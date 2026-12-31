(* Internal LP relaxation, warm-start simplex reuse via `OptLp.solveWarmStart`,
   exact IntInf dual proof, reduced-cost fixing, MIR/CG/Zero-Half/Knapsack-Cover/
   GMI cuts, routing subtour & rounded capacity cuts via `GraphFlowInt`, and
   disjunctive/cumulative/diffn LP energetic cuts.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpLpCuts =
struct
  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1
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

  (* Structured global constraint metadata for specialized cut separation. *)
  type route_arc_lp = {
    tail : int,
    head : int,
    varIdx : int,
    negated : bool
  }

  type route_demand_lp = {
    nodeDemands : IntInf.int vector,
    capacity : IntInf.int
  }

  type route_cut_spec = {
    isRoutes : bool,
    numNodes : int,
    arcs : route_arc_lp vector,
    demands : route_demand_lp list
  }

  type disj_task_lp = {
    startVar : int,
    sizeVar : int,
    endVar : int
  }

  type cumul_task_lp = {
    startVar : int,
    sizeVar : int,
    endVar : int,
    demandVar : int
  }

  type cumul_cut_spec = {
    capVar : int,
    tasks : cumul_task_lp vector
  }

  type box2d_lp = {
    sx : int,
    sizeX : int,
    ex : int,
    sy : int,
    sizeY : int,
    ey : int
  }

  type cut_context = {
    routes : route_cut_spec list,
    disjunctives : disj_task_lp vector list,
    cumulatives : cumul_cut_spec list,
    boxes2d : box2d_lp vector list
  }

  val emptyCutContext : cut_context = {
    routes = [],
    disjunctives = [],
    cumulatives = [],
    boxes2d = []
  }

  type lp_result = {
    solved : bool,
    lpSolves : int,
    lpIterations : int,
    primal : RealVector.vector option,
    provedObjLowerBound : IntInf.int option,
    cutoffConflict : bool,
    conflictBounds : bound_fixing list,
    boundFixings : bound_fixing list,
    cuts : exact_cut list,
    warmBasisOut : OptLp.warm_basis option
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

  fun cutFitsLp ({coeffs, rhs, ...} : exact_cut) : bool =
    Vector.all fitsLp coeffs andalso fitsLp rhs

  (* Infer a compatible `OptLp.warm_basis` from an `OptModel.solution` so
     subsequent cutting-plane rounds and node LP solves reuse `OptLp.solveWarmStart`. *)
  fun inferWarmBasis (numVars : int,
                      varLb : IntInf.int vector,
                      varUb : IntInf.int vector,
                      rows : exact_row vector,
                      sol : OptModel.solution) : OptLp.warm_basis =
    let
      val x = #x sol
      val y = #yLin sol
      val z = #zVars sol
      val m = Vector.length rows
      val tol = 1.0e~6
      val colStatus =
        Vector.tabulate (numVars, fn j =>
          let
            val lo = Vector.sub (varLb, j)
            val hi = Vector.sub (varUb, j)
          in
            if lo = hi then OptLp.Fixed
            else
              let
                val xj = if j < RealVector.length x then RealVector.sub (x, j) else 0.0
                val zj = if j < RealVector.length z then RealVector.sub (z, j) else 0.0
                val loR = intInfToReal lo
                val hiR = intInfToReal hi
              in
                if zj > tol then OptLp.AtLower
                else if zj < ~tol then OptLp.AtUpper
                else if Real.abs (xj - loR) <= tol then OptLp.AtLower
                else if Real.abs (xj - hiR) <= tol then OptLp.AtUpper
                else OptLp.Basic
              end
          end)
      val rowStatus =
        Vector.tabulate (m, fn i =>
          let
            val row = Vector.sub (rows, i)
            val yi = if i < RealVector.length y then RealVector.sub (y, i) else 0.0
          in
            case (#lb row, #ub row) of
              (SOME l, SOME u) =>
                if l = u then OptLp.Fixed
                else if yi > tol then OptLp.AtLower
                else if yi < ~tol then OptLp.AtUpper
                else OptLp.Basic
            | (SOME _, NONE) => if yi > tol then OptLp.AtLower else OptLp.Basic
            | (NONE, SOME _) => if yi < ~tol then OptLp.AtUpper else OptLp.Basic
            | (NONE, NONE) => OptLp.Basic
          end)
    in
      {colStatus = colStatus, rowStatus = rowStatus}
    end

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
            val cut =
              if IntInf.> (g, one) then
                {vars = Vector.fromList (List.map #1 pairs),
                 coeffs = Vector.fromList (List.map (fn (_, c) => IntInf.quot (c, g)) pairs),
                 rhs = IntInf.div (rhs, g)}
              else
                {vars = Vector.fromList (List.map #1 pairs),
                 coeffs = Vector.fromList (List.map #2 pairs),
                 rhs = rhs}
          in
            if cutFitsLp cut then SOME cut else NONE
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

  (* ---- General Linear Cuts: MIR/CG, Knapsack Cover, Zero-Half, Dual-GMI ---- *)

  fun mirFromLeq (vs : int vector, cs : IntInf.int vector, rhs : IntInf.int,
                  rootLb : IntInf.int vector, d : IntInf.int) : exact_cut option =
    if IntInf.< (d, two) then NONE
    else
      let
        val k = Vector.length vs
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
                        val lifted = List.filter (fn (_, w, _, _) => IntInf.>= (w, wMax)) dropped
                        val activeTerms = cover @ lifted
                        val rhsBase = IntInf.fromInt (covLen - 1)
                        fun uncomp ([], rhsAcc, tAcc) = (tAcc, rhsAcc)
                          | uncomp ((j, _, comp, _) :: rest, rhsAcc, tAcc) =
                              if comp then uncomp (rest, IntInf.- (rhsAcc, one), (j, negOne) :: tAcc)
                              else uncomp (rest, rhsAcc, (j, one) :: tAcc)
                        val (terms, rhsFinal) = uncomp (activeTerms, rhsBase, [])
                      in
                        normalizeCut (terms, rhsFinal)
                      end
                  end
            end
        end
    end

  (* ---- Routing Subtour Elimination & Rounded Capacity Cuts via GraphFlowInt ---- *)

  fun arcLpVal (a : route_arc_lp, xStar : RealVector.vector) : real =
    let
      val j = #varIdx a
    in
      if j < 0 then if #negated a then 0.0 else 1.0
      else
        let
          val xv = if j < RealVector.length xStar then RealVector.sub (xStar, j) else 0.0
          val raw = if #negated a then 1.0 - xv else xv
        in
          if raw < 0.0 then 0.0 else if raw > 1.0 then 1.0 else raw
        end
    end

  (* Add `sign * arc_a` to LHS of `sum <= rhs`. *)
  fun addArcTerm (sign : IntInf.int, a : route_arc_lp,
                  terms : (int * IntInf.int) list, rhs : IntInf.int)
      : (int * IntInf.int) list * IntInf.int =
    if #varIdx a < 0 then
      if #negated a then (terms, rhs)
      else (terms, IntInf.- (rhs, sign))
    else if not (#negated a) then ((#varIdx a, sign) :: terms, rhs)
    else ((#varIdx a, IntInf.~ sign) :: terms, IntInf.- (rhs, sign))

  fun separateRoutingCuts (routes : route_cut_spec list,
                           xStar : RealVector.vector,
                           consider : exact_cut option -> unit) : unit =
    let
      val capScale = 10000.0
      fun separateOne (spec : route_cut_spec) =
        let
          val n = #numNodes spec
          val arcs = #arcs spec
          val m = Vector.length arcs
        in
          if n < 3 orelse n > 48 orelse m = 0 then ()
          else
            let
              val selfArcOpt = Array.array (n, NONE : route_arc_lp option)
              val flowArcsRev = ref ([] : GraphFlowInt.flow_arc list)
              val nonSelfArcsRev = ref ([] : route_arc_lp list)
              val () =
                Vector.app (fn a =>
                  if #tail a = #head a then
                    Array.update (selfArcOpt, #tail a, SOME a)
                  else
                    let
                      val v = arcLpVal (a, xStar)
                      val capI =
                        case roundToIntInf (v * capScale) of
                          SOME c => if IntInf.< (c, zero) then zero else c
                        | NONE => zero
                    in
                      nonSelfArcsRev := a :: !nonSelfArcsRev;
                      if IntInf.> (capI, zero) then
                        flowArcsRev := {src = #tail a, dst = #head a, capacity = capI} :: !flowArcsRev
                      else ()
                    end) arcs
              val flowArcs = Vector.fromList (List.rev (!flowArcsRev))
              val nonSelfArcs = Vector.fromList (List.rev (!nonSelfArcsRev))

              fun nodeActVal (u : int) : real =
                case Array.sub (selfArcOpt, u) of
                  NONE => 1.0
                | SOME sa => 1.0 - arcLpVal (sa, xStar)

              fun emitSubtourCut (inS : bool array, rhsNodes : int list) : unit =
                let
                  val (t0, r0) =
                    Vector.foldl (fn (a, (ts, rh)) =>
                      if Array.sub (inS, #tail a) andalso not (Array.sub (inS, #head a)) then
                        addArcTerm (negOne, a, ts, rh)
                      else (ts, rh)) ([], negOne) nonSelfArcs
                  val (t1, r1) =
                    List.foldl (fn (u, (ts, rh)) =>
                      case Array.sub (selfArcOpt, u) of
                        NONE => (ts, rh)
                      | SOME sa => addArcTerm (negOne, sa, ts, rh)) (t0, r0) rhsNodes
                in
                  consider (normalizeCut (t1, r1))
                end

              fun emitCapacityCut (inS : bool array, kMin : IntInf.int) : unit =
                let
                  val (t0, r0) =
                    Vector.foldl (fn (a, (ts, rh)) =>
                      if Array.sub (inS, #tail a) andalso not (Array.sub (inS, #head a)) then
                        addArcTerm (negOne, a, ts, rh)
                      else (ts, rh)) ([], IntInf.~ kMin) nonSelfArcs
                in
                  consider (normalizeCut (t0, r0))
                end

              fun outFlowOf (inS : bool array) : real =
                Vector.foldl (fn (a, acc) =>
                  if Array.sub (inS, #tail a) andalso not (Array.sub (inS, #head a)) then
                    acc + arcLpVal (a, xStar)
                  else acc) 0.0 nonSelfArcs

              fun checkRccOnSet (nodesS : int list, inS : bool array, outF : real) : unit =
                if List.null (#demands spec) then ()
                else if List.exists (fn u => isSome (Array.sub (selfArcOpt, u))) nodesS then ()
                else
                  List.app (fn {nodeDemands, capacity} =>
                    if IntInf.> (capacity, zero) then
                      let
                        val sumD =
                          List.foldl (fn (u, acc) =>
                            if u < Vector.length nodeDemands then IntInf.+ (acc, Vector.sub (nodeDemands, u))
                            else acc) zero nodesS
                        val kMin = ceilDiv (sumD, capacity)
                      in
                        if IntInf.>= (kMin, two) andalso outF < intInfToReal kMin - 1.0e~3 then
                          emitCapacityCut (inS, kMin)
                        else ()
                      end
                    else ()) (#demands spec)
            in
              if #isRoutes spec then
                let
                  (* 1. Min s-t cuts from each customer v to depot 0 via GraphFlowInt.minStCut *)
                  fun loopV v =
                    if v >= n then ()
                    else
                      let
                        val actV = nodeActVal v
                      in
                        if actV > 0.5 then
                          (let
                             val cutRes =
                               GraphFlowInt.minStCut GraphLimits.default {
                                 nodeCount = n, arcs = flowArcs, source = v, sink = 0
                               }
                             val sNodes = #sourceSide cutRes
                             val inS = Array.array (n, false)
                             val () = List.app (fn u => Array.update (inS, u, true)) sNodes
                             val outF = outFlowOf inS
                           in
                             if outF < actV - 1.0e~3 then
                               emitSubtourCut (inS, [v])
                             else ();
                             checkRccOnSet (sNodes, inS, outF)
                           end
                           handle GraphError.GraphError _ => ())
                        else ();
                        loopV (v + 1)
                      end
                  val () = loopV 1

                  (* 2. Connected-component RCC separation on support graph minus depot 0 *)
                  val () =
                    if not (List.null (#demands spec)) then
                      let
                        val adj = Array.array (n, [] : int list)
                        val () = Vector.app (fn a =>
                          let val t = #tail a val h = #head a
                          in
                            if t <> 0 andalso h <> 0 andalso arcLpVal (a, xStar) > 0.05 then
                              (Array.update (adj, t, h :: Array.sub (adj, t));
                               Array.update (adj, h, t :: Array.sub (adj, h)))
                            else ()
                          end) nonSelfArcs
                        val vis = Array.array (n, false)
                        val () = Array.update (vis, 0, true)
                        fun scanComp u =
                          if u >= n then ()
                          else if Array.sub (vis, u) then scanComp (u + 1)
                          else
                            let
                              val () = Array.update (vis, u, true)
                              val q = ref (Queue.enqueue (Queue.empty, u))
                              val comp = ref [u]
                              fun bfs () =
                                case Queue.dequeue (!q) of
                                  NONE => ()
                                | SOME (x, q') =>
                                    (q := q';
                                     List.app (fn y =>
                                       if not (Array.sub (vis, y)) then
                                         (Array.update (vis, y, true);
                                          comp := y :: !comp;
                                          q := Queue.enqueue (!q, y))
                                       else ()) (Array.sub (adj, x));
                                     bfs ())
                              val () = bfs ()
                              val cNodes = !comp
                              val inS = Array.array (n, false)
                              val () = List.app (fn w => Array.update (inS, w, true)) cNodes
                              val outF = outFlowOf inS
                            in
                              checkRccOnSet (cNodes, inS, outF);
                              scanComp (u + 1)
                            end
                      in scanComp 1 end
                    else ()
                in () end
              else
                (* Single Circuit: separate min s-t cuts between anchor 0 and every active node v *)
                let
                  val act0 = nodeActVal 0
                  fun tryDir (src, dst, req) =
                    (let
                       val cutRes =
                         GraphFlowInt.minStCut GraphLimits.default {
                           nodeCount = n, arcs = flowArcs, source = src, sink = dst
                         }
                       val inS = Array.array (n, false)
                       val () = List.app (fn u => Array.update (inS, u, true)) (#sourceSide cutRes)
                       val outF = outFlowOf inS
                     in
                       if outF < req - 1.0e~3 then emitSubtourCut (inS, [src, dst]) else ()
                     end
                     handle GraphError.GraphError _ => ())
                  fun loopV v =
                    if v >= n then ()
                    else
                      let
                        val actV = nodeActVal v
                        val req = act0 + actV - 1.0
                      in
                        if req > 0.25 then
                          (tryDir (v, 0, req); tryDir (0, v, req))
                        else ();
                        loopV (v + 1)
                      end
                in
                  if act0 > 0.5 then loopV 1 else ()
                end
            end
        end
    in
      List.app separateOne routes
    end

  (* ---- Disjunctive (Queyranne), Cumulative, & Diffn (2D) LP Energetic Cuts ---- *)

  (* Generic cumulative/disjunctive completion-time & start-time energetic cut separator:
     Each item has (startVar, endVar, pMin > 0, dMin > 0), with constant global capacity C > 0. *)
  fun separateEnergeticFamily (items : {sVar : int, eVar : int, p : IntInf.int, d : IntInf.int} list,
                               capMax : IntInf.int,
                               rootLb : IntInf.int vector,
                               rootUb : IntInf.int vector,
                               xStar : RealVector.vector,
                               consider : exact_cut option -> unit) : unit =
    if IntInf.<= (capMax, zero) orelse List.length items < 2 then ()
    else
      let
        val twoCap = IntInf.* (two, capMax)

        (* Forward completion-time cut sorted by xStar[end] ascending *)
        val byEnd =
          ListSort.sort (fn (a, b) =>
            Real.compare (RealVector.sub (xStar, #eVar a), RealVector.sub (xStar, #eVar b))) items

        fun sweepEnd ([], _, _, _, _, _, _) = ()
          | sweepEnd (it :: rest, cnt, rMinOpt, sumE, sumEp, lhsReal, terms) =
              let
                val sLo = Vector.sub (rootLb, #sVar it)
                val rMin = case rMinOpt of NONE => sLo | SOME r => IntInf.min (r, sLo)
                val e_i = IntInf.* (#p it, #d it)
                val sumE' = IntInf.+ (sumE, e_i)
                val sumEp' = IntInf.+ (sumEp, IntInf.* (e_i, #p it))
                val cnt' = cnt + 1
                val lhs' = lhsReal + intInfToReal e_i * RealVector.sub (xStar, #eVar it)
                val terms' = (#eVar it, IntInf.~ e_i) :: terms
              in
                if cnt' >= 2 andalso cnt' <= 24 then
                  let
                    val num = IntInf.+ (IntInf.* (sumE', sumE'), IntInf.* (capMax, sumEp'))
                    val rhsPos = IntInf.+ (IntInf.* (rMin, sumE'), ceilDiv (num, twoCap))
                  in
                    if lhs' < intInfToReal rhsPos - 1.0e~3 then
                      consider (normalizeCut (terms', IntInf.~ rhsPos))
                    else ()
                  end
                else ();
                if cnt' < 24 then sweepEnd (rest, cnt', SOME rMin, sumE', sumEp', lhs', terms') else ()
              end

        (* Backward start-time cut sorted by xStar[start] descending *)
        val byStartDesc =
          ListSort.sort (fn (a, b) =>
            Real.compare (RealVector.sub (xStar, #sVar b), RealVector.sub (xStar, #sVar a))) items

        fun sweepStart ([], _, _, _, _, _, _) = ()
          | sweepStart (it :: rest, cnt, dMaxOpt, sumE, sumEp, lhsReal, terms) =
              let
                val eHi = Vector.sub (rootUb, #eVar it)
                val dMax = case dMaxOpt of NONE => eHi | SOME d => IntInf.max (d, eHi)
                val e_i = IntInf.* (#p it, #d it)
                val sumE' = IntInf.+ (sumE, e_i)
                val sumEp' = IntInf.+ (sumEp, IntInf.* (e_i, #p it))
                val cnt' = cnt + 1
                val lhs' = lhsReal + intInfToReal e_i * RealVector.sub (xStar, #sVar it)
                val terms' = (#sVar it, e_i) :: terms
              in
                if cnt' >= 2 andalso cnt' <= 24 then
                  let
                    val num = IntInf.+ (IntInf.* (sumE', sumE'), IntInf.* (capMax, sumEp'))
                    val rhsMax = IntInf.- (IntInf.* (dMax, sumE'), ceilDiv (num, twoCap))
                  in
                    if lhs' > intInfToReal rhsMax + 1.0e~3 then
                      consider (normalizeCut (terms', rhsMax))
                    else ()
                  end
                else ();
                if cnt' < 24 then sweepStart (rest, cnt', SOME dMax, sumE', sumEp', lhs', terms') else ()
              end
      in
        sweepEnd (byEnd, 0, NONE, zero, zero, 0.0, []);
        sweepStart (byStartDesc, 0, NONE, zero, zero, 0.0, [])
      end

  fun separateSchedulingCuts (cutCtx : cut_context,
                              rootLb : IntInf.int vector,
                              rootUb : IntInf.int vector,
                              xStar : RealVector.vector,
                              consider : exact_cut option -> unit) : unit =
    let
      val nV = Vector.length rootLb
      fun inRange v = v >= 0 andalso v < nV

      (* 1. Disjunctive (NoOverlap) Queyranne cuts (capacity = 1, demand = 1) *)
      val () = List.app (fn tasks =>
        let
          val items =
            Vector.foldr (fn ({startVar, sizeVar, endVar}, acc) =>
              if inRange startVar andalso inRange sizeVar andalso inRange endVar then
                let val p = Vector.sub (rootLb, sizeVar)
                in
                  if IntInf.> (p, zero) then
                    {sVar = startVar, eVar = endVar, p = p, d = one} :: acc
                  else acc
                end
              else acc) [] tasks
        in
          separateEnergeticFamily (items, one, rootLb, rootUb, xStar, consider)
        end) (#disjunctives cutCtx)

      (* 2. Cumulative energetic completion/start-time cuts *)
      val () = List.app (fn {capVar, tasks} =>
        if inRange capVar then
          let
            val capMax = Vector.sub (rootUb, capVar)
            val items =
              Vector.foldr (fn ({startVar, sizeVar, endVar, demandVar}, acc) =>
                if inRange startVar andalso inRange sizeVar andalso inRange endVar andalso inRange demandVar then
                  let
                    val p = Vector.sub (rootLb, sizeVar)
                    val d = Vector.sub (rootLb, demandVar)
                  in
                    if IntInf.> (p, zero) andalso IntInf.> (d, zero) then
                      {sVar = startVar, eVar = endVar, p = p, d = d} :: acc
                    else acc
                  end
                else acc) [] tasks
          in
            separateEnergeticFamily (items, capMax, rootLb, rootUb, xStar, consider)
          end
        else ()) (#cumulatives cutCtx)

      (* 3. Diffn (NoOverlap2D) projected energetic cuts along both X and Y axes *)
      val () = List.app (fn boxes =>
        let
          val validBoxes =
            Vector.foldr (fn (b, acc) =>
              if inRange (#sx b) andalso inRange (#sizeX b) andalso inRange (#ex b)
                 andalso inRange (#sy b) andalso inRange (#sizeY b) andalso inRange (#ey b) then
                let
                  val w = Vector.sub (rootLb, #sizeX b)
                  val h = Vector.sub (rootLb, #sizeY b)
                in
                  if IntInf.> (w, zero) andalso IntInf.> (h, zero) then (b, w, h) :: acc
                  else acc
                end
              else acc) [] boxes
        in
          case validBoxes of
            [] => ()
          | [_] => ()
          | (b0, _, _) :: restB =>
              let
                val (xLo, xHi, yLo, yHi) =
                  List.foldl (fn ((b, _, _), (xl, xh, yl, yh)) =>
                    (IntInf.min (xl, Vector.sub (rootLb, #sx b)),
                     IntInf.max (xh, Vector.sub (rootUb, #ex b)),
                     IntInf.min (yl, Vector.sub (rootLb, #sy b)),
                     IntInf.max (yh, Vector.sub (rootUb, #ey b))))
                    (Vector.sub (rootLb, #sx b0), Vector.sub (rootUb, #ex b0),
                     Vector.sub (rootLb, #sy b0), Vector.sub (rootUb, #ey b0)) restB
                val capH = IntInf.- (yHi, yLo)
                val capW = IntInf.- (xHi, xLo)
                val xItems =
                  List.map (fn (b, w, h) => {sVar = #sx b, eVar = #ex b, p = w, d = h}) validBoxes
                val yItems =
                  List.map (fn (b, w, h) => {sVar = #sy b, eVar = #ey b, p = h, d = w}) validBoxes
              in
                separateEnergeticFamily (xItems, capH, rootLb, rootUb, xStar, consider);
                separateEnergeticFamily (yItems, capW, rootLb, rootUb, xStar, consider)
              end
        end) (#boxes2d cutCtx)
    in
      ()
    end

  fun separateRound (rows : exact_row vector,
                     rootLb : IntInf.int vector,
                     rootUb : IntInf.int vector,
                     xStar : RealVector.vector,
                     yDual : RealVector.vector,
                     cutCtx : cut_context,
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

      (* 0. Specialized Routing (subtour + capacity) and Scheduling/Diffn energetic cuts *)
      val () = separateRoutingCuts (#routes cutCtx, xStar, consider)
      val () = separateSchedulingCuts (cutCtx, rootLb, rootUb, xStar, consider)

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
          val () = consider (coverCutFromLeq (vs, cs, rhs, rootLb, rootUb, xStar))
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

  (* Build base OptModel.t for incremental warm-started LP solves (`OptLp.solveWarmStart`). *)
  fun buildOptModel (numVars : int,
                     varLb : IntInf.int vector,
                     varUb : IntInf.int vector,
                     objCoeffs : IntInf.int vector,
                     rows : exact_row vector,
                     maxIter : int) : OptModel.t =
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
      m9
    end

  fun solveOptModelWarm (m : OptModel.t,
                         primalOpt : RealVector.vector option,
                         basisOpt : OptLp.warm_basis option) : OptModel.solution option =
    let
      val mUse =
        case basisOpt of
          NONE => m
        | SOME b =>
            let
              val v = OptModel.inspect m
              val n = Vector.length (#varNames v)
              val nRows = Vector.length (#linCons v)
            in
              if Vector.length (#colStatus b) = n andalso Vector.length (#rowStatus b) = nRows then
                OptModel.setWarmHint {primal = primalOpt, basis = SOME b} m
              else m
            end
    in
      SOME (OptModel.solveConic mUse)
      handle OptError.Error _ => NONE
    end

  fun solveAndSeparateWith ({numVars, varLb, varUb, rootLb, rootUb, objCoeffs, hasObj,
                             objCutoffOpt, rows, cutContext, warmBasisIn,
                             generateCuts, maxCutRounds, limits} : {
        numVars : int,
        varLb : IntInf.int vector,
        varUb : IntInf.int vector,
        rootLb : IntInf.int vector,
        rootUb : IntInf.int vector,
        objCoeffs : IntInf.int vector,
        hasObj : bool,
        objCutoffOpt : IntInf.int option,
        rows : exact_row vector,
        cutContext : cut_context,
        warmBasisIn : OptLp.warm_basis option,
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
        cuts = [],
        warmBasisOut = warmBasisIn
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
              val optModelRef = ref (buildOptModel (numVars, varLb, varUb, objCoeffs, baseRows, 400))
              val curBasisRef = ref warmBasisIn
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
                    case solveOptModelWarm (!optModelRef, !bestPrimal, !curBasisRef) of
                      NONE => ()
                    | SOME sol =>
                        let
                          val () = totalIters := !totalIters + #iterations sol
                        in
                          case #status sol of
                            OptLp.Optimal =>
                              let
                                val () = bestPrimal := SOME (#x sol)
                                val nextBasis = inferWarmBasis (numVars, varLb, varUb, activeRows, sol)
                                val () = curBasisRef := SOME nextBasis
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
                                      separateRound (activeRows, rootLb, rootUb, #x sol, #yLin sol,
                                                     cutContext, seenKeys, 16)
                                  in
                                    if List.null newCuts then ()
                                    else
                                      let
                                        val cutRows =
                                          Vector.fromList (List.map (fn {vars, coeffs, rhs} =>
                                            {vars = vars, coeffs = coeffs, lb = NONE, ub = SOME rhs}) newCuts)
                                        (* Incrementally append cuts to OptModel & extend warm basis with Basic slacks! *)
                                        val mUpdated =
                                          List.foldl (fn ({vars, coeffs, rhs}, accM) =>
                                            let
                                              val k = Vector.length vars
                                              val terms = List.tabulate (k, fn i =>
                                                (Vector.sub (vars, i), intInfToReal (Vector.sub (coeffs, i))))
                                            in
                                              OptModel.addLinCon {
                                                name = "", coeffs = terms,
                                                lower = Real.negInf, upper = intInfToReal rhs
                                              } accM
                                            end) (!optModelRef) newCuts
                                        val oldRowSt = #rowStatus nextBasis
                                        val oldM = Vector.length oldRowSt
                                        val nNew = List.length newCuts
                                        val extBasis : OptLp.warm_basis = {
                                          colStatus = #colStatus nextBasis,
                                          rowStatus = Vector.tabulate (oldM + nNew, fn i =>
                                            if i < oldM then Vector.sub (oldRowSt, i) else OptLp.Basic)
                                        }
                                      in
                                        optModelRef := mUpdated;
                                        curBasisRef := SOME extBasis;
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
               cuts = List.rev (!cutsRev),
               warmBasisOut = !curBasisRef}
            end
        end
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
    solveAndSeparateWith {
      numVars = numVars,
      varLb = varLb,
      varUb = varUb,
      rootLb = rootLb,
      rootUb = rootUb,
      objCoeffs = objCoeffs,
      hasObj = hasObj,
      objCutoffOpt = objCutoffOpt,
      rows = rows,
      cutContext = emptyCutContext,
      warmBasisIn = NONE,
      generateCuts = generateCuts,
      maxCutRounds = maxCutRounds,
      limits = limits
    }
end
