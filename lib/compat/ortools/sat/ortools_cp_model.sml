(* Shallow vendor-isolated Google OR-Tools v10.0 `CpModelBuilder` facade.

   Implements: ORTOOLS_CP_MODEL *)
structure OrToolsCpModel :> ORTOOLS_CP_MODEL =
struct
  structure M = CpModel
  structure E = CpSatError

  type int_var = M.var_id
  type bool_var = M.lit
  type interval_var = M.interval_id
  type constraint_ref = int
  type linear_expr = M.linear_expr

  type t = {
    base : M.t,
    extraEnf : M.lit list IntMap.map,
    hints : IntInf.int IntMap.map,
    assumpsRev : M.lit list
  }

  val constExpr = M.constExpr
  val varExpr = M.varExpr
  val termExpr = M.termExpr
  val affineExpr = M.affineExpr
  val linearExpr = M.linearExpr
  val addExpr = M.addExpr
  val negExpr = M.negExpr
  val scaleExpr = M.scaleExpr
  val notBool = M.notLit

  fun withBase (b : M.t, m : t) : t = {
    base = b,
    extraEnf = #extraEnf m,
    hints = #hints m,
    assumpsRev = #assumpsRev m
  }

  fun newModel () : t = {
    base = M.empty (),
    extraEnf = IntMap.empty,
    hints = IntMap.empty,
    assumpsRev = []
  }

  fun withName (name : string, m : t) : t =
    withBase (M.withName (name, #base m), m)

  fun newIntVar ({name, lb, ub} : {name : string, lb : IntInf.int, ub : IntInf.int}) (m : t) : int_var * t =
    let val (v, b') = M.addIntVar {name = name, min = lb, max = ub} (#base m)
    in (v, withBase (b', m)) end

  fun newIntVarFromDomain ({name, domain} : {name : string, domain : FdDomain.t}) (m : t) : int_var * t =
    let val (v, b') = M.addVar {name = name, domain = domain} (#base m)
    in (v, withBase (b', m)) end

  fun newBoolVar (name : string) (m : t) : bool_var * t =
    let val (v, b') = M.addBoolVar name (#base m)
    in (v, withBase (b', m)) end

  fun newConstant (c : IntInf.int) (m : t) : int_var * t =
    let val (v, b') = M.addConstant c (#base m)
    in (v, withBase (b', m)) end

  fun newIntervalVar ({name, start, size, endExpr} : {
        name : string, start : linear_expr, size : linear_expr, endExpr : linear_expr
      }) (m : t) : interval_var * t =
    let
      val (iv, b') = M.addInterval {
        name = name,
        enforcementLiterals = [],
        start = start,
        size = size,
        endExpr = endExpr
      } (#base m)
    in (iv, withBase (b', m)) end

  fun newOptionalIntervalVar ({name, start, size, endExpr, isPresent} : {
        name : string, start : linear_expr, size : linear_expr, endExpr : linear_expr, isPresent : bool_var
      }) (m : t) : interval_var * t =
    let
      val (iv, b') = M.addInterval {
        name = name,
        enforcementLiterals = [isPresent],
        start = start,
        size = size,
        endExpr = endExpr
      } (#base m)
    in (iv, withBase (b', m)) end

  fun addConKind (k : M.constraint_kind) (m : t) : constraint_ref * t =
    let
      val (cid, b') = M.addConstraintWith {name = "", enforcementLiterals = [], kind = k} (#base m)
    in (cid, withBase (b', m)) end

  fun addLinearConstraint ({expr, lb, ub} : {expr : linear_expr, lb : IntInf.int, ub : IntInf.int}) (m : t)
      : constraint_ref * t =
    let
      val dom = FdDomain.interval (FdDomain.Finite lb, FdDomain.Finite ub)
      val (cid, b') = M.addLinearExpr (expr, dom) (#base m)
    in (cid, withBase (b', m)) end

  fun addLinearConstraintInDomain ({expr, domain} : {expr : linear_expr, domain : FdDomain.t}) (m : t)
      : constraint_ref * t =
    let val (cid, b') = M.addLinearExpr (expr, domain) (#base m)
    in (cid, withBase (b', m)) end

  fun addBoolOr (lits : bool_var list) (m : t) : constraint_ref * t =
    addConKind (M.BoolOr (Vector.fromList lits)) m

  fun addBoolAnd (lits : bool_var list) (m : t) : constraint_ref * t =
    addConKind (M.BoolAnd (Vector.fromList lits)) m

  fun addAtMostOne (lits : bool_var list) (m : t) : constraint_ref * t =
    addConKind (M.AtMostOne (Vector.fromList lits)) m

  fun addExactlyOne (lits : bool_var list) (m : t) : constraint_ref * t =
    addConKind (M.ExactlyOne (Vector.fromList lits)) m

  fun addBoolXor (lits : bool_var list) (m : t) : constraint_ref * t =
    addConKind (M.BoolXor (Vector.fromList lits)) m

  fun addAllDifferent (exprs : linear_expr list) (m : t) : constraint_ref * t =
    addConKind (M.AllDiff (Vector.fromList exprs)) m

  fun addElement ({index, exprs, target} : {index : linear_expr, exprs : linear_expr list, target : linear_expr})
                 (m : t) : constraint_ref * t =
    addConKind (M.Element {index = index, target = target, exprs = Vector.fromList exprs}) m

  fun flattenTable (arity : int, tuples : IntInf.int list list) : IntInf.int vector =
    let
      fun check [] = ()
        | check (row :: rest) =
            if List.length row <> arity then
              E.fail (E.InvalidConstraint,
                "table tuple length " ^ Int.toString (List.length row)
                ^ " does not match expression count " ^ Int.toString arity)
            else check rest
      val () = check tuples
    in
      Vector.fromList (List.concat tuples)
    end

  fun addAllowedAssignments ({exprs, tuples} : {exprs : linear_expr list, tuples : IntInf.int list list}) (m : t)
      : constraint_ref * t =
    let
      val arity = List.length exprs
      val flat = flattenTable (arity, tuples)
    in
      addConKind (M.Table {exprs = Vector.fromList exprs, values = flat, negated = false}) m
    end

  fun addForbiddenAssignments ({exprs, tuples} : {exprs : linear_expr list, tuples : IntInf.int list list}) (m : t)
      : constraint_ref * t =
    let
      val arity = List.length exprs
      val flat = flattenTable (arity, tuples)
    in
      addConKind (M.Table {exprs = Vector.fromList exprs, values = flat, negated = true}) m
    end

  fun addAutomaton ({exprs, startingState, finalStates, transitions} : {
        exprs : linear_expr list,
        startingState : IntInf.int,
        finalStates : IntInf.int list,
        transitions : (IntInf.int * IntInf.int * IntInf.int) list
      }) (m : t) : constraint_ref * t =
    addConKind (M.Automaton {
      startingState = startingState,
      finalStates = Vector.fromList finalStates,
      transitionTail = Vector.fromList (List.map #1 transitions),
      transitionLabel = Vector.fromList (List.map #2 transitions),
      transitionHead = Vector.fromList (List.map #3 transitions),
      exprs = Vector.fromList exprs
    }) m

  fun addInverse ({direct, inverse} : {direct : linear_expr list, inverse : linear_expr list}) (m : t)
      : constraint_ref * t =
    addConKind (M.Inverse {
      direct = Vector.fromList direct,
      inverse = Vector.fromList inverse
    }) m

  fun addCircuit (arcs : (int * int * bool_var) list) (m : t) : constraint_ref * t =
    addConKind (M.Circuit {
      tails = Vector.fromList (List.map #1 arcs),
      heads = Vector.fromList (List.map #2 arcs),
      literals = Vector.fromList (List.map #3 arcs)
    }) m

  fun addMultipleCircuit ({arcs, dimensions} : {
        arcs : (int * int * bool_var) list,
        dimensions : linear_expr list list
      }) (m : t) : constraint_ref * t =
    addConKind (M.Routes {
      tails = Vector.fromList (List.map #1 arcs),
      heads = Vector.fromList (List.map #2 arcs),
      literals = Vector.fromList (List.map #3 arcs),
      dimensions = Vector.fromList (List.map Vector.fromList dimensions)
    }) m

  fun addNoOverlap (intervals : interval_var list) (m : t) : constraint_ref * t =
    addConKind (M.NoOverlap (Vector.fromList intervals)) m

  fun addNoOverlap2D (rects : (interval_var * interval_var) list) (m : t) : constraint_ref * t =
    addConKind (M.NoOverlap2D {
      xIntervals = Vector.fromList (List.map #1 rects),
      yIntervals = Vector.fromList (List.map #2 rects)
    }) m

  fun addCumulative ({intervals, demands, capacity} : {
        intervals : interval_var list, demands : linear_expr list, capacity : linear_expr
      }) (m : t) : constraint_ref * t =
    addConKind (M.Cumulative {
      capacity = capacity,
      intervals = Vector.fromList intervals,
      demands = Vector.fromList demands
    }) m

  fun addReservoirConstraint ({times, levelChanges, activeLiterals, minLevel, maxLevel} : {
        times : linear_expr list,
        levelChanges : linear_expr list,
        activeLiterals : bool_var list,
        minLevel : IntInf.int,
        maxLevel : IntInf.int
      }) (m : t) : constraint_ref * t =
    addConKind (M.Reservoir {
      minLevel = minLevel,
      maxLevel = maxLevel,
      timeExprs = Vector.fromList times,
      levelChanges = Vector.fromList levelChanges,
      activeLiterals = Vector.fromList activeLiterals
    }) m

  fun addMultiplicationEquality ({target, exprs} : {target : linear_expr, exprs : linear_expr list}) (m : t)
      : constraint_ref * t =
    addConKind (M.IntProd {target = target, exprs = Vector.fromList exprs}) m

  fun addDivisionEquality ({target, numerator, denominator} : {
        target : linear_expr, numerator : linear_expr, denominator : linear_expr
      }) (m : t) : constraint_ref * t =
    addConKind (M.IntDiv {target = target, exprs = Vector.fromList [numerator, denominator]}) m

  fun addModuloEquality ({target, dividend, modulus} : {
        target : linear_expr, dividend : linear_expr, modulus : linear_expr
      }) (m : t) : constraint_ref * t =
    addConKind (M.IntMod {target = target, exprs = Vector.fromList [dividend, modulus]}) m

  fun addMaxEquality ({target, exprs} : {target : linear_expr, exprs : linear_expr list}) (m : t)
      : constraint_ref * t =
    addConKind (M.LinMax {target = target, exprs = Vector.fromList exprs}) m

  fun addMinEquality ({target, exprs} : {target : linear_expr, exprs : linear_expr list}) (m : t)
      : constraint_ref * t =
    addConKind (M.LinMax {
      target = M.negExpr target,
      exprs = Vector.fromList (List.map M.negExpr exprs)
    }) m

  fun exprTermsAndOffset (e : linear_expr) : (IntInf.int * int_var) list * real =
    let
      val k = Vector.length (#vars e)
      val terms = List.tabulate (k, fn i => (Vector.sub (#coeffs e, i), Vector.sub (#vars e, i)))
      val off = Real.fromLargeInt (IntInf.toLarge (#offset e))
    in
      (terms, off)
    end

  fun minimize (e : linear_expr) (m : t) : t =
    let val (terms, off) = exprTermsAndOffset e
    in withBase (M.minimize (terms, off) (#base m), m) end

  fun maximize (e : linear_expr) (m : t) : t =
    let val (terms, off) = exprTermsAndOffset e
    in withBase (M.maximize (terms, off) (#base m), m) end

  fun addDecisionStrategy ({variables, varSelection, domainReduction} : {
        variables : int_var list,
        varSelection : M.var_selection,
        domainReduction : M.domain_reduction
      }) (m : t) : t =
    withBase (M.addDecisionStrategy {
      variables = Vector.fromList variables,
      exprs = Vector.fromList [],
      varSelection = varSelection,
      domainReduction = domainReduction
    } (#base m), m)

  fun addHint (v : int_var, value : IntInf.int) (m : t) : t = {
    base = #base m,
    extraEnf = #extraEnf m,
    hints = IntMap.insert (#hints m, v, value),
    assumpsRev = #assumpsRev m
  }

  fun addAssumptions (lits : bool_var list) (m : t) : t = {
    base = #base m,
    extraEnf = #extraEnf m,
    hints = #hints m,
    assumpsRev = List.revAppend (lits, #assumpsRev m)
  }

  fun onlyEnforceIf (cid : constraint_ref, lits : bool_var list) (m : t) : t =
    if cid < 0 orelse cid >= M.numConstraints (#base m) then
      E.fail (E.InvalidConstraint, "onlyEnforceIf: constraint index " ^ Int.toString cid ^ " out of range")
    else
      let
        val prev = Option.getOpt (IntMap.find (#extraEnf m, cid), [])
      in
        {base = #base m,
         extraEnf = IntMap.insert (#extraEnf m, cid, prev @ lits),
         hints = #hints m,
         assumpsRev = #assumpsRev m}
      end

  fun toCpModel (m : t) : M.t =
    if IntMap.isEmpty (#extraEnf m) andalso IntMap.isEmpty (#hints m) andalso List.null (#assumpsRev m) then
      #base m
    else
      let
        val v = M.inspect (#base m)
        val cons' =
          if IntMap.isEmpty (#extraEnf m) then #constraints v
          else
            Vector.mapi (fn (cid, spec) =>
              case IntMap.find (#extraEnf m, cid) of
                NONE => spec
              | SOME extra =>
                  {name = #name spec,
                   enforcementLiterals = Vector.concat [#enforcementLiterals spec, Vector.fromList extra],
                   kind = #kind spec}) (#constraints v)
        val hint' =
          if IntMap.isEmpty (#hints m) then #solutionHint v
          else
            let val pairs = IntMap.toList (#hints m)
            in SOME {vars = Vector.fromList (List.map #1 pairs),
                     values = Vector.fromList (List.map #2 pairs)} end
        val assumps' =
          if List.null (#assumpsRev m) then #assumptions v
          else Vector.fromList (List.rev (#assumpsRev m))
      in
        M.fromView {
          name = #name v,
          variables = #variables v,
          constraints = cons',
          objective = #objective v,
          searchStrategy = #searchStrategy v,
          solutionHint = hint',
          assumptions = assumps',
          symmetry = #symmetry v,
          limits = #limits v
        }
      end

  fun fromCpModel (model : M.t) : t =
    let
      val v = M.inspect model
      val hints =
        case #solutionHint v of
          NONE => IntMap.empty
        | SOME {vars, values} =>
            let
              val k = Int.min (Vector.length vars, Vector.length values)
              fun go (i, acc) =
                if i >= k then acc
                else go (i + 1, IntMap.insert (acc, Vector.sub (vars, i), Vector.sub (values, i)))
            in go (0, IntMap.empty) end
      val assumpsRev = Vector.foldl (op ::) [] (#assumptions v)
    in
      {base = model,
       extraEnf = IntMap.empty,
       hints = hints,
       assumpsRev = assumpsRev}
    end
end
