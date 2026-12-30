(* Traverso's Hilbert-driven Groebner basis algorithm using Bayer-Stillman
   divide-and-conquer monomial-ideal Hilbert series computation to prune
   superfluous critical pairs whenever the target Hilbert series is known.

   Implements: HILBERT_GB *)

structure HilbertGb :> HILBERT_GB =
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

  type hilbert_series = {
    numerator : IntPoly.t,
    denominatorExp : int
  }

  type 'a hilbert_result = {
    basis : 'a GroebnerCtx.poly list,
    pairsSkippedByHilbert : int,
    rounds : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1
  val oneMinusT : IntPoly.t = IntPoly.fromCoeffs (Vector.fromList [oneI, negOneI])

  (* ---- Monomial helpers ---- *)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun unitPowerMono (n : int, v : int, e : int) : MPoly.mono =
    Vector.tabulate (n, fn i => if i = v then e else 0)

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

  fun monoDiv (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) - Vector.sub (b, i))

  fun monoLcm (a : MPoly.mono, b : MPoly.mono) : MPoly.mono =
    Vector.tabulate (Vector.length a, fn i => Int.max (Vector.sub (a, i), Vector.sub (b, i)))

  fun monoQuotByPower (m : MPoly.mono, v : int, e : int) : MPoly.mono =
    let val cur = Vector.sub (m, v) in
      if cur = 0 then m
      else
        let val nextE = Int.max (0, cur - e) in
          Vector.tabulate (Vector.length m, fn i => if i = v then nextE else Vector.sub (m, i))
        end
    end

  fun purePowerOpt (m : MPoly.mono) : (int * int) option =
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

  fun minimizeMonos (ms : MPoly.mono list) : MPoly.mono list =
    let
      val sorted = mergeSortBy (fn (a, b) => Int.compare (monoDeg a, monoDeg b)) ms
      fun keep ([], acc) = List.rev acc
        | keep (m :: rest, acc) =
            if List.exists (fn k => monoDivides (k, m)) acc then keep (rest, acc)
            else keep (rest, m :: acc)
    in
      keep (sorted, [])
    end

  fun polyOneMinusTPow (d : int) : IntPoly.t =
    if d <= 0 then IntPoly.zero
    else
      IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        if i = 0 then oneI else if i = d then negOneI else zeroI))

  fun polyShiftT (p : IntPoly.t, k : int) : IntPoly.t =
    if IntPoly.isZero p orelse k = 0 then p
    else
      let
        val cs = IntPoly.toCoeffs p
        val len = Vector.length cs
      in
        IntPoly.fromCoeffs (Vector.tabulate (len + k, fn i =>
          if i < k then zeroI else Vector.sub (cs, i - k)))
      end

  (* ---- Bayer-Stillman Divide-and-Conquer Hilbert Series ---- *)

  fun bayerStillmanNum (n : int, monos0 : MPoly.mono list) : IntPoly.t =
    let
      val monos = minimizeMonos monos0
    in
      case monos of
        [] => IntPoly.one
      | [m] =>
          let val d = monoDeg m in
            if d = 0 then IntPoly.zero else polyOneMinusTPow d
          end
      | _ =>
          if List.exists (fn m => monoDeg m = 0) monos then IntPoly.zero
          else
            (* Check if all generators are pure powers (fast closed form) *)
            let
              val nonPure = List.filter (fn m => not (Option.isSome (purePowerOpt m))) monos
            in
              if List.null nonPure then
                List.foldl (fn (m, acc) => IntPoly.mul (acc, polyOneMinusTPow (monoDeg m)))
                  IntPoly.one monos
              else
                (* Pick pivot variable appearing in non-pure generators with maximal frequency *)
                let
                  fun countVar v =
                    List.foldl (fn (m, (cnt, minPos, maxPos)) =>
                      let val e = Vector.sub (m, v) in
                        if e > 0 then
                          (cnt + 1, if minPos = 0 then e else Int.min (minPos, e), Int.max (maxPos, e))
                        else (cnt, minPos, maxPos)
                      end) (0, 0, 0) monos
                  fun inNonPure v =
                    List.exists (fn m => Vector.sub (m, v) > 0) nonPure
                  fun bestVar (v, bestOpt) =
                    if v >= n then bestOpt
                    else if not (inNonPure v) then bestVar (v + 1, bestOpt)
                    else
                      let val (cnt, minE, maxE) = countVar v in
                        case bestOpt of
                          NONE => bestVar (v + 1, SOME (v, cnt, minE, maxE))
                        | SOME (_, bCnt, _, _) =>
                            if cnt > bCnt then bestVar (v + 1, SOME (v, cnt, minE, maxE))
                            else bestVar (v + 1, bestOpt)
                      end
                  val (pivV, _, minE, _) =
                    case bestVar (0, NONE) of
                      SOME x => x
                    | NONE => (0, 0, 1, 1)
                  val pivExp = Int.max (1, minE)
                  val pivMono = unitPowerMono (n, pivV, pivExp)
                  val branchAdd = pivMono :: monos
                  val branchQuot = List.map (fn m => monoQuotByPower (m, pivV, pivExp)) monos
                  val hAdd = bayerStillmanNum (n, branchAdd)
                  val hQuot = bayerStillmanNum (n, branchQuot)
                in
                  IntPoly.add (hAdd, polyShiftT (hQuot, pivExp))
                end
            end
    end

  fun reduceHilbertSeries (num0 : IntPoly.t, denExp0 : int) : hilbert_series =
    if IntPoly.isZero num0 then {numerator = IntPoly.zero, denominatorExp = 0}
    else
      let
        fun loop (p, d) =
          if d <= 0 then {numerator = p, denominatorExp = 0}
          else if IntPoly.eval (p, oneI) = zeroI then
            (case IntPoly.exactDiv (p, oneMinusT) of
               SOME q => loop (q, d - 1)
             | NONE => {numerator = p, denominatorExp = d})
          else {numerator = p, denominatorExp = d}
      in
        loop (num0, denExp0)
      end

  fun monomialHilbertSeries (numVars : int, leadMonos : MPoly.mono list) : hilbert_series =
    let
      val () =
        if numVars < 0 then
          MathError.raiseError (MathError.Domain, "HilbertGb.monomialHilbertSeries",
            "numVars must be >= 0")
        else ()
      val () =
        List.app (fn m =>
          if Vector.length m <> numVars then
            MathError.raiseError (MathError.DimensionMismatch, "HilbertGb.monomialHilbertSeries",
              "monomial length does not match numVars")
          else
            let
              fun chk i =
                if i >= numVars then ()
                else if Vector.sub (m, i) < 0 then
                  MathError.raiseError (MathError.Domain, "HilbertGb.monomialHilbertSeries",
                    "monomial exponent must be >= 0")
                else chk (i + 1)
            in
              chk 0
            end) leadMonos
      val rawNum = bayerStillmanNum (numVars, leadMonos)
    in
      reduceHilbertSeries (rawNum, numVars)
    end

  (* Compare H_cur(t) - H_tgt(t) as formal power series:
     returns Equal, Negative (inconsistent target), or FirstDiff (dMin, delta > 0) *)
  datatype hilbert_diff =
      HDiffZero
    | HDiffNegative
    | HDiffPos of int * IntInf.int

  fun compareHilbertSeries (cur : hilbert_series, tgt : hilbert_series) : hilbert_diff =
    let
      val dMax = Int.max (#denominatorExp cur, #denominatorExp tgt)
      fun liftNum ({numerator, denominatorExp} : hilbert_series) =
        let val k = dMax - denominatorExp in
          if k = 0 then numerator
          else IntPoly.mul (numerator, IntPoly.pow (oneMinusT, k))
        end
      val diff = IntPoly.sub (liftNum cur, liftNum tgt)
    in
      if IntPoly.isZero diff then HDiffZero
      else
        let
          val degD = IntPoly.degree diff
          fun findLow k =
            if k > degD then HDiffZero
            else
              let val c = IntPoly.coeff (diff, k) in
                if c = zeroI then findLow (k + 1)
                else if IntInf.< (c, zeroI) then HDiffNegative
                else HDiffPos (k, c)
              end
        in
          findLow 0
        end
    end

  (* ---- Ring / Homogeneity Helpers ---- *)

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

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun isPolyHomogeneous (p : 'a GroebnerCtx.poly) : bool =
    case GroebnerCtx.toTerms p of
      [] => true
    | (_, m0) :: rest =>
        let val d0 = monoDeg m0 in
          List.all (fn (_, m) => monoDeg m = d0) rest
        end

  fun polyDegree (p : 'a GroebnerCtx.poly) : int =
    List.foldl (fn ((_, m), acc) => Int.max (acc, monoDeg m)) 0 (GroebnerCtx.toTerms p)

  fun makeMonic (fctx : 'a RingCtx.field_ctx) (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
    case GroebnerCtx.leadTerm p of
      NONE => p
    | SOME (lc, _) =>
        let val rCtx = #ring fctx in
          if #equal rCtx (lc, #one rCtx) then p
          else GroebnerCtx.scale rCtx (#inv fctx lc, p)
        end

  fun interReduce (fctx : 'a RingCtx.field_ctx)
        (n : int, ring : GroebnerCtx.ring, ps : 'a GroebnerCtx.poly list)
        : 'a GroebnerCtx.poly list =
    let
      val nz = List.map (makeMonic fctx) (List.filter (fn p => not (GroebnerCtx.isZero p)) ps)
      val indexed = List.tabulate (List.length nz, fn i =>
        let
          val p = List.nth (nz, i)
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
      fun redAll (idx, vec) =
        if idx >= k then Vector.foldr (op ::) [] vec
        else
          let
            val p = Vector.sub (vec, idx)
            val others =
              List.mapPartial (fn j => if j = idx then NONE else SOME (Vector.sub (vec, j)))
                (List.tabulate (k, fn j => j))
            val pRed = makeMonic fctx (GroebnerCtx.normalFormField fctx (p, others))
            val vec' = Vector.tabulate (k, fn j => if j = idx then pRed else Vector.sub (vec, j))
          in
            redAll (idx + 1, vec')
          end
      val reduced = redAll (0, Vector.fromList minPolys)
      val cmp = GroebnerCtx.compareMono (n, #order ring)
    in
      mergeSortBy (fn (p1, p2) =>
        case (GroebnerCtx.leadMono p1, GroebnerCtx.leadMono p2) of
          (SOME m1, SOME m2) =>
            (case cmp (m1, m2) of GREATER => LESS | LESS => GREATER | EQUAL => EQUAL)
        | _ => EQUAL) reduced
    end

  (* ---- Traverso's Hilbert-Driven Groebner Basis Algorithm ---- *)

  type 'a h_entry = {
    id : int,
    poly : 'a GroebnerCtx.poly,
    lm : MPoly.mono,
    lmDeg : int
  }

  type h_pair = {
    i : int,
    j : int,
    lcm : MPoly.mono,
    lcmDeg : int,
    pairId : int
  }

  fun groebnerDriven (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({ring, gens, knownHilbert}
         : {ring : GroebnerCtx.ring, gens : 'a GroebnerCtx.poly list, knownHilbert : hilbert_series})
        : ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("HilbertGb.groebnerDriven", bdg)
      val n = Vector.length (#vars (#spec ring))
      val _ = GroebnerCtx.fromTerms RingCtx.intRingCtx (ring, [])
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order ring) then ()
        else MathError.raiseError (MathError.Domain, "HilbertGb.groebnerDriven",
               "Hilbert-driven Groebner basis requires a global monomial order")
      val () =
        if #denominatorExp knownHilbert < 0 then
          MathError.raiseError (MathError.Domain, "HilbertGb.groebnerDriven",
            "knownHilbert denominatorExp must be >= 0")
        else ()
      val () =
        List.app (fn g =>
          if not (equalRing (GroebnerCtx.ringOf g, ring)) then
            MathError.raiseError (MathError.RingMismatch, "HilbertGb.groebnerDriven",
              "generator does not belong to target ring")
          else if not (isPolyHomogeneous g) then
            MathError.raiseError (MathError.Domain, "HilbertGb.groebnerDriven",
              "Hilbert-driven Groebner basis requires homogeneous generators")
          else ()) gens

      val rCtx = #ring fctx
      val tgtHs = reduceHilbertSeries (#numerator knownHilbert, #denominatorExp knownHilbert)
      val maxSPolys = #maxSPolys bdg
      val maxBasisSize = #maxBasisSize bdg
      val maxDegree = #maxDegree bdg
      val maxTerms = #maxTerms bdg

      fun getE (st : 'a h_entry IntMap.map, id : int) : 'a h_entry = IntMap.lookup (st, id)
      fun activePolys (st, active) = List.map (fn id => #poly (getE (st, id))) active
      fun activeLms (st, active) = List.map (fn id => #lm (getE (st, id))) active

      fun addEntry (st, nextId, p) =
        let
          val pm = makeMonic fctx p
          val lm = case GroebnerCtx.leadMono pm of SOME m => m | NONE => zeroMono n
          val e : 'a h_entry = {id = nextId, poly = pm, lm = lm, lmDeg = monoDeg lm}
        in
          (IntMap.insert (st, nextId, e), nextId + 1, e)
        end

      fun gmUpdate (st, newEntry : 'a h_entry, active : int list,
                    pairs : h_pair list, nextPid : int) : int list * h_pair list * int =
        let
          val t = #id newEntry
          val lmT = #lm newEntry
          val cands = List.map (fn g =>
            let val lmG = #lm (getE (st, g)) in
              (g, monoLcm (lmG, lmT), monoCoprime (lmG, lmT))
            end) active
          fun filterMF ([], dAcc) = dAcc
            | filterMF ((c as (_, lcmG, coprimeG)) :: restC, dAcc) =
                if coprimeG then filterMF (restC, c :: dAcc)
                else
                  let fun dom (_, lcmO, _) = monoDivides (lcmO, lcmG) in
                    if List.exists dom restC orelse List.exists dom dAcc then
                      filterMF (restC, dAcc)
                    else filterMF (restC, c :: dAcc)
                  end
          val dList = filterMF (cands, [])
          fun filterProd ([], eAcc, pid) = (eAcc, pid)
            | filterProd ((g, lcmG, coprimeG) :: restD, eAcc, pid) =
                if coprimeG then filterProd (restD, eAcc, pid)
                else
                  let
                    val pr : h_pair = {i = g, j = t, lcm = lcmG, lcmDeg = monoDeg lcmG, pairId = pid}
                  in
                    filterProd (restD, pr :: eAcc, pid + 1)
                  end
          val (newPairs, nextPid') = filterProd (dList, [], nextPid)
          fun filterB ([], bAcc) = bAcc
            | filterB ((p as {i, j, lcm = lcmIJ, ...}) :: restB, bAcc) =
                if monoDivides (lmT, lcmIJ) then
                  let
                    val lcmIT = monoLcm (#lm (getE (st, i)), lmT)
                    val lcmJT = monoLcm (#lm (getE (st, j)), lmT)
                  in
                    if equalMono (lcmIT, lcmIJ) orelse equalMono (lcmJT, lcmIJ) then
                      filterB (restB, p :: bAcc)
                    else filterB (restB, bAcc)
                  end
                else filterB (restB, p :: bAcc)
          val survB = filterB (pairs, [])
          val prunedActive = List.filter (fn g => not (monoDivides (lmT, #lm (getE (st, g))))) active
        in
          (t :: prunedActive, List.revAppend (newPairs, survB), nextPid')
        end

      fun sPoly (st, p : h_pair) : 'a GroebnerCtx.poly =
        let
          val ei = getE (st, #i p)
          val ej = getE (st, #j p)
          val mi = monoDiv (#lcm p, #lm ei)
          val mj = monoDiv (#lcm p, #lm ej)
          val ti = GroebnerCtx.fromTerms rCtx (ring, [(#one rCtx, mi)])
          val tj = GroebnerCtx.fromTerms rCtx (ring, [(#one rCtx, mj)])
        in
          GroebnerCtx.sub rCtx
            (GroebnerCtx.mul rCtx (ti, #poly ei),
             GroebnerCtx.mul rCtx (tj, #poly ej))
        end

      val sortedGens =
        let
          val nz = List.filter (fn g => not (GroebnerCtx.isZero g)) gens
        in
          mergeSortBy (fn (a, b) => Int.compare (polyDegree a, polyDegree b)) nz
        end

      fun insertPendingOfDeg (targetDeg : int, pending : 'a GroebnerCtx.poly list,
                              st, nextId, active, pairs, nextPid) =
        case pending of
          [] => MathError.Decided ([], st, nextId, active, pairs, nextPid, false)
        | g :: rest =>
            let val dg = polyDegree g in
              if dg > targetDeg then
                MathError.Decided (pending, st, nextId, active, pairs, nextPid, false)
              else if dg > maxDegree then
                MathError.Undetermined {reason = "maxDegree limit exceeded", partial = activePolys (st, active)}
              else
                let
                  val gRed =
                    if List.null active then g
                    else GroebnerCtx.normalFormField fctx (g, activePolys (st, active))
                in
                  if GroebnerCtx.isZero gRed then
                    insertPendingOfDeg (targetDeg, rest, st, nextId, active, pairs, nextPid)
                  else if List.length (GroebnerCtx.toTerms gRed) > maxTerms then
                    MathError.Undetermined {reason = "maxTerms limit exceeded", partial = activePolys (st, active)}
                  else
                    let
                      val (st1, nextId1, eNew) = addEntry (st, nextId, gRed)
                    in
                      if #lmDeg eNew = 0 then
                        MathError.Decided ([], st1, nextId1, [#id eNew], [], nextPid, true)
                      else
                        let val (active1, pairs1, nextPid1) = gmUpdate (st1, eNew, active, pairs, nextPid) in
                          if List.length active1 > maxBasisSize then
                            MathError.Undetermined {reason = "maxBasisSize limit exceeded",
                                                    partial = activePolys (st1, active1)}
                          else
                            insertPendingOfDeg (targetDeg, rest, st1, nextId1, active1, pairs1, nextPid1)
                        end
                    end
                end
            end

      fun mainLoop (pending, st, nextId, active, pairs, nextPid, rounds, sProc, hSkipped) =
        let
          val curHs = monomialHilbertSeries (n, activeLms (st, active))
          val diff = compareHilbertSeries (curHs, tgtHs)
        in
          case diff of
            HDiffNegative =>
              MathError.raiseError (MathError.Domain, "HilbertGb.groebnerDriven",
                "knownHilbert is inconsistent with input generators")
          | HDiffZero =>
              if List.null pending then
                (* Hilbert series matched completely: prune all remaining critical pairs! *)
                let
                  val skipFinal = hSkipped + List.length pairs
                  val basis = interReduce fctx (n, ring, activePolys (st, active))
                in
                  MathError.Decided {
                    basis = basis,
                    pairsSkippedByHilbert = skipFinal,
                    rounds = rounds
                  }
                end
              else
                (* Remaining generators might still be checked; insert next pending degree *)
                let val dNext = polyDegree (List.hd pending) in
                  case insertPendingOfDeg (dNext, pending, st, nextId, active, pairs, nextPid) of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided (_, _, _, _, _, _, true) =>
                      MathError.Decided {
                        basis = [GroebnerCtx.one rCtx ring],
                        pairsSkippedByHilbert = hSkipped + List.length pairs,
                        rounds = rounds
                      }
                  | MathError.Decided (pend', st', nid', act', prs', pid', false) =>
                      mainLoop (pend', st', nid', act', prs', pid', rounds, sProc, hSkipped)
                end
          | HDiffPos (dMin, deltaInf) =>
              (* First skip all pairs of degree strictly < dMin *)
              let
                fun partitionBelow ([], kept, skippedCnt) = (List.rev kept, skippedCnt)
                  | partitionBelow (p :: ps, kept, skippedCnt) =
                      if #lcmDeg p < dMin then partitionBelow (ps, kept, skippedCnt + 1)
                      else partitionBelow (ps, p :: kept, skippedCnt)
                val (pairsGe, skBelow) = partitionBelow (pairs, [], 0)
                val hSkipped1 = hSkipped + skBelow
              in
                case pending of
                  g0 :: _ =>
                    if polyDegree g0 <= dMin then
                      let val dIns = polyDegree g0 in
                        case insertPendingOfDeg (dIns, pending, st, nextId, active, pairsGe, nextPid) of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided (_, _, _, _, _, _, true) =>
                            MathError.Decided {
                              basis = [GroebnerCtx.one rCtx ring],
                              pairsSkippedByHilbert = hSkipped1 + List.length pairsGe,
                              rounds = rounds
                            }
                        | MathError.Decided (pend', st', nid', act', prs', pid', false) =>
                            mainLoop (pend', st', nid', act', prs', pid', rounds, sProc, hSkipped1)
                      end
                    else
                      processDegree (dMin, deltaInf, pending, st, nextId, active, pairsGe, nextPid,
                                     rounds, sProc, hSkipped1)
                | [] =>
                    processDegree (dMin, deltaInf, pending, st, nextId, active, pairsGe, nextPid,
                                   rounds, sProc, hSkipped1)
              end
        end

      and processDegree (dMin : int, deltaInf : IntInf.int, pending, st, nextId, active,
                         pairsGe, nextPid, rounds, sProc, hSkipped) =
        if dMin > maxDegree then
          MathError.Undetermined {reason = "maxDegree limit exceeded", partial = activePolys (st, active)}
        else
          let
            val (degPairs, laterPairs) =
              List.partition (fn p => #lcmDeg p = dMin) pairsGe
            fun runDegBatch ([], remDelta, stC, nidC, actC, laterC, pidC, sC, skC) =
                  MathError.Decided (remDelta, stC, nidC, actC, laterC, pidC, sC, skC, false)
              | runDegBatch (p :: restDeg, remDelta, stC, nidC, actC, laterC, pidC, sC, skC) =
                  if remDelta <= zeroI then
                    (* Exact degree quota reached: skip all remaining pairs of degree dMin! *)
                    MathError.Decided (zeroI, stC, nidC, actC, laterC, pidC, sC,
                                       skC + 1 + List.length restDeg, false)
                  else if sC >= maxSPolys then
                    MathError.Undetermined {reason = "maxSPolys limit exceeded",
                                            partial = activePolys (stC, actC)}
                  else
                    let
                      val sp = sPoly (stC, p)
                      val rem = GroebnerCtx.normalFormField fctx (sp, activePolys (stC, actC))
                    in
                      if GroebnerCtx.isZero rem then
                        runDegBatch (restDeg, remDelta, stC, nidC, actC, laterC, pidC, sC + 1, skC)
                      else if List.length (GroebnerCtx.toTerms rem) > maxTerms then
                        MathError.Undetermined {reason = "maxTerms limit exceeded",
                                                partial = activePolys (stC, actC)}
                      else
                        let
                          val (st1, nid1, eNew) = addEntry (stC, nidC, rem)
                        in
                          if #lmDeg eNew = 0 then
                            MathError.Decided (zeroI, st1, nid1, [#id eNew], [], pidC, sC + 1,
                                               skC + List.length restDeg + List.length laterC, true)
                          else
                            let
                              val (act1, allPrs1, pid1) = gmUpdate (st1, eNew, actC, restDeg @ laterC, pidC)
                              val (deg1, later1) = List.partition (fn q => #lcmDeg q = dMin) allPrs1
                              val (deg1Ok, skBelow1) =
                                List.partition (fn q => #lcmDeg q >= dMin) later1
                              val remDelta' = IntInf.- (remDelta, oneI)
                            in
                              if List.length act1 > maxBasisSize then
                                MathError.Undetermined {reason = "maxBasisSize limit exceeded",
                                                        partial = activePolys (st1, act1)}
                              else if remDelta' <= zeroI then
                                (* Quota hit! Skip remaining degree-dMin pairs immediately *)
                                MathError.Decided (zeroI, st1, nid1, act1, deg1Ok, pid1, sC + 1,
                                                   skC + List.length deg1 + List.length skBelow1, false)
                              else
                                runDegBatch (deg1, remDelta', st1, nid1, act1, deg1Ok, pid1,
                                             sC + 1, skC + List.length skBelow1)
                            end
                        end
                    end
          in
            if List.null degPairs then
              (* No pairs at dMin: if remaining pairs exist, process minimal degree pair to guarantee progress *)
              (case pairsGe of
                 [] =>
                   MathError.Decided {
                     basis = interReduce fctx (n, ring, activePolys (st, active)),
                     pairsSkippedByHilbert = hSkipped,
                     rounds = rounds
                   }
               | p0 :: _ =>
                   let
                     val nextDeg = List.foldl (fn (p, acc) => Int.min (acc, #lcmDeg p)) (#lcmDeg p0) pairsGe
                   in
                     if nextDeg > dMin then
                       MathError.raiseError (MathError.Domain, "HilbertGb.groebnerDriven",
                         "knownHilbert does not match ideal generated by gens")
                     else
                       MathError.Decided {
                         basis = interReduce fctx (n, ring, activePolys (st, active)),
                         pairsSkippedByHilbert = hSkipped,
                         rounds = rounds
                       }
                   end)
            else
              case runDegBatch (degPairs, deltaInf, st, nextId, active, laterPairs, nextPid, sProc, hSkipped) of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided (_, _, _, _, _, _, _, sk', true) =>
                  MathError.Decided {
                    basis = [GroebnerCtx.one rCtx ring],
                    pairsSkippedByHilbert = sk',
                    rounds = rounds + 1
                  }
              | MathError.Decided (_, st', nid', act', prs', pid', sC', sk', false) =>
                  mainLoop (pending, st', nid', act', prs', pid', rounds + 1, sC', sk')
          end
    in
      mainLoop (sortedGens, IntMap.empty, 0, [], [], 0, 0, 0, 0)
    end

  (* ---- Hilbert-Driven Order Conversion ---- *)

  fun freshHomogVar (vars : string vector) : string =
    let
      fun used name =
        Vector.exists (fn v => v = name) vars
      fun tryName k =
        let val cand = if k = 0 then "_h" else "_h" ^ Int.toString k in
          if used cand then tryName (k + 1) else cand
        end
    in
      tryName 0
    end

  fun homogenizePoly (rCtx : 'a RingCtx.ring_ctx)
        (n : int, rHom : GroebnerCtx.ring, p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
    let
      val d = polyDegree p
      val termsH =
        List.map (fn (c, m) =>
          let
            val pad = d - monoDeg m
            val mH = Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (m, i) else pad)
          in
            (c, mH)
          end) (GroebnerCtx.toTerms p)
    in
      GroebnerCtx.fromTerms rCtx (rHom, termsH)
    end

  fun dehomogenizePoly (rCtx : 'a RingCtx.ring_ctx)
        (n : int, rDst : GroebnerCtx.ring, p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
    let
      val termsD =
        List.map (fn (c, m) =>
          (c, Vector.tabulate (n, fn i => Vector.sub (m, i)))) (GroebnerCtx.toTerms p)
    in
      GroebnerCtx.fromTerms rCtx (rDst, termsD)
    end

  fun isDegCompatOrder GroebnerCtx.GrevLex = true
    | isDegCompatOrder GroebnerCtx.GrLex = true
    | isDegCompatOrder _ = false

  fun changeOrderDriven (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({sourceGb, targetOrder} : {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order})
        : ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("HilbertGb.changeOrderDriven", bdg)
      val rCtx = #ring fctx
      val rSrc =
        case sourceGb of
          [] => MathError.raiseError (MathError.Domain, "HilbertGb.changeOrderDriven",
                  "source Groebner basis must be non-empty")
        | p0 :: _ => GroebnerCtx.ringOf p0
      val spec = #spec rSrc
      val n = Vector.length (#vars spec)
      val () =
        List.app (fn g =>
          if equalRing (GroebnerCtx.ringOf g, rSrc) then ()
          else MathError.raiseError (MathError.RingMismatch, "HilbertGb.changeOrderDriven",
                 "source Groebner basis polynomials belong to different rings")) sourceGb
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order rSrc) then ()
        else MathError.raiseError (MathError.Domain, "HilbertGb.changeOrderDriven",
               "source Groebner basis must use a global monomial order")
      val () =
        if GroebnerCtx.isGlobalOrder (n, targetOrder) then ()
        else MathError.raiseError (MathError.Domain, "HilbertGb.changeOrderDriven",
               "targetOrder must be a global monomial order")
      val rTgt : GroebnerCtx.ring = {spec = spec, order = targetOrder}
      val nzSrc = List.filter (fn g => not (GroebnerCtx.isZero g)) sourceGb
    in
      if List.null nzSrc then
        MathError.Decided {basis = [], pairsSkippedByHilbert = 0, rounds = 0}
      else if List.all isPolyHomogeneous nzSrc then
        let
          val lms = List.mapPartial GroebnerCtx.leadMono nzSrc
          val knownH = monomialHilbertSeries (n, lms)
          val tgtGens = List.map (fn g => GroebnerCtx.fromTerms rCtx (rTgt, GroebnerCtx.toTerms g)) nzSrc
        in
          groebnerDriven bdg fctx {ring = rTgt, gens = tgtGens, knownHilbert = knownH}
        end
      else
        (* Inhomogeneous ideal: homogenize from a degree-compatible GB via Traverso's trick *)
        let
          val degGbDec =
            if isDegCompatOrder (#order rSrc) then MathError.Decided nzSrc
            else
              case GbWalk.walk bdg fctx {sourceGb = nzSrc, targetOrder = GroebnerCtx.GrevLex,
                                         mode = GbWalk.StandardWalk} of
                MathError.Decided res => MathError.Decided (#basis res)
              | MathError.Undetermined u => MathError.Undetermined u
        in
          case degGbDec of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided degGb =>
              if equalOrder (GroebnerCtx.GrevLex, targetOrder) andalso not (isDegCompatOrder (#order rSrc)) then
                MathError.Decided {
                  basis = interReduce fctx (n, rTgt,
                            List.map (fn g => GroebnerCtx.fromTerms rCtx (rTgt, GroebnerCtx.toTerms g)) degGb),
                  pairsSkippedByHilbert = 0,
                  rounds = 1
                }
              else
                let
                  val hVar = freshHomogVar (#vars spec)
                  val homVars = Vector.tabulate (n + 1, fn i =>
                    if i < n then Vector.sub (#vars spec, i) else hVar)
                  val homSpec : MPoly.ring_spec = {vars = homVars}
                  val rHomSrc : GroebnerCtx.ring = {spec = homSpec, order = GroebnerCtx.GrevLex}
                  val rHomTgt : GroebnerCtx.ring = {
                    spec = homSpec,
                    order = GroebnerCtx.Block (n, targetOrder, GroebnerCtx.Lex)
                  }
                  val homSrcGb = List.map (fn g => homogenizePoly rCtx (n, rHomSrc, g)) degGb
                  val lmsH = List.mapPartial GroebnerCtx.leadMono homSrcGb
                  val knownH = monomialHilbertSeries (n + 1, lmsH)
                  val homTgtGens =
                    List.map (fn g => GroebnerCtx.fromTerms rCtx (rHomTgt, GroebnerCtx.toTerms g)) homSrcGb
                in
                  case groebnerDriven bdg fctx {ring = rHomTgt, gens = homTgtGens, knownHilbert = knownH} of
                    MathError.Undetermined {reason, partial} =>
                      MathError.Undetermined {
                        reason = reason,
                        partial = List.map (fn p => dehomogenizePoly rCtx (n, rTgt, p)) partial
                      }
                  | MathError.Decided {basis, pairsSkippedByHilbert, rounds} =>
                      let
                        val dehom = List.map (fn p => dehomogenizePoly rCtx (n, rTgt, p)) basis
                      in
                        MathError.Decided {
                          basis = interReduce fctx (n, rTgt, dehom),
                          pairsSkippedByHilbert = pairsSkippedByHilbert,
                          rounds = rounds
                        }
                      end
                end
        end
    end
end
