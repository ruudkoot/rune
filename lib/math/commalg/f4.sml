(* Faugere's F4 Groebner basis algorithm over `SparseExactCore` CSR Macaulay
   matrices, supporting arbitrary `RingCtx.field_ctx`, finite fields `F_q`,
   and verified multi-prime CRT-reconstructed `Q` with pure immutable state.

   Implements: F4 *)

structure F4 :> F4 =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  datatype selection_strategy =
      Normal
    | Sugar
    | Homogeneous

  type options = {
    strategy : selection_strategy,
    useModularQ : bool,
    verifyModular : bool,
    interReduce : bool
  }

  type 'a stats = {
    basis : 'a GroebnerCtx.poly list,
    rounds : int,
    pairsProcessed : int,
    pairsSkipped : int,
    maxMatrixRows : int,
    maxMatrixCols : int
  }

  type 'a partial = {
    partialBasis : 'a GroebnerCtx.poly list,
    rounds : int,
    pairsProcessed : int
  }

  val defaultOptions : options = {
    strategy = Normal,
    useModularQ = true,
    verifyModular = true,
    interReduce = true
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Monomial helpers and canonical maps ---- *)

  fun monoCompareLex (a : MPoly.mono, b : MPoly.mono) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  structure MonoMap = OrdMapFn (struct
    type ord_key = MPoly.mono
    val compare = monoCompareLex
  end)

  structure MonoSet = OrdSetFn (struct
    type ord_key = MPoly.mono
    val compare = monoCompareLex
  end)

  structure ShiftRowKey = struct
    type ord_key = int * MPoly.mono
    fun compare ((i1, m1), (i2, m2)) =
      case Int.compare (i1, i2) of
        EQUAL => monoCompareLex (m1, m2)
      | ord => ord
  end

  structure ShiftRowSet = OrdSetFn (ShiftRowKey)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun equalMono (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun monoCoprime (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i =
        i >= n orelse ((Vector.sub (a, i) = 0 orelse Vector.sub (b, i) = 0) andalso go (i + 1))
    in
      go 0
    end

  fun monoMul (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun monoDiv (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun monoLcm (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun polyMaxDeg (p : 'a GroebnerCtx.poly) : int =
    List.foldl (fn ((_, m), acc) => Int.max (acc, monoDeg m)) 0 (GroebnerCtx.toTerms p)

  fun polyTermCount (p : 'a GroebnerCtx.poly) : int =
    List.length (GroebnerCtx.toTerms p)

  fun makeMonic (fctx : 'a RingCtx.field_ctx) (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
    case GroebnerCtx.leadTerm p of
      NONE => p
    | SOME (lc, _) =>
        let val rCtx = #ring fctx in
          if #equal rCtx (lc, #one rCtx) then p
          else GroebnerCtx.scale rCtx (#inv fctx lc, p)
        end

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfVec (a : IntInf.int vector, b : IntInf.int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfMat (a : IntInf.int vector vector, b : IntInf.int vector vector) : bool =
    let
      val m = Vector.length a
      fun go i = i >= m orelse (equalInfVec (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      m = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (GroebnerCtx.Lex, GroebnerCtx.Lex) = true
    | equalOrder (GroebnerCtx.GrLex, GroebnerCtx.GrLex) = true
    | equalOrder (GroebnerCtx.GrevLex, GroebnerCtx.GrevLex) = true
    | equalOrder (GroebnerCtx.NegLex, GroebnerCtx.NegLex) = true
    | equalOrder (GroebnerCtx.NegGrevLex, GroebnerCtx.NegGrevLex) = true
    | equalOrder (GroebnerCtx.Block (k1, a1, b1), GroebnerCtx.Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (GroebnerCtx.ProductOrder bs1, GroebnerCtx.ProductOrder bs2) =
        let
          fun go ([], []) = true
            | go ((k1, o1) :: r1, (k2, o2) :: r2) =
                k1 = k2 andalso equalOrder (o1, o2) andalso go (r1, r2)
            | go _ = false
        in
          go (bs1, bs2)
        end
    | equalOrder (GroebnerCtx.Weighted (w1, t1), GroebnerCtx.Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder (GroebnerCtx.MatrixOrder m1, GroebnerCtx.MatrixOrder m2) = equalInfMat (m1, m2)
    | equalOrder _ = false

  fun equalRing (r1 : GroebnerCtx.ring, r2 : GroebnerCtx.ring) : bool =
    equalStringVec (#vars (#spec r1), #vars (#spec r2))
    andalso equalOrder (#order r1, #order r2)

  fun validateGlobalRing (oper : string, r : GroebnerCtx.ring) : int =
    let
      val n = Vector.length (#vars (#spec r))
      val _ = GroebnerCtx.fromTerms RingCtx.intRingCtx (r, [])
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, oper,
               "F4 requires a global monomial order")
    in
      n
    end

  fun checkPolysInRing (oper : string, r : GroebnerCtx.ring, ps : 'a GroebnerCtx.poly list) : unit =
    List.app (fn p =>
      if equalRing (GroebnerCtx.ringOf p, r) then ()
      else MathError.raiseError (MathError.RingMismatch, oper,
             "polynomial does not belong to target ring")) ps

  (* ---- Symbolic Preprocessing & Macaulay Matrix Reduction ---- *)

  type 'a red_entry = {
    idx : int,
    terms : ('a * MPoly.mono) list,
    lm : MPoly.mono,
    lmDeg : int,
    numTerms : int
  }

  fun symbolicPreprocessCore (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (ring : GroebnerCtx.ring,
         n : int,
         basisVec : 'a red_entry vector,
         reducers : 'a red_entry list,
         initRows : (int * MPoly.mono) list)
        : {matrix : 'a SparseExactCore.csr, colMonos : MPoly.mono vector, lmSet : MonoSet.set} =
    let
      val rCtx = #ring fctx
      val cmpAsc = GroebnerCtx.compareMono (n, #order ring)
      val maxNnz = #maxNnz bdg
      val maxRows = #maxMatrixRows bdg
      val maxCols = #maxMatrixCols bdg
      val maxDeg = #maxDegree bdg

      fun findReducer (m : MPoly.mono, mDeg : int) : 'a red_entry option =
        let
          fun scan ([], bestOpt) = bestOpt
            | scan (e :: rest, bestOpt) =
                if #lmDeg e <= mDeg andalso monoDivides (#lm e, m) then
                  case bestOpt of
                    NONE => scan (rest, SOME e)
                  | SOME b =>
                      if #numTerms e < #numTerms b
                         orelse (#numTerms e = #numTerms b andalso #idx e < #idx b)
                      then scan (rest, SOME e)
                      else scan (rest, bestOpt)
                else scan (rest, bestOpt)
        in
          scan (reducers, NONE)
        end

      fun addShiftedRow (idx : int, shift : MPoly.mono,
                         rowSet : ShiftRowSet.set,
                         rowsAcc : ('a * MPoly.mono) list list,
                         rowCnt : int,
                         nnzCnt : int,
                         lmSet : MonoSet.set,
                         doneSet : MonoSet.set,
                         todoSet : MonoSet.set) =
        let
          val key = (idx, shift)
        in
          if ShiftRowSet.member (rowSet, key) then
            (rowSet, rowsAcc, rowCnt, nnzCnt, lmSet, doneSet, todoSet)
          else
            let
              val e = Vector.sub (basisVec, idx)
              val rowCnt' = rowCnt + 1
              val () = CommAlgBudget.checkMatrixDim (bdg, "F4.symbolicPreprocess", rowCnt', 0)
              val shiftedTerms = List.map (fn (c, tm) => (c, monoMul (shift, tm))) (#terms e)
              val lenT = List.length shiftedTerms
              val nnzCnt' = nnzCnt + lenT
              val () =
                if nnzCnt' > maxNnz then
                  MathError.raiseError (MathError.Budget, "F4.symbolicPreprocess",
                    "Macaulay matrix nnz " ^ Int.toString nnzCnt' ^ " exceeds maxNnz " ^ Int.toString maxNnz)
                else ()
              val (lmRow, tailTerms) =
                case shiftedTerms of
                  ((_, m0) :: tl) => (m0, tl)
                | [] => (zeroMono n, [])
              val () =
                if monoDeg lmRow > maxDeg then
                  CommAlgBudget.checkDegree (bdg, "F4.symbolicPreprocess", monoDeg lmRow)
                else ()
              val lmSet' = MonoSet.add (lmSet, lmRow)
              val doneSet' = MonoSet.add (doneSet, lmRow)
              val todoSet' =
                List.foldl (fn ((_, tm), td) =>
                  let
                    val d = monoDeg tm
                    val () =
                      if d > maxDeg then
                        CommAlgBudget.checkDegree (bdg, "F4.symbolicPreprocess", d)
                      else ()
                  in
                    if MonoSet.member (doneSet', tm) then td
                    else MonoSet.add (td, tm)
                  end) todoSet tailTerms
            in
              (ShiftRowSet.add (rowSet, key), shiftedTerms :: rowsAcc, rowCnt', nnzCnt',
               lmSet', doneSet', todoSet')
            end
        end

      val (rowSet0, rows0, rowCnt0, nnz0, lmSet0, done0, todo0) =
        List.foldl (fn ((idx, shift), (rs, ra, rc, nc, ls, ds, ts)) =>
          addShiftedRow (idx, shift, rs, ra, rc, nc, ls, ds, ts))
          (ShiftRowSet.empty, [], 0, 0, MonoSet.empty, MonoSet.empty, MonoSet.empty)
          initRows

      fun preprocessLoop (rowSet, rowsAcc, rowCnt, nnzCnt, lmSet, doneSet, todoSet) =
        case MonoSet.minView todoSet of
          NONE => (List.rev rowsAcc, rowCnt, lmSet, doneSet)
        | SOME (m, todoRest) =>
            if MonoSet.member (doneSet, m) then
              preprocessLoop (rowSet, rowsAcc, rowCnt, nnzCnt, lmSet, doneSet, todoRest)
            else
              let
                val done1 = MonoSet.add (doneSet, m)
                val () =
                  if MonoSet.size done1 > maxCols then
                    CommAlgBudget.checkMatrixDim (bdg, "F4.symbolicPreprocess", rowCnt, MonoSet.size done1)
                  else ()
                val mDeg = monoDeg m
              in
                case findReducer (m, mDeg) of
                  NONE =>
                    preprocessLoop (rowSet, rowsAcc, rowCnt, nnzCnt, lmSet, done1, todoRest)
                | SOME red =>
                    let
                      val shift = monoDiv (m, #lm red)
                      val (rs', ra', rc', nc', ls', ds', ts') =
                        addShiftedRow (#idx red, shift, rowSet, rowsAcc, rowCnt, nnzCnt,
                                       lmSet, done1, todoRest)
                    in
                      preprocessLoop (rs', ra', rc', nc', ls', ds', ts')
                    end
              end

      val (allRows, numRows, lmSetFinal, allMonosSet) =
        preprocessLoop (rowSet0, rows0, rowCnt0, nnz0, lmSet0, done0, todo0)

      val sortedMonosDesc =
        mergeSortBy (fn (a, b) =>
          case cmpAsc (a, b) of
            GREATER => LESS
          | LESS => GREATER
          | EQUAL => EQUAL)
          (MonoSet.toList allMonosSet)

      val numCols = List.length sortedMonosDesc
      val () = CommAlgBudget.checkMatrixDim (bdg, "F4.symbolicPreprocess", numRows, numCols)
      val colMonos = Vector.fromList sortedMonosDesc

      val colMap =
        let
          fun build ([], _, acc) = acc
            | build (m :: ms, idx, acc) = build (ms, idx + 1, MonoMap.insert (acc, m, idx))
        in
          build (sortedMonosDesc, 0, MonoMap.empty)
        end

      val triplets =
        let
          fun addRow (rIdx, [], acc) = acc
            | addRow (rIdx, (c, m) :: ts, acc) =
                let val cIdx = MonoMap.lookup (colMap, m) in
                  addRow (rIdx, ts, (rIdx, cIdx, c) :: acc)
                end
          fun loop ([], _, acc) = List.rev acc
            | loop (row :: rs, rIdx, acc) =
                loop (rs, rIdx + 1, addRow (rIdx, row, acc))
        in
          loop (allRows, 0, [])
        end

      val matrix =
        SparseExactCore.fromTriplets rCtx {rows = numRows, cols = numCols, entries = triplets}
    in
      {matrix = matrix, colMonos = colMonos, lmSet = lmSetFinal}
    end

  fun symbolicPreprocess (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({ring, basis, pairs} : {ring : GroebnerCtx.ring, basis : 'a GroebnerCtx.poly list, pairs : (int * int) list})
        : {matrix : 'a SparseExactCore.csr, colMonos : MPoly.mono vector} =
    let
      val () = validateBudget ("F4.symbolicPreprocess", bdg)
      val n = validateGlobalRing ("F4.symbolicPreprocess", ring)
      val () = checkPolysInRing ("F4.symbolicPreprocess", ring, basis)
      val bLen = List.length basis
      val basisVec =
        Vector.fromList (List.tabulate (bLen, fn idx =>
          let
            val p = List.nth (basis, idx)
            val ts = GroebnerCtx.toTerms p
            val lm = case ts of (_, m) :: _ => m | [] => zeroMono n
          in
            {idx = idx, terms = ts, lm = lm, lmDeg = monoDeg lm, numTerms = List.length ts}
          end))
      val reducers =
        let
          fun collect (i, acc) =
            if i >= bLen then List.rev acc
            else
              let val e = Vector.sub (basisVec, i) in
                if #numTerms e = 0 then collect (i + 1, acc)
                else collect (i + 1, e :: acc)
              end
        in
          collect (0, [])
        end
      val initRows =
        List.foldr (fn ((i, j), acc) =>
          if i < 0 orelse i >= bLen orelse j < 0 orelse j >= bLen then
            MathError.raiseError (MathError.Domain, "F4.symbolicPreprocess",
              "pair index out of range")
          else
            let
              val ei = Vector.sub (basisVec, i)
              val ej = Vector.sub (basisVec, j)
            in
              if #numTerms ei = 0 orelse #numTerms ej = 0 then
                MathError.raiseError (MathError.Domain, "F4.symbolicPreprocess",
                  "pair references zero basis polynomial")
              else
                let
                  val l = monoLcm (#lm ei, #lm ej)
                  val si = monoDiv (l, #lm ei)
                  val sj = monoDiv (l, #lm ej)
                in
                  (i, si) :: (j, sj) :: acc
                end
            end) [] pairs
    in
      if List.null initRows then
        {matrix = SparseExactCore.fromTriplets (#ring fctx) {rows = 0, cols = 0, entries = []},
         colMonos = Vector.fromList []}
      else
        let
          val {matrix, colMonos, ...} =
            symbolicPreprocessCore bdg fctx (ring, n, basisVec, reducers, initRows)
        in
          {matrix = matrix, colMonos = colMonos}
        end
    end

  fun reduceMacaulayMatrix (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({ring, matrix, colMonos} : {ring : GroebnerCtx.ring, matrix : 'a SparseExactCore.csr, colMonos : MPoly.mono vector})
        : 'a GroebnerCtx.poly list =
    let
      val () = validateBudget ("F4.reduceMacaulayMatrix", bdg)
      val _ = validateGlobalRing ("F4.reduceMacaulayMatrix", ring)
      val numCols = SparseExactCore.cols matrix
      val () =
        if numCols <> Vector.length colMonos then
          MathError.raiseError (MathError.DimensionMismatch, "F4.reduceMacaulayMatrix",
            "matrix column count does not match colMonos length")
        else ()
      val () = CommAlgBudget.checkMatrixDim (bdg, "F4.reduceMacaulayMatrix", SparseExactCore.rows matrix, numCols)
    in
      if SparseExactCore.rows matrix = 0 orelse numCols = 0 then []
      else
        let
          val rCtx = #ring fctx
          val sBdg = CommAlgBudget.toSparseBudget bdg
          val {echelon, ...} = SparseExactCore.echelonForm sBdg fctx matrix
          val trips = SparseExactCore.toTriplets echelon
          fun flushRow ([], acc) = acc
            | flushRow (revTerms, acc) =
                let
                  val p = GroebnerCtx.fromTerms rCtx (ring, List.rev revTerms)
                in
                  if GroebnerCtx.isZero p then acc else p :: acc
                end
          fun group ([], _, curRow, acc) = List.rev (flushRow (curRow, acc))
            | group ((rIdx, cIdx, v) :: rest, prevR, curRow, acc) =
                if #isZero rCtx v then group (rest, prevR, curRow, acc)
                else
                  let val term = (v, Vector.sub (colMonos, cIdx)) in
                    if rIdx = prevR then
                      group (rest, prevR, term :: curRow, acc)
                    else
                      group (rest, rIdx, [term], flushRow (curRow, acc))
                  end
        in
          group (trips, ~1, [], [])
        end
    end

  (* ---- Main F4 Algorithm over an arbitrary RingCtx.field_ctx ---- *)

  type 'a f4_entry = {
    id : int,
    poly : 'a GroebnerCtx.poly,
    terms : ('a * MPoly.mono) list,
    lm : MPoly.mono,
    lmDeg : int,
    numTerms : int,
    sugar : int
  }

  type crit_pair = {
    i : int,
    j : int,
    lcm : MPoly.mono,
    lcmDeg : int,
    sugar : int,
    pairId : int
  }

  fun selectBatch (strat : selection_strategy, pairs : crit_pair list)
        : crit_pair list * crit_pair list =
    case pairs of
      [] => ([], [])
    | p0 :: rest0 =>
        let
          fun keyOf (p : crit_pair) =
            case strat of
              Normal => #lcmDeg p
            | Sugar => #sugar p
            | Homogeneous => #lcmDeg p
          val minKey =
            List.foldl (fn (p, acc) => Int.min (acc, keyOf p)) (keyOf p0) rest0
          fun part ([], sel, rem) = (List.rev sel, List.rev rem)
            | part (p :: ps, sel, rem) =
                if keyOf p = minKey then part (ps, p :: sel, rem)
                else part (ps, sel, p :: rem)
        in
          part (pairs, [], [])
        end

  fun sortPolysDesc (n : int, ord : GroebnerCtx.mono_order, ps : 'a GroebnerCtx.poly list)
        : 'a GroebnerCtx.poly list =
    let
      val cmp = GroebnerCtx.compareMono (n, ord)
    in
      mergeSortBy (fn (p1, p2) =>
        case (GroebnerCtx.leadMono p1, GroebnerCtx.leadMono p2) of
          (SOME m1, SOME m2) =>
            (case cmp (m1, m2) of GREATER => LESS | LESS => GREATER | EQUAL => EQUAL)
        | _ => EQUAL) ps
    end

  fun interReducePolys (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (n : int, ring : GroebnerCtx.ring, polys : 'a GroebnerCtx.poly list)
        : 'a GroebnerCtx.poly list =
    let
      val nonzero = List.map (makeMonic fctx) (List.filter (fn p => not (GroebnerCtx.isZero p)) polys)
      val indexed = List.tabulate (List.length nonzero, fn i =>
        let
          val p = List.nth (nonzero, i)
          val lm = case GroebnerCtx.leadMono p of SOME m => m | NONE => zeroMono n
        in
          (i, p, lm)
        end)
      val minimal =
        List.filter (fn (i, _, lmi) =>
          not (List.exists (fn (j, _, lmj) =>
            j <> i andalso monoDivides (lmj, lmi)
            andalso (not (equalMono (lmj, lmi)) orelse j < i)) indexed)) indexed
      val minPolys = List.map #2 minimal
      val k = List.length minPolys
      fun reduceAll (idx, curVec) =
        if idx >= k then Vector.foldr (op ::) [] curVec
        else
          let
            val p = Vector.sub (curVec, idx)
            val others =
              List.mapPartial (fn j => if j = idx then NONE else SOME (Vector.sub (curVec, j)))
                (List.tabulate (k, fn j => j))
            val pRed = makeMonic fctx (GroebnerCtx.normalFormField fctx (p, others))
            val () =
              if polyTermCount pRed > #maxTerms bdg then
                MathError.raiseError (MathError.Budget, "F4.interReduce", "maxTerms limit exceeded")
              else ()
            val nextVec = Vector.tabulate (k, fn j => if j = idx then pRed else Vector.sub (curVec, j))
          in
            reduceAll (idx + 1, nextVec)
          end
      val reduced = reduceAll (0, Vector.fromList minPolys)
    in
      sortPolysDesc (n, #order ring, reduced)
    end

  fun groebner (bdg : budget) (opts : options) (fctx : 'a RingCtx.field_ctx)
        (ring : GroebnerCtx.ring, gens : 'a GroebnerCtx.poly list)
        : ('a stats, 'a partial) MathError.decision =
    let
      val () = validateBudget ("F4.groebner", bdg)
      val n = validateGlobalRing ("F4.groebner", ring)
      val () = checkPolysInRing ("F4.groebner", ring, gens)
      val rCtx = #ring fctx
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun getE (st : 'a f4_entry IntMap.map, id : int) : 'a f4_entry = IntMap.lookup (st, id)

      fun currentActivePolys (st, active) =
        List.map (fn id => #poly (getE (st, id))) active

      fun addEntry (st, nextId, p : 'a GroebnerCtx.poly, sugar : int) =
        let
          val pm = makeMonic fctx p
          val ts = GroebnerCtx.toTerms pm
          val lm = case ts of (_, m) :: _ => m | [] => zeroMono n
          val e : 'a f4_entry = {
            id = nextId,
            poly = pm,
            terms = ts,
            lm = lm,
            lmDeg = monoDeg lm,
            numTerms = List.length ts,
            sugar = sugar
          }
        in
          (IntMap.insert (st, nextId, e), nextId + 1, e)
        end

      fun insertActive (st, gid, active) =
        let
          val eNew = getE (st, gid)
          val dNew = #lmDeg eNew
          val lenNew = #numTerms eNew
          fun go [] = [gid]
            | go (x :: xs) =
                let val ex = getE (st, x) in
                  if dNew < #lmDeg ex orelse (dNew = #lmDeg ex andalso lenNew <= #numTerms ex) then
                    gid :: x :: xs
                  else x :: go xs
                end
        in
          go active
        end

      fun gmUpdate (st, newEntry : 'a f4_entry, active : int list,
                    pairs : crit_pair list, nextPid : int, skipped : int)
            : int list * crit_pair list * int * int =
        let
          val t = #id newEntry
          val lmT = #lm newEntry
          val lmDegT = #lmDeg newEntry
          val sugT = #sugar newEntry
          val cands = List.map (fn g =>
            let val lmG = #lm (getE (st, g)) in
              (g, monoLcm (lmG, lmT), monoCoprime (lmG, lmT))
            end) active
          fun filterMF ([], dAcc, sk) = (dAcc, sk)
            | filterMF ((c as (_, lcmG, coprimeG)) :: restC, dAcc, sk) =
                if coprimeG then filterMF (restC, c :: dAcc, sk)
                else
                  let fun dom (_, lcmO, _) = monoDivides (lcmO, lcmG) in
                    if List.exists dom restC orelse List.exists dom dAcc then
                      filterMF (restC, dAcc, sk + 1)
                    else filterMF (restC, c :: dAcc, sk)
                  end
          val (dList, sk1) = filterMF (cands, [], 0)
          fun filterProd ([], eAcc, pid, sk) = (eAcc, pid, sk)
            | filterProd ((g, lcmG, coprimeG) :: restD, eAcc, pid, sk) =
                if coprimeG then filterProd (restD, eAcc, pid, sk + 1)
                else
                  let
                    val eG = getE (st, g)
                    val lcmDeg = monoDeg lcmG
                    val sug = Int.max (#sugar eG + lcmDeg - #lmDeg eG, sugT + lcmDeg - lmDegT)
                    val pr : crit_pair = {
                      i = g, j = t, lcm = lcmG, lcmDeg = lcmDeg, sugar = sug, pairId = pid
                    }
                  in
                    filterProd (restD, pr :: eAcc, pid + 1, sk)
                  end
          val (newPairs, nextPid', sk2) = filterProd (dList, [], nextPid, 0)
          fun filterB ([], bAcc, sk) = (bAcc, sk)
            | filterB ((p as {i, j, lcm = lcmIJ, ...}) :: restB, bAcc, sk) =
                if monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getE (st, i)), lmT)
                    val lcmJT = monoLcm (#lm (getE (st, j)), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc, sk)
                    else filterB (restB, bAcc, sk + 1)
                  end
                else filterB (restB, p :: bAcc, sk)
          val (survB, sk3) = filterB (pairs, [], 0)
          val prunedActive =
            List.filter (fn g => not (monoDivides (lmT, #lm (getE (st, g))))) active
          val activeNew = insertActive (st, t, prunedActive)
        in
          (activeNew, List.revAppend (newPairs, survB), nextPid', skipped + sk1 + sk2 + sk3)
        end

      val sortedGens =
        let
          val nz = List.filter (fn g => not (GroebnerCtx.isZero g)) gens
          val tagged = List.tabulate (List.length nz, fn i =>
            let val p = List.nth (nz, i) in (i, p, polyMaxDeg p, polyTermCount p) end)
        in
          List.map #2 (mergeSortBy (fn ((i1, _, d1, c1), (i2, _, d2, c2)) =>
            case Int.compare (d1, d2) of
              EQUAL => (case Int.compare (c1, c2) of EQUAL => Int.compare (i1, i2) | o2 => o2)
            | o1 => o1) tagged)
        end

      fun initLoop ([], st, nextId, active, pairs, nextPid, skipped) =
            MathError.Decided (st, nextId, active, pairs, nextPid, skipped, false)
        | initLoop (g :: rest, st, nextId, active, pairs, nextPid, skipped) =
            let
              val degG = polyMaxDeg g
              val cntG = polyTermCount g
            in
              if degG > maxDegree then
                MathError.Undetermined {
                  reason = "maxDegree limit exceeded",
                  partial = {partialBasis = currentActivePolys (st, active), rounds = 0, pairsProcessed = 0}
                }
              else if cntG > maxTerms then
                MathError.Undetermined {
                  reason = "maxTerms limit exceeded",
                  partial = {partialBasis = currentActivePolys (st, active), rounds = 0, pairsProcessed = 0}
                }
              else
                let
                  val gRed =
                    if List.null active then g
                    else GroebnerCtx.normalFormField fctx (g, currentActivePolys (st, active))
                in
                  if GroebnerCtx.isZero gRed then
                    initLoop (rest, st, nextId, active, pairs, nextPid, skipped)
                  else
                    let
                      val degR = polyMaxDeg gRed
                      val cntR = polyTermCount gRed
                    in
                      if degR > maxDegree then
                        MathError.Undetermined {
                          reason = "maxDegree limit exceeded",
                          partial = {partialBasis = currentActivePolys (st, active), rounds = 0, pairsProcessed = 0}
                        }
                      else if cntR > maxTerms then
                        MathError.Undetermined {
                          reason = "maxTerms limit exceeded",
                          partial = {partialBasis = currentActivePolys (st, active), rounds = 0, pairsProcessed = 0}
                        }
                      else
                        let
                          val (st1, nextId1, e) = addEntry (st, nextId, gRed, Int.max (degG, degR))
                        in
                          if #lmDeg e = 0 then
                            if maxBasisSize < 1 then
                              MathError.Undetermined {
                                reason = "maxBasisSize limit exceeded",
                                partial = {partialBasis = [], rounds = 0, pairsProcessed = 0}
                              }
                            else
                              MathError.Decided (st1, nextId1, [#id e], [], nextPid, skipped, true)
                          else
                            let
                              val (active', pairs', nextPid', skipped') =
                                gmUpdate (st1, e, active, pairs, nextPid, skipped)
                            in
                              if List.length active' > maxBasisSize then
                                MathError.Undetermined {
                                  reason = "maxBasisSize limit exceeded",
                                  partial = {partialBasis = currentActivePolys (st1, active'), rounds = 0, pairsProcessed = 0}
                                }
                              else
                                initLoop (rest, st1, nextId1, active', pairs', nextPid', skipped')
                            end
                        end
                    end
                end
            end

      fun buildBasisVec (st : 'a f4_entry IntMap.map, nextId : int) : 'a red_entry vector =
        Vector.tabulate (nextId, fn id =>
          let val e = getE (st, id) in
            {idx = id, terms = #terms e, lm = #lm e, lmDeg = #lmDeg e, numTerms = #numTerms e}
          end)

      fun mainLoop (st, nextId, active, pairs, nextPid, rounds, processed, skipped, maxR, maxC) =
        case pairs of
          [] =>
            let
              val rawPolys = currentActivePolys (st, active)
              val finalPolys =
                if #interReduce opts then
                  interReducePolys bdg fctx (n, ring, rawPolys)
                else
                  sortPolysDesc (n, #order ring, rawPolys)
            in
              MathError.Decided {
                basis = finalPolys,
                rounds = rounds,
                pairsProcessed = processed,
                pairsSkipped = skipped,
                maxMatrixRows = maxR,
                maxMatrixCols = maxC
              }
            end
        | _ =>
            let
              val (batch, restPairs) = selectBatch (#strategy opts, pairs)
              val batchLen = List.length batch
              val processed' = processed + batchLen
            in
              if processed' > maxSPolys then
                MathError.Undetermined {
                  reason = "maxSPolys limit exceeded",
                  partial = {
                    partialBasis = currentActivePolys (st, active),
                    rounds = rounds,
                    pairsProcessed = processed
                  }
                }
              else
                let
                  val roundMaxDeg =
                    List.foldl (fn (p, acc) => Int.max (acc, #lcmDeg p)) 0 batch
                  val roundSugar =
                    List.foldl (fn (p, acc) => Int.max (acc, #sugar p)) 0 batch
                in
                  if roundMaxDeg > maxDegree then
                    MathError.Undetermined {
                      reason = "maxDegree limit exceeded",
                      partial = {
                        partialBasis = currentActivePolys (st, active),
                        rounds = rounds,
                        pairsProcessed = processed
                      }
                    }
                  else
                    let
                      val basisVec = buildBasisVec (st, nextId)
                      val reducers = List.map (fn id => Vector.sub (basisVec, id)) active
                      val initRows =
                        List.foldr (fn (p, acc) =>
                          let
                            val ei = Vector.sub (basisVec, #i p)
                            val ej = Vector.sub (basisVec, #j p)
                            val si = monoDiv (#lcm p, #lm ei)
                            val sj = monoDiv (#lcm p, #lm ej)
                          in
                            (#i p, si) :: (#j p, sj) :: acc
                          end) [] batch
                      val roundRes =
                        let
                          val {matrix, colMonos, lmSet} =
                            symbolicPreprocessCore bdg fctx (ring, n, basisVec, reducers, initRows)
                          val mRows = SparseExactCore.rows matrix
                          val mCols = SparseExactCore.cols matrix
                          val reduced =
                            reduceMacaulayMatrix bdg fctx
                              {ring = ring, matrix = matrix, colMonos = colMonos}
                        in
                          MathError.Decided (reduced, lmSet, mRows, mCols)
                        end
                        handle MathError.Error {kind = MathError.Budget, msg, ...} =>
                          MathError.Undetermined {
                            reason = msg,
                            partial = {
                              partialBasis = currentActivePolys (st, active),
                              rounds = rounds,
                              pairsProcessed = processed
                            }
                          }
                    in
                      case roundRes of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided (reducedPolys, lmSet, mRows, mCols) =>
                          let
                            val rounds' = rounds + 1
                            val maxR' = Int.max (maxR, mRows)
                            val maxC' = Int.max (maxC, mCols)
                            (* Extract genuinely new leading monomials not in LM(F) or LM(active) *)
                            val newPolys =
                              List.filter (fn h =>
                                case GroebnerCtx.leadMono h of
                                  NONE => false
                                | SOME lmH =>
                                    not (MonoSet.member (lmSet, lmH))
                                    andalso not (List.exists (fn id =>
                                      monoDivides (#lm (getE (st, id)), lmH)) active)) reducedPolys
                            (* Add new polynomials smallest-LM first for cleaner pruning *)
                            val cmpAsc = GroebnerCtx.compareMono (n, #order ring)
                            val newPolysSorted =
                              mergeSortBy (fn (p1, p2) =>
                                case (GroebnerCtx.leadMono p1, GroebnerCtx.leadMono p2) of
                                  (SOME m1, SOME m2) => cmpAsc (m1, m2)
                                | _ => EQUAL) newPolys

                            fun insertNew ([], stC, nidC, actC, prsC, pidC, skC) =
                                  MathError.Decided (stC, nidC, actC, prsC, pidC, skC, false)
                              | insertNew (h :: hs, stC, nidC, actC, prsC, pidC, skC) =
                                  let
                                    val lmH = case GroebnerCtx.leadMono h of SOME m => m | NONE => zeroMono n
                                    (* Reduce h against current active basis if an earlier polynomial
                                       inserted in this same F4 round divides lmH; never discard nonzero
                                       reduced polynomials from popped critical pairs. *)
                                    val hRed =
                                      if List.exists (fn id => monoDivides (#lm (getE (stC, id)), lmH)) actC then
                                        GroebnerCtx.normalFormField fctx (h, currentActivePolys (stC, actC))
                                      else h
                                  in
                                    if GroebnerCtx.isZero hRed then
                                      insertNew (hs, stC, nidC, actC, prsC, pidC, skC)
                                    else
                                      let
                                        val degH = polyMaxDeg hRed
                                        val cntH = polyTermCount hRed
                                      in
                                        if degH > maxDegree then
                                          MathError.Undetermined {
                                            reason = "maxDegree limit exceeded",
                                            partial = {partialBasis = currentActivePolys (stC, actC),
                                                       rounds = rounds', pairsProcessed = processed'}
                                          }
                                        else if cntH > maxTerms then
                                          MathError.Undetermined {
                                            reason = "maxTerms limit exceeded",
                                            partial = {partialBasis = currentActivePolys (stC, actC),
                                                       rounds = rounds', pairsProcessed = processed'}
                                          }
                                        else
                                          let
                                            val sugH = Int.max (degH, roundSugar)
                                            val (st1, nid1, eNew) = addEntry (stC, nidC, hRed, sugH)
                                          in
                                            if #lmDeg eNew = 0 then
                                              MathError.Decided (st1, nid1, [#id eNew], [], pidC, skC, true)
                                            else
                                              let
                                                val (act1, prs1, pid1, sk1) =
                                                  gmUpdate (st1, eNew, actC, prsC, pidC, skC)
                                              in
                                                if List.length act1 > maxBasisSize then
                                                  MathError.Undetermined {
                                                    reason = "maxBasisSize limit exceeded",
                                                    partial = {partialBasis = currentActivePolys (st1, act1),
                                                               rounds = rounds', pairsProcessed = processed'}
                                                  }
                                                else
                                                  insertNew (hs, st1, nid1, act1, prs1, pid1, sk1)
                                              end
                                          end
                                      end
                                  end
                          in
                            case insertNew (newPolysSorted, st, nextId, active, restPairs, nextPid, skipped) of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided (_, _, _, _, _, sk', true) =>
                                MathError.Decided {
                                  basis = [GroebnerCtx.one rCtx ring],
                                  rounds = rounds',
                                  pairsProcessed = processed',
                                  pairsSkipped = sk',
                                  maxMatrixRows = maxR',
                                  maxMatrixCols = maxC'
                                }
                            | MathError.Decided (st', nid', act', prs', pid', sk', false) =>
                                mainLoop (st', nid', act', prs', pid', rounds', processed', sk', maxR', maxC')
                          end
                    end
                end
            end
    in
      if List.null sortedGens then
        MathError.Decided {
          basis = [],
          rounds = 0,
          pairsProcessed = 0,
          pairsSkipped = 0,
          maxMatrixRows = 0,
          maxMatrixCols = 0
        }
      else
        (case initLoop (sortedGens, IntMap.empty, 0, [], [], 0, 0) of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided (_, _, _, _, _, skipped0, true) =>
             MathError.Decided {
               basis = [GroebnerCtx.one rCtx ring],
               rounds = 0,
               pairsProcessed = 0,
               pairsSkipped = skipped0,
               maxMatrixRows = 0,
               maxMatrixCols = 0
             }
         | MathError.Decided (st0, nextId0, active0, pairs0, nextPid0, skipped0, false) =>
             mainLoop (st0, nextId0, active0, pairs0, nextPid0, 0, 0, skipped0, 0, 0))
        handle MathError.Error {kind = MathError.Budget, msg, ...} =>
          MathError.Undetermined {
            reason = msg,
            partial = {partialBasis = [], rounds = 0, pairsProcessed = 0}
          }
    end

  fun groebnerFiniteField (bdg : budget) (opts : options) (ffctx : 'a RingCtx.finite_field_ctx)
        (ring : GroebnerCtx.ring, gens : 'a GroebnerCtx.poly list)
        : ('a stats, 'a partial) MathError.decision =
    groebner bdg opts (#field ffctx) (ring, gens)

  (* ---- Modular CRT + Wang Rational Reconstruction F4 over Q ---- *)

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun modInvInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val am = IntInf.mod (a, m)
    in
      if am = zeroI then
        MathError.raiseError (MathError.DivByZero, "F4.modInvInf", "division by zero mod p")
      else
        let val {g, u, ...} = extGcdInf (am, m) in
          if g <> oneI then
            MathError.raiseError (MathError.DivByZero, "F4.modInvInf", "non-invertible mod p")
          else IntInf.mod (u, m)
        end
    end

  fun mkPrimeFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      fun norm x = IntInf.mod (x, p)
      fun invFn x = modInvInf (x, p)
      val rCtx : IntInf.int RingCtx.ring_ctx = {
        name = "GF(" ^ IntInf.toString p ^ ")",
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => norm x = zeroI,
        equal = fn (a, b) => norm (IntInf.- (a, b)) = zeroI,
        compare = fn (a, b) => IntInf.compare (norm a, norm b),
        toString = fn x => IntInf.toString (norm x),
        add = fn (a, b) => norm (IntInf.+ (a, b)),
        sub = fn (a, b) => norm (IntInf.- (a, b)),
        neg = fn a => norm (IntInf.~ a),
        mul = fn (a, b) => norm (IntInf.* (a, b)),
        fromInt = norm,
        invOpt = fn x => if norm x = zeroI then NONE else SOME (invFn x)
      }
    in
      {
        ring = rCtx,
        inv = invFn,
        divF = fn (a, b) => norm (IntInf.* (a, invFn b)),
        fromRational = fn q => norm (IntInf.* (Rational.num q, invFn (Rational.den q)))
      }
    end

  fun isqrtInf (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zeroI) then zeroI
    else
      let
        fun loop x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
            if IntInf.>= (y, x) then x else loop y
          end
        val bits = IntInf.log2 n
        val start = IntInf.<< (oneI, Word.fromInt ((bits div 2) + 1))
      in
        loop start
      end

  (* Wang's exact rational reconstruction: recover r / t with |r|, t <= sqrt(m/2), gcd(|r|, t) = 1 *)
  fun ratRecon (a0 : IntInf.int, m : IntInf.int) : Rational.t option =
    let
      val a = IntInf.mod (a0, m)
    in
      if a = zeroI then SOME Rational.zero
      else
        let
          val bound = isqrtInf (IntInf.quot (m, twoI))
          fun loop (r0, r1, t0, t1) =
            if IntInf.<= (r1, bound) then
              let
                val (rn, tn) =
                  if IntInf.< (t1, zeroI) then (IntInf.~ r1, IntInf.~ t1)
                  else (r1, t1)
              in
                if tn = zeroI orelse IntInf.> (tn, bound) then NONE
                else if Rational.gcd (rn, tn) <> oneI then NONE
                else if IntInf.mod (IntInf.- (IntInf.* (tn, a), rn), m) <> zeroI then NONE
                else SOME (Rational.make (rn, tn))
              end
            else
              let
                val (q, r2) = IntInf.quotRem (r0, r1)
                val t2 = IntInf.- (t0, IntInf.* (q, t1))
              in
                loop (r1, r2, t1, t2)
              end
        in
          loop (m, a, zeroI, oneI)
        end
    end

  fun crtPair (a1 : IntInf.int, m1 : IntInf.int, a2 : IntInf.int, m2 : IntInf.int)
        : IntInf.int * IntInf.int =
    let
      val invM1 = modInvInf (m1, m2)
      val k = IntInf.mod (IntInf.* (IntInf.- (a2, a1), invM1), m2)
      val m = IntInf.* (m1, m2)
    in
      (IntInf.mod (IntInf.+ (a1, IntInf.* (m1, k)), m), m)
    end

  (* Clear denominators of a rational polynomial to a primitive integer polynomial *)
  fun clearDenomPoly (p : Rational.t GroebnerCtx.poly)
        : (IntInf.int * MPoly.mono) list * IntInf.int list =
    let
      val ts = GroebnerCtx.toTerms p
      val denLcm =
        List.foldl (fn ((q, _), acc) => Rational.lcm (acc, Rational.den q)) oneI ts
      val intTerms0 =
        List.map (fn (q, m) =>
          (IntInf.* (Rational.num q, IntInf.quot (denLcm, Rational.den q)), m)) ts
      val content =
        List.foldl (fn ((c, _), acc) => Rational.gcd (acc, c)) zeroI intTerms0
      val intTerms =
        if content = zeroI orelse content = oneI then intTerms0
        else List.map (fn (c, m) => (IntInf.quot (c, content), m)) intTerms0
      val bads =
        case intTerms of
          [] => []
        | (lc, _) :: _ => [denLcm, IntInf.abs lc]
    in
      (intTerms, bads)
    end

  fun sameSupportList (a : MPoly.mono list list, b : MPoly.mono list list) : bool =
    let
      fun eqMonoList ([], []) = true
        | eqMonoList (x :: xs, y :: ys) = equalMono (x, y) andalso eqMonoList (xs, ys)
        | eqMonoList _ = false
      fun eqAll ([], []) = true
        | eqAll (x :: xs, y :: ys) = eqMonoList (x, y) andalso eqAll (xs, ys)
        | eqAll _ = false
    in
      eqAll (a, b)
    end

  fun sameRatBasis (a : Rational.t GroebnerCtx.poly list, b : Rational.t GroebnerCtx.poly list) : bool =
    let
      val rCtx = #ring RingCtx.ratFieldCtx
      fun go ([], []) = true
        | go (x :: xs, y :: ys) = GroebnerCtx.equal rCtx (x, y) andalso go (xs, ys)
        | go _ = false
    in
      go (a, b)
    end

  (* Exact Buchberger + generator containment verification over Q *)
  fun verifyBasisQ (n : int, ring : GroebnerCtx.ring,
                    gens : Rational.t GroebnerCtx.poly list,
                    gb : Rational.t GroebnerCtx.poly list) : bool =
    let
      val fctx = RingCtx.ratFieldCtx
      val rCtx = #ring fctx
      val zeroP = GroebnerCtx.zero ring
      (* 1. Every generator reduces to 0 mod gb *)
      val gensOk =
        List.all (fn g => GroebnerCtx.isZero (GroebnerCtx.normalFormField fctx (g, gb))) gens
    in
      if not gensOk then false
      else
        let
          val m = List.length gb
          val vec = Vector.fromList gb
          val lms = Vector.tabulate (m, fn i =>
            case GroebnerCtx.leadMono (Vector.sub (vec, i)) of
              SOME lm => lm
            | NONE => zeroMono n)
          fun checkPairs i =
            if i >= m then true
            else
              let
                val gi = Vector.sub (vec, i)
                val lmi = Vector.sub (lms, i)
                fun inner j =
                  if j >= m then checkPairs (i + 1)
                  else
                    let
                      val gj = Vector.sub (vec, j)
                      val lmj = Vector.sub (lms, j)
                    in
                      if monoCoprime (lmi, lmj) then inner (j + 1)
                      else
                        let
                          val l = monoLcm (lmi, lmj)
                          (* Chain criterion check *)
                          fun chainHit k =
                            if k >= m then false
                            else if k = i orelse k = j then chainHit (k + 1)
                            else
                              let val lmk = Vector.sub (lms, k) in
                                if monoDivides (lmk, l)
                                   andalso not (equalMono (monoLcm (lmi, lmk), l))
                                   andalso not (equalMono (monoLcm (lmj, lmk), l))
                                then true
                                else chainHit (k + 1)
                              end
                        in
                          if chainHit 0 then inner (j + 1)
                          else
                            let
                              val mi = monoDiv (l, lmi)
                              val mj = monoDiv (l, lmj)
                              val termI = GroebnerCtx.fromTerms rCtx (ring, [(#one rCtx, mi)])
                              val termJ = GroebnerCtx.fromTerms rCtx (ring, [(#one rCtx, mj)])
                              val sp =
                                GroebnerCtx.sub rCtx
                                  (GroebnerCtx.mul rCtx (termI, gi),
                                   GroebnerCtx.mul rCtx (termJ, gj))
                              val rem =
                                if GroebnerCtx.isZero sp then zeroP
                                else GroebnerCtx.normalFormField fctx (sp, gb)
                            in
                              if GroebnerCtx.isZero rem then inner (j + 1)
                              else false
                            end
                        end
                    end
              in
                inner (i + 1)
              end
        in
          checkPairs 0
        end
    end

  fun groebnerQ (bdg : budget) (opts : options)
        (ring : GroebnerCtx.ring, gens : Rational.t GroebnerCtx.poly list)
        : (Rational.t stats, Rational.t partial) MathError.decision =
    let
      val () = validateBudget ("F4.groebnerQ", bdg)
      val n = validateGlobalRing ("F4.groebnerQ", ring)
      val () = checkPolysInRing ("F4.groebnerQ", ring, gens)
      val nzGens = List.filter (fn g => not (GroebnerCtx.isZero g)) gens
    in
      if not (#useModularQ opts) orelse List.null nzGens then
        groebner bdg opts RingCtx.ratFieldCtx (ring, gens)
      else
        let
          val cleared = List.map clearDenomPoly nzGens
          val intGens = List.map #1 cleared
          val badFactors = List.concat (List.map #2 cleared)

          fun isGoodPrime (p : IntInf.int) : bool =
            List.all (fn b => b = zeroI orelse IntInf.mod (b, p) <> zeroI) badFactors

          fun nextGoodPrime (start : IntInf.int) : IntInf.int =
            case Prime.precPrime start of
              NONE => MathError.raiseError (MathError.Domain, "F4.groebnerQ", "exhausted primes")
            | SOME p =>
                if isGoodPrime p then p
                else nextGoodPrime (IntInf.- (p, oneI))

          val optsFp : options = {
            strategy = #strategy opts,
            useModularQ = false,
            verifyModular = false,
            interReduce = true
          }

          fun runModP (p : IntInf.int) =
            let
              val fpCtx = mkPrimeFieldCtx p
              val fpRing = #ring fpCtx
              val gensP =
                List.map (fn ts =>
                  GroebnerCtx.fromTerms fpRing (ring,
                    List.map (fn (c, m) => (IntInf.mod (c, p), m)) ts)) intGens
            in
              groebner bdg optsFp fpCtx (ring, gensP)
            end

          fun extractShape (gbP : IntInf.int GroebnerCtx.poly list)
                : MPoly.mono list list * IntInf.int list list =
            let
              val shapes = List.map (fn g => List.map #2 (GroebnerCtx.toTerms g)) gbP
              val coeffs = List.map (fn g => List.map #1 (GroebnerCtx.toTerms g)) gbP
            in
              (shapes, coeffs)
            end

          fun reconstructBasis (shapes : MPoly.mono list list,
                                crtCoeffs : IntInf.int list list,
                                modulus : IntInf.int)
                : Rational.t GroebnerCtx.poly list option =
            let
              val rCtx = #ring RingCtx.ratFieldCtx
              fun reconRow ([], [], acc) = SOME (List.rev acc)
                | reconRow (m :: ms, c :: cs, acc) =
                    (case ratRecon (c, modulus) of
                       NONE => NONE
                     | SOME q => reconRow (ms, cs, (q, m) :: acc))
                | reconRow _ = NONE
              fun reconAll ([], [], acc) = SOME (List.rev acc)
                | reconAll (ms :: mss, cs :: css, acc) =
                    (case reconRow (ms, cs, []) of
                       NONE => NONE
                     | SOME terms =>
                         reconAll (mss, css, GroebnerCtx.fromTerms rCtx (ring, terms) :: acc))
                | reconAll _ = NONE
            in
              reconAll (shapes, crtCoeffs, [])
            end

          fun combineCrtCoeffs (c1 : IntInf.int list list, m1 : IntInf.int,
                                c2 : IntInf.int list list, p : IntInf.int)
                : IntInf.int list list * IntInf.int =
            let
              val newM = IntInf.* (m1, p)
              val combined =
                ListPair.map (fn (row1, row2) =>
                  ListPair.map (fn (a, b) => #1 (crtPair (a, m1, b, p))) (row1, row2))
                  (c1, c2)
            in
              (combined, newM)
            end

          fun ratBasisAgreesModP (gbQ : Rational.t GroebnerCtx.poly list, p : IntInf.int) : bool =
            let
              val allDenOk =
                List.all (fn g =>
                  List.all (fn (q, _) => IntInf.mod (Rational.den q, p) <> zeroI)
                    (GroebnerCtx.toTerms g)) gbQ
            in
              if not allDenOk then false
              else
                case runModP p of
                  MathError.Undetermined _ => false
                | MathError.Decided stP =>
                    let
                      val fpCtx = mkPrimeFieldCtx p
                      val fpRing = #ring fpCtx
                      val gbQModP =
                        List.map (fn g =>
                          GroebnerCtx.fromTerms fpRing (ring,
                            List.map (fn (q, m) => (#fromRational fpCtx q, m))
                              (GroebnerCtx.toTerms g))) gbQ
                    in
                      List.length gbQModP = List.length (#basis stP)
                      andalso ListPair.all (fn (a, b) => GroebnerCtx.equal fpRing (a, b))
                                (gbQModP, #basis stP)
                    end
            end

          val maxPrimes = 48
          val startPrime = IntInf.fromInt 1073741823

          fun modLoop (primeCursor : IntInf.int, primeTries : int,
                       accOpt : (IntInf.int * MPoly.mono list list * IntInf.int list list * int
                                 * Rational.t GroebnerCtx.poly list option
                                 * int * int * int * int * int) option,
                       altOpt : (IntInf.int * MPoly.mono list list * IntInf.int list list
                                 * int * int * int * int * int) option) =
            if primeTries >= maxPrimes then
              groebner bdg opts RingCtx.ratFieldCtx (ring, gens)
            else
              let
                val p = nextGoodPrime primeCursor
                val nextCursor = IntInf.- (p, oneI)
              in
                case runModP p of
                  MathError.Undetermined {reason, partial = {rounds, pairsProcessed, ...}} =>
                    MathError.Undetermined {
                      reason = reason,
                      partial = {partialBasis = [], rounds = rounds, pairsProcessed = pairsProcessed}
                    }
                | MathError.Decided stP =>
                    let
                      val (shP, csP) = extractShape (#basis stP)
                    in
                      case accOpt of
                        NONE =>
                          let
                            val recOpt = reconstructBasis (shP, csP, p)
                            val newAcc =
                              (p, shP, csP, 1, recOpt,
                               #rounds stP, #pairsProcessed stP, #pairsSkipped stP,
                               #maxMatrixRows stP, #maxMatrixCols stP)
                          in
                            modLoop (nextCursor, primeTries + 1, SOME newAcc, NONE)
                          end
                      | SOME (mOld, shOld, csOld, cntOld, prevRecOpt, r0, pp0, ps0, mr0, mc0) =>
                          if sameSupportList (shOld, shP) then
                            let
                              val (csNew, mNew) = combineCrtCoeffs (csOld, mOld, csP, p)
                              val cntNew = cntOld + 1
                              val recOpt = reconstructBasis (shOld, csNew, mNew)
                              val stabilized =
                                case (prevRecOpt, recOpt) of
                                  (SOME prevB, SOME curB) => sameRatBasis (prevB, curB)
                                | _ => false
                            in
                              case (stabilized, recOpt) of
                                (true, SOME candQ) =>
                                  let
                                    val verified =
                                      if not (#verifyModular opts) then true
                                      else
                                        verifyBasisQ (n, ring, nzGens, candQ)
                                        andalso ratBasisAgreesModP (candQ, nextGoodPrime nextCursor)
                                  in
                                    if verified then
                                      MathError.Decided {
                                        basis = candQ,
                                        rounds = r0,
                                        pairsProcessed = pp0,
                                        pairsSkipped = ps0,
                                        maxMatrixRows = Int.max (mr0, #maxMatrixRows stP),
                                        maxMatrixCols = Int.max (mc0, #maxMatrixCols stP)
                                      }
                                    else
                                      modLoop (nextCursor, primeTries + 1,
                                        SOME (mNew, shOld, csNew, cntNew, NONE,
                                              r0, pp0, ps0, Int.max (mr0, #maxMatrixRows stP),
                                              Int.max (mc0, #maxMatrixCols stP)),
                                        NONE)
                                  end
                              | _ =>
                                  modLoop (nextCursor, primeTries + 1,
                                    SOME (mNew, shOld, csNew, cntNew, recOpt,
                                          r0, pp0, ps0, Int.max (mr0, #maxMatrixRows stP),
                                          Int.max (mc0, #maxMatrixCols stP)),
                                    NONE)
                            end
                          else
                            (* Support mismatch: possible unlucky prime *)
                            if cntOld = 1 then
                              case altOpt of
                                SOME (mAlt, shAlt, csAlt, rA, ppA, psA, mrA, mcA) =>
                                  if sameSupportList (shAlt, shP) then
                                    (* Two primes agree on alt shape: discard first unlucky prime *)
                                    let
                                      val (csNew, mNew) = combineCrtCoeffs (csAlt, mAlt, csP, p)
                                      val recOpt = reconstructBasis (shAlt, csNew, mNew)
                                    in
                                      modLoop (nextCursor, primeTries + 1,
                                        SOME (mNew, shAlt, csNew, 2, recOpt,
                                              rA, ppA, psA, Int.max (mrA, #maxMatrixRows stP),
                                              Int.max (mcA, #maxMatrixCols stP)),
                                        NONE)
                                    end
                                  else
                                    modLoop (nextCursor, primeTries + 1, accOpt,
                                      SOME (p, shP, csP, #rounds stP, #pairsProcessed stP,
                                            #pairsSkipped stP, #maxMatrixRows stP, #maxMatrixCols stP))
                              | NONE =>
                                  modLoop (nextCursor, primeTries + 1, accOpt,
                                    SOME (p, shP, csP, #rounds stP, #pairsProcessed stP,
                                          #pairsSkipped stP, #maxMatrixRows stP, #maxMatrixCols stP))
                            else
                              (* Old shape already agreed on >= 2 primes; discard this unlucky prime *)
                              modLoop (nextCursor, primeTries + 1, accOpt, altOpt)
                    end
              end
        in
          modLoop (startPrime, 0, NONE, NONE)
        end
    end
end
