(* Internal LP relaxation, exact IntInf dual proof, reduced-cost fixing, and
   MIR/CG/Zero-Half/Knapsack-Cover/GMI cutting-plane manager over `OptModel`.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpLpCuts =
struct
  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val two : IntInf.int = IntInf.fromInt 2
  val dualScale : IntInf.int = IntInf.fromInt 1000000
  val dualScaleReal : real = 1000000.0
  val maxLpCoeff : IntInf.int = IntInf.fromInt 1000000000

  type exact_row = {
    vars : int vector,
    coeffs : IntInf.int vector,
    lb : IntInf.int option,
    ub : IntInf.int option
  }

  type exact_cut = {
    vars : int vector,
    coeffs : IntInf.int vector,
    rhs : IntInf.int
  }

  (* Exact bound tightening: (varIdx, isLowerBound, boundValue). *)
  type bound_fixing = int * bool * IntInf.int

  type lp_result = {
    solved : bool,
    lpSolves : int,
    lpIterations : int,
    primal : RealVector.vector option,
    provedObjLowerBound : IntInf.int option,
    cutoffConflict : bool,
    conflictBounds : bound_fixing list,
    boundFixings : bound_fixing list,
    cuts : exact_cut list
  }

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  fun roundToIntInf (x : real) : IntInf.int option =
    if not (Real.isFinite x) then NONE
    else if Real.abs x > 1.0e15 then NONE
    else
      SOME (IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x))
      handle Overflow => NONE | Domain => NONE

  fun fitsLp (n : IntInf.int) : bool =
    IntInf.<= (IntInf.abs n, maxLpCoeff)

  fun rowFitsLp ({coeffs, lb, ub, ...} : exact_row) : bool =
    Vector.all fitsLp coeffs
    andalso (case lb of NONE => true | SOME v => fitsLp v)
    andalso (case ub of NONE => true | SOME v => fitsLp v)

  (* Exact IntInf dual verification for min c^T x s.t. rLo <= A x <= rHi, lb <= x <= ub.
     Returns (provedLowerBound, numLB, reducedCosts). *)
  fun verifyDual (numVars : int,
                  varLb : IntInf.int vector,
                  varUb : IntInf.int vector,
                  objCoeffs : IntInf.int vector,
                  rows : exact_row vector,
                  yReal : RealVector.vector,
                  negateY : bool)
      : IntInf.int * IntInf.int * IntInf.int array =
    let
      val m = Vector.length rows
      val yInt = Array.array (m, zero)
      val rArr = Array.tabulate (numVars, fn j => IntInf.* (dualScale, Vector.sub (objCoeffs, j)))
      val rowPart = ref zero

      fun processRow i =
        if i >= m then ()
        else
          let
            val row = Vector.sub (rows, i)
            val yiR0 = if i < RealVector.length yReal then RealVector.sub (yReal, i) else 0.0
            val yiR = if negateY then ~yiR0 else yiR0
            val yiRaw = Option.getOpt (roundToIntInf (yiR * dualScaleReal), zero)
            val yi =
              if IntInf.> (yiRaw, zero) then
                (case #lb row of NONE => zero | SOME _ => yiRaw)
              else if IntInf.< (yiRaw, zero) then
                (case #ub row of NONE => zero | SOME _ => yiRaw)
              else zero
          in
            if yi <> zero then
              let
                val () = Array.update (yInt, i, yi)
                val () =
                  if IntInf.> (yi, zero) then
                    rowPart := IntInf.+ (!rowPart, IntInf.* (yi, valOf (#lb row)))
                  else
                    rowPart := IntInf.+ (!rowPart, IntInf.* (yi, valOf (#ub row)))
                val vs = #vars row
                val cs = #coeffs row
                val k = Vector.length vs
                fun subTerms t =
                  if t >= k then ()
                  else
                    let
                      val j = Vector.sub (vs, t)
                      val aij = Vector.sub (cs, t)
                    in
                      Array.update (rArr, j, IntInf.- (Array.sub (rArr, j), IntInf.* (yi, aij)));
                      subTerms (t + 1)
                    end
              in
                subTerms 0
              end
            else ();
            processRow (i + 1)
          end
      val () = processRow 0

      fun sumCols (j, acc) =
        if j >= numVars then acc
        else
          let val rj = Array.sub (rArr, j)
          in
            if IntInf.> (rj, zero) then
              sumCols (j + 1, IntInf.+ (acc, IntInf.* (rj, Vector.sub (varLb, j))))
            else if IntInf.< (rj, zero) then
              sumCols (j + 1, IntInf.+ (acc, IntInf.* (rj, Vector.sub (varUb, j))))
            else sumCols (j + 1, acc)
          end
      val numLB = sumCols (0, !rowPart)
      val provedLb = ceilDiv (numLB, dualScale)
    in
      (provedLb, numLB, rArr)
    end

  (* Normalize a cut sum c_j x_j <= rhs by dividing by gcd and dropping zeros. *)
  fun normalizeCut (terms : (int * IntInf.int) list, rhs : IntInf.int) : exact_cut option =
    let
      val merged =
        List.foldl (fn ((v, c), m) =>
          if c = zero then m
          else
            let
              val prev = Option.getOpt (IntMap.find (m, v), zero)
              val nxt = IntInf.+ (prev, c)
            in if nxt = zero then IntMap.remove (m, v) else IntMap.insert (m, v, nxt) end)
          IntMap.empty terms
      val pairs = IntMap.toList merged
    in
      case pairs of
        [] => NONE
      | _ =>
          let
            val g = List.foldl (fn ((_, c), acc) => Rational.gcd (acc, IntInf.abs c)) zero pairs
          in
            if IntInf.> (g, one) then
              let
                val vs = Vector.fromList (List.map #1 pairs)
                val cs = Vector.fromList (List.map (fn (_, c) => IntInf.quot (c, g)) pairs)
                val rhs' = IntInf.div (rhs, g)
              in SOME {vars = vs, coeffs = cs, rhs = rhs'} end
            else
              SOME {vars = Vector.fromList (List.map #1 pairs),
                    coeffs = Vector.fromList (List.map #2 pairs),
                    rhs = rhs}
          end
    end

  fun cutEfficacy (cut : exact_cut, xStar : RealVector.vector) : real * real =
    let
      val k = Vector.length (#vars cut)
      fun go (i, lhsAcc, normSqAcc) =
        if i >= k then (lhsAcc, normSqAcc)
        else
          let
            val j = Vector.sub (#vars cut, i)
            val c = intInfToReal (Vector.sub (#coeffs cut, i))
            val xj = RealVector.sub (xStar, j)
          in
            go (i + 1, lhsAcc + c * xj, normSqAcc + c * c)
          end
      val (lhs, normSq) = go (0, 0.0, 0.0)
      val viol = lhs - intInfToReal (#rhs cut)
      val norm = Math.sqrt normSq
      val eff = if norm > 1.0e~12 then viol / norm else 0.0
    in
      (viol, eff)
    end

  fun cutKey ({vars, coeffs, rhs} : exact_cut) : string =
    let
      val k = Vector.length vars
      val ts = List.tabulate (k, fn i =>
        Int.toString (Vector.sub (vars, i)) ^ ":" ^ IntInf.toString (Vector.sub (coeffs, i)))
    in
      String.concatWith "," ts ^ "<=" ^ IntInf.toString rhs
    end

  (* Exact MIR inequality for sum a_j x_j <= rhs with x_j >= rootLb_j, dividing by d >= 2. *)
  fun mirFromLeq (vs : int vector, cs : IntInf.int vector, rhs : IntInf.int,
                  rootLb : IntInf.int vector, d : IntInf.int) : exact_cut option =
    if IntInf.< (d, two) then NONE
    else
      let
        val k = Vector.length vs
        (* Shift to y_j = x_j - rootLb_j >= 0: sum a_j y_j <= rhs' *)
        fun shiftRhs (i, acc) =
          if i >= k then acc
          else
            let
              val j = Vector.sub (vs, i)
              val a = Vector.sub (cs, i)
            in shiftRhs (i + 1, IntInf.- (acc, IntInf.* (a, Vector.sub (rootLb, j)))) end
        val rhs' = shiftRhs (0, rhs)
        val (bigQ, f) = IntInf.divMod (rhs', d)
      in
        if f = zero then NONE
        else
          let
            val fComp = IntInf.- (d, f)
            fun build (i, termsAcc, shiftBackAcc) =
              if i >= k then (termsAcc, shiftBackAcc)
              else
                let
                  val j = Vector.sub (vs, i)
                  val a = Vector.sub (cs, i)
                  val (qj, rj) = IntInf.divMod (a, d)
                  val extra = if IntInf.> (rj, f) then IntInf.- (rj, f) else zero
                  val cj = IntInf.+ (IntInf.* (fComp, qj), extra)
                in
                  if cj = zero then build (i + 1, termsAcc, shiftBackAcc)
                  else
                    build (i + 1, (j, cj) :: termsAcc,
                           IntInf.+ (shiftBackAcc, IntInf.* (cj, Vector.sub (rootLb, j))))
                end
            val (terms, shiftBack) = build (0, [], IntInf.* (fComp, bigQ))
          in
            normalizeCut (terms, shiftBack)
          end
      end

  (* Separate lifted minimal knapsack cover cut from sum a_j x_j <= rhs on 0-1 vars. *)
  fun coverCutFromLeq (vs : int vector, cs : IntInf.int vector, rhs : IntInf.int,
                       rootLb : IntInf.int vector, rootUb : IntInf.int vector,
                       xStar : RealVector.vector) : exact_cut option =
    let
      val k = Vector.length vs
      fun allBinary i =
        if i >= k then true
        else
          let val j = Vector.sub (vs, i)
          in Vector.sub (rootLb, j) = zero andalso Vector.sub (rootUb, j) = one andalso allBinary (i + 1) end
    in
      if k < 3 orelse not (allBinary 0) then NONE
      else
        let
          (* Complement negative weights: w_i > 0, x'_i in {0, 1}, sum w_i x'_i <= cap' *)
          fun buildItems (i, capAcc, itemsAcc) =
            if i >= k then (capAcc, itemsAcc)
            else
              let
                val j = Vector.sub (vs, i)
                val a = Vector.sub (cs, i)
                val xv = RealVector.sub (xStar, j)
              in
                if IntInf.> (a, zero) then
                  buildItems (i + 1, capAcc, (j, a, false, xv) :: itemsAcc)
                else if IntInf.< (a, zero) then
                  let val w = IntInf.~ a
                  in buildItems (i + 1, IntInf.+ (capAcc, w), (j, w, true, 1.0 - xv) :: itemsAcc) end
                else buildItems (i + 1, capAcc, itemsAcc)
              end
          val (cap, items) = buildItems (0, rhs, [])
        in
          if IntInf.< (cap, zero) then NONE
          else
            let
              (* Sort by (1 - x') ascending, then weight descending *)
              fun cmpItem ((_, w1, _, x1), (_, w2, _, x2)) =
                let
                  val d1 = 1.0 - x1
                  val d2 = 1.0 - x2
                in
                  if d1 < d2 - 1.0e~9 then LESS
                  else if d1 > d2 + 1.0e~9 then GREATER
                  else IntInf.compare (w2, w1)
                end
              val sorted = ListSort.sort cmpItem items
              (* Greedily pick minimal cover *)
              fun pick ([], _, _, _) = NONE
                | pick (it :: rest, sumW, cov, nonCov) =
                    let
                      val (_, w, _, _) = it
                      val sumW' = IntInf.+ (sumW, w)
                      val cov' = it :: cov
                    in
                      if IntInf.> (sumW', cap) then SOME (cov', sumW', rest @ nonCov)
                      else pick (rest, sumW', cov', nonCov)
                    end
            in
              case pick (sorted, zero, [], []) of
                NONE => NONE
              | SOME (covRaw, sumW0, rem0) =>
                  let
                    (* Prune redundant items (smallest weight first) *)
                    val covByW = ListSort.sort (fn ((_, w1, _, _), (_, w2, _, _)) => IntInf.compare (w1, w2)) covRaw
                    fun prune ([], sumW, kept, dropped) = (kept, sumW, dropped)
                      | prune (it :: rest, sumW, kept, dropped) =
                          let val (_, w, _, _) = it
                          in
                            if IntInf.> (IntInf.- (sumW, w), cap) then
                              prune (rest, IntInf.- (sumW, w), kept, it :: dropped)
                            else prune (rest, sumW, it :: kept, dropped)
                          end
                    val (cover, _, dropped) = prune (covByW, sumW0, [], rem0)
                    val covLen = List.length cover
                  in
                    if covLen < 2 then NONE
                    else
                      let
                        val wMax = List.foldl (fn ((_, w, _, _), acc) => IntInf.max (acc, w)) zero cover
                        (* Lift non-cover items with weight >= wMax to coeff 1 *)
                        val lifted = List.filter (fn (_, w, _, _) => IntInf.>= (w, wMax)) dropped
                        val activeTerms = cover @ lifted
                        val rhsBase = IntInf.fromInt (covLen - 1)
                        (* Uncomplement back to original x_j *)
                        fun uncomp ([], rhsAcc, tAcc) = (tAcc, rhsAcc)
                          | uncomp ((j, _, comp, _) :: rest, rhsAcc, tAcc) =
                              if comp then uncomp (rest, IntInf.- (rhsAcc, one), (j, IntInf.~ one) :: tAcc)
                              else uncomp (rest, rhsAcc, (j, one) :: tAcc)
                        val (terms, rhsFinal) = uncomp (activeTerms, rhsBase, [])
                      in
                        normalizeCut (terms, rhsFinal)
                      end
                  end
            end
        end
    end

  fun separateRound (rows : exact_row vector,
                     rootLb : IntInf.int vector,
                     rootUb : IntInf.int vector,
                     xStar : RealVector.vector,
                     yDual : RealVector.vector,
                     seenKeys : StringSet.set ref,
                     maxCuts : int) : exact_cut list =
    let
      val cands = ref ([] : (real * exact_cut) list)
      fun consider (cutOpt : exact_cut option) =
        case cutOpt of
          NONE => ()
        | SOME cut =>
            let
              val (viol, eff) = cutEfficacy (cut, xStar)
            in
              if viol > 1.0e~4 andalso eff > 1.0e~3 then
                let val k = cutKey cut
                in
                  if StringSet.member (!seenKeys, k) then ()
                  else (seenKeys := StringSet.add (!seenKeys, k); cands := (eff, cut) :: !cands)
                end
              else ()
            end

      (* Collect all <= representations of exact rows *)
      val leqRows = ref ([] : (int vector * IntInf.int vector * IntInf.int * real) list)
      fun evalRow (vs, cs) =
        let
          val k = Vector.length vs
          fun go (i, acc) =
            if i >= k then acc
            else go (i + 1, acc + intInfToReal (Vector.sub (cs, i)) * RealVector.sub (xStar, Vector.sub (vs, i)))
        in go (0, 0.0) end

      val () = Vector.app (fn {vars, coeffs, lb, ub} =>
        if Vector.length vars >= 2 andalso Vector.length vars <= 40 then
          let val act = evalRow (vars, coeffs)
          in
            (case ub of
               SOME u =>
                 let val sl = intInfToReal u - act
                 in if sl < 0.75 then leqRows := (vars, coeffs, u, sl) :: !leqRows else () end
             | NONE => ());
            (case lb of
               SOME l =>
                 let val sl = act - intInfToReal l
                 in if sl < 0.75 then
                      leqRows := (vars, Vector.map IntInf.~ coeffs, IntInf.~ l, sl) :: !leqRows
                    else () end
             | NONE => ())
          end
        else ()) rows

      val tightList = !leqRows

      (* 1. MIR / CG cuts + Knapsack Cover cuts on each tight row *)
      val () = List.app (fn (vs, cs, rhs, _) =>
        let
          (* Try Knapsack cover cut *)
          val () = consider (coverCutFromLeq (vs, cs, rhs, rootLb, rootUb, xStar))
          (* Try MIR with d = 2 and divisors from fractional variable coeffs *)
          val () = consider (mirFromLeq (vs, cs, rhs, rootLb, two))
          val k = Vector.length vs
          fun tryDivs (i, tried) =
            if i >= k orelse tried >= 4 then ()
            else
              let
                val j = Vector.sub (vs, i)
                val xj = RealVector.sub (xStar, j)
                val frac = Real.abs (xj - Real.realRound xj)
                val a = IntInf.abs (Vector.sub (cs, i))
              in
                if frac > 1.0e~4 andalso IntInf.>= (a, two) andalso IntInf.<= (a, IntInf.fromInt 10000) then
                  (consider (mirFromLeq (vs, cs, rhs, rootLb, a));
                   tryDivs (i + 1, tried + 1))
                else tryDivs (i + 1, tried)
              end
        in
          tryDivs (0, 0)
        end) tightList

      (* 2. Zero-Half ({0, 1/2}) cuts on pairs of tight rows *)
      val () =
        let
          val topTight =
            let
              val sorted = ListSort.sort (fn ((_, _, _, s1), (_, _, _, s2)) => Real.compare (s1, s2)) tightList
            in
              if List.length sorted > 24 then List.take (sorted, 24) else sorted
            end
          fun combineTwo ((v1, c1, r1, _), (v2, c2, r2, _)) =
            let
              val m1 =
                Vector.foldli (fn (i, v, acc) => IntMap.insert (acc, v, Vector.sub (c1, i))) IntMap.empty v1
              val m2 =
                Vector.foldli (fn (i, v, acc) =>
                  let
                    val prev = Option.getOpt (IntMap.find (acc, v), zero)
                    val nxt = IntInf.+ (prev, Vector.sub (c2, i))
                  in if nxt = zero then IntMap.remove (acc, v) else IntMap.insert (acc, v, nxt) end) m1 v2
              val ps = IntMap.toList m2
              val vs = Vector.fromList (List.map #1 ps)
              val cs = Vector.fromList (List.map #2 ps)
              val rhs = IntInf.+ (r1, r2)
            in
              consider (mirFromLeq (vs, cs, rhs, rootLb, two))
            end
          fun pairs [] = ()
            | pairs (a :: rest) = (List.app (fn b => combineTwo (a, b)) rest; pairs rest)
        in
          pairs topTight
        end

      (* 3. Dual-aggregated GMI cuts using active LP dual multipliers *)
      val () =
        let
          val m = Vector.length rows
          fun tryScale (mult : int) =
            let
              val multR = Real.fromInt mult
              val accMap = ref (IntMap.empty : IntInf.int IntMap.map)
              val rhsAcc = ref zero
              val used = ref 0
              fun addRow i =
                if i >= m then ()
                else
                  let
                    val yi = if i < RealVector.length yDual then RealVector.sub (yDual, i) else 0.0
                    val row = Vector.sub (rows, i)
                  in
                    case roundToIntInf (yi * multR) of
                      NONE => addRow (i + 1)
                    | SOME w =>
                        if w = zero orelse IntInf.> (IntInf.abs w, IntInf.fromInt 20) then addRow (i + 1)
                        else
                          (* y_i < 0 means active upper bound: (~w) * (A x <= ub);
                             y_i > 0 means active lower bound: w * (~A x <= ~lb) *)
                          let
                            val contribOpt =
                              if IntInf.< (w, zero) then
                                Option.map (fn u => (IntInf.~ w, u)) (#ub row)
                              else
                                Option.map (fn l => (IntInf.~ w, l)) (#lb row)
                          in
                            (case contribOpt of
                               NONE => ()
                             | SOME (coeffScale, boundVal) =>
                                 (* coeffScale * (Ax) <= coeffScale * boundVal when coeffScale > 0 (ub) or < 0 (lb) *)
                                 let
                                   val vs = #vars row
                                   val cs = #coeffs row
                                   val k = Vector.length vs
                                   fun addT t =
                                     if t >= k then ()
                                     else
                                       let
                                         val v = Vector.sub (vs, t)
                                         val prev = Option.getOpt (IntMap.find (!accMap, v), zero)
                                         val nxt = IntInf.+ (prev, IntInf.* (coeffScale, Vector.sub (cs, t)))
                                       in
                                         accMap := (if nxt = zero then IntMap.remove (!accMap, v)
                                                    else IntMap.insert (!accMap, v, nxt));
                                         addT (t + 1)
                                       end
                                 in
                                   addT 0;
                                   rhsAcc := IntInf.+ (!rhsAcc, IntInf.* (coeffScale, boundVal));
                                   used := !used + 1
                                 end);
                            addRow (i + 1)
                          end
                  end
              val () = addRow 0
            in
              if !used >= 2 andalso IntMap.size (!accMap) >= 2 then
                let
                  val ps = IntMap.toList (!accMap)
                  val vs = Vector.fromList (List.map #1 ps)
                  val cs = Vector.fromList (List.map #2 ps)
                  val rhs = !rhsAcc
                in
                  consider (mirFromLeq (vs, cs, rhs, rootLb, two));
                  if mult >= 2 then consider (mirFromLeq (vs, cs, rhs, rootLb, IntInf.fromInt mult)) else ()
                end
              else ()
            end
        in
          List.app tryScale [1, 2, 3]
        end

      val sortedCuts =
        ListSort.sort (fn ((e1, _), (e2, _)) => Real.compare (e2, e1)) (!cands)
      val selected =
        if List.length sortedCuts > maxCuts then List.take (sortedCuts, maxCuts)
        else sortedCuts
    in
      List.map #2 selected
    end

  fun solveSingleLp (numVars : int,
                     varLb : IntInf.int vector,
                     varUb : IntInf.int vector,
                     objCoeffs : IntInf.int vector,
                     rows : exact_row vector,
                     maxIter : int)
      : OptModel.solution option =
    let
      val loVec = RealVector.tabulate (numVars, fn j => intInfToReal (Vector.sub (varLb, j)))
      val hiVec = RealVector.tabulate (numVars, fn j => intInfToReal (Vector.sub (varUb, j)))
      val objTerms =
        let
          fun go (j, acc) =
            if j >= numVars then acc
            else
              let val c = Vector.sub (objCoeffs, j)
              in if c = zero then go (j + 1, acc) else go (j + 1, (j, intInfToReal c) :: acc) end
        in go (0, []) end
      val m0 = OptModel.empty ()
      val m1 = OptModel.setSense (OptLp.Minimize, m0)
      val m2 =
        OptModel.addVars {
          count = numVars, names = NONE,
          lower = ~1.0e15, upper = 1.0e15, kind = OptMilp.Continuous
        } m1
      val m3 = OptModel.setAllBounds {lower = loVec, upper = hiVec} m2
      val m4 = OptModel.setLinObjSparse {coeffs = objTerms, offset = 0.0} m3
      val m5 =
        Vector.foldl (fn ({vars, coeffs, lb, ub}, acc) =>
          let
            val k = Vector.length vars
            val terms = List.tabulate (k, fn i =>
              (Vector.sub (vars, i), intInfToReal (Vector.sub (coeffs, i))))
            val rLo = case lb of NONE => Real.negInf | SOME v => intInfToReal v
            val rHi = case ub of NONE => Real.posInf | SOME v => intInfToReal v
          in
            OptModel.addLinCon {name = "", coeffs = terms, lower = rLo, upper = rHi} acc
          end) m4 rows
      val m6 = OptModel.setOption ("method", OptModel.OptString "simplex") m5
      val m7 = OptModel.setOption ("maxIter", OptModel.OptInt maxIter) m6
      val m8 = OptModel.setOption ("tolFeas", OptModel.OptReal 1.0e~7) m7
      val m9 = OptModel.setOption ("tolOpt", OptModel.OptReal 1.0e~7) m8
    in
      SOME (OptModel.solveConic m9)
      handle OptError.Error _ => NONE
    end

  fun solveAndSeparate ({numVars, varLb, varUb, rootLb, rootUb, objCoeffs, hasObj,
                         objCutoffOpt, rows, generateCuts, maxCutRounds, limits} : {
        numVars : int,
        varLb : IntInf.int vector,
        varUb : IntInf.int vector,
        rootLb : IntInf.int vector,
        rootUb : IntInf.int vector,
        objCoeffs : IntInf.int vector,
        hasObj : bool,
        objCutoffOpt : IntInf.int option,
        rows : exact_row vector,
        generateCuts : bool,
        maxCutRounds : int,
        limits : CpSatLimits.t
      }) : lp_result =
    let
      val emptyRes : lp_result = {
        solved = false,
        lpSolves = 0,
        lpIterations = 0,
        primal = NONE,
        provedObjLowerBound = NONE,
        cutoffConflict = false,
        conflictBounds = [],
        boundFixings = [],
        cuts = []
      }
      val varsFit =
        numVars > 0 andalso numVars <= Int.min (1000, #maxVars limits)
        andalso Vector.all fitsLp varLb andalso Vector.all fitsLp varUb
        andalso Vector.all fitsLp objCoeffs
    in
      if not varsFit then emptyRes
      else
        let
          val baseRows =
            Vector.fromList
              (Vector.foldr (fn (r, acc) =>
                if rowFitsLp r andalso Vector.length (#vars r) > 0 then r :: acc else acc) [] rows)
        in
          if Vector.length baseRows = 0 orelse Vector.length baseRows > 2000 then emptyRes
          else
            let
              val curRows = ref baseRows
              val cutsRev = ref ([] : exact_cut list)
              val seenKeys = ref StringSet.empty
              val totalSolves = ref 0
              val totalIters = ref 0
              val bestLb = ref (NONE : IntInf.int option)
              val bestPrimal = ref (NONE : RealVector.vector option)
              val conflictFlag = ref false
              val conflictBnds = ref ([] : bound_fixing list)
              val fixingsRev = ref ([] : bound_fixing list)

              val rounds = if generateCuts then Int.max (1, Int.min (maxCutRounds + 1, 6)) else 1

              fun runRound r =
                if r >= rounds orelse !conflictFlag orelse !totalSolves >= #maxLpSolves limits then ()
                else
                  let
                    val activeRows = !curRows
                    val () = totalSolves := !totalSolves + 1
                  in
                    case solveSingleLp (numVars, varLb, varUb, objCoeffs, activeRows, 400) of
                      NONE => ()
                    | SOME sol =>
                        let
                          val () = totalIters := !totalIters + #iterations sol
                        in
                          case #status sol of
                            OptLp.Optimal =>
                              let
                                val () = bestPrimal := SOME (#x sol)
                                (* Exact IntInf dual verification (check both y and ~y; take tighter verified bound) *)
                                val () =
                                  if hasObj then
                                    let
                                      val (lb1, num1, r1) =
                                        verifyDual (numVars, varLb, varUb, objCoeffs, activeRows, #yLin sol, false)
                                      val (lb2, num2, r2) =
                                        verifyDual (numVars, varLb, varUb, objCoeffs, activeRows, #yLin sol, true)
                                      val (provedLb, numLB, rArr) =
                                        if IntInf.>= (num1, num2) then (lb1, num1, r1) else (lb2, num2, r2)
                                      val () =
                                        case !bestLb of
                                          NONE => bestLb := SOME provedLb
                                        | SOME prev => if IntInf.> (provedLb, prev) then bestLb := SOME provedLb else ()
                                    in
                                      case objCutoffOpt of
                                        NONE => ()
                                      | SOME cutoff =>
                                          if IntInf.> (provedLb, cutoff) then
                                            let
                                              fun collectBnds (j, acc) =
                                                if j >= numVars then acc
                                                else
                                                  let val rj = Array.sub (rArr, j)
                                                  in
                                                    if IntInf.> (rj, zero) then
                                                      collectBnds (j + 1, (j, true, Vector.sub (varLb, j)) :: acc)
                                                    else if IntInf.< (rj, zero) then
                                                      collectBnds (j + 1, (j, false, Vector.sub (varUb, j)) :: acc)
                                                    else collectBnds (j + 1, acc)
                                                  end
                                            in
                                              conflictFlag := true;
                                              conflictBnds := collectBnds (0, [])
                                            end
                                          else
                                            (* Exact reduced-cost fixing *)
                                            let
                                              val gap = IntInf.- (IntInf.* (dualScale, cutoff), numLB)
                                              fun scanRC j =
                                                if j >= numVars then ()
                                                else
                                                  let
                                                    val rj = Array.sub (rArr, j)
                                                    val lbj = Vector.sub (varLb, j)
                                                    val ubj = Vector.sub (varUb, j)
                                                  in
                                                    if IntInf.> (rj, zero) then
                                                      let val newUb = IntInf.+ (lbj, IntInf.div (gap, rj))
                                                      in
                                                        if IntInf.< (newUb, ubj) then
                                                          fixingsRev := (j, false, newUb) :: !fixingsRev
                                                        else ()
                                                      end
                                                    else if IntInf.< (rj, zero) then
                                                      let val newLb = IntInf.- (ubj, IntInf.div (gap, IntInf.~ rj))
                                                      in
                                                        if IntInf.> (newLb, lbj) then
                                                          fixingsRev := (j, true, newLb) :: !fixingsRev
                                                        else ()
                                                      end
                                                    else ();
                                                    scanRC (j + 1)
                                                  end
                                            in
                                              if IntInf.>= (gap, zero) then scanRC 0 else ()
                                            end
                                    end
                                  else ()
                              in
                                if generateCuts andalso r + 1 < rounds andalso not (!conflictFlag) then
                                  let
                                    val newCuts =
                                      separateRound (activeRows, rootLb, rootUb, #x sol, #yLin sol, seenKeys, 12)
                                  in
                                    if List.null newCuts then ()
                                    else
                                      let
                                        val cutRows =
                                          Vector.fromList (List.map (fn {vars, coeffs, rhs} =>
                                            {vars = vars, coeffs = coeffs, lb = NONE, ub = SOME rhs}) newCuts)
                                      in
                                        cutsRev := List.revAppend (newCuts, !cutsRev);
                                        curRows := Vector.concat [activeRows, cutRows];
                                        runRound (r + 1)
                                      end
                                  end
                                else ()
                              end
                          | _ => ()
                        end
                  end

              val () = runRound 0
            in
              {solved = !totalSolves > 0,
               lpSolves = !totalSolves,
               lpIterations = !totalIters,
               primal = !bestPrimal,
               provedObjLowerBound = !bestLb,
               cutoffConflict = !conflictFlag,
               conflictBounds = !conflictBnds,
               boundFixings = List.rev (!fixingsRev),
               cuts = List.rev (!cutsRev)}
            end
        end
    end
end
