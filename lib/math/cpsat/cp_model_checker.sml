(* Independent validator and exact solution checker for `CpModel.t`.

   Implements: CP_MODEL_CHECKER *)
structure CpModelChecker :> CP_MODEL_CHECKER =
struct
  structure M = CpModel

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val boolDom : FdDomain.t = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)

  fun intInfToReal (n : IntInf.int) : real =
    Rational.toReal (Rational.fromIntInf n)

  fun firstSome (xs : 'a list, f : 'a -> string option) : string option =
    case xs of
      [] => NONE
    | x :: rest =>
        (case f x of
           SOME e => SOME e
         | NONE => firstSome (rest, f))

  fun vecFirstSome (v : 'a vector, f : int * 'a -> string option) : string option =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then NONE
        else
          case f (i, Vector.sub (v, i)) of
            SOME e => SOME e
          | NONE => go (i + 1)
    in
      go 0
    end

  fun evalVarRef (r : M.var_id, sol : IntInf.int vector) : IntInf.int =
    if r >= 0 then Vector.sub (sol, r)
    else IntInf.~ (Vector.sub (sol, M.litVar r))

  fun evalLiteral (l : M.lit, sol : IntInf.int vector) : bool =
    if l >= 0 then Vector.sub (sol, l) = one
    else Vector.sub (sol, M.litVar l) = zero

  fun evalLinearExpr ({vars, coeffs, offset} : M.linear_expr, sol : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length vars
      fun go (i, acc) =
        if i >= n then acc
        else
          let
            val v = evalVarRef (Vector.sub (vars, i), sol)
            val c = Vector.sub (coeffs, i)
          in
            go (i + 1, IntInf.+ (acc, IntInf.* (c, v)))
          end
    in
      go (0, offset)
    end

  fun innerObjectiveValue (m : M.t, sol : IntInf.int vector) : IntInf.int option =
    case #objective (M.inspect m) of
      M.IntObjective {vars, coeffs, ...} =>
        SOME (evalLinearExpr ({vars = vars, coeffs = coeffs, offset = zero}, sol))
    | _ => NONE

  fun objectiveValue (m : M.t, sol : IntInf.int vector) : real =
    case #objective (M.inspect m) of
      M.NoObjective => 0.0
    | M.IntObjective {vars, coeffs, offset, scalingFactor, ...} =>
        let
          val inner = evalLinearExpr ({vars = vars, coeffs = coeffs, offset = zero}, sol)
          val sf = if Real.== (scalingFactor, 0.0) then 1.0 else scalingFactor
        in
          sf * (intInfToReal inner + offset)
        end
    | M.FloatObjective {vars, coeffs, offset, ...} =>
        let
          val n = Vector.length vars
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val v = intInfToReal (evalVarRef (Vector.sub (vars, i), sol))
                val c = Vector.sub (coeffs, i)
              in
                go (i + 1, acc + c * v)
              end
        in
          go (0, offset)
        end

  (* ---- Model Validation ---- *)

  fun boundFinite (b : FdDomain.bound) : IntInf.int =
    case b of
      FdDomain.Finite x => x
    | _ => zero

  fun exprCanonicalTerms (vars : M.int_var vector, e : M.linear_expr)
      : (int * IntInf.int) list * IntInf.int =
    let
      val n = Vector.length (#vars e)
      fun go (i, accMap, off) =
        if i >= n then (accMap, off)
        else
          let
            val r = Vector.sub (#vars e, i)
            val c0 = Vector.sub (#coeffs e, i)
          in
            if c0 = zero then go (i + 1, accMap, off)
            else
              let
                val v = M.litVar r
                val c = if r >= 0 then c0 else IntInf.~ c0
                val dom = #domain (Vector.sub (vars, v))
              in
                case FdDomain.isSingleton dom of
                  SOME k => go (i + 1, accMap, IntInf.+ (off, IntInf.* (c, k)))
                | NONE =>
                    let
                      val prev = Option.getOpt (IntMap.find (accMap, v), zero)
                      val next = IntInf.+ (prev, c)
                      val accMap' =
                        if next = zero then IntMap.remove (accMap, v)
                        else IntMap.insert (accMap, v, next)
                    in
                      go (i + 1, accMap', off)
                    end
              end
          end
      val (m, off) = go (0, IntMap.empty, #offset e)
    in
      (IntMap.toList m, off)
    end

  fun exprMinMax (vars : M.int_var vector, e : M.linear_expr) : IntInf.int * IntInf.int =
    let
      val (terms, off) = exprCanonicalTerms (vars, e)
      fun step ((v, c), (loAcc, hiAcc)) =
        let
          val dom = #domain (Vector.sub (vars, v))
          val dLo = boundFinite (FdDomain.min dom)
          val dHi = boundFinite (FdDomain.max dom)
        in
          if IntInf.> (c, zero) then
            (IntInf.+ (loAcc, IntInf.* (c, dLo)), IntInf.+ (hiAcc, IntInf.* (c, dHi)))
          else
            (IntInf.+ (loAcc, IntInf.* (c, dHi)), IntInf.+ (hiAcc, IntInf.* (c, dLo)))
        end
    in
      List.foldl step (off, off) terms
    end

  fun exprCanBeZero (vars : M.int_var vector, e : M.linear_expr) : bool =
    let
      val (terms, off) = exprCanonicalTerms (vars, e)
    in
      case terms of
        [] => off = zero
      | [(v, c)] =>
          let
            val negOff = IntInf.~ off
            val (q, r) = IntInf.quotRem (negOff, c)
          in
            r = zero andalso FdDomain.member (#domain (Vector.sub (vars, v)), q)
          end
      | _ =>
          let
            val (lo, hi) = exprMinMax (vars, e)
            val g = List.foldl (fn ((_, c), acc) => Rational.gcd (acc, IntInf.abs c)) zero terms
          in
            IntInf.<= (lo, zero) andalso IntInf.>= (hi, zero)
            andalso (g = zero orelse IntInf.rem (off, g) = zero)
          end
    end

  structure PairIntOrd =
  struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end
  structure PairIntSet = OrdSetFn (PairIntOrd)

  structure PairInfOrd =
  struct
    type ord_key = IntInf.int * IntInf.int
    fun compare ((a1, b1), (a2, b2)) =
      case IntInf.compare (a1, a2) of
        EQUAL => IntInf.compare (b1, b2)
      | ord => ord
  end
  structure PairInfMap = OrdMapFn (PairInfOrd)

  structure InfOrd =
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end
  structure InfSet = OrdSetFn (InfOrd)
  structure InfMap = OrdMapFn (InfOrd)

  fun validateModel (m : M.t) : string option =
    let
      val view = M.inspect m
      val vars = #variables view
      val cons = #constraints view
      val nv = Vector.length vars
      val nc = Vector.length cons

      fun checkVarIndex (ctx : string, v : int) : string option =
        if v < 0 orelse v >= nv then
          SOME (ctx ^ ": variable index " ^ Int.toString v ^ " out of [0, " ^ Int.toString nv ^ ")")
        else NONE

      fun checkVarRef (ctx : string, r : M.var_id) : string option =
        checkVarIndex (ctx, M.litVar r)

      fun checkBoolLit (ctx : string, l : M.lit) : string option =
        let
          val v = M.litVar l
        in
          if v < 0 orelse v >= nv then
            SOME (ctx ^ ": literal " ^ Int.toString l ^ " references out-of-range variable " ^ Int.toString v)
          else
            let val dom = #domain (Vector.sub (vars, v))
            in
              if FdDomain.subset (dom, boolDom) then NONE
              else SOME (ctx ^ ": literal variable " ^ Int.toString v ^ " does not have boolean domain [0, 1]")
            end
        end

      fun checkBoolLits (ctx : string, lits : M.lit vector) : string option =
        vecFirstSome (lits, fn (_, l) => checkBoolLit (ctx, l))

      fun checkLinearExpr (ctx : string, e : M.linear_expr) : string option =
        if Vector.length (#vars e) <> Vector.length (#coeffs e) then
          SOME (ctx ^ ": linear expression vars/coeffs length mismatch")
        else
          vecFirstSome (#vars e, fn (_, r) => checkVarRef (ctx, r))

      fun checkLinearExprs (ctx : string, es : M.linear_expr vector) : string option =
        vecFirstSome (es, fn (_, e) => checkLinearExpr (ctx, e))

      fun checkIntervalRef (ctx : string, ivId : M.interval_id) : string option =
        if ivId < 0 orelse ivId >= nc then
          SOME (ctx ^ ": interval constraint index " ^ Int.toString ivId ^ " out of range")
        else
          case #kind (Vector.sub (cons, ivId)) of
            M.Interval _ => NONE
          | _ => SOME (ctx ^ ": constraint index " ^ Int.toString ivId ^ " is not an Interval")

      (* 1. Validate all variables have non-empty bounded domains *)
      val varsErr =
        vecFirstSome (vars, fn (i, iv) =>
          let val d = #domain iv
          in
            if FdDomain.isEmpty d then
              SOME ("variable " ^ Int.toString i ^ " has empty domain")
            else if not (FdDomain.isBounded d) then
              SOME ("variable " ^ Int.toString i ^ " has unbounded domain")
            else NONE
          end)

      fun checkConstraint (ci : int, spec : M.constraint_spec) : string option =
        let
          val ctx = "constraint #" ^ Int.toString ci
          val enfErr = checkBoolLits (ctx ^ " enforcement", #enforcementLiterals spec)
        in
          case enfErr of
            SOME e => SOME e
          | NONE =>
              (case #kind spec of
                 M.BoolOr ls => checkBoolLits (ctx ^ " bool_or", ls)
               | M.BoolAnd ls => checkBoolLits (ctx ^ " bool_and", ls)
               | M.AtMostOne ls => checkBoolLits (ctx ^ " at_most_one", ls)
               | M.ExactlyOne ls => checkBoolLits (ctx ^ " exactly_one", ls)
               | M.BoolXor ls => checkBoolLits (ctx ^ " bool_xor", ls)
               | M.Linear {vars = vs, coeffs = cs, ...} =>
                   if Vector.length vs <> Vector.length cs then
                     SOME (ctx ^ " linear: vars/coeffs length mismatch")
                   else vecFirstSome (vs, fn (_, r) => checkVarRef (ctx ^ " linear", r))
               | M.IntProd {target, exprs} =>
                   (case checkLinearExpr (ctx ^ " int_prod target", target) of
                      SOME e => SOME e
                    | NONE => checkLinearExprs (ctx ^ " int_prod exprs", exprs))
               | M.IntDiv {target, exprs} =>
                   if Vector.length exprs <> 2 then
                     SOME (ctx ^ " int_div: expected exactly 2 operand expressions")
                   else
                     (case checkLinearExpr (ctx ^ " int_div target", target) of
                        SOME e => SOME e
                      | NONE =>
                          (case checkLinearExprs (ctx ^ " int_div exprs", exprs) of
                             SOME e => SOME e
                           | NONE =>
                               if exprCanBeZero (vars, Vector.sub (exprs, 1)) then
                                 SOME (ctx ^ " int_div: divisor domain can contain 0")
                               else NONE))
               | M.IntMod {target, exprs} =>
                   if Vector.length exprs <> 2 then
                     SOME (ctx ^ " int_mod: expected exactly 2 operand expressions")
                   else
                     (case checkLinearExpr (ctx ^ " int_mod target", target) of
                        SOME e => SOME e
                      | NONE =>
                          (case checkLinearExprs (ctx ^ " int_mod exprs", exprs) of
                             SOME e => SOME e
                           | NONE =>
                               let val (lo, _) = exprMinMax (vars, Vector.sub (exprs, 1))
                               in
                                 if IntInf.<= (lo, zero) then
                                   SOME (ctx ^ " int_mod: divisor domain must be strictly positive")
                                 else NONE
                               end))
               | M.LinMax {target, exprs} =>
                   if Vector.length exprs = 0 then
                     SOME (ctx ^ " lin_max: exprs must be non-empty")
                   else
                     (case checkLinearExpr (ctx ^ " lin_max target", target) of
                        SOME e => SOME e
                      | NONE => checkLinearExprs (ctx ^ " lin_max exprs", exprs))
               | M.AllDiff exprs => checkLinearExprs (ctx ^ " all_diff", exprs)
               | M.Element {index, target, exprs} =>
                   if Vector.length exprs = 0 then
                     SOME (ctx ^ " element: exprs must be non-empty")
                   else
                     (case checkLinearExpr (ctx ^ " element index", index) of
                        SOME e => SOME e
                      | NONE =>
                          (case checkLinearExpr (ctx ^ " element target", target) of
                             SOME e => SOME e
                           | NONE => checkLinearExprs (ctx ^ " element exprs", exprs)))
               | M.Interval {start, endExpr, size} =>
                   if Vector.length (#enforcementLiterals spec) > 1 then
                     SOME (ctx ^ " interval: at most one enforcement literal is allowed")
                   else
                     (case checkLinearExpr (ctx ^ " interval start", start) of
                        SOME e => SOME e
                      | NONE =>
                          (case checkLinearExpr (ctx ^ " interval end", endExpr) of
                             SOME e => SOME e
                           | NONE => checkLinearExpr (ctx ^ " interval size", size)))
               | M.NoOverlap ivs =>
                   vecFirstSome (ivs, fn (_, ivId) => checkIntervalRef (ctx ^ " no_overlap", ivId))
               | M.NoOverlap2D {xIntervals, yIntervals} =>
                   if Vector.length xIntervals <> Vector.length yIntervals then
                     SOME (ctx ^ " no_overlap_2d: xIntervals and yIntervals must have equal length")
                   else
                     (case vecFirstSome (xIntervals, fn (_, ivId) => checkIntervalRef (ctx ^ " no_overlap_2d x", ivId)) of
                        SOME e => SOME e
                      | NONE => vecFirstSome (yIntervals, fn (_, ivId) => checkIntervalRef (ctx ^ " no_overlap_2d y", ivId)))
               | M.Cumulative {capacity, intervals, demands} =>
                   if Vector.length intervals <> Vector.length demands then
                     SOME (ctx ^ " cumulative: intervals and demands must have equal length")
                   else
                     (case checkLinearExpr (ctx ^ " cumulative capacity", capacity) of
                        SOME e => SOME e
                      | NONE =>
                          (case vecFirstSome (intervals, fn (_, ivId) => checkIntervalRef (ctx ^ " cumulative", ivId)) of
                             SOME e => SOME e
                           | NONE =>
                               vecFirstSome (demands, fn (j, dem) =>
                                 case checkLinearExpr (ctx ^ " cumulative demand", dem) of
                                   SOME e => SOME e
                                 | NONE =>
                                     let val (lo, _) = exprMinMax (vars, dem)
                                     in
                                       if IntInf.< (lo, zero) then
                                         SOME (ctx ^ " cumulative: demand #" ^ Int.toString j ^ " may be negative")
                                       else NONE
                                     end)))
               | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
                   if IntInf.> (minLevel, zero) orelse IntInf.< (maxLevel, zero) then
                     SOME (ctx ^ " reservoir: minLevel must be <= 0 and maxLevel must be >= 0")
                   else if Vector.length timeExprs <> Vector.length levelChanges then
                     SOME (ctx ^ " reservoir: timeExprs and levelChanges length mismatch")
                   else if Vector.length activeLiterals <> 0
                           andalso Vector.length activeLiterals <> Vector.length timeExprs then
                     SOME (ctx ^ " reservoir: activeLiterals must be empty or match timeExprs length")
                   else
                     (case checkLinearExprs (ctx ^ " reservoir time", timeExprs) of
                        SOME e => SOME e
                      | NONE =>
                          (case checkLinearExprs (ctx ^ " reservoir delta", levelChanges) of
                             SOME e => SOME e
                           | NONE => checkBoolLits (ctx ^ " reservoir active", activeLiterals)))
               | M.Circuit {tails, heads, literals} =>
                   let val k = Vector.length tails
                   in
                     if Vector.length heads <> k orelse Vector.length literals <> k then
                       SOME (ctx ^ " circuit: tails, heads, and literals length mismatch")
                     else
                       (case checkBoolLits (ctx ^ " circuit", literals) of
                          SOME e => SOME e
                        | NONE =>
                            let
                              fun loop (i, selfSeen) =
                                if i >= k then NONE
                                else
                                  let
                                    val t = Vector.sub (tails, i)
                                    val h = Vector.sub (heads, i)
                                  in
                                    if t < 0 orelse h < 0 then
                                      SOME (ctx ^ " circuit: negative node index")
                                    else if t = h then
                                      if IntSet.member (selfSeen, t) then
                                        SOME (ctx ^ " circuit: duplicate self-loop on node " ^ Int.toString t)
                                      else loop (i + 1, IntSet.add (selfSeen, t))
                                    else loop (i + 1, selfSeen)
                                  end
                            in loop (0, IntSet.empty) end)
                   end
               | M.Routes {tails, heads, literals, dimensions} =>
                   let val k = Vector.length tails
                   in
                     if Vector.length heads <> k orelse Vector.length literals <> k then
                       SOME (ctx ^ " routes: tails, heads, and literals length mismatch")
                     else
                       (case checkBoolLits (ctx ^ " routes", literals) of
                          SOME e => SOME e
                        | NONE =>
                            let
                              fun scan (i, nodes, maxN, arcs) =
                                if i >= k then (NONE, nodes, maxN)
                                else
                                  let
                                    val t = Vector.sub (tails, i)
                                    val h = Vector.sub (heads, i)
                                  in
                                    if t < 0 orelse h < 0 then
                                      (SOME (ctx ^ " routes: negative node index"), nodes, maxN)
                                    else if t = 0 andalso h = 0 then
                                      (SOME (ctx ^ " routes: self-loop on depot node 0 is forbidden"), nodes, maxN)
                                    else if PairIntSet.member (arcs, (t, h)) then
                                      (SOME (ctx ^ " routes: duplicate arc"), nodes, maxN)
                                    else
                                      scan (i + 1,
                                            IntSet.add (IntSet.add (nodes, t), h),
                                            Int.max (maxN, Int.max (t, h)),
                                            PairIntSet.add (arcs, (t, h)))
                                  end
                              val (errOpt, nodes, maxN) = scan (0, IntSet.empty, 0, PairIntSet.empty)
                            in
                              case errOpt of
                                SOME e => SOME e
                              | NONE =>
                                  let val nNodes = IntSet.size nodes
                                  in
                                    if nNodes > 0 andalso maxN <> nNodes - 1 then
                                      SOME (ctx ^ " routes: all nodes in [0, numNodes) must have an incident arc")
                                    else
                                      vecFirstSome (dimensions, fn (_, dimExprs) =>
                                        if Vector.length dimExprs <> nNodes then
                                          SOME (ctx ^ " routes: dimension expression count must equal numNodes")
                                        else checkLinearExprs (ctx ^ " routes dimension", dimExprs))
                                  end
                            end)
                   end
               | M.Table {exprs, values, ...} =>
                   let
                     val arity = Vector.length exprs
                     val nVals = Vector.length values
                   in
                     if arity = 0 andalso nVals > 0 then
                       SOME (ctx ^ " table: non-empty values with zero expressions")
                     else if arity > 0 andalso nVals mod arity <> 0 then
                       SOME (ctx ^ " table: values length must be a multiple of exprs length")
                     else checkLinearExprs (ctx ^ " table", exprs)
                   end
               | M.Inverse {direct, inverse} =>
                   if Vector.length direct <> Vector.length inverse then
                     SOME (ctx ^ " inverse: direct and inverse length mismatch")
                   else
                     (case checkLinearExprs (ctx ^ " inverse direct", direct) of
                        SOME e => SOME e
                      | NONE => checkLinearExprs (ctx ^ " inverse inverse", inverse))
               | M.Automaton {transitionTail, transitionHead, transitionLabel, exprs, ...} =>
                   let val nt = Vector.length transitionTail
                   in
                     if Vector.length transitionHead <> nt orelse Vector.length transitionLabel <> nt then
                       SOME (ctx ^ " automaton: transition vector length mismatch")
                     else
                       (case checkLinearExprs (ctx ^ " automaton", exprs) of
                          SOME e => SOME e
                        | NONE =>
                            let
                              fun loop (i, seen) =
                                if i >= nt then NONE
                                else
                                  let
                                    val key = (Vector.sub (transitionTail, i), Vector.sub (transitionLabel, i))
                                    val hd = Vector.sub (transitionHead, i)
                                  in
                                    case PairInfMap.find (seen, key) of
                                      SOME _ => SOME (ctx ^ " automaton: duplicate or non-deterministic transition")
                                    | NONE => loop (i + 1, PairInfMap.insert (seen, key, hd))
                                  end
                            in loop (0, PairInfMap.empty) end)
                   end
               | M.Dummy _ => SOME (ctx ^ ": dummy constraint is not valid for solving"))
        end

      fun checkObjective () : string option =
        case #objective view of
          M.NoObjective => NONE
        | M.IntObjective {vars = vs, coeffs = cs, offset, scalingFactor, integerScalingFactor, ...} =>
            if Vector.length vs <> Vector.length cs then
              SOME "objective: vars/coeffs length mismatch"
            else if not (Real.isFinite offset) orelse not (Real.isFinite scalingFactor) then
              SOME "objective: offset and scalingFactor must be finite"
            else if IntInf.< (integerScalingFactor, zero) then
              SOME "objective: integerScalingFactor must be non-negative"
            else vecFirstSome (vs, fn (_, r) => checkVarRef ("objective", r))
        | M.FloatObjective {vars = vs, coeffs = cs, offset, ...} =>
            if Vector.length vs <> Vector.length cs then
              SOME "floating_point_objective: vars/coeffs length mismatch"
            else if not (Real.isFinite offset) then
              SOME "floating_point_objective: offset must be finite"
            else
              (case vecFirstSome (cs, fn (_, c) =>
                 if Real.isFinite c then NONE
                 else SOME "floating_point_objective: non-finite coefficient") of
                 SOME e => SOME e
               | NONE => vecFirstSome (vs, fn (_, r) => checkVarRef ("floating_point_objective", r)))

      fun checkStrategies () : string option =
        vecFirstSome (#searchStrategy view, fn (i, ds) =>
          let val ctx = "search_strategy #" ^ Int.toString i
          in
            if Vector.length (#variables ds) > 0 andalso Vector.length (#exprs ds) > 0 then
              SOME (ctx ^ ": cannot specify both variables and exprs")
            else
              case vecFirstSome (#variables ds, fn (_, r) => checkVarRef (ctx, r)) of
                SOME e => SOME e
              | NONE => checkLinearExprs (ctx, #exprs ds)
          end)

      fun checkHint () : string option =
        case #solutionHint view of
          NONE => NONE
        | SOME {vars = hs, values = vs} =>
            if Vector.length hs <> Vector.length vs then
              SOME "solution_hint: vars/values length mismatch"
            else
              let
                fun loop (i, seen) =
                  if i >= Vector.length hs then NONE
                  else
                    let val v = Vector.sub (hs, i)
                    in
                      if v < 0 orelse v >= nv then
                        SOME ("solution_hint: variable index " ^ Int.toString v ^ " out of range")
                      else if IntSet.member (seen, v) then
                        SOME ("solution_hint: duplicate variable index " ^ Int.toString v)
                      else loop (i + 1, IntSet.add (seen, v))
                    end
              in loop (0, IntSet.empty) end
    in
      case varsErr of
        SOME e => SOME e
      | NONE =>
          (case vecFirstSome (cons, checkConstraint) of
             SOME e => SOME e
           | NONE =>
               (case checkObjective () of
                  SOME e => SOME e
                | NONE =>
                    (case checkStrategies () of
                       SOME e => SOME e
                     | NONE =>
                         (case checkHint () of
                            SOME e => SOME e
                          | NONE => checkBoolLits ("assumptions", #assumptions view)))))
    end

  (* ---- Solution Verification ---- *)

  fun rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) : bool =
    let
      val ix =
        if x1 = X1 andalso x2 = X2 then false
        else if x1 = X1 then IntInf.< (x2, x1) andalso IntInf.< (x1, X2)
        else if x2 = X2 then IntInf.< (x1, x2) andalso IntInf.< (x2, X1)
        else IntInf.< (IntInf.max (x1, x2), IntInf.min (X1, X2))
      val iy =
        if y1 = Y1 andalso y2 = Y2 then false
        else if y1 = Y1 then IntInf.< (y2, y1) andalso IntInf.< (y1, Y2)
        else if y2 = Y2 then IntInf.< (y1, y2) andalso IntInf.< (y2, Y1)
        else IntInf.< (IntInf.max (y1, y2), IntInf.min (Y1, Y2))
    in
      ix andalso iy
    end

  fun checkSolution (m : M.t, sol : IntInf.int vector) : string option =
    let
      val view = M.inspect m
      val vars = #variables view
      val cons = #constraints view
      val nv = Vector.length vars
    in
      if Vector.length sol <> nv then
        SOME ("solution length " ^ Int.toString (Vector.length sol)
              ^ " does not match model variable count " ^ Int.toString nv)
      else
        let
          fun isEnforced (enfs : M.lit vector) : bool =
            let
              val n = Vector.length enfs
              fun go i =
                if i >= n then true
                else evalLiteral (Vector.sub (enfs, i), sol) andalso go (i + 1)
            in go 0 end

          (* 1. Check all variable domains *)
          val domErr =
            vecFirstSome (vars, fn (i, iv) =>
              let val x = Vector.sub (sol, i)
              in
                if FdDomain.member (#domain iv, x) then NONE
                else SOME ("variable #" ^ Int.toString i ^ " value " ^ IntInf.toString x
                           ^ " is outside domain " ^ FdDomain.toString (#domain iv))
              end)

          fun intervalValues (ivId : M.interval_id) : (IntInf.int * IntInf.int * IntInf.int) option =
            let val spec = Vector.sub (cons, ivId)
            in
              if not (isEnforced (#enforcementLiterals spec)) then NONE
              else
                case #kind spec of
                  M.Interval {start, endExpr, size} =>
                    SOME (evalLinearExpr (start, sol),
                          evalLinearExpr (size, sol),
                          evalLinearExpr (endExpr, sol))
                | _ => NONE
            end

          fun checkOneCon (ci : int, spec : M.constraint_spec) : string option =
            if not (isEnforced (#enforcementLiterals spec)) then NONE
            else
              let
                val ctx = "constraint #" ^ Int.toString ci
                fun countTrue (ls : M.lit vector) : int =
                  Vector.foldl (fn (l, acc) => if evalLiteral (l, sol) then acc + 1 else acc) 0 ls
              in
                case #kind spec of
                  M.BoolOr ls =>
                    if countTrue ls >= 1 then NONE
                    else SOME (ctx ^ " bool_or violated")
                | M.BoolAnd ls =>
                    if countTrue ls = Vector.length ls then NONE
                    else SOME (ctx ^ " bool_and violated")
                | M.AtMostOne ls =>
                    if countTrue ls <= 1 then NONE
                    else SOME (ctx ^ " at_most_one violated")
                | M.ExactlyOne ls =>
                    if countTrue ls = 1 then NONE
                    else SOME (ctx ^ " exactly_one violated")
                | M.BoolXor ls =>
                    if countTrue ls mod 2 = 1 then NONE
                    else SOME (ctx ^ " bool_xor violated")
                | M.Linear {vars = vs, coeffs = cs, domain} =>
                    let val s = evalLinearExpr ({vars = vs, coeffs = cs, offset = zero}, sol)
                    in
                      if FdDomain.member (domain, s) then NONE
                      else SOME (ctx ^ " linear sum " ^ IntInf.toString s
                                 ^ " not in " ^ FdDomain.toString domain)
                    end
                | M.IntProd {target, exprs} =>
                    let
                      val tgt = evalLinearExpr (target, sol)
                      val prod = Vector.foldl (fn (e, acc) => IntInf.* (acc, evalLinearExpr (e, sol))) one exprs
                    in
                      if tgt = prod then NONE
                      else SOME (ctx ^ " int_prod: expected " ^ IntInf.toString prod ^ ", got " ^ IntInf.toString tgt)
                    end
                | M.IntDiv {target, exprs} =>
                    let
                      val tgt = evalLinearExpr (target, sol)
                      val a = evalLinearExpr (Vector.sub (exprs, 0), sol)
                      val b = evalLinearExpr (Vector.sub (exprs, 1), sol)
                    in
                      if b = zero then SOME (ctx ^ " int_div: division by zero")
                      else if tgt = IntInf.quot (a, b) then NONE
                      else SOME (ctx ^ " int_div violated")
                    end
                | M.IntMod {target, exprs} =>
                    let
                      val tgt = evalLinearExpr (target, sol)
                      val a = evalLinearExpr (Vector.sub (exprs, 0), sol)
                      val b = evalLinearExpr (Vector.sub (exprs, 1), sol)
                    in
                      if IntInf.<= (b, zero) then SOME (ctx ^ " int_mod: non-positive divisor")
                      else if tgt = IntInf.rem (a, b) then NONE
                      else SOME (ctx ^ " int_mod violated")
                    end
                | M.LinMax {target, exprs} =>
                    let
                      val tgt = evalLinearExpr (target, sol)
                      val v0 = evalLinearExpr (Vector.sub (exprs, 0), sol)
                      val mx = Vector.foldl (fn (e, acc) => IntInf.max (acc, evalLinearExpr (e, sol))) v0 exprs
                    in
                      if tgt = mx then NONE
                      else SOME (ctx ^ " lin_max violated")
                    end
                | M.AllDiff exprs =>
                    let
                      val k = Vector.length exprs
                      fun loop (i, seen) =
                        if i >= k then NONE
                        else
                          let val v = evalLinearExpr (Vector.sub (exprs, i), sol)
                          in
                            if InfSet.member (seen, v) then
                              SOME (ctx ^ " all_diff duplicate value " ^ IntInf.toString v)
                            else loop (i + 1, InfSet.add (seen, v))
                          end
                    in loop (0, InfSet.empty) end
                | M.Element {index, target, exprs} =>
                    let
                      val idxInf = evalLinearExpr (index, sol)
                      val k = Vector.length exprs
                    in
                      if IntInf.< (idxInf, zero) orelse IntInf.>= (idxInf, IntInf.fromInt k) then
                        SOME (ctx ^ " element: index out of bounds")
                      else
                        let
                          val idx = IntInf.toInt idxInf
                          val lhs = evalLinearExpr (target, sol)
                          val rhs = evalLinearExpr (Vector.sub (exprs, idx), sol)
                        in
                          if lhs = rhs then NONE
                          else SOME (ctx ^ " element violated")
                        end
                    end
                | M.Interval {start, endExpr, size} =>
                    let
                      val s = evalLinearExpr (start, sol)
                      val d = evalLinearExpr (size, sol)
                      val e = evalLinearExpr (endExpr, sol)
                    in
                      if IntInf.< (d, zero) then SOME (ctx ^ " interval: negative size")
                      else if IntInf.+ (s, d) <> e then SOME (ctx ^ " interval: start + size <> end")
                      else NONE
                    end
                | M.NoOverlap ivs =>
                    let
                      val active =
                        Vector.foldl (fn (ivId, acc) =>
                          case intervalValues ivId of
                            NONE => acc
                          | SOME (s, d, _) => (s, d) :: acc) [] ivs
                      fun cmpPair ((s1, d1), (s2, d2)) =
                        case IntInf.compare (s1, s2) of
                          EQUAL => IntInf.compare (d1, d2)
                        | ord => ord
                      val sorted = ListSort.sort cmpPair active
                      fun scan [] = NONE
                        | scan [_] = NONE
                        | scan ((s1, d1) :: (rest as (s2, _) :: _)) =
                            if IntInf.< (s2, IntInf.+ (s1, d1)) then
                              SOME (ctx ^ " no_overlap violated")
                            else scan rest
                    in scan sorted end
                | M.NoOverlap2D {xIntervals, yIntervals} =>
                    let
                      val k = Vector.length xIntervals
                      fun collect (i, acc) =
                        if i >= k then Vector.fromList (List.rev acc)
                        else
                          case (intervalValues (Vector.sub (xIntervals, i)),
                                intervalValues (Vector.sub (yIntervals, i))) of
                            (SOME (sx, _, ex), SOME (sy, _, ey)) =>
                              collect (i + 1, (sx, ex, sy, ey) :: acc)
                          | _ => collect (i + 1, acc)
                      val rects = collect (0, [])
                      val nr = Vector.length rects
                      fun outer i =
                        if i >= nr then NONE
                        else
                          let
                            val (x1, X1, y1, Y1) = Vector.sub (rects, i)
                            fun inner j =
                              if j >= nr then outer (i + 1)
                              else
                                let val (x2, X2, y2, Y2) = Vector.sub (rects, j)
                                in
                                  if rectsOverlap (x1, X1, y1, Y1, x2, X2, y2, Y2) then
                                    SOME (ctx ^ " no_overlap_2d violated")
                                  else inner (j + 1)
                                end
                          in inner (i + 1) end
                    in outer 0 end
                | M.Cumulative {capacity, intervals, demands} =>
                    let val cap = evalLinearExpr (capacity, sol)
                    in
                      if IntInf.< (cap, zero) then SOME (ctx ^ " cumulative: negative capacity")
                      else
                        let
                          val k = Vector.length intervals
                          fun collect (i, acc) =
                            if i >= k then acc
                            else
                              case intervalValues (Vector.sub (intervals, i)) of
                                NONE => collect (i + 1, acc)
                              | SOME (s, d, _) =>
                                  let val dem = evalLinearExpr (Vector.sub (demands, i), sol)
                                  in
                                    if IntInf.< (dem, zero) then
                                      (s, IntInf.+ (cap, one)) :: acc
                                    else if d = zero orelse dem = zero then collect (i + 1, acc)
                                    else collect (i + 1, (s, dem) :: (IntInf.+ (s, d), IntInf.~ dem) :: acc)
                                  end
                          fun cmpEv ((t1, d1), (t2, d2)) =
                            case IntInf.compare (t1, t2) of
                              EQUAL => IntInf.compare (d1, d2)
                            | ord => ord
                          val evs = ListSort.sort cmpEv (collect (0, []))
                          fun sweep ([], _) = NONE
                            | sweep ((_, delta) :: rest, load) =
                                let val load' = IntInf.+ (load, delta)
                                in
                                  if IntInf.> (load', cap) then SOME (ctx ^ " cumulative capacity exceeded")
                                  else sweep (rest, load')
                                end
                        in sweep (evs, zero) end
                    end
                | M.Reservoir {minLevel, maxLevel, timeExprs, levelChanges, activeLiterals} =>
                    let
                      val k = Vector.length timeExprs
                      val hasAct = Vector.length activeLiterals > 0
                      fun collect (i, acc) =
                        if i >= k then acc
                        else if hasAct andalso not (evalLiteral (Vector.sub (activeLiterals, i), sol)) then
                          collect (i + 1, acc)
                        else
                          let
                            val t = evalLinearExpr (Vector.sub (timeExprs, i), sol)
                            val d = evalLinearExpr (Vector.sub (levelChanges, i), sol)
                            val prev = Option.getOpt (InfMap.find (acc, t), zero)
                          in
                            collect (i + 1, InfMap.insert (acc, t, IntInf.+ (prev, d)))
                          end
                      val deltas = InfMap.toList (collect (0, InfMap.empty))
                      fun walk ([], _) = NONE
                        | walk ((_, d) :: rest, lvl) =
                            let val lvl' = IntInf.+ (lvl, d)
                            in
                              if IntInf.< (lvl', minLevel) orelse IntInf.> (lvl', maxLevel) then
                                SOME (ctx ^ " reservoir level out of bounds")
                              else walk (rest, lvl')
                            end
                    in walk (deltas, zero) end
                | M.Circuit {tails, heads, literals} =>
                    let
                      val k = Vector.length tails
                      fun scan (i, nodes, nexts) =
                        if i >= k then (NONE, nodes, nexts)
                        else
                          let
                            val t = Vector.sub (tails, i)
                            val h = Vector.sub (heads, i)
                            val nodes' = IntSet.add (IntSet.add (nodes, t), h)
                          in
                            if not (evalLiteral (Vector.sub (literals, i), sol)) then
                              scan (i + 1, nodes', nexts)
                            else if IntMap.member (nexts, t) then
                              (SOME (ctx ^ " circuit: node has multiple outgoing arcs"), nodes', nexts)
                            else
                              scan (i + 1, nodes', IntMap.insert (nexts, t, h))
                          end
                      val (errOpt, nodes, nexts) = scan (0, IntSet.empty, IntMap.empty)
                    in
                      case errOpt of
                        SOME e => SOME e
                      | NONE =>
                          let
                            val nodeList = IntSet.toList nodes
                            fun countCycle ([], cycSz, startOpt) = (NONE, cycSz, startOpt)
                              | countCycle (u :: rest, cycSz, startOpt) =
                                  (case IntMap.find (nexts, u) of
                                     NONE => (SOME (ctx ^ " circuit: node has no outgoing arc"), cycSz, startOpt)
                                   | SOME v =>
                                       if v = u then countCycle (rest, cycSz, startOpt)
                                       else countCycle (rest, cycSz + 1, SOME u))
                            val (missErr, cycSz, startOpt) = countCycle (nodeList, 0, NONE)
                          in
                            case (missErr, startOpt) of
                              (SOME e, _) => SOME e
                            | (NONE, NONE) => NONE
                            | (NONE, SOME startNode) =>
                                let
                                  fun follow (cur, vis, cnt) =
                                    if IntSet.member (vis, cur) then
                                      if cur = startNode andalso cnt = cycSz then NONE
                                      else SOME (ctx ^ " circuit: disconnected cycles or rho shape")
                                    else
                                      case IntMap.find (nexts, cur) of
                                        NONE => SOME (ctx ^ " circuit: broken cycle")
                                      | SOME nxt => follow (nxt, IntSet.add (vis, cur), cnt + 1)
                                in follow (startNode, IntSet.empty, 0) end
                          end
                    end
                | M.Routes {tails, heads, literals, ...} =>
                    let
                      val k = Vector.length tails
                      val numNodes =
                        let
                          fun mx (i, acc) =
                            if i >= k then acc
                            else mx (i + 1, Int.max (acc, Int.max (1 + Vector.sub (tails, i), 1 + Vector.sub (heads, i))))
                        in mx (0, 0) end
                    in
                      if numNodes = 0 then NONE
                      else
                        let
                          val nextArr = Array.array (numNodes, ~1)
                          val hasIn = Array.array (numNodes, false)
                          val hasOut = Array.array (numNodes, false)
                          fun scan (i, usedArcs, selfArcs, depotNexts) =
                            if i >= k then (NONE, usedArcs, selfArcs, depotNexts)
                            else if not (evalLiteral (Vector.sub (literals, i), sol)) then
                              scan (i + 1, usedArcs, selfArcs, depotNexts)
                            else
                              let
                                val t = Vector.sub (tails, i)
                                val h = Vector.sub (heads, i)
                              in
                                if t <> 0 andalso Array.sub (hasOut, t) then
                                  (SOME (ctx ^ " routes: duplicate outgoing arc"), usedArcs, selfArcs, depotNexts)
                                else if h <> 0 andalso Array.sub (hasIn, h) then
                                  (SOME (ctx ^ " routes: duplicate incoming arc"), usedArcs, selfArcs, depotNexts)
                                else
                                  let
                                    val () = if t <> 0 then Array.update (hasOut, t, true) else ()
                                    val () = if h <> 0 then Array.update (hasIn, h, true) else ()
                                  in
                                    if t = h then
                                      if t = 0 then
                                        (SOME (ctx ^ " routes: self-loop on depot 0"), usedArcs, selfArcs, depotNexts)
                                      else scan (i + 1, usedArcs, selfArcs + 1, depotNexts)
                                    else if t = 0 then
                                      scan (i + 1, usedArcs + 1, selfArcs, h :: depotNexts)
                                    else
                                      (Array.update (nextArr, t, h);
                                       scan (i + 1, usedArcs + 1, selfArcs, depotNexts))
                                  end
                              end
                          val (errOpt, usedArcs, selfArcs, depotNexts) = scan (0, 0, 0, [])
                        in
                          case errOpt of
                            SOME e => SOME e
                          | NONE =>
                              let
                                fun traceRoute (cur, steps) =
                                  if steps > usedArcs + 1 then NONE
                                  else if cur = 0 then SOME steps
                                  else
                                    let val nxt = Array.sub (nextArr, cur)
                                    in if nxt < 0 then NONE else traceRoute (nxt, steps + 1) end
                                fun traceAll ([], acc) = SOME acc
                                  | traceAll (s :: rest, acc) =
                                      (case traceRoute (s, 1) of
                                         NONE => NONE
                                       | SOME c => traceAll (rest, acc + c))
                              in
                                case traceAll (depotNexts, 0) of
                                  NONE => SOME (ctx ^ " routes: open route or subtour")
                                | SOME cnt =>
                                    if cnt <> usedArcs then
                                      SOME (ctx ^ " routes: disconnected subtour")
                                    else if cnt - List.length depotNexts + 1 + selfArcs <> numNodes then
                                      SOME (ctx ^ " routes: uncovered node")
                                    else NONE
                              end
                        end
                    end
                | M.Table {exprs, values, negated} =>
                    let val arity = Vector.length exprs
                    in
                      if arity = 0 then NONE
                      else
                        let
                          val tuple = Vector.map (fn e => evalLinearExpr (e, sol)) exprs
                          val nVals = Vector.length values
                          fun matchRow base =
                            let
                              fun go j =
                                if j >= arity then true
                                else Vector.sub (tuple, j) = Vector.sub (values, base + j) andalso go (j + 1)
                            in go 0 end
                          fun search base =
                            if base >= nVals then false
                            else matchRow base orelse search (base + arity)
                          val found = search 0
                        in
                          if found <> negated then NONE
                          else SOME (ctx ^ " table violated")
                        end
                    end
                | M.Inverse {direct, inverse} =>
                    let
                      val k = Vector.length direct
                      fun loop i =
                        if i >= k then NONE
                        else
                          let val fi = evalLinearExpr (Vector.sub (direct, i), sol)
                          in
                            if IntInf.< (fi, zero) orelse IntInf.>= (fi, IntInf.fromInt k) then
                              SOME (ctx ^ " inverse: value out of range")
                            else if evalLinearExpr (Vector.sub (inverse, IntInf.toInt fi), sol) <> IntInf.fromInt i then
                              SOME (ctx ^ " inverse violated")
                            else loop (i + 1)
                          end
                    in loop 0 end
                | M.Automaton {startingState, finalStates, transitionTail, transitionHead, transitionLabel, exprs} =>
                    let
                      val nt = Vector.length transitionTail
                      fun buildMap (i, acc) =
                        if i >= nt then acc
                        else
                          buildMap (i + 1,
                            PairInfMap.insert (acc,
                              (Vector.sub (transitionTail, i), Vector.sub (transitionLabel, i)),
                              Vector.sub (transitionHead, i)))
                      val tMap = buildMap (0, PairInfMap.empty)
                      val nSteps = Vector.length exprs
                      fun step (i, st) =
                        if i >= nSteps then
                          if Vector.exists (fn fs => fs = st) finalStates then NONE
                          else SOME (ctx ^ " automaton: ended in non-accepting state")
                        else
                          let val lbl = evalLinearExpr (Vector.sub (exprs, i), sol)
                          in
                            case PairInfMap.find (tMap, (st, lbl)) of
                              NONE => SOME (ctx ^ " automaton: missing transition")
                            | SOME nxt => step (i + 1, nxt)
                          end
                    in step (0, startingState) end
                | M.Dummy _ => SOME (ctx ^ ": dummy constraint")
              end

          fun checkObjDomain () : string option =
            case #objective view of
              M.IntObjective {vars = vs, coeffs = cs, domain = SOME d, ...} =>
                let val inner = evalLinearExpr ({vars = vs, coeffs = cs, offset = zero}, sol)
                in
                  if FdDomain.member (d, inner) then NONE
                  else SOME ("objective inner value " ^ IntInf.toString inner ^ " not in objective domain")
                end
            | _ => NONE

          fun checkAssumps () : string option =
            vecFirstSome (#assumptions view, fn (i, l) =>
              if evalLiteral (l, sol) then NONE
              else SOME ("assumption #" ^ Int.toString i ^ " (lit " ^ Int.toString l ^ ") is false"))
        in
          case domErr of
            SOME e => SOME e
          | NONE =>
              (case vecFirstSome (cons, checkOneCon) of
                 SOME e => SOME e
               | NONE =>
                   (case checkObjDomain () of
                      SOME e => SOME e
                    | NONE => checkAssumps ()))
        end
    end
end
