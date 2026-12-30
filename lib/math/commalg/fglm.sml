(* Faugere-Gianni-Lazard-Mora (FGLM) exact linear-algebra Groebner basis order
   conversion for zero-dimensional polynomial ideals in O(n D^3), computing the
   target reduced Groebner basis, standard monomial basis, and commuting
   multiplication matrices with pure immutable state.

   Implements: FGLM *)

structure Fglm :> FGLM =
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

  type 'a fglm_result = {
    basis : 'a GroebnerCtx.poly list,
    normalMonos : MPoly.mono list,
    quotientDim : int,
    multMatrices : 'a MatCtx.mat vector
  }

  (* ---- Monomial helpers and maps ---- *)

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

  (* Pure functional leftist heap keyed by a runtime comparator *)
  datatype ('k, 'v) heap =
      HEmpty
    | HNode of int * 'k * 'v * ('k, 'v) heap * ('k, 'v) heap

  fun heapRank HEmpty = 0
    | heapRank (HNode (r, _, _, _, _)) = r

  fun makeHeapNode (k, v, a, b) =
    if heapRank a >= heapRank b then HNode (heapRank b + 1, k, v, a, b)
    else HNode (heapRank a + 1, k, v, b, a)

  fun heapMerge (cmp : 'k * 'k -> order) (h1, h2) =
    case (h1, h2) of
      (HEmpty, h) => h
    | (h, HEmpty) => h
    | (HNode (_, k1, v1, l1, r1), HNode (_, k2, v2, l2, r2)) =>
        (case cmp (k1, k2) of
           GREATER => makeHeapNode (k2, v2, l2, heapMerge cmp (h1, r2))
         | _ => makeHeapNode (k1, v1, l1, heapMerge cmp (r1, h2)))

  fun heapInsert (cmp : 'k * 'k -> order) (h, k, v) =
    heapMerge cmp (HNode (1, k, v, HEmpty, HEmpty), h)

  fun heapPopMin (cmp : 'k * 'k -> order) HEmpty = NONE
    | heapPopMin cmp (HNode (_, k, v, l, r)) = SOME ((k, v), heapMerge cmp (l, r))

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun monoMulVar (m : MPoly.mono, vIdx : int) : MPoly.mono =
    Vector.tabulate (Vector.length m, fn i =>
      if i = vIdx then Vector.sub (m, i) + 1 else Vector.sub (m, i))

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun purePowerVar (m : MPoly.mono) : (int * int) option =
    let
      val n = Vector.length m
      fun scan (i, found) =
        if i >= n then found
        else
          let val e = Vector.sub (m, i) in
            if e = 0 then scan (i + 1, found)
            else
              case found of
                NONE => scan (i + 1, SOME (i, e))
              | SOME _ => NONE
          end
    in
      scan (0, NONE)
    end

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

  (* ---- Zero-dimensionality test and standard monomial enumeration ---- *)

  fun isZeroDimensional (gb : 'a GroebnerCtx.poly list) : bool =
    case gb of
      [] => false
    | p0 :: _ =>
        let
          val r = GroebnerCtx.ringOf p0
          val n = Vector.length (#vars (#spec r))
          val lms = List.mapPartial GroebnerCtx.leadMono gb
        in
          if n = 0 then true
          else if List.exists (fn m => monoDeg m = 0) lms then true
          else
            let
              fun hasPurePower v =
                List.exists (fn m =>
                  case purePowerVar m of
                    SOME (idx, e) => idx = v andalso e > 0
                  | NONE => false) lms
              fun allVars v = v >= n orelse (hasPurePower v andalso allVars (v + 1))
            in
              allVars 0
            end
        end

  fun quotientBasis (gb : 'a GroebnerCtx.poly list) : MPoly.mono list option =
    case gb of
      [] => NONE
    | p0 :: _ =>
        let
          val r = GroebnerCtx.ringOf p0
          val n = Vector.length (#vars (#spec r))
          val () =
            List.app (fn g =>
              if equalRing (GroebnerCtx.ringOf g, r) then ()
              else MathError.raiseError (MathError.RingMismatch, "Fglm.quotientBasis",
                     "polynomials in Groebner basis belong to different rings")) gb
          val lms = List.mapPartial GroebnerCtx.leadMono gb
        in
          if not (isZeroDimensional gb) then NONE
          else if List.exists (fn m => monoDeg m = 0) lms then SOME []
          else if n = 0 then SOME [zeroMono 0]
          else
            let
              val minLms =
                List.filter (fn m =>
                  not (List.exists (fn oM =>
                    monoDivides (oM, m) andalso monoCompareLex (oM, m) <> EQUAL) lms)) lms
              fun lastActiveVar (m : MPoly.mono) : int =
                let
                  fun go i =
                    if i < 0 then ~1
                    else if Vector.sub (m, i) > 0 then i
                    else go (i - 1)
                in
                  go (n - 1)
                end
              val lmsAtLevel =
                Vector.tabulate (n, fn k =>
                  List.filter (fn m => lastActiveVar m = k) minLms)
              fun blockedAt (k : int, prefix : int list) : bool =
                let
                  val revPref = List.rev prefix
                  val cands = Vector.sub (lmsAtLevel, k)
                  fun divPref (lm : MPoly.mono) =
                    let
                      fun go (i, []) = true
                        | go (i, e :: es) = Vector.sub (lm, i) <= e andalso go (i + 1, es)
                    in
                      go (0, revPref)
                    end
                in
                  List.exists divPref cands
                end
              fun enum (k : int, revPrefix : int list, acc : MPoly.mono list) : MPoly.mono list =
                if k >= n then
                  Vector.fromList (List.rev revPrefix) :: acc
                else
                  let
                    fun tryExp (e : int, accE : MPoly.mono list) =
                      let val nextPref = e :: revPrefix in
                        if blockedAt (k, nextPref) then accE
                        else tryExp (e + 1, enum (k + 1, nextPref, accE))
                      end
                  in
                    tryExp (0, acc)
                  end
              val rawMonos = enum (0, [], [])
              val cmp = GroebnerCtx.compareMono (n, #order r)
            in
              SOME (mergeSortBy cmp rawMonos)
            end
        end

  (* ---- Incremental Echelon System for Exact Linear-Dependence Testing ---- *)

  type 'a piv_entry = {
    piv : int,
    echRow : 'a vector,
    comb : (int * 'a) list
  }

  fun vecSubScale (rCtx : 'a RingCtx.ring_ctx)
        (v : 'a vector, factor : 'a, u : 'a vector) : 'a vector =
    let
      val d = Vector.length v
      val subF = #sub rCtx
      val mulF = #mul rCtx
    in
      Vector.tabulate (d, fn i =>
        let val ui = Vector.sub (u, i) in
          if #isZero rCtx ui then Vector.sub (v, i)
          else subF (Vector.sub (v, i), mulF (factor, ui))
        end)
    end

  fun vecScale (rCtx : 'a RingCtx.ring_ctx) (factor : 'a, v : 'a vector) : 'a vector =
    let val mulF = #mul rCtx in
      Vector.map (fn x => if #isZero rCtx x then x else mulF (factor, x)) v
    end

  fun firstNonzero (rCtx : 'a RingCtx.ring_ctx) (v : 'a vector) : (int * 'a) option =
    let
      val d = Vector.length v
      fun go i =
        if i >= d then NONE
        else
          let val vi = Vector.sub (v, i) in
            if #isZero rCtx vi then go (i + 1) else SOME (i, vi)
          end
    in
      go 0
    end

  fun combSubScale (rCtx : 'a RingCtx.ring_ctx)
        (xs : (int * 'a) list, factor : 'a, ys : (int * 'a) list) : (int * 'a) list =
    if #isZero rCtx factor then xs
    else
      let
        val subF = #sub rCtx
        val mulF = #mul rCtx
        val negF = #neg rCtx
        val isZero = #isZero rCtx
        fun loop ([], []) = []
          | loop (a, []) = a
          | loop ([], (j, y) :: bs) =
              let val v = negF (mulF (factor, y)) in
                if isZero v then loop ([], bs) else (j, v) :: loop ([], bs)
              end
          | loop ((i, x) :: xs', (j, y) :: ys') =
              if i < j then (i, x) :: loop (xs', (j, y) :: ys')
              else if j < i then
                let val v = negF (mulF (factor, y)) in
                  if isZero v then loop ((i, x) :: xs', ys')
                  else (j, v) :: loop ((i, x) :: xs', ys')
                end
              else
                let val v = subF (x, mulF (factor, y)) in
                  if isZero v then loop (xs', ys') else (i, v) :: loop (xs', ys')
                end
      in
        loop (xs, ys)
      end

  fun combScale (rCtx : 'a RingCtx.ring_ctx) (factor : 'a, xs : (int * 'a) list) : (int * 'a) list =
    let
      val mulF = #mul rCtx
      val isZero = #isZero rCtx
    in
      List.mapPartial (fn (i, c) =>
        let val v = mulF (factor, c) in if isZero v then NONE else SOME (i, v) end) xs
    end

  fun reduceAgainstEchelon (fctx : 'a RingCtx.field_ctx)
        (echelon : 'a piv_entry list, w0 : 'a vector)
        : 'a vector * (int * 'a) list =
    let
      val rCtx = #ring fctx
      fun go ([], w, combAcc) = (w, combAcc)
        | go ({piv, echRow, comb} :: rest, w, combAcc) =
            let val c = Vector.sub (w, piv) in
              if #isZero rCtx c then go (rest, w, combAcc)
              else
                let
                  val w' = vecSubScale rCtx (w, c, echRow)
                  val combAcc' = combSubScale rCtx (combAcc, #neg rCtx c, comb)
                in
                  go (rest, w', combAcc')
                end
            end
    in
      go (echelon, w0, [])
    end

  fun rowVecMulMat (rCtx : 'a RingCtx.ring_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val d = Vector.length v
      val addF = #add rCtx
      val mulF = #mul rCtx
      val isZero = #isZero rCtx
      val zeroV = #zero rCtx
    in
      Vector.tabulate (d, fn col =>
        let
          fun go (row, acc) =
            if row >= d then acc
            else
              let val vr = Vector.sub (v, row) in
                if isZero vr then go (row + 1, acc)
                else
                  let val mr = Vector.sub (Vector.sub (m, row), col) in
                    if isZero mr then go (row + 1, acc)
                    else go (row + 1, addF (acc, mulF (vr, mr)))
                  end
              end
        in
          go (0, zeroV)
        end)
    end

  (* ---- FGLM Conversion ---- *)

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun convert (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({sourceGb, targetOrder} : {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order})
        : ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("Fglm.convert", bdg)
      val rCtx = #ring fctx
      val rSrc =
        case sourceGb of
          [] => MathError.raiseError (MathError.Domain, "Fglm.convert",
                  "source Groebner basis must be non-empty (zero ideal is not zero-dimensional)")
        | p0 :: _ => GroebnerCtx.ringOf p0
      val spec = #spec rSrc
      val n = Vector.length (#vars spec)
      val () =
        List.app (fn g =>
          if equalRing (GroebnerCtx.ringOf g, rSrc) then ()
          else MathError.raiseError (MathError.RingMismatch, "Fglm.convert",
                 "source Groebner basis polynomials belong to different rings")) sourceGb
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order rSrc) then ()
        else MathError.raiseError (MathError.Domain, "Fglm.convert",
               "source Groebner basis must use a global monomial order")
      val () =
        if GroebnerCtx.isGlobalOrder (n, targetOrder) then ()
        else MathError.raiseError (MathError.Domain, "Fglm.convert",
               "targetOrder must be a global monomial order")
      val rTgt : GroebnerCtx.ring = {spec = spec, order = targetOrder}
      val srcMonos =
        case quotientBasis sourceGb of
          NONE => MathError.raiseError (MathError.Domain, "Fglm.convert",
                    "source ideal is not zero-dimensional")
        | SOME ms => ms
      val dimQ = List.length srcMonos
    in
      if dimQ = 0 then
        MathError.Decided {
          basis = [GroebnerCtx.one rCtx rTgt],
          normalMonos = [],
          quotientDim = 0,
          multMatrices = Vector.tabulate (n, fn _ => Vector.fromList [])
        }
      else if dimQ > #maxMatrixRows bdg orelse dimQ > #maxMatrixCols bdg then
        MathError.Undetermined {
          reason = "quotient dimension " ^ Int.toString dimQ ^ " exceeds matrix budget",
          partial = []
        }
      else
        let
          val srcIdxMap =
            let
              fun build ([], _, acc) = acc
                | build (m :: ms, i, acc) = build (ms, i + 1, MonoMap.insert (acc, m, i))
            in
              build (srcMonos, 0, MonoMap.empty)
            end

          fun polyToSrcVec (p : 'a GroebnerCtx.poly) : 'a vector =
            let
              val arr = Array.array (dimQ, #zero rCtx)
              val () =
                List.app (fn (c, m) =>
                  let val idx = MonoMap.lookup (srcIdxMap, m) in
                    Array.update (arr, idx, #add rCtx (Array.sub (arr, idx), c))
                  end) (GroebnerCtx.toTerms p)
            in
              Array.vector arr
            end

          val srcMultMats : 'a MatCtx.mat vector =
            let
              val srcMonoVec = Vector.fromList srcMonos
            in
              Vector.tabulate (n, fn vIdx =>
                Vector.tabulate (dimQ, fn rowIdx =>
                  let
                    val m = monoMulVar (Vector.sub (srcMonoVec, rowIdx), vIdx)
                  in
                    case MonoMap.find (srcIdxMap, m) of
                      SOME colIdx =>
                        Vector.tabulate (dimQ, fn j => if j = colIdx then #one rCtx else #zero rCtx)
                    | NONE =>
                        let
                          val pM = GroebnerCtx.fromTerms rCtx (rSrc, [(#one rCtx, m)])
                          val nf = GroebnerCtx.normalFormField fctx (pM, sourceGb)
                        in
                          polyToSrcVec nf
                        end
                  end))
            end

          val cmpTgt = GroebnerCtx.compareMono (n, targetOrder)

          val oneSrcVec : 'a vector =
            let val idx1 = MonoMap.lookup (srcIdxMap, zeroMono n) in
              Vector.tabulate (dimQ, fn j => if j = idx1 then #one rCtx else #zero rCtx)
            end

          val maxIters = Int.max (#maxSPolys bdg * 4, #maxIters (#math bdg))
          val maxBasisSize = #maxBasisSize bdg
          val maxDegree = #maxDegree bdg

          fun insertChildren (m : MPoly.mono, bIdx : int,
                              q : (MPoly.mono, (int * int) option) heap,
                              seen : MonoSet.set) =
            let
              fun go (v, qAcc, sAcc) =
                if v >= n then (qAcc, sAcc)
                else
                  let val child = monoMulVar (m, v) in
                    if MonoSet.member (sAcc, child) then go (v + 1, qAcc, sAcc)
                    else go (v + 1, heapInsert cmpTgt (qAcc, child, SOME (bIdx, v)),
                             MonoSet.add (sAcc, child))
                  end
            in
              go (0, q, seen)
            end

          fun loop (cands : (MPoly.mono, (int * int) option) heap,
                    seen : MonoSet.set,
                    bMonoMap : MPoly.mono IntMap.map,
                    bVecMap : 'a vector IntMap.map,
                    bCount : int,
                    echelonRev : 'a piv_entry list,
                    gbRev : 'a GroebnerCtx.poly list,
                    gbLms : MPoly.mono list,
                    gbCount : int,
                    iters : int) =
            case heapPopMin cmpTgt cands of
              NONE =>
                let
                  val echelon = List.rev echelonRev
                  val bMonos = List.tabulate (bCount, fn i => IntMap.lookup (bMonoMap, i))
                  val gbSorted =
                    mergeSortBy (fn (p1, p2) =>
                      case (GroebnerCtx.leadMono p1, GroebnerCtx.leadMono p2) of
                        (SOME m1, SOME m2) =>
                          (case cmpTgt (m1, m2) of GREATER => LESS | LESS => GREATER | EQUAL => EQUAL)
                      | _ => EQUAL) gbRev
                  val tgtMultMats =
                    Vector.tabulate (n, fn vIdx =>
                      let val mSrcV = Vector.sub (srcMultMats, vIdx) in
                        Vector.tabulate (bCount, fn rowIdx =>
                          let
                            val wSrc = rowVecMulMat rCtx (IntMap.lookup (bVecMap, rowIdx), mSrcV)
                            val (_, comb) = reduceAgainstEchelon fctx (echelon, wSrc)
                            val arr = Array.array (bCount, #zero rCtx)
                            val () = List.app (fn (j, c) => Array.update (arr, j, c)) comb
                          in
                            Array.vector arr
                          end)
                      end)
                in
                  MathError.Decided {
                    basis = gbSorted,
                    normalMonos = bMonos,
                    quotientDim = bCount,
                    multMatrices = tgtMultMats
                  }
                end
            | SOME ((m, parentOpt), restCands) =>
                if iters >= maxIters then
                  MathError.Undetermined {reason = "FGLM iteration budget exceeded", partial = List.rev gbRev}
                else if List.exists (fn lm => monoDivides (lm, m)) gbLms then
                  loop (restCands, seen, bMonoMap, bVecMap, bCount, echelonRev, gbRev, gbLms, gbCount, iters + 1)
                else if monoDeg m > maxDegree then
                  MathError.Undetermined {reason = "maxDegree limit exceeded", partial = List.rev gbRev}
                else
                  let
                    val w =
                      case parentOpt of
                        NONE => oneSrcVec
                      | SOME (pIdx, vIdx) =>
                          rowVecMulMat rCtx (IntMap.lookup (bVecMap, pIdx), Vector.sub (srcMultMats, vIdx))
                    val (wRed, comb) = reduceAgainstEchelon fctx (List.rev echelonRev, w)
                  in
                    case firstNonzero rCtx wRed of
                      NONE =>
                        if gbCount + 1 > maxBasisSize then
                          MathError.Undetermined {reason = "maxBasisSize limit exceeded", partial = List.rev gbRev}
                        else
                          let
                            val tailTerms =
                              List.map (fn (j, c) => (#neg rCtx c, IntMap.lookup (bMonoMap, j))) comb
                            val gPoly =
                              GroebnerCtx.fromTerms rCtx (rTgt, (#one rCtx, m) :: tailTerms)
                          in
                            loop (restCands, seen, bMonoMap, bVecMap, bCount, echelonRev,
                                  gPoly :: gbRev, m :: gbLms, gbCount + 1, iters + 1)
                          end
                    | SOME (pivCol, pivVal) =>
                        let
                          val invPiv = #inv fctx pivVal
                          val echRow = vecScale rCtx (invPiv, wRed)
                          val combNew =
                            combScale rCtx (invPiv,
                              combSubScale rCtx ([(bCount, #one rCtx)], #one rCtx, comb))
                          val newEntry : 'a piv_entry = {piv = pivCol, echRow = echRow, comb = combNew}
                          val (cands', seen') = insertChildren (m, bCount, restCands, seen)
                        in
                          loop (cands', seen',
                                IntMap.insert (bMonoMap, bCount, m),
                                IntMap.insert (bVecMap, bCount, w),
                                bCount + 1,
                                newEntry :: echelonRev, gbRev, gbLms, gbCount, iters + 1)
                        end
                  end

          val z0 = zeroMono n
          val initCands = heapInsert cmpTgt (HEmpty, z0, NONE)
          val initSeen = MonoSet.singleton z0
        in
          loop (initCands, initSeen, IntMap.empty, IntMap.empty, 0, [], [], [], 0, 0)
        end
    end

  fun convertToLex (bdg : budget) (fctx : 'a RingCtx.field_ctx) (sourceGb : 'a GroebnerCtx.poly list)
        : ('a fglm_result, 'a GroebnerCtx.poly list) MathError.decision =
    convert bdg fctx {sourceGb = sourceGb, targetOrder = GroebnerCtx.Lex}
end
