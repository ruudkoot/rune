(* Single-threaded deterministic interleaved portfolio solver for `lib/math/cpsat`.

   Schedules bounded work quanta in deterministic round-robin order across five
   cooperating subsolvers sharing a unified state (best verified incumbent,
   global proven dual lower bound, unconditionally valid level-0 bound
   tightenings, LP primal relaxation, warm simplex basis, and deduplicated
   solution pool):
     1. Default LCG + LP-Cut subsolver (`CpEngine.solveEngineWith`)
     2. Core-Guided MaxSAT / OLL subsolver (assumes objective bound literals,
        extracts UNSAT cores via LCG, introduces exact linear relaxation
        variables to ratchet the proven dual lower bound up)
     3. Objective-LB Tree Search (best-bound LP tree with pseudocosts and
        warm-started `OptLp.solveWarmStart` solves + fractional diving)
     4. Large Neighborhood Search (`CpLns`: random fixation, constraint-graph
        BFS, RINS, RENS, and scheduling time-window relaxations)
     5. Feasibility Pump (LP L1 projection + deterministic cycle perturbation)
        and Violation Local Search (tabu-guided constraint violation repair)

   Driven strictly by explicit `Random.gen` derived from `randomSeed` with zero
   wall-clock dependence: identical seeds produce bit-for-bit identical runs.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpPortfolio =
struct
  structure M = CpModel
  structure C = CpModelChecker
  structure E = CpSatError
  structure L = CpSatLimits
  structure Eng = CpEngine

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1
  val two : IntInf.int = IntInf.fromInt 2
  val boolDom : FdDomain.t = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)

  type portfolio_options = {
    enableCoreGuided : bool,
    enableLbTree : bool,
    enableLns : bool,
    enableFeasibilityPump : bool,
    enableViolationLs : bool,
    quantumConflicts : int,
    maxRounds : int,
    maxSolutionPool : int
  }

  val defaultPortfolioOptions : portfolio_options = {
    enableCoreGuided = true,
    enableLbTree = true,
    enableLns = true,
    enableFeasibilityPump = true,
    enableViolationLs = true,
    quantumConflicts = 64,
    maxRounds = 12,
    maxSolutionPool = 10
  }

  fun validatePortfolioOptions (pOpts : portfolio_options) : unit =
    if #quantumConflicts pOpts <= 0 then
      E.fail (E.InvalidConfig, "quantumConflicts must be positive")
    else if #maxRounds pOpts <= 0 then
      E.fail (E.InvalidConfig, "maxRounds must be positive")
    else if #maxSolutionPool pOpts < 0 then
      E.fail (E.InvalidConfig, "maxSolutionPool must be non-negative")
    else ()

  fun boundFinite (b : FdDomain.bound) : IntInf.int =
    case b of FdDomain.Finite x => x | _ => zero

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun solKey (sol : IntInf.int vector) : string =
    String.concatWith "," (List.tabulate (Vector.length sol, fn i => IntInf.toString (Vector.sub (sol, i))))

  (* Snap a real value to the nearest integer in finite domain `dom`. *)
  fun nearestInDom (dom : FdDomain.t, x : real) : IntInf.int =
    let
      val lo = boundFinite (FdDomain.min dom)
      val hi = boundFinite (FdDomain.max dom)
      val cand =
        if not (Real.isFinite x) orelse Real.abs x > 1.0e15 then lo
        else
          let
            val r = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST x)
              handle Overflow => lo | Domain => lo
          in IntInf.max (lo, IntInf.min (hi, r)) end
    in
      if FdDomain.member (dom, cand) then cand
      else
        let
          fun scan ([], bestOpt) = Option.getOpt (bestOpt, lo)
            | scan ((FdDomain.Finite a, FdDomain.Finite b) :: rest, bestOpt) =
                let
                  val p = if IntInf.< (cand, a) then a else if IntInf.> (cand, b) then b else cand
                  val best' =
                    case bestOpt of
                      NONE => SOME p
                    | SOME prev =>
                        if IntInf.< (IntInf.abs (IntInf.- (p, cand)), IntInf.abs (IntInf.- (prev, cand))) then
                          SOME p
                        else SOME prev
                in scan (rest, best') end
            | scan (_ :: rest, bestOpt) = scan (rest, bestOpt)
        in scan (FdDomain.intervals dom, NONE) end
    end

  (* Sample a deterministic random value from bounded `FdDomain.t` using `Random.gen`. *)
  fun randomInDom (dom : FdDomain.t, g : Random.gen) : IntInf.int * Random.gen =
    let
      val ivs = FdDomain.intervals dom
      val nIv = List.length ivs
    in
      if nIv = 0 then (zero, g)
      else
        let
          val (ivIdx, g1) = Random.int (0, nIv - 1) g
          val (bLo, bHi) = List.nth (ivs, ivIdx)
          val lo = boundFinite bLo
          val hi = boundFinite bHi
          val span = IntInf.- (hi, lo)
        in
          if span = zero then (lo, g1)
          else if IntInf.<= (span, IntInf.fromInt 1000000) then
            let val (off, g2) = Random.int (0, IntInf.toInt span) g1
            in (IntInf.+ (lo, IntInf.fromInt off), g2) end
          else
            let
              val (w, g2) = Random.word64 g1
              val wInf = IntInf.fromLarge (Word64.toLargeInt w)
              val off = IntInf.mod (wInf, IntInf.+ (span, one))
            in (IntInf.+ (lo, off), g2) end
        end
    end

  (* Extract normalized linear objective terms on model variables 0..nv-1. *)
  fun extractObjective (view : M.model_view)
      : bool * int vector * IntInf.int vector * IntInf.int vector =
    let
      val nv = Vector.length (#variables view)
      fun normalizeTerms (vs : M.var_id vector, cs : IntInf.int vector) =
        let
          val k = Vector.length vs
          fun go (i, acc) =
            if i >= k then acc
            else
              let
                val r = Vector.sub (vs, i)
                val c0 = Vector.sub (cs, i)
                val v = M.litVar r
                val c = if r >= 0 then c0 else IntInf.~ c0
              in
                if c = zero then go (i + 1, acc)
                else
                  let
                    val prev = Option.getOpt (IntMap.find (acc, v), zero)
                    val nxt = IntInf.+ (prev, c)
                  in go (i + 1, if nxt = zero then IntMap.remove (acc, v) else IntMap.insert (acc, v, nxt)) end
              end
          val pairs = IntMap.toList (go (0, IntMap.empty))
          val dense = Array.array (nv, zero)
          val () = List.app (fn (v, c) => if v < nv then Array.update (dense, v, c) else ()) pairs
        in
          (Vector.fromList (List.map #1 pairs),
           Vector.fromList (List.map #2 pairs),
           Array.vector dense)
        end
    in
      case #objective view of
        M.NoObjective =>
          (false, Vector.fromList [], Vector.fromList [], Vector.tabulate (nv, fn _ => zero))
      | M.IntObjective {vars, coeffs, ...} =>
          let val (vs, cs, dense) = normalizeTerms (vars, coeffs)
          in (true, vs, cs, dense) end
      | M.FloatObjective {vars, coeffs, maximize, ...} =>
          let
            val (scaled, _) = Eng.scaleFloatObjective (vars, coeffs, maximize)
            val (vs, cs, dense) = normalizeTerms (vars, scaled)
          in (true, vs, cs, dense) end
    end

  (* Extract exact linear LP relaxation rows directly from model constraints on 0..nv-1. *)
  fun extractLpRows (view : M.model_view) : CpLpCuts.exact_row vector =
    let
      val nv = Vector.length (#variables view)
      val rowsRev = ref ([] : CpLpCuts.exact_row list)
      fun normLin (vs, cs) =
        let
          val k = Vector.length vs
          fun go (i, acc) =
            if i >= k then acc
            else
              let
                val r = Vector.sub (vs, i)
                val v = M.litVar r
                val c0 = Vector.sub (cs, i)
                val c = if r >= 0 then c0 else IntInf.~ c0
              in
                if c = zero then go (i + 1, acc)
                else
                  let
                    val prev = Option.getOpt (IntMap.find (acc, v), zero)
                    val nxt = IntInf.+ (prev, c)
                  in go (i + 1, if nxt = zero then IntMap.remove (acc, v) else IntMap.insert (acc, v, nxt)) end
              end
          val ps = IntMap.toList (go (0, IntMap.empty))
        in (Vector.fromList (List.map #1 ps), Vector.fromList (List.map #2 ps)) end

      fun addLitSum (ls : M.lit vector, lbOpt : IntInf.int option, ubOpt : IntInf.int option) =
        let
          val k = Vector.length ls
          fun go (i, vsA, csA, off) =
            if i >= k then (vsA, csA, off)
            else
              let
                val l = Vector.sub (ls, i)
                val v = M.litVar l
              in
                if l >= 0 then go (i + 1, v :: vsA, one :: csA, off)
                else go (i + 1, v :: vsA, negOne :: csA, IntInf.+ (off, one))
              end
          val (vs, cs, off) = go (0, [], [], zero)
          val (vs', cs') = normLin (Vector.fromList vs, Vector.fromList cs)
        in
          if Vector.length vs' > 0 then
            rowsRev := {
              vars = vs', coeffs = cs',
              lb = Option.map (fn l => IntInf.- (l, off)) lbOpt,
              ub = Option.map (fn u => IntInf.- (u, off)) ubOpt
            } :: !rowsRev
          else ()
        end

      val () = Vector.app (fn spec =>
        if Vector.length (#enforcementLiterals spec) > 0 then ()
        else
          case #kind spec of
            M.Linear {vars, coeffs, domain} =>
              let
                val (vs, cs) = normLin (vars, coeffs)
                val lbOpt = case FdDomain.min domain of FdDomain.Finite l => SOME l | _ => NONE
                val ubOpt = case FdDomain.max domain of FdDomain.Finite u => SOME u | _ => NONE
              in
                if Vector.length vs > 0 andalso (isSome lbOpt orelse isSome ubOpt) then
                  rowsRev := {vars = vs, coeffs = cs, lb = lbOpt, ub = ubOpt} :: !rowsRev
                else ()
              end
          | M.BoolOr ls => addLitSum (ls, SOME one, NONE)
          | M.AtMostOne ls => addLitSum (ls, NONE, SOME one)
          | M.ExactlyOne ls => addLitSum (ls, SOME one, SOME one)
          | M.Interval {start, endExpr, size} =>
              let
                val expr = M.addExpr (M.addExpr (start, size), M.negExpr endExpr)
                val (vs, cs) = normLin (#vars expr, #coeffs expr)
                val rhs = IntInf.~ (#offset expr)
              in
                if Vector.length vs > 0 then
                  rowsRev := {vars = vs, coeffs = cs, lb = SOME rhs, ub = SOME rhs} :: !rowsRev
                else ()
              end
          | _ => ()) (#constraints view)

      (* Also include IntObjective domain if present *)
      val () =
        case #objective view of
          M.IntObjective {vars, coeffs, domain = SOME d, ...} =>
            let
              val (vs, cs) = normLin (vars, coeffs)
              val lbOpt = case FdDomain.min d of FdDomain.Finite l => SOME l | _ => NONE
              val ubOpt = case FdDomain.max d of FdDomain.Finite u => SOME u | _ => NONE
            in
              if Vector.length vs > 0 andalso (isSome lbOpt orelse isSome ubOpt) then
                rowsRev := {vars = vs, coeffs = cs, lb = lbOpt, ub = ubOpt} :: !rowsRev
              else ()
            end
        | _ => ()
    in
      if nv = 0 then Vector.fromList []
      else Vector.fromList (List.rev (!rowsRev))
    end

  (* Collect all model variable indices appearing in a constraint (for Constraint-Graph LNS & Violation-LS). *)
  fun varsInExpr (e : M.linear_expr, acc : IntSet.set) : IntSet.set =
    Vector.foldl (fn (r, s) => IntSet.add (s, M.litVar r)) acc (#vars e)

  fun varsInLits (ls : M.lit vector, acc : IntSet.set) : IntSet.set =
    Vector.foldl (fn (l, s) => IntSet.add (s, M.litVar l)) acc ls

  fun varsInConstraint (cons : M.constraint_spec vector, spec : M.constraint_spec) : int list =
    let
      val s0 = varsInLits (#enforcementLiterals spec, IntSet.empty)
      fun addIv (ivId, s) =
        let val sp = Vector.sub (cons, ivId)
        in
          case #kind sp of
            M.Interval {start, endExpr, size} =>
              varsInExpr (size, varsInExpr (endExpr, varsInExpr (start, varsInLits (#enforcementLiterals sp, s))))
          | _ => s
        end
      val s1 =
        case #kind spec of
          M.BoolOr ls => varsInLits (ls, s0)
        | M.BoolAnd ls => varsInLits (ls, s0)
        | M.AtMostOne ls => varsInLits (ls, s0)
        | M.ExactlyOne ls => varsInLits (ls, s0)
        | M.BoolXor ls => varsInLits (ls, s0)
        | M.Linear {vars, ...} => Vector.foldl (fn (r, s) => IntSet.add (s, M.litVar r)) s0 vars
        | M.IntProd {target, exprs} => Vector.foldl varsInExpr (varsInExpr (target, s0)) exprs
        | M.IntDiv {target, exprs} => Vector.foldl varsInExpr (varsInExpr (target, s0)) exprs
        | M.IntMod {target, exprs} => Vector.foldl varsInExpr (varsInExpr (target, s0)) exprs
        | M.LinMax {target, exprs} => Vector.foldl varsInExpr (varsInExpr (target, s0)) exprs
        | M.AllDiff exprs => Vector.foldl varsInExpr s0 exprs
        | M.Element {index, target, exprs} =>
            Vector.foldl varsInExpr (varsInExpr (target, varsInExpr (index, s0))) exprs
        | M.Table {exprs, ...} => Vector.foldl varsInExpr s0 exprs
        | M.Automaton {exprs, ...} => Vector.foldl varsInExpr s0 exprs
        | M.Inverse {direct, inverse} =>
            Vector.foldl varsInExpr (Vector.foldl varsInExpr s0 direct) inverse
        | M.Interval {start, endExpr, size} =>
            varsInExpr (size, varsInExpr (endExpr, varsInExpr (start, s0)))
        | M.NoOverlap ivs => Vector.foldl addIv s0 ivs
        | M.NoOverlap2D {xIntervals, yIntervals} =>
            Vector.foldl addIv (Vector.foldl addIv s0 xIntervals) yIntervals
        | M.Cumulative {capacity, intervals, demands} =>
            Vector.foldl varsInExpr (Vector.foldl addIv (varsInExpr (capacity, s0)) intervals) demands
        | M.Reservoir {timeExprs, levelChanges, activeLiterals, ...} =>
            varsInLits (activeLiterals, Vector.foldl varsInExpr (Vector.foldl varsInExpr s0 timeExprs) levelChanges)
        | M.Circuit {literals, ...} => varsInLits (literals, s0)
        | M.Routes {literals, dimensions, ...} =>
            Vector.foldl (fn (es, s) => Vector.foldl varsInExpr s es) (varsInLits (literals, s0)) dimensions
        | M.Dummy vs => Vector.foldl (fn (r, s) => IntSet.add (s, M.litVar r)) s0 vs
    in
      IntSet.toList s1
    end

  (* ---- Exact Per-Constraint Violation Penalty for Violation Local Search ---- *)

  fun domDist (dom : FdDomain.t, x : IntInf.int) : IntInf.int =
    if FdDomain.member (dom, x) then zero
    else
      let
        fun go ([], bestOpt) = Option.getOpt (bestOpt, one)
          | go ((bLo, bHi) :: rest, bestOpt) =
              let
                val d =
                  case (bLo, bHi) of
                    (FdDomain.Finite a, FdDomain.Finite b) =>
                      if IntInf.< (x, a) then IntInf.- (a, x)
                      else if IntInf.> (x, b) then IntInf.- (x, b)
                      else zero
                  | (FdDomain.Finite a, FdDomain.PosInf) =>
                      if IntInf.< (x, a) then IntInf.- (a, x) else zero
                  | (FdDomain.NegInf, FdDomain.Finite b) =>
                      if IntInf.> (x, b) then IntInf.- (x, b) else zero
                  | _ => zero
                val best' = case bestOpt of NONE => SOME d | SOME p => SOME (IntInf.min (p, d))
              in go (rest, best') end
      in go (FdDomain.intervals dom, NONE) end

  fun constraintViolation (cons : M.constraint_spec vector, spec : M.constraint_spec, sol : IntInf.int vector)
      : IntInf.int =
    let
      fun isEnf (enfs : M.lit vector) =
        let
          val k = Vector.length enfs
          fun go i = i >= k orelse (C.evalLiteral (Vector.sub (enfs, i), sol) andalso go (i + 1))
        in go 0 end
    in
      if not (isEnf (#enforcementLiterals spec)) then zero
      else
        let
          fun cntTrue ls =
            Vector.foldl (fn (l, a) => if C.evalLiteral (l, sol) then a + 1 else a) 0 ls
          fun ivVals ivId =
            let val sp = Vector.sub (cons, ivId)
            in
              if not (isEnf (#enforcementLiterals sp)) then NONE
              else
                case #kind sp of
                  M.Interval {start, endExpr, size} =>
                    SOME (C.evalLinearExpr (start, sol), C.evalLinearExpr (size, sol), C.evalLinearExpr (endExpr, sol))
                | _ => NONE
            end
        in
          case #kind spec of
            M.BoolOr ls => if cntTrue ls >= 1 then zero else one
          | M.BoolAnd ls => IntInf.fromInt (Vector.length ls - cntTrue ls)
          | M.AtMostOne ls =>
              let val c = cntTrue ls
              in if c <= 1 then zero else IntInf.fromInt (c - 1) end
          | M.ExactlyOne ls => IntInf.fromInt (Int.abs (cntTrue ls - 1))
          | M.BoolXor ls => if cntTrue ls mod 2 = 1 then zero else one
          | M.Linear {vars, coeffs, domain} =>
              domDist (domain, C.evalLinearExpr ({vars = vars, coeffs = coeffs, offset = zero}, sol))
          | M.IntProd {target, exprs} =>
              let
                val t = C.evalLinearExpr (target, sol)
                val p = Vector.foldl (fn (e, a) => IntInf.* (a, C.evalLinearExpr (e, sol))) one exprs
              in IntInf.abs (IntInf.- (t, p)) end
          | M.IntDiv {target, exprs} =>
              let
                val t = C.evalLinearExpr (target, sol)
                val a = C.evalLinearExpr (Vector.sub (exprs, 0), sol)
                val b = C.evalLinearExpr (Vector.sub (exprs, 1), sol)
              in if b = zero then one else IntInf.abs (IntInf.- (t, IntInf.quot (a, b))) end
          | M.IntMod {target, exprs} =>
              let
                val t = C.evalLinearExpr (target, sol)
                val a = C.evalLinearExpr (Vector.sub (exprs, 0), sol)
                val b = C.evalLinearExpr (Vector.sub (exprs, 1), sol)
              in if IntInf.<= (b, zero) then one else IntInf.abs (IntInf.- (t, IntInf.rem (a, b))) end
          | M.LinMax {target, exprs} =>
              let
                val t = C.evalLinearExpr (target, sol)
                val v0 = C.evalLinearExpr (Vector.sub (exprs, 0), sol)
                val mx = Vector.foldl (fn (e, a) => IntInf.max (a, C.evalLinearExpr (e, sol))) v0 exprs
              in IntInf.abs (IntInf.- (t, mx)) end
          | M.AllDiff exprs =>
              let
                val k = Vector.length exprs
                val s = Vector.foldl (fn (e, acc) => CpGlobals.InfSet.add (acc, C.evalLinearExpr (e, sol)))
                          CpGlobals.InfSet.empty exprs
              in IntInf.fromInt (k - CpGlobals.InfSet.size s) end
          | M.Element {index, target, exprs} =>
              let
                val k = Vector.length exprs
                val idx = C.evalLinearExpr (index, sol)
                val tgt = C.evalLinearExpr (target, sol)
              in
                if IntInf.< (idx, zero) then IntInf.+ (IntInf.~ idx, one)
                else if IntInf.>= (idx, IntInf.fromInt k) then IntInf.+ (IntInf.- (idx, IntInf.fromInt (k - 1)), one)
                else IntInf.abs (IntInf.- (tgt, C.evalLinearExpr (Vector.sub (exprs, IntInf.toInt idx), sol)))
              end
          | M.Interval {start, endExpr, size} =>
              let
                val s = C.evalLinearExpr (start, sol)
                val d = C.evalLinearExpr (size, sol)
                val e = C.evalLinearExpr (endExpr, sol)
              in IntInf.+ (IntInf.abs (IntInf.- (IntInf.+ (s, d), e)), IntInf.max (zero, IntInf.~ d)) end
          | M.NoOverlap ivs =>
              let
                val act =
                  Vector.fromList
                    (Vector.foldr (fn (id, a) => case ivVals id of SOME v => v :: a | NONE => a) [] ivs)
                val na = Vector.length act
                fun outer (i, acc) =
                  if i >= na then acc
                  else
                    let
                      val (s1, d1, e1) = Vector.sub (act, i)
                      fun inner (j, a) =
                        if j >= na then outer (i + 1, a)
                        else
                          let
                            val (s2, d2, e2) = Vector.sub (act, j)
                            val pen =
                              if d1 = zero andalso d2 = zero then zero
                              else if d1 = zero then
                                if IntInf.< (s2, s1) andalso IntInf.< (s1, e2) then one else zero
                              else if d2 = zero then
                                if IntInf.< (s1, s2) andalso IntInf.< (s2, e1) then one else zero
                              else IntInf.max (zero, IntInf.- (IntInf.min (e1, e2), IntInf.max (s1, s2)))
                          in inner (j + 1, IntInf.+ (a, pen)) end
                    in inner (i + 1, acc) end
              in outer (0, zero) end
          | M.NoOverlap2D {xIntervals, yIntervals} =>
              let
                val k = Vector.length xIntervals
                fun gather (i, acc) =
                  if i >= k then Vector.fromList (List.rev acc)
                  else
                    case (ivVals (Vector.sub (xIntervals, i)), ivVals (Vector.sub (yIntervals, i))) of
                      (SOME (sx, _, ex), SOME (sy, _, ey)) => gather (i + 1, (sx, ex, sy, ey) :: acc)
                    | _ => gather (i + 1, acc)
                val rs = gather (0, [])
                val nr = Vector.length rs
                fun outer (i, acc) =
                  if i >= nr then acc
                  else
                    let
                      val (x1, X1, y1, Y1) = Vector.sub (rs, i)
                      fun inner (j, a) =
                        if j >= nr then outer (i + 1, a)
                        else
                          let
                            val (x2, X2, y2, Y2) = Vector.sub (rs, j)
                            val pen =
                              if Eng.rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) then
                                IntInf.max (one,
                                  IntInf.* (IntInf.max (one, IntInf.- (IntInf.min (X1, X2), IntInf.max (x1, x2))),
                                            IntInf.max (one, IntInf.- (IntInf.min (Y1, Y2), IntInf.max (y1, y2)))))
                              else zero
                          in inner (j + 1, IntInf.+ (a, pen)) end
                    in inner (i + 1, acc) end
              in outer (0, zero) end
          | M.Cumulative {capacity, intervals, demands} =>
              let
                val cap = C.evalLinearExpr (capacity, sol)
                val k = Vector.length intervals
                fun collect (i, acc) =
                  if i >= k then acc
                  else
                    case ivVals (Vector.sub (intervals, i)) of
                      NONE => collect (i + 1, acc)
                    | SOME (s, d, e) =>
                        let val dem = C.evalLinearExpr (Vector.sub (demands, i), sol)
                        in
                          if IntInf.<= (d, zero) orelse IntInf.<= (dem, zero) then collect (i + 1, acc)
                          else collect (i + 1, (s, dem) :: (e, IntInf.~ dem) :: acc)
                        end
                fun cmpE ((t1, d1), (t2, d2)) =
                  case IntInf.compare (t1, t2) of EQUAL => IntInf.compare (d1, d2) | ord => ord
                val evs = ListSort.sort cmpE (collect (0, []))
                fun sweep ([], _, pen) = pen
                  | sweep ((_, d) :: rs, load, pen) =
                      let val l' = IntInf.+ (load, d)
                      in sweep (rs, l', IntInf.+ (pen, IntInf.max (zero, IntInf.- (l', cap)))) end
              in IntInf.+ (IntInf.max (zero, IntInf.~ cap), sweep (evs, zero, zero)) end
          | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
              let
                val k = Vector.length timeExprs
                val hasAct = Vector.length activeLiterals > 0
                fun collect (i, acc) =
                  if i >= k then acc
                  else if hasAct andalso not (C.evalLiteral (Vector.sub (activeLiterals, i), sol)) then
                    collect (i + 1, acc)
                  else
                    let
                      val t = C.evalLinearExpr (Vector.sub (timeExprs, i), sol)
                      val d = C.evalLinearExpr (Vector.sub (levelChanges, i), sol)
                      val prev = Option.getOpt (CpGlobals.InfMap.find (acc, t), zero)
                    in collect (i + 1, CpGlobals.InfMap.insert (acc, t, IntInf.+ (prev, d))) end
                fun walk ([], _, pen) = pen
                  | walk ((_, d) :: rs, lvl, pen) =
                      let
                        val l' = IntInf.+ (lvl, d)
                        val p =
                          if IntInf.< (l', minLevel) then IntInf.- (minLevel, l')
                          else if IntInf.> (l', maxLevel) then IntInf.- (l', maxLevel)
                          else zero
                      in walk (rs, l', IntInf.+ (pen, p)) end
              in walk (CpGlobals.InfMap.toList (collect (0, CpGlobals.InfMap.empty)), zero, zero) end
          | M.Inverse {direct, inverse} =>
              let
                val k = Vector.length direct
                fun go (i, pen) =
                  if i >= k then pen
                  else
                    let val fi = C.evalLinearExpr (Vector.sub (direct, i), sol)
                    in
                      if IntInf.< (fi, zero) orelse IntInf.>= (fi, IntInf.fromInt k) then
                        go (i + 1, IntInf.+ (pen, one))
                      else if C.evalLinearExpr (Vector.sub (inverse, IntInf.toInt fi), sol) <> IntInf.fromInt i then
                        go (i + 1, IntInf.+ (pen, one))
                      else go (i + 1, pen)
                    end
              in go (0, zero) end
          | M.Table {exprs, values, negated} =>
              let val arity = Vector.length exprs
              in
                if arity = 0 then zero
                else
                  let
                    val tup = Vector.map (fn e => C.evalLinearExpr (e, sol)) exprs
                    val nVals = Vector.length values
                    fun bestDist (base, bestOpt) =
                      if base >= nVals then Option.getOpt (bestOpt, one)
                      else
                        let
                          fun rowD (j, d) =
                            if j >= arity then d
                            else rowD (j + 1, IntInf.+ (d, if Vector.sub (tup, j) = Vector.sub (values, base + j) then zero else one))
                          val d = rowD (0, zero)
                          val b' = case bestOpt of NONE => SOME d | SOME p => SOME (IntInf.min (p, d))
                        in bestDist (base + arity, b') end
                    val minD = bestDist (0, NONE)
                  in
                    if negated then (if minD = zero then one else zero)
                    else minD
                  end
              end
          | _ =>
              (* Automaton, Circuit, Routes: exact binary violation check via mini check *)
              let
                val singleM =
                  M.fromView {
                    name = "",
                    variables = Vector.tabulate (Vector.length sol, fn i =>
                      {name = "", domain = FdDomain.singleton (Vector.sub (sol, i))}),
                    constraints = Vector.fromList [spec],
                    objective = M.NoObjective,
                    searchStrategy = Vector.fromList [],
                    solutionHint = NONE,
                    assumptions = Vector.fromList [],
                    symmetry = NONE,
                    limits = L.unlimited
                  }
              in
                case C.checkSolution (singleM, sol) of NONE => zero | SOME _ => one
              end
        end
    end

  (* ---- Main Deterministic Interleaved Portfolio Entry Point ---- *)

  fun solvePortfolio (engOpts : Eng.engine_options)
                     (pOpts : portfolio_options)
                     (onSolution : (IntInf.int vector -> Eng.callback_action) option)
                     (model : M.t) : Eng.engine_result =
    let
      val () = validatePortfolioOptions pOpts
      val view = M.inspect model
      val origVars = #variables view
      val origNv = Vector.length origVars
      val origCons = #constraints view
      val lim = #limits engOpts
    in
      (* Exact assumption core extraction, exhaustive enumeration, or 0-var models delegate directly to CpEngine *)
      if origNv = 0 orelse Vector.length (#assumptions view) > 0 orelse #enumerateAllSolutions engOpts then
        Eng.solveEngine engOpts onSolution model
      else
        let
          val (hasObj, objVarsVec, objCoeffsVec, objDenseCoeffs) = extractObjective view

          fun evalInnerObj (sol : IntInf.int vector) : IntInf.int =
            let
              val k = Vector.length objVarsVec
              fun go (i, acc) =
                if i >= k then acc
                else
                  let
                    val v = Vector.sub (objVarsVec, i)
                    val c = Vector.sub (objCoeffsVec, i)
                  in go (i + 1, IntInf.+ (acc, IntInf.* (c, Vector.sub (sol, v)))) end
            in go (0, zero) end

          (* ---- Unified Shared State Across All Five Subsolvers ---- *)
          val initLb = Vector.tabulate (origNv, fn v => boundFinite (FdDomain.min (#domain (Vector.sub (origVars, v)))))
          val initUb = Vector.tabulate (origNv, fn v => boundFinite (FdDomain.max (#domain (Vector.sub (origVars, v)))))
          val learnedLb = Array.tabulate (origNv, fn v => Vector.sub (initLb, v))
          val learnedUb = Array.tabulate (origNv, fn v => Vector.sub (initUb, v))

          val bestSolRef = ref (NONE : IntInf.int vector option)
          val bestInnerObjRef = ref (NONE : IntInf.int option)
          val globalLbRef = ref (NONE : IntInf.int option)
          val provenStatusRef = ref (NONE : Eng.solve_status option)
          val stopRequestedRef = ref false
          val lpPrimalRef = ref (NONE : RealVector.vector option)
          val warmBasisRef = ref (NONE : OptLp.warm_basis option)
          val poolRevRef = ref ([] : IntInf.int vector list)
          val poolKeysRef = ref StringSet.empty

          (* Aggregated statistics *)
          val statConflicts = ref 0
          val statBranches = ref 0
          val statBinProps = ref zero
          val statIntProps = ref zero
          val statRestarts = ref zero
          val statLpIters = ref zero
          val statCutsAdded = ref 0
          val maxBooleans = ref zero
          val maxFixedBooleans = ref zero
          val lpSolvesUsed = ref 0

          (* Deterministic split PRNG streams per subsolver *)
          val gRoot = Random.fromSeed (#randomSeed engOpts)
          val (gLns0, gTmp1) = Random.split gRoot
          val (gFp0, gTmp2) = Random.split gTmp1
          val (gLs0, gTmp3) = Random.split gTmp2
          val (gTree0, _) = Random.split gTmp3
          val rngLns = ref gLns0
          val rngFp = ref gFp0
          val rngLs = ref gLs0
          val rngTree = ref gTree0

          fun addStats (st : Eng.engine_stats) : unit =
            (statConflicts := !statConflicts + IntInf.toInt (#numConflicts st);
             statBranches := !statBranches + IntInf.toInt (#numBranches st);
             statBinProps := IntInf.+ (!statBinProps, #numBinaryPropagations st);
             statIntProps := IntInf.+ (!statIntProps, #numIntegerPropagations st);
             statRestarts := IntInf.+ (!statRestarts, #numRestarts st);
             statLpIters := IntInf.+ (!statLpIters, #numLpIterations st);
             statCutsAdded := !statCutsAdded + #numCutsAdded st;
             if IntInf.> (#numBooleans st, !maxBooleans) then maxBooleans := #numBooleans st else ();
             if IntInf.> (#numFixedBooleans st, !maxFixedBooleans) then maxFixedBooleans := #numFixedBooleans st else ())

          fun isDone () : bool =
            isSome (!provenStatusRef) orelse !stopRequestedRef
            orelse !statConflicts >= #maxConflicts lim
            orelse !statBranches >= #maxBranches lim

          fun remConflicts () : int = Int.max (0, #maxConflicts lim - !statConflicts)
          fun remBranches () : int = Int.max (0, #maxBranches lim - !statBranches)

          fun updateLowerBound (lb : IntInf.int) : unit =
            let
              val improved =
                case !globalLbRef of
                  NONE => (globalLbRef := SOME lb; true)
                | SOME prev => if IntInf.> (lb, prev) then (globalLbRef := SOME lb; true) else false
            in
              if improved then
                case !bestInnerObjRef of
                  SOME bo =>
                    if IntInf.<= (bo, lb) then
                      (globalLbRef := SOME bo; provenStatusRef := SOME Eng.StatusOptimal)
                    else ()
                | NONE => ()
              else ()
            end

          fun mergeUnitBounds (ubs : (int * bool * IntInf.int) list) : unit =
            List.app (fn (v, isLo, bVal) =>
              if v >= 0 andalso v < origNv then
                if isLo then
                  (if IntInf.> (bVal, Array.sub (learnedLb, v)) then Array.update (learnedLb, v, bVal) else ();
                   if IntInf.> (Array.sub (learnedLb, v), Array.sub (learnedUb, v)) then
                     provenStatusRef := SOME Eng.StatusInfeasible
                   else ())
                else
                  (if IntInf.< (bVal, Array.sub (learnedUb, v)) then Array.update (learnedUb, v, bVal) else ();
                   if IntInf.> (Array.sub (learnedLb, v), Array.sub (learnedUb, v)) then
                     provenStatusRef := SOME Eng.StatusInfeasible
                   else ())
              else ()) ubs

          fun currentLearnedBounds () : (int * bool * IntInf.int) list =
            let
              fun go (v, acc) =
                if v >= origNv then acc
                else
                  let
                    val lo = Array.sub (learnedLb, v)
                    val hi = Array.sub (learnedUb, v)
                    val a1 = if IntInf.> (lo, Vector.sub (initLb, v)) then (v, true, lo) :: acc else acc
                    val a2 = if IntInf.< (hi, Vector.sub (initUb, v)) then (v, false, hi) :: a1 else a1
                  in go (v + 1, a2) end
            in go (0, []) end

          fun registerIncumbent (sol : IntInf.int vector) : unit =
            if Vector.length sol <> origNv then ()
            else
              case C.checkSolution (model, sol) of
                SOME _ => () (* reject any unverified candidate defensively *)
              | NONE =>
                  let
                    (* Record in deduplicated solution pool *)
                    val () =
                      if #maxSolutionPool pOpts > 0
                         andalso List.length (!poolRevRef) < #maxSolutionPool pOpts then
                        let val key = solKey sol
                        in
                          if not (StringSet.member (!poolKeysRef, key)) then
                            (poolKeysRef := StringSet.add (!poolKeysRef, key);
                             poolRevRef := sol :: !poolRevRef)
                          else ()
                        end
                      else ()
                  in
                    if not hasObj then
                      let
                        val isNew = not (isSome (!bestSolRef))
                      in
                        if isNew then
                          (bestSolRef := SOME sol;
                           (case onSolution of
                              NONE => ()
                            | SOME cb => (case cb sol of Eng.Continue => () | Eng.Stop => stopRequestedRef := true));
                           provenStatusRef := SOME Eng.StatusOptimal)
                        else ()
                      end
                    else
                      let
                        val ov = evalInnerObj sol
                        val isBetter =
                          case !bestInnerObjRef of
                            NONE => true
                          | SOME prev => IntInf.< (ov, prev)
                      in
                        if isBetter then
                          (bestSolRef := SOME sol;
                           bestInnerObjRef := SOME ov;
                           (case onSolution of
                              NONE => ()
                            | SOME cb => (case cb sol of Eng.Continue => () | Eng.Stop => stopRequestedRef := true));
                           case !globalLbRef of
                             SOME lb =>
                               if IntInf.<= (ov, lb) then
                                 (globalLbRef := SOME ov; provenStatusRef := SOME Eng.StatusOptimal)
                               else ()
                           | NONE => ())
                        else ()
                      end
                  end

          (* Build model with current globally valid learned bounds tightened *)
          fun tightenedModel () : M.t =
            let
              fun go (v, m) =
                if v >= origNv then m
                else
                  let
                    val lo = Array.sub (learnedLb, v)
                    val hi = Array.sub (learnedUb, v)
                  in
                    if lo = Vector.sub (initLb, v) andalso hi = Vector.sub (initUb, v) then go (v + 1, m)
                    else
                      let
                        val d0 = #domain (Vector.sub (origVars, v))
                        val d' = FdDomain.inter (d0, FdDomain.interval (FdDomain.Finite lo, FdDomain.Finite hi))
                      in
                        if FdDomain.isEmpty d' then (provenStatusRef := SOME Eng.StatusInfeasible; m)
                        else go (v + 1, M.setVarDomain (v, d') m)
                      end
                  end
            in go (0, model) end

          (* Precomputed structural metadata shared by LNS, LB-Tree, FP, and Violation-LS *)
          val lpRows = extractLpRows view
          val varGraphAdj : int list vector =
            let
              val adj = Array.array (origNv, IntSet.empty)
              val () = Vector.app (fn spec =>
                let val vs = varsInConstraint (origCons, spec)
                in
                  if List.length vs <= 24 then
                    List.app (fn u =>
                      List.app (fn v =>
                        if u <> v then Array.update (adj, u, IntSet.add (Array.sub (adj, u), v))
                        else ()) vs) vs
                  else ()
                end) origCons
            in Vector.tabulate (origNv, fn v => IntSet.toList (Array.sub (adj, v))) end

          val intervalSpecs : (int * int list) vector =
            let
              val acc = ref ([] : (int * int list) list)
              val () = Vector.appi (fn (cid, spec) =>
                case #kind spec of
                  M.Interval _ => acc := (cid, varsInConstraint (origCons, spec)) :: !acc
                | _ => ()) origCons
            in Vector.fromList (List.rev (!acc)) end

          (* ================================================================ *)
          (* SUBSOLVER 1: Default LCG + LP-Cut Worker                         *)
          (* ================================================================ *)
          fun runDefaultLcgQuantum (roundIdx : int, qConf : int) : unit =
            if isDone () then ()
            else
              let
                val budC = Int.min (qConf, remConflicts ())
                val budB = Int.min (qConf * 10, remBranches ())
              in
                if budC <= 0 orelse budB <= 0 then ()
                else
                  let
                    val cutOpt = Option.map (fn bo => IntInf.- (bo, one)) (!bestInnerObjRef)
                    val hooks : Eng.extra_hooks = {
                      initialCutoff = cutOpt,
                      initialLowerBound = !globalLbRef,
                      learnedUnitBounds = currentLearnedBounds (),
                      extraHints = [],
                      lpGuidePrimal = !lpPrimalRef,
                      warmBasisIn = !warmBasisRef,
                      searchMode = Eng.StandardSearch,
                      maxWorkConflicts = SOME budC,
                      maxWorkBranches = SOME budB
                    }
                    val subOpts : Eng.engine_options = {
                      useLp = #useLp engOpts,
                      useCuts = #useCuts engOpts,
                      maxCutRounds = if roundIdx = 0 then #maxCutRounds engOpts else Int.min (2, #maxCutRounds engOpts),
                      searchBranching = Eng.AutomaticSearch,
                      enumerateAllSolutions = false,
                      maxSolutions = NONE,
                      fillTightenedDomains = false,
                      randomSeed = Word64.+ (#randomSeed engOpts, Word64.fromInt (roundIdx * 97 + 1)),
                      limits = lim
                    }
                    val subCb = SOME (fn sol =>
                      (registerIncumbent sol;
                       if !stopRequestedRef then Eng.Stop else Eng.Continue))
                    val full = Eng.solveEngineWith subOpts hooks subCb model
                    val res = #result full
                    val () = addStats (#stats res)
                    val () =
                      case #lpPrimal full of
                        SOME xp => lpPrimalRef := SOME xp
                      | NONE => ()
                    val () =
                      case #warmBasisOut full of
                        SOME wb => warmBasisRef := SOME wb
                      | NONE => ()
                    val () = mergeUnitBounds (#unitBoundsOut full)
                    val () =
                      if Vector.length (#solution res) = origNv then registerIncumbent (#solution res) else ()
                    val () =
                      case #bestInnerBound res of
                        SOME lb => if not (isSome cutOpt) then updateLowerBound lb else ()
                      | NONE => ()
                  in
                    case #status res of
                      Eng.StatusOptimal =>
                        (if hasObj andalso isSome (!bestInnerObjRef) then
                           globalLbRef := !bestInnerObjRef
                         else ();
                         provenStatusRef := SOME Eng.StatusOptimal)
                    | Eng.StatusInfeasible =>
                        if isSome cutOpt andalso isSome (!bestSolRef) then
                          (globalLbRef := !bestInnerObjRef;
                           provenStatusRef := SOME Eng.StatusOptimal)
                        else if not (isSome cutOpt) then
                          provenStatusRef := SOME Eng.StatusInfeasible
                        else ()
                    | _ => ()
                  end
              end

          (* ================================================================ *)
          (* SUBSOLVER 2: Core-Guided MaxSAT / OLL Worker                     *)
          (* ================================================================ *)
          type oll_term = {
            id : int,
            weight : IntInf.int,
            varIdx : int,
            curBound : IntInf.int,
            isPos : bool,
            minVal : IntInf.int,
            maxVal : IntInf.int
          }

          val ollInitDone = ref false
          val ollDisabled = ref false
          val ollModelRef = ref model
          val ollTermsRef = ref ([] : oll_term list)
          val ollLbRef = ref zero
          val ollStratWRef = ref one
          val ollNextIdRef = ref 0

          fun initOll () : unit =
            if !ollInitDone then ()
            else
              let
                val () = ollInitDone := true
                val k = Vector.length objVarsVec
              in
                if not hasObj orelse k = 0 orelse k > 128 then ollDisabled := true
                else
                  let
                    val baseM = tightenedModel ()
                    val baseView = M.inspect baseM
                    val bVars = #variables baseView
                    fun build (i, acc, baseAcc, maxW) =
                      if i >= k then (List.rev acc, baseAcc, maxW)
                      else
                        let
                          val v = Vector.sub (objVarsVec, i)
                          val c = Vector.sub (objCoeffsVec, i)
                          val dom = #domain (Vector.sub (bVars, v))
                          val lo = boundFinite (FdDomain.min dom)
                          val hi = boundFinite (FdDomain.max dom)
                        in
                          if IntInf.> (c, zero) then
                            let
                              val term : oll_term = {
                                id = i, weight = c, varIdx = v,
                                curBound = lo, isPos = true, minVal = lo, maxVal = hi
                              }
                            in
                              build (i + 1,
                                     if IntInf.< (lo, hi) then term :: acc else acc,
                                     IntInf.+ (baseAcc, IntInf.* (c, lo)),
                                     IntInf.max (maxW, c))
                            end
                          else if IntInf.< (c, zero) then
                            let
                              val w = IntInf.~ c
                              val term : oll_term = {
                                id = i, weight = w, varIdx = v,
                                curBound = hi, isPos = false, minVal = lo, maxVal = hi
                              }
                            in
                              build (i + 1,
                                     if IntInf.< (lo, hi) then term :: acc else acc,
                                     IntInf.+ (baseAcc, IntInf.* (c, hi)),
                                     IntInf.max (maxW, w))
                            end
                          else build (i + 1, acc, baseAcc, maxW)
                        end
                    val (terms, baseObj, maxW) = build (0, [], zero, one)
                    val baseWithObjDom =
                      case #objective baseView of
                        M.IntObjective {vars = ovs, coeffs = ocs, domain = SOME d, ...} =>
                          #2 (M.addLinear {
                            vars = Vector.foldr (op ::) [] ovs,
                            coeffs = Vector.foldr (op ::) [] ocs,
                            domain = d
                          } baseM)
                      | _ => baseM
                  in
                    ollModelRef := M.clearObjective baseWithObjDom;
                    ollTermsRef := terms;
                    ollLbRef := baseObj;
                    ollStratWRef := maxW;
                    ollNextIdRef := k;
                    updateLowerBound baseObj;
                    if List.null terms then ollDisabled := true else ()
                  end
              end

          fun runCoreGuidedOllQuantum (qConf : int) : unit =
            if not (#enableCoreGuided pOpts) orelse not hasObj orelse isDone () then ()
            else
              let
                val () = initOll ()
              in
                if !ollDisabled then ()
                else
                  let
                    fun stepOll (iter : int) : unit =
                      if iter >= 4 orelse !ollDisabled orelse isDone () then ()
                      else
                        let
                          val budC = Int.min (Int.max (8, qConf div 2), remConflicts ())
                          val budB = Int.min (budC * 8, remBranches ())
                        in
                          if budC <= 0 orelse budB <= 0 then ()
                          else
                            let
                              val terms = !ollTermsRef
                              val activeTerms =
                                List.filter (fn t =>
                                  IntInf.>= (#weight t, !ollStratWRef)
                                  andalso (if #isPos t then IntInf.< (#curBound t, #maxVal t)
                                           else IntInf.> (#curBound t, #minVal t))) terms
                              val hasLowerWeights =
                                List.exists (fn t => IntInf.< (#weight t, !ollStratWRef)) terms
                            in
                              if List.null activeTerms then
                                if hasLowerWeights then
                                  let
                                    val nextW =
                                      List.foldl (fn (t, acc) =>
                                        if IntInf.< (#weight t, !ollStratWRef) then IntInf.max (acc, #weight t)
                                        else acc) one terms
                                  in ollStratWRef := nextW; stepOll iter end
                                else
                                  (updateLowerBound (!ollLbRef); ollDisabled := true)
                              else if M.numVars (!ollModelRef) + List.length activeTerms + 4 >= #maxVars lim
                                      orelse M.numConstraints (!ollModelRef) + List.length activeTerms + 4 >= #maxConstraints lim then
                                ollDisabled := true
                              else
                                let
                                  (* Attach assumption literals for activeTerms to a temporary query model *)
                                  val qMRef = ref (!ollModelRef)
                                  val assumpsRev = ref ([] : M.lit list)
                                  val litToTerm = ref (IntMap.empty : oll_term IntMap.map)
                                  val () = List.app (fn t =>
                                    let
                                      val v = #varIdx t
                                      val dom = M.varDomain (!qMRef, v)
                                    in
                                      if FdDomain.subset (dom, boolDom)
                                         andalso ((#isPos t andalso #curBound t = zero)
                                                  orelse (not (#isPos t) andalso #curBound t = one)) then
                                        let
                                          val al = if #isPos t then M.notLit v else v
                                        in
                                          if not (IntMap.member (!litToTerm, al)) then
                                            (assumpsRev := al :: !assumpsRev;
                                             litToTerm := IntMap.insert (!litToTerm, al, t))
                                          else ()
                                        end
                                      else
                                        let
                                          val (av, m1) = M.addBoolVar ("oll_a_" ^ Int.toString (#id t)) (!qMRef)
                                          val domB =
                                            if #isPos t then
                                              FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (#curBound t))
                                            else
                                              FdDomain.interval (FdDomain.Finite (#curBound t), FdDomain.PosInf)
                                          val (_, m2) = M.addConstraintWith {
                                            name = "", enforcementLiterals = [av],
                                            kind = M.Linear {
                                              vars = Vector.fromList [v],
                                              coeffs = Vector.fromList [one],
                                              domain = domB
                                            }
                                          } m1
                                        in
                                          qMRef := m2;
                                          assumpsRev := av :: !assumpsRev;
                                          litToTerm := IntMap.insert (!litToTerm, av, t)
                                        end
                                    end) activeTerms
                                  val qModel = M.setAssumptions (List.rev (!assumpsRev)) (!qMRef)
                                  val ollEngOpts : Eng.engine_options = {
                                    useLp = false,
                                    useCuts = false,
                                    maxCutRounds = 0,
                                    searchBranching = Eng.AutomaticSearch,
                                    enumerateAllSolutions = false,
                                    maxSolutions = NONE,
                                    fillTightenedDomains = false,
                                    randomSeed = Word64.+ (#randomSeed engOpts, Word64.fromInt (iter * 13 + 7)),
                                    limits = lim
                                  }
                                  val ollHooks : Eng.extra_hooks = {
                                    initialCutoff = NONE,
                                    initialLowerBound = NONE,
                                    learnedUnitBounds = [],
                                    extraHints = [],
                                    lpGuidePrimal = NONE,
                                    warmBasisIn = NONE,
                                    searchMode = Eng.CoreGuidedMode,
                                    maxWorkConflicts = SOME budC,
                                    maxWorkBranches = SOME budB
                                  }
                                  val full = Eng.solveEngineWith ollEngOpts ollHooks NONE qModel
                                  val res = #result full
                                  val () = addStats (#stats res)
                                in
                                  case #status res of
                                    Eng.StatusOptimal =>
                                      let
                                        val solFull = #solution res
                                        val () =
                                          if Vector.length solFull >= origNv then
                                            registerIncumbent (Vector.tabulate (origNv, fn i => Vector.sub (solFull, i)))
                                          else ()
                                      in
                                        if not hasLowerWeights then
                                          (updateLowerBound (!ollLbRef);
                                           provenStatusRef := SOME Eng.StatusOptimal)
                                        else
                                          let
                                            val nextW =
                                              List.foldl (fn (t, acc) =>
                                                if IntInf.< (#weight t, !ollStratWRef) then IntInf.max (acc, #weight t)
                                                else acc) one terms
                                          in ollStratWRef := nextW; stepOll (iter + 1) end
                                      end
                                  | Eng.StatusInfeasible =>
                                      let
                                        val coreLits = #sufficientAssumptions res
                                        val coreMap =
                                          Vector.foldl (fn (al, mp) =>
                                            case IntMap.find (!litToTerm, al) of
                                              SOME t => IntMap.insert (mp, #id t, t)
                                            | NONE => mp) IntMap.empty coreLits
                                        val coreTerms = IntMap.values coreMap
                                      in
                                        case coreTerms of
                                          [] =>
                                            (* Empty core: hard constraints alone are UNSAT! *)
                                            (provenStatusRef := SOME Eng.StatusInfeasible;
                                             ollDisabled := true)
                                        | [t0] =>
                                            (* Unit core: tighten bound permanently and ratchet ollLb across any domain gap! *)
                                            let
                                              val w = #weight t0
                                              val newB =
                                                if #isPos t0 then IntInf.+ (#curBound t0, one)
                                                else IntInf.- (#curBound t0, one)
                                              val v = #varIdx t0
                                              val curDom = M.varDomain (!ollModelRef, v)
                                              val newDom =
                                                if #isPos t0 then FdDomain.removeBelow (curDom, newB)
                                                else FdDomain.removeAbove (curDom, newB)
                                            in
                                              if FdDomain.isEmpty newDom then
                                                (provenStatusRef := SOME Eng.StatusInfeasible; ollDisabled := true)
                                              else
                                                let
                                                  val lo' = boundFinite (FdDomain.min newDom)
                                                  val hi' = boundFinite (FdDomain.max newDom)
                                                  val deltaStep =
                                                    if #isPos t0 then IntInf.- (lo', #curBound t0)
                                                    else IntInf.- (#curBound t0, hi')
                                                  val () = ollLbRef := IntInf.+ (!ollLbRef, IntInf.* (w, deltaStep))
                                                  val () = updateLowerBound (!ollLbRef)
                                                  val () = ollModelRef := M.setVarDomain (v, newDom) (!ollModelRef)
                                                  val () =
                                                    if v < origNv then
                                                      mergeUnitBounds [(v, #isPos t0, if #isPos t0 then lo' else hi')]
                                                    else ()
                                                  val terms' =
                                                    List.mapPartial (fn t =>
                                                      if #id t <> #id t0 then SOME t
                                                      else
                                                        let val cb' = if #isPos t then lo' else hi'
                                                        in
                                                          if IntInf.< (lo', hi') then
                                                            SOME {id = #id t, weight = #weight t, varIdx = v,
                                                                  curBound = cb', isPos = #isPos t,
                                                                  minVal = lo', maxVal = hi'}
                                                          else NONE
                                                        end) (!ollTermsRef)
                                                in
                                                  ollTermsRef := terms';
                                                  stepOll (iter + 1)
                                                end
                                            end
                                        | tFirst :: tRest =>
                                            (* Multi-term core: OLL exact linear relaxation variable! *)
                                            let
                                              val minW =
                                                List.foldl (fn (t, m) => IntInf.min (m, #weight t)) (#weight tFirst) tRest
                                              val () = ollLbRef := IntInf.+ (!ollLbRef, minW)
                                              val () = updateLowerBound (!ollLbRef)
                                              val maxSlackSum =
                                                List.foldl (fn (t, acc) =>
                                                  let
                                                    val sl =
                                                      if #isPos t then IntInf.- (#maxVal t, #curBound t)
                                                      else IntInf.- (#curBound t, #minVal t)
                                                  in IntInf.+ (acc, IntInf.max (zero, sl)) end) zero coreTerms
                                              val coreIds =
                                                List.foldl (fn (t, s) => IntSet.add (s, #id t)) IntSet.empty coreTerms
                                              val reducedTerms =
                                                List.mapPartial (fn t =>
                                                  if not (IntSet.member (coreIds, #id t)) then SOME t
                                                  else
                                                    let val remW = IntInf.- (#weight t, minW)
                                                    in
                                                      if IntInf.> (remW, zero) then
                                                        SOME {id = #id t, weight = remW, varIdx = #varIdx t,
                                                              curBound = #curBound t, isPos = #isPos t,
                                                              minVal = #minVal t, maxVal = #maxVal t}
                                                      else NONE
                                                    end) (!ollTermsRef)
                                            in
                                              if IntInf.< (maxSlackSum, one) then
                                                (provenStatusRef := SOME Eng.StatusInfeasible; ollDisabled := true)
                                              else if M.numVars (!ollModelRef) + 2 >= #maxVars lim
                                                      orelse M.numConstraints (!ollModelRef) + 2 >= #maxConstraints lim then
                                                ollDisabled := true
                                              else
                                                let
                                                  val rMax = IntInf.- (maxSlackSum, one)
                                                  val rId = !ollNextIdRef
                                                  val () = ollNextIdRef := rId + 1
                                                  val (rVar, m1) =
                                                    M.addIntVar {name = "oll_r_" ^ Int.toString rId, min = zero, max = rMax} (!ollModelRef)
                                                  (* Post exact identity: sum s_t - r = 1 *)
                                                  fun buildEq ([], vsA, csA, rhsA) = (rVar :: vsA, negOne :: csA, rhsA)
                                                    | buildEq (t :: ts, vsA, csA, rhsA) =
                                                        if #isPos t then
                                                          buildEq (ts, #varIdx t :: vsA, one :: csA, IntInf.+ (rhsA, #curBound t))
                                                        else
                                                          buildEq (ts, #varIdx t :: vsA, negOne :: csA, IntInf.- (rhsA, #curBound t))
                                                  val (eqVs, eqCs, eqRhs) = buildEq (coreTerms, [], [], one)
                                                  val (_, m2) = M.addLinear {
                                                    vars = eqVs, coeffs = eqCs,
                                                    domain = FdDomain.singleton eqRhs
                                                  } m1
                                                  val () = ollModelRef := m2
                                                  val newTermOpt =
                                                    if IntInf.> (rMax, zero) then
                                                      SOME {id = rId, weight = minW, varIdx = rVar,
                                                            curBound = zero, isPos = true,
                                                            minVal = zero, maxVal = rMax}
                                                    else NONE
                                                  val terms' =
                                                    case newTermOpt of
                                                      NONE => reducedTerms
                                                    | SOME nt => nt :: reducedTerms
                                                in
                                                  ollTermsRef := terms';
                                                  stepOll (iter + 1)
                                                end
                                            end
                                      end
                                  | _ => () (* quantum budget hit; yield to next subsolver *)
                                end
                            end
                        end
                  in
                    stepOll 0
                  end
              end

          (* ================================================================ *)
          (* SUBSOLVER 3: Objective-LB Tree Search (Best-Bound + Pseudocosts) *)
          (* ================================================================ *)
          type lb_node = {
            lb : IntInf.int,
            varLb : IntInf.int vector,
            varUb : IntInf.int vector,
            warm : OptLp.warm_basis option
          }

          val lbTreeInitDone = ref false
          val lbTreeDisabled = ref false
          val lbOpenNodes = ref ([] : lb_node list)
          val lbFrontierComplete = ref true
          val pcUp = Array.array (origNv, 1.0)
          val pcDown = Array.array (origNv, 1.0)
          val pcCntUp = Array.array (origNv, 0)
          val pcCntDown = Array.array (origNv, 0)

          fun insertLbNode (nd : lb_node, xs : lb_node list) : lb_node list =
            case xs of
              [] => [nd]
            | y :: ys =>
                if IntInf.<= (#lb nd, #lb y) then nd :: xs
                else y :: insertLbNode (nd, ys)

          fun runObjLbTreeQuantum (qConf : int) : unit =
            if not (#enableLbTree pOpts) orelse not hasObj orelse not (#useLp engOpts)
               orelse Vector.length lpRows = 0 orelse origNv > 200 orelse isDone ()
               orelse !lbTreeDisabled then ()
            else
              let
                val () =
                  if not (!lbTreeInitDone) then
                    (lbTreeInitDone := true;
                     let
                       val rootLb = Vector.tabulate (origNv, fn v => Array.sub (learnedLb, v))
                       val rootUb = Vector.tabulate (origNv, fn v => Array.sub (learnedUb, v))
                       val trivLb =
                         let
                           val k = Vector.length objVarsVec
                           fun go (i, acc) =
                             if i >= k then acc
                             else
                               let
                                 val v = Vector.sub (objVarsVec, i)
                                 val c = Vector.sub (objCoeffsVec, i)
                                 val b = if IntInf.> (c, zero) then Vector.sub (rootLb, v) else Vector.sub (rootUb, v)
                               in go (i + 1, IntInf.+ (acc, IntInf.* (c, b))) end
                         in go (0, zero) end
                       val initB = Option.getOpt (!globalLbRef, trivLb)
                     in
                       lbOpenNodes := [{lb = initB, varLb = rootLb, varUb = rootUb, warm = !warmBasisRef}]
                     end)
                  else ()

                val bestDivePrimal = ref (NONE : RealVector.vector option)

                fun expandNode (stepsLeft : int) : unit =
                  if stepsLeft <= 0 orelse isDone () orelse !lpSolvesUsed >= #maxLpSolves lim then ()
                  else
                    case !lbOpenNodes of
                      [] =>
                        if !lbFrontierComplete then
                          (if isSome (!bestSolRef) then
                             (globalLbRef := !bestInnerObjRef;
                              provenStatusRef := SOME Eng.StatusOptimal)
                           else provenStatusRef := SOME Eng.StatusInfeasible)
                        else lbTreeDisabled := true
                    | nd :: rest =>
                        let
                          val () = lbOpenNodes := rest
                          (* Update global proven LB if frontier is complete! *)
                          val () = if !lbFrontierComplete then updateLowerBound (#lb nd) else ()
                          val prunedByBound =
                            case !bestInnerObjRef of
                              SOME bo => IntInf.<= (bo, #lb nd)
                            | NONE => false
                        in
                          if prunedByBound then
                            (if !lbFrontierComplete then
                               (globalLbRef := !bestInnerObjRef;
                                provenStatusRef := SOME Eng.StatusOptimal)
                             else expandNode (stepsLeft - 1))
                          else
                            let
                              val rootLb = Vector.tabulate (origNv, fn v => Array.sub (learnedLb, v))
                              val rootUb = Vector.tabulate (origNv, fn v => Array.sub (learnedUb, v))
                              val cutOpt = Option.map (fn bo => IntInf.- (bo, one)) (!bestInnerObjRef)
                              val lpRes =
                                CpLpCuts.solveAndSeparateWith {
                                  numVars = origNv,
                                  varLb = #varLb nd,
                                  varUb = #varUb nd,
                                  rootLb = rootLb,
                                  rootUb = rootUb,
                                  objCoeffs = objDenseCoeffs,
                                  hasObj = true,
                                  objCutoffOpt = cutOpt,
                                  rows = lpRows,
                                  cutContext = CpLpCuts.emptyCutContext,
                                  warmBasisIn = #warm nd,
                                  generateCuts = false,
                                  maxCutRounds = 0,
                                  limits = lim
                                }
                              val () = lpSolvesUsed := !lpSolvesUsed + #lpSolves lpRes
                              val () = statLpIters := IntInf.+ (!statLpIters, IntInf.fromInt (#lpIterations lpRes))
                            in
                              if not (#solved lpRes) then
                                (lbFrontierComplete := false; lbTreeDisabled := true)
                              else if #cutoffConflict lpRes then
                                expandNode (stepsLeft - 1)
                              else
                                case #primal lpRes of
                                  NONE =>
                                    (* LP did not return Optimal (infeasible or MaxIter/Stalled); mark frontier incomplete for soundness *)
                                    (lbFrontierComplete := false;
                                     expandNode (stepsLeft - 1))
                                | SOME xStar =>
                                    let
                                      val () = if not (isSome (!bestDivePrimal)) then bestDivePrimal := SOME xStar else ()
                                      val ndLb =
                                        case #provedObjLowerBound lpRes of
                                          NONE => #lb nd
                                        | SOME b => IntInf.max (#lb nd, b)
                                      val prunedNow =
                                        case !bestInnerObjRef of
                                          SOME bo => IntInf.<= (bo, ndLb)
                                        | NONE => false
                                    in
                                      if prunedNow then expandNode (stepsLeft - 1)
                                      else
                                        let
                                          (* Check integrality & full model feasibility *)
                                          val rounded =
                                            Vector.tabulate (origNv, fn j =>
                                              nearestInDom (#domain (Vector.sub (origVars, j)), RealVector.sub (xStar, j)))
                                          val allInt =
                                            let
                                              fun chk j =
                                                if j >= origNv then true
                                                else
                                                  Real.abs (RealVector.sub (xStar, j) - intInfToReal (Vector.sub (rounded, j))) <= 1.0e~6
                                                  andalso chk (j + 1)
                                            in chk 0 end
                                        in
                                          if allInt andalso C.checkSolution (model, rounded) = NONE then
                                            (registerIncumbent rounded;
                                             if IntInf.> (evalInnerObj rounded, ndLb) then
                                               lbFrontierComplete := false
                                             else ();
                                             expandNode (stepsLeft - 1))
                                          else
                                            (* Pick branching variable by pseudocost * fractionality *)
                                            let
                                              fun pickBest (j, bestOpt) =
                                                if j >= origNv then bestOpt
                                                else
                                                  let
                                                    val lo = Vector.sub (#varLb nd, j)
                                                    val hi = Vector.sub (#varUb nd, j)
                                                  in
                                                    if IntInf.>= (lo, hi) then pickBest (j + 1, bestOpt)
                                                    else
                                                      let
                                                        val xj = RealVector.sub (xStar, j)
                                                        val fl = Real.realFloor xj
                                                        val f = xj - fl
                                                        val frac = Real.min (f, 1.0 - f)
                                                        val score =
                                                          if frac > 1.0e~5 then
                                                            let
                                                              val pD = Array.sub (pcDown, j) * f
                                                              val pU = Array.sub (pcUp, j) * (1.0 - f)
                                                              val cW = 1.0 + Real.abs (intInfToReal (Vector.sub (objDenseCoeffs, j)))
                                                            in (Real.max (1.0e~4, pD) * Real.max (1.0e~4, pU) + 0.1 * frac) * cW end
                                                          else 1.0e~6
                                                      in
                                                        case bestOpt of
                                                          NONE => pickBest (j + 1, SOME (j, score, xj))
                                                        | SOME (_, bs, _) =>
                                                            if score > bs then pickBest (j + 1, SOME (j, score, xj))
                                                            else pickBest (j + 1, bestOpt)
                                                      end
                                                  end
                                            in
                                              case pickBest (0, NONE) of
                                                NONE =>
                                                  (lbFrontierComplete := false; expandNode (stepsLeft - 1))
                                              | SOME (bv, _, xj) =>
                                                  let
                                                    val lo = Vector.sub (#varLb nd, bv)
                                                    val hi = Vector.sub (#varUb nd, bv)
                                                    val mid = IntInf.div (IntInf.+ (lo, hi), two)
                                                    val splitVal =
                                                      let
                                                        val flOpt =
                                                          SOME (IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF xj))
                                                          handle Overflow => NONE | Domain => NONE
                                                      in
                                                        case flOpt of
                                                          SOME fl => if IntInf.>= (fl, lo) andalso IntInf.< (fl, hi) then fl else mid
                                                        | NONE => mid
                                                      end
                                                    val delta = Real.max (0.01, intInfToReal (IntInf.- (ndLb, #lb nd)))
                                                    val () =
                                                      let
                                                        val cU = Array.sub (pcCntUp, bv)
                                                        val cD = Array.sub (pcCntDown, bv)
                                                      in
                                                        Array.update (pcUp, bv, (Array.sub (pcUp, bv) * Real.fromInt cU + delta) / Real.fromInt (cU + 1));
                                                        Array.update (pcDown, bv, (Array.sub (pcDown, bv) * Real.fromInt cD + delta) / Real.fromInt (cD + 1));
                                                        Array.update (pcCntUp, bv, cU + 1);
                                                        Array.update (pcCntDown, bv, cD + 1)
                                                      end
                                                    val leftUb = Vector.tabulate (origNv, fn j => if j = bv then splitVal else Vector.sub (#varUb nd, j))
                                                    val rightLb = Vector.tabulate (origNv, fn j => if j = bv then IntInf.+ (splitVal, one) else Vector.sub (#varLb nd, j))
                                                    val leftNd : lb_node = {lb = ndLb, varLb = #varLb nd, varUb = leftUb, warm = #warmBasisOut lpRes}
                                                    val rightNd : lb_node = {lb = ndLb, varLb = rightLb, varUb = #varUb nd, warm = #warmBasisOut lpRes}
                                                    val q1 = insertLbNode (leftNd, !lbOpenNodes)
                                                    val q2 = insertLbNode (rightNd, q1)
                                                    val qTrim =
                                                      if List.length q2 > 64 then
                                                        (lbFrontierComplete := false; List.take (q2, 64))
                                                      else q2
                                                  in
                                                    lbOpenNodes := qTrim;
                                                    expandNode (stepsLeft - 1)
                                                  end
                                            end
                                        end
                                    end
                            end
                        end

                val () = expandNode 6
                val (doDive, gT') = Random.bool (!rngTree)
                val () = rngTree := gT'
              in
                (* Periodic LP-guided Objective-LB LCG dive for strong primal incumbents *)
                if doDive andalso isSome (!bestDivePrimal) andalso not (isDone ()) then
                  let
                    val budC = Int.min (Int.min (20, qConf), remConflicts ())
                    val budB = Int.min (budC * 8, remBranches ())
                  in
                    if budC > 0 andalso budB > 0 then
                      let
                        val cutOpt = Option.map (fn bo => IntInf.- (bo, one)) (!bestInnerObjRef)
                        val hooks : Eng.extra_hooks = {
                          initialCutoff = cutOpt,
                          initialLowerBound = !globalLbRef,
                          learnedUnitBounds = currentLearnedBounds (),
                          extraHints = [],
                          lpGuidePrimal = !bestDivePrimal,
                          warmBasisIn = NONE,
                          searchMode = Eng.ObjLbDive,
                          maxWorkConflicts = SOME budC,
                          maxWorkBranches = SOME budB
                        }
                        val (diveSeed, gT2) = Random.word64 (!rngTree)
                        val () = rngTree := gT2
                        val diveOpts : Eng.engine_options = {
                          useLp = false, useCuts = false, maxCutRounds = 0,
                          searchBranching = Eng.AutomaticSearch,
                          enumerateAllSolutions = false, maxSolutions = NONE,
                          fillTightenedDomains = false,
                          randomSeed = diveSeed,
                          limits = lim
                        }
                        val full = Eng.solveEngineWith diveOpts hooks NONE model
                        val res = #result full
                      in
                        addStats (#stats res);
                        if Vector.length (#solution res) = origNv then registerIncumbent (#solution res) else ()
                      end
                    else ()
                  end
                else ()
              end

          (* ================================================================ *)
          (* SUBSOLVER 4: Large Neighborhood Search (CpLns)                   *)
          (* ================================================================ *)
          val lnsStepRef = ref 0
          val lnsRelaxRateRef = ref 0.40

          fun runLnsQuantum (qConf : int) : unit =
            if not (#enableLns pOpts) orelse not hasObj orelse isDone () then ()
            else
              let
                val opIdx = !lnsStepRef mod 5
                val () = lnsStepRef := !lnsStepRef + 1
                val budC = Int.min (Int.min (32, qConf), remConflicts ())
                val budB = Int.min (budC * 8, remBranches ())
              in
                if budC <= 0 orelse budB <= 0 then ()
                else
                  let
                    (* Determine sub-model for chosen LNS neighborhood *)
                    val subModelOpt : M.t option =
                      case (opIdx, !bestSolRef, !lpPrimalRef) of
                        (3, _, SOME xStar) =>
                          (* RENS: restrict each var to [floor(xStar), ceil(xStar)] *)
                          let
                            val baseM = tightenedModel ()
                            fun restrict (v, m, ok) =
                              if not ok orelse v >= origNv then (m, ok)
                              else if v >= RealVector.length xStar then (m, ok)
                              else
                                let
                                  val xv = RealVector.sub (xStar, v)
                                  val d0 = M.varDomain (m, v)
                                in
                                  if not (Real.isFinite xv) orelse Real.abs xv > 1.0e15 then restrict (v + 1, m, ok)
                                  else
                                    let
                                      val fl = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF xv)
                                        handle Overflow => boundFinite (FdDomain.min d0) | Domain => boundFinite (FdDomain.min d0)
                                      val cl = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_POSINF xv)
                                        handle Overflow => boundFinite (FdDomain.max d0) | Domain => boundFinite (FdDomain.max d0)
                                      val d' = FdDomain.inter (d0, FdDomain.interval (FdDomain.Finite fl, FdDomain.Finite cl))
                                    in
                                      if FdDomain.isEmpty d' then restrict (v + 1, m, true)
                                      else restrict (v + 1, M.setVarDomain (v, d') m, true)
                                    end
                                end
                            val (mRens, ok) = restrict (0, baseM, true)
                          in if ok then SOME mRens else NONE end
                      | (_, NONE, _) => NONE
                      | (_, SOME incSol, lpOpt) =>
                          let
                            val relaxCnt = Int.max (2, Real.floor (!lnsRelaxRateRef * Real.fromInt origNv))
                            val freeArr = Array.array (origNv, false)

                            (* Build free variable mask according to neighborhood operator *)
                            val () =
                              if opIdx = 0 then
                                (* 0: Random variable fixation *)
                                let
                                  val rate = !lnsRelaxRateRef
                                  fun mark (v, g) =
                                    if v >= origNv then rngLns := g
                                    else
                                      let val (r, g') = Random.real g
                                      in
                                        if r < rate then Array.update (freeArr, v, true) else ();
                                        mark (v + 1, g')
                                      end
                                in mark (0, !rngLns) end
                              else if opIdx = 1 then
                                (* 1: Constraint-Graph BFS neighborhood *)
                                let
                                  val (seedV, g1) = Random.int (0, origNv - 1) (!rngLns)
                                  val () = rngLns := g1
                                  val () = Array.update (freeArr, seedV, true)
                                  val q = ref (Queue.enqueue (Queue.empty, seedV))
                                  val cnt = ref 1
                                  fun bfs () =
                                    if !cnt >= relaxCnt then ()
                                    else
                                      case Queue.dequeue (!q) of
                                        NONE => ()
                                      | SOME (u, q') =>
                                          (q := q';
                                           List.app (fn w =>
                                             if !cnt < relaxCnt andalso not (Array.sub (freeArr, w)) then
                                               (Array.update (freeArr, w, true);
                                                cnt := !cnt + 1;
                                                q := Queue.enqueue (!q, w))
                                             else ()) (Vector.sub (varGraphAdj, u));
                                           bfs ())
                                in bfs () end
                              else if opIdx = 2 then
                                (* 2: RINS (Relaxation Induced Neighborhood Search) *)
                                (case lpOpt of
                                   SOME xStar =>
                                     let
                                       val nCheck = Int.min (origNv, RealVector.length xStar)
                                       fun scan (v, nFree) =
                                         if v >= nCheck then nFree
                                         else
                                           let
                                             val xv = RealVector.sub (xStar, v)
                                             val iv = intInfToReal (Vector.sub (incSol, v))
                                           in
                                             if Real.abs (xv - iv) > 0.05 then
                                               (Array.update (freeArr, v, true); scan (v + 1, nFree + 1))
                                             else scan (v + 1, nFree)
                                           end
                                       val nf = scan (0, 0)
                                     in
                                       (* Ensure at least 2 free variables for progress *)
                                       if nf < 2 then
                                         let
                                           fun addMore (k, g) =
                                             if k <= 0 then rngLns := g
                                             else
                                               let val (v, g') = Random.int (0, origNv - 1) g
                                               in Array.update (freeArr, v, true); addMore (k - 1, g') end
                                         in addMore (Int.max (2, relaxCnt), !rngLns) end
                                       else ()
                                     end
                                 | NONE =>
                                     let
                                       fun mark (v, g) =
                                         if v >= origNv then rngLns := g
                                         else
                                           let val (r, g') = Random.real g
                                           in if r < !lnsRelaxRateRef then Array.update (freeArr, v, true) else ();
                                              mark (v + 1, g') end
                                     in mark (0, !rngLns) end)
                              else
                                (* 4: Scheduling LNS (time-window / random-interval relaxation) *)
                                let val nIv = Vector.length intervalSpecs
                                in
                                  if nIv >= 2 then
                                    let
                                      val (pickK, g1) = Random.int (0, nIv - 1) (!rngLns)
                                      val () = rngLns := g1
                                      val kRel = Int.max (2, nIv div 2)
                                      fun relIvs (j, g) =
                                        if j >= kRel then rngLns := g
                                        else
                                          let
                                            val idx = (pickK + j) mod nIv
                                            val (_, ivVars) = Vector.sub (intervalSpecs, idx)
                                          in
                                            List.app (fn v => Array.update (freeArr, v, true)) ivVars;
                                            relIvs (j + 1, g)
                                          end
                                      val () = relIvs (0, !rngLns)
                                      (* Also free objective variables so makespan can improve! *)
                                      val () = Vector.app (fn v => Array.update (freeArr, v, true)) objVarsVec
                                    in () end
                                  else
                                    (* Fallback to random fixation on non-scheduling models *)
                                    let
                                      fun mark (v, g) =
                                        if v >= origNv then rngLns := g
                                        else
                                          let val (r, g') = Random.real g
                                          in if r < !lnsRelaxRateRef then Array.update (freeArr, v, true) else ();
                                             mark (v + 1, g') end
                                    in mark (0, !rngLns) end
                                end

                            (* Ensure at least 1 variable is fixed and at least 1 is free *)
                            val nFree =
                              let fun cnt (v, a) = if v >= origNv then a else cnt (v + 1, if Array.sub (freeArr, v) then a + 1 else a)
                              in cnt (0, 0) end
                          in
                            if nFree = 0 orelse nFree >= origNv then NONE
                            else
                              let
                                val baseM = tightenedModel ()
                                fun fixVars (v, m) =
                                  if v >= origNv then m
                                  else if Array.sub (freeArr, v) then fixVars (v + 1, m)
                                  else M.setVarDomain (v, FdDomain.singleton (Vector.sub (incSol, v))) (fixVars (v + 1, m))
                              in SOME (fixVars (0, baseM)) end
                          end
                  in
                    case subModelOpt of
                      NONE => ()
                    | SOME subM =>
                        let
                          val prevBest = !bestInnerObjRef
                          val cutOpt = Option.map (fn bo => IntInf.- (bo, one)) prevBest
                          val hints =
                            case !bestSolRef of
                              NONE => []
                            | SOME s => List.tabulate (origNv, fn v => (v, Vector.sub (s, v)))
                          val hooks : Eng.extra_hooks = {
                            initialCutoff = cutOpt,
                            initialLowerBound = !globalLbRef,
                            learnedUnitBounds = [],
                            extraHints = hints,
                            lpGuidePrimal = !lpPrimalRef,
                            warmBasisIn = NONE,
                            searchMode = Eng.StandardSearch,
                            maxWorkConflicts = SOME budC,
                            maxWorkBranches = SOME budB
                          }
                          val (lnsSeed, gL2) = Random.word64 (!rngLns)
                          val () = rngLns := gL2
                          val lnsOpts : Eng.engine_options = {
                            useLp = false, useCuts = false, maxCutRounds = 0,
                            searchBranching = Eng.AutomaticSearch,
                            enumerateAllSolutions = false, maxSolutions = NONE,
                            fillTightenedDomains = false,
                            randomSeed = lnsSeed,
                            limits = lim
                          }
                          val full = Eng.solveEngineWith lnsOpts hooks NONE subM
                          val res = #result full
                          val () = addStats (#stats res)
                          val () =
                            if Vector.length (#solution res) = origNv then registerIncumbent (#solution res) else ()
                          (* Adaptive relaxation rate *)
                          val () =
                            if #reachedQuantumLimit full then
                              lnsRelaxRateRef := Real.max (0.15, !lnsRelaxRateRef * 0.85)
                            else if !bestInnerObjRef = prevBest then
                              lnsRelaxRateRef := Real.min (0.75, !lnsRelaxRateRef * 1.15)
                            else ()
                        in () end
                  end
              end

          (* ================================================================ *)
          (* SUBSOLVER 5a: Feasibility Pump (LP L1 Projection + Rounding)     *)
          (* ================================================================ *)
          fun runFeasibilityPumpQuantum () : unit =
            if not (#enableFeasibilityPump pOpts) orelse not (#useLp engOpts)
               orelse Vector.length lpRows = 0 orelse origNv > 160 orelse isDone ()
               orelse !lpSolvesUsed >= #maxLpSolves lim then ()
            else
              let
                val curLb = Vector.tabulate (origNv, fn v => Array.sub (learnedLb, v))
                val curUb = Vector.tabulate (origNv, fn v => Array.sub (learnedUb, v))
                (* Obtain starting LP point if not yet cached *)
                val startXOpt =
                  case !lpPrimalRef of
                    SOME xp => SOME xp
                  | NONE =>
                      let
                        val lpRes =
                          CpLpCuts.solveAndSeparateWith {
                            numVars = origNv,
                            varLb = curLb, varUb = curUb,
                            rootLb = curLb, rootUb = curUb,
                            objCoeffs = objDenseCoeffs,
                            hasObj = hasObj,
                            objCutoffOpt = NONE,
                            rows = lpRows,
                            cutContext = CpLpCuts.emptyCutContext,
                            warmBasisIn = !warmBasisRef,
                            generateCuts = false, maxCutRounds = 0,
                            limits = lim
                          }
                        val () = lpSolvesUsed := !lpSolvesUsed + #lpSolves lpRes
                        val () = statLpIters := IntInf.+ (!statLpIters, IntInf.fromInt (#lpIterations lpRes))
                        val () =
                          case #provedObjLowerBound lpRes of
                            SOME lb => updateLowerBound lb
                          | NONE => ()
                        val () =
                          case #warmBasisOut lpRes of
                            SOME wb => warmBasisRef := SOME wb
                          | NONE => ()
                        val () =
                          case #primal lpRes of
                            SOME xp => lpPrimalRef := SOME xp
                          | NONE => ()
                      in #primal lpRes end
              in
                case startXOpt of
                  NONE => ()
                | SOME x0 =>
                    let
                      val visited = ref StringSet.empty
                      fun fpStep (iter : int, xCont : RealVector.vector) : unit =
                        if iter >= 8 orelse isDone () orelse !lpSolvesUsed >= #maxLpSolves lim then ()
                        else
                          let
                            val xInt0 =
                              Vector.tabulate (origNv, fn v =>
                                nearestInDom (#domain (Vector.sub (origVars, v)),
                                  if v < RealVector.length xCont then RealVector.sub (xCont, v) else 0.0))
                          in
                            case C.checkSolution (model, xInt0) of
                              NONE => registerIncumbent xInt0
                            | SOME _ =>
                                let
                                  val key0 = solKey xInt0
                                  val xInt =
                                    if not (StringSet.member (!visited, key0)) then
                                      (visited := StringSet.add (!visited, key0); xInt0)
                                    else
                                      (* Deterministic perturbation on cycle *)
                                      let
                                        val arr = Array.tabulate (origNv, fn v => Vector.sub (xInt0, v))
                                        val nFlip = Int.max (1, origNv div 6)
                                        fun flips (k, g) =
                                          if k <= 0 then rngFp := g
                                          else
                                            let
                                              val (v, g1) = Random.int (0, origNv - 1) g
                                              val (nv, g2) = randomInDom (#domain (Vector.sub (origVars, v)), g1)
                                            in
                                              Array.update (arr, v, nv);
                                              flips (k - 1, g2)
                                            end
                                        val () = flips (nFlip, !rngFp)
                                      in Array.vector arr end
                                in
                                  case C.checkSolution (model, xInt) of
                                    NONE => registerIncumbent xInt
                                  | SOME _ =>
                                      (* L1 projection objective: pull bound-touching vars toward xInt *)
                                      let
                                        val projObj =
                                          Vector.tabulate (origNv, fn v =>
                                            let
                                              val xv = Vector.sub (xInt, v)
                                              val lo = Vector.sub (curLb, v)
                                              val hi = Vector.sub (curUb, v)
                                            in
                                              if xv = lo then one
                                              else if xv = hi then negOne
                                              else if v < RealVector.length xCont then
                                                if RealVector.sub (xCont, v) > intInfToReal xv then one else negOne
                                              else zero
                                            end)
                                        val lpRes =
                                          CpLpCuts.solveAndSeparateWith {
                                            numVars = origNv,
                                            varLb = curLb, varUb = curUb,
                                            rootLb = curLb, rootUb = curUb,
                                            objCoeffs = projObj,
                                            hasObj = false,
                                            objCutoffOpt = NONE,
                                            rows = lpRows,
                                            cutContext = CpLpCuts.emptyCutContext,
                                            warmBasisIn = !warmBasisRef,
                                            generateCuts = false, maxCutRounds = 0,
                                            limits = lim
                                          }
                                        val () = lpSolvesUsed := !lpSolvesUsed + #lpSolves lpRes
                                        val () = statLpIters := IntInf.+ (!statLpIters, IntInf.fromInt (#lpIterations lpRes))
                                      in
                                        case #primal lpRes of
                                          NONE => ()
                                        | SOME xNext => fpStep (iter + 1, xNext)
                                      end
                                end
                          end
                    in fpStep (0, x0) end
              end

          (* ================================================================ *)
          (* SUBSOLVER 5b: Violation Local Search (Tabu Repair & Polish)      *)
          (* ================================================================ *)
          val nCons = Vector.length origCons
          val conVarsVec = Vector.tabulate (nCons, fn ci => varsInConstraint (origCons, Vector.sub (origCons, ci)))

          fun runViolationLsQuantum (maxSteps : int) : unit =
            if not (#enableViolationLs pOpts) orelse isDone () orelse origNv > 200 orelse nCons > 400 then ()
            else
              let
                (* Initialize starting assignment *)
                val cur = Array.array (origNv, zero)
                val () =
                  case (!bestSolRef, !lpPrimalRef, #solutionHint view) of
                    (SOME bs, _, _) =>
                      let fun cp v = if v >= origNv then () else (Array.update (cur, v, Vector.sub (bs, v)); cp (v + 1))
                      in cp 0 end
                  | (NONE, SOME xp, _) =>
                      let fun cp v = if v >= origNv then () else (Array.update (cur, v, nearestInDom (#domain (Vector.sub (origVars, v)), if v < RealVector.length xp then RealVector.sub (xp, v) else 0.0)); cp (v + 1))
                      in cp 0 end
                  | (NONE, NONE, SOME {vars = hs, values = hvs}) =>
                      let
                        fun initR (v, g) =
                          if v >= origNv then rngLs := g
                          else
                            let val (nv, g') = randomInDom (#domain (Vector.sub (origVars, v)), g)
                            in Array.update (cur, v, nv); initR (v + 1, g') end
                        val () = initR (0, !rngLs)
                        val () = Vector.appi (fn (i, v) =>
                          if v >= 0 andalso v < origNv then
                            let val hv = Vector.sub (hvs, i)
                            in if FdDomain.member (#domain (Vector.sub (origVars, v)), hv) then Array.update (cur, v, hv) else () end
                          else ()) hs
                      in () end
                  | _ =>
                      let
                        fun initR (v, g) =
                          if v >= origNv then rngLs := g
                          else
                            let val (nv, g') = randomInDom (#domain (Vector.sub (origVars, v)), g)
                            in Array.update (cur, v, nv); initR (v + 1, g') end
                      in initR (0, !rngLs) end

                fun evalAll (sol : IntInf.int vector) : IntInf.int * int list =
                  let
                    fun go (ci, tot, bads) =
                      if ci >= nCons then (tot, bads)
                      else
                        let val p = constraintViolation (origCons, Vector.sub (origCons, ci), sol)
                        in
                          if IntInf.> (p, zero) then go (ci + 1, IntInf.+ (tot, p), ci :: bads)
                          else go (ci + 1, tot, bads)
                        end
                  in go (0, zero, []) end

                fun candValues (v : int, curV : IntInf.int) : IntInf.int list =
                  let
                    val dom = #domain (Vector.sub (origVars, v))
                    val lo = Array.sub (learnedLb, v)
                    val hi = Array.sub (learnedUb, v)
                    val dEff = FdDomain.inter (dom, FdDomain.interval (FdDomain.Finite lo, FdDomain.Finite hi))
                    val (r1, g1) = randomInDom (dEff, !rngLs)
                    val (r2, g2) = randomInDom (dEff, g1)
                    val () = rngLs := g2
                    val raw = [lo, hi, IntInf.- (curV, one), IntInf.+ (curV, one), r1, r2]
                    val valid =
                      List.filter (fn x => x <> curV andalso FdDomain.member (dEff, x)) raw
                  in ListSort.sortUnique IntInf.compare valid end

                val tabuUntil = Array.array (origNv, 0)
                val bestViolRef = ref (IntInf.fromInt 1000000000)

                fun lsStep (step : int) : unit =
                  if step >= maxSteps orelse isDone () then ()
                  else
                    let
                      val solVec = Array.vector cur
                      val (totV, badCons) = evalAll solVec
                    in
                      if totV = zero then
                        let
                          val () = registerIncumbent solVec
                        in
                          if not hasObj orelse isDone () then ()
                          else
                            (* Zero-violation objective polish: try single-variable improving moves *)
                            let
                              val curObj = evalInnerObj solVec
                              val nObjV = Vector.length objVarsVec
                              fun tryPolish i =
                                if i >= nObjV then false
                                else
                                  let
                                    val v = Vector.sub (objVarsVec, i)
                                    val oldV = Array.sub (cur, v)
                                    val cands = candValues (v, oldV)
                                    fun tryC [] = false
                                      | tryC (cv :: cvs) =
                                          (Array.update (cur, v, cv);
                                           let val s' = Array.vector cur
                                           in
                                             if IntInf.< (evalInnerObj s', curObj)
                                                andalso #1 (evalAll s') = zero then
                                               (registerIncumbent s'; true)
                                             else (Array.update (cur, v, oldV); tryC cvs)
                                           end)
                                  in if tryC cands then true else tryPolish (i + 1) end
                            in
                              if tryPolish 0 then lsStep (step + 1) else ()
                            end
                        end
                      else
                        let
                          val () = if IntInf.< (totV, !bestViolRef) then bestViolRef := totV else ()
                          val nBad = List.length badCons
                          val (pickIdx, g1) = Random.int (0, nBad - 1) (!rngLs)
                          val () = rngLs := g1
                          val badCi = List.nth (badCons, pickIdx)
                          val candVars = Vector.sub (conVarsVec, badCi)
                          val bestMove = ref (NONE : (int * IntInf.int * IntInf.int * IntInf.int) option)

                          val () = List.app (fn v =>
                            let
                              val oldV = Array.sub (cur, v)
                              val isTabu = Array.sub (tabuUntil, v) > step
                              val vals = candValues (v, oldV)
                            in
                              List.app (fn cv =>
                                (Array.update (cur, v, cv);
                                 let
                                   val s' = Array.vector cur
                                   val (nv, _) = evalAll s'
                                   val objV = if hasObj then evalInnerObj s' else zero
                                   val allowed = (not isTabu) orelse IntInf.< (nv, !bestViolRef)
                                 in
                                   if allowed then
                                     case !bestMove of
                                       NONE => bestMove := SOME (v, cv, nv, objV)
                                     | SOME (_, _, bv, bObj) =>
                                         if IntInf.< (nv, bv)
                                            orelse (nv = bv andalso IntInf.< (objV, bObj)) then
                                           bestMove := SOME (v, cv, nv, objV)
                                         else ()
                                   else ();
                                   Array.update (cur, v, oldV)
                                 end)) vals
                            end) candVars
                        in
                          case !bestMove of
                            NONE => ()
                          | SOME (v, cv, _, _) =>
                              (Array.update (cur, v, cv);
                               Array.update (tabuUntil, v, step + 3 + (step mod 5));
                               lsStep (step + 1))
                        end
                    end
              in
                lsStep 0
              end

          (* ================================================================ *)
          (* Deterministic Interleaved Round-Robin Portfolio Scheduler        *)
          (* ================================================================ *)
          val baseQ = #quantumConflicts pOpts
          val maxR = #maxRounds pOpts

          fun runRounds (r : int) : unit =
            if r >= maxR orelse isDone () then ()
            else
              let
                val qConf = baseQ * (r + 1)
              in
                (* Round 0 starts with quick Feasibility Pump + Default LCG + Core-Guided OLL + Violation-LS *)
                if r = 0 then
                  (runFeasibilityPumpQuantum ();
                   runDefaultLcgQuantum (0, qConf);
                   runCoreGuidedOllQuantum qConf;
                   if not (isSome (!bestSolRef)) then runViolationLsQuantum 80 else ())
                else
                  (runDefaultLcgQuantum (r, qConf);
                   runCoreGuidedOllQuantum qConf;
                   runObjLbTreeQuantum qConf;
                   runLnsQuantum qConf;
                   if r mod 2 = 1 then runViolationLsQuantum 60 else ());
                runRounds (r + 1)
              end

          val () = runRounds 0

          (* Final completion pass if budget remains and status still unresolved *)
          val () =
            if not (isDone ()) then
              runDefaultLcgQuantum (maxR, remConflicts ())
            else ()

          val finalStatus =
            case !provenStatusRef of
              SOME st => st
            | NONE =>
                if isSome (!bestSolRef) then Eng.StatusFeasible else Eng.StatusUnknown

          val () =
            case (finalStatus, !bestInnerObjRef) of
              (Eng.StatusOptimal, SOME bv) => globalLbRef := SOME bv
            | _ => ()

          val tightenedDoms =
            if #fillTightenedDomains engOpts then
              Vector.tabulate (origNv, fn v =>
                FdDomain.inter (#domain (Vector.sub (origVars, v)),
                                FdDomain.interval (FdDomain.Finite (Array.sub (learnedLb, v)),
                                                   FdDomain.Finite (Array.sub (learnedUb, v)))))
            else Vector.fromList []

          val infoStr =
            if finalStatus = Eng.StatusUnknown then
              if !statConflicts >= #maxConflicts lim then "maxConflicts limit reached"
              else if !statBranches >= #maxBranches lim then "maxBranches limit reached"
              else "portfolio round limit reached"
            else ""
        in
          {status = finalStatus,
           solution = Option.getOpt (!bestSolRef, Vector.fromList []),
           additionalSolutions = Vector.fromList (List.rev (!poolRevRef)),
           tightenedDomains = tightenedDoms,
           sufficientAssumptions = Vector.fromList [],
           bestInnerObj = !bestInnerObjRef,
           bestInnerBound = !globalLbRef,
           solutionInfo = infoStr,
           stats = {
             numIntegers = IntInf.fromInt origNv,
             numBooleans = !maxBooleans,
             numFixedBooleans = !maxFixedBooleans,
             numConflicts = IntInf.fromInt (!statConflicts),
             numBranches = IntInf.fromInt (!statBranches),
             numBinaryPropagations = !statBinProps,
             numIntegerPropagations = !statIntProps,
             numRestarts = !statRestarts,
             numLpIterations = !statLpIters,
             numCutsAdded = !statCutsAdded
           }}
        end
    end
end
