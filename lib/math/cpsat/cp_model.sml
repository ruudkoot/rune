(* Immutable arbitrary-precision CP-SAT model builder (`CpModel.t`).

   Implements: CP_MODEL *)
structure CpModel :> CP_MODEL =
struct
  structure E = CpSatError
  structure L = CpSatLimits

  type var_id = int
  type lit = int
  type interval_id = int

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val boolDom : FdDomain.t = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)

  fun notLit (l : lit) : lit = ~l - 1
  fun litVar (l : lit) : int = if l >= 0 then l else ~l - 1
  fun litIsPositive (l : lit) : bool = l >= 0

  type int_var = {
    name : string,
    domain : FdDomain.t
  }

  type linear_expr = {
    vars : var_id vector,
    coeffs : IntInf.int vector,
    offset : IntInf.int
  }

  fun constExpr (c : IntInf.int) : linear_expr =
    {vars = Vector.fromList [], coeffs = Vector.fromList [], offset = c}

  fun varExpr (v : var_id) : linear_expr =
    {vars = Vector.fromList [v], coeffs = Vector.fromList [one], offset = zero}

  fun termExpr (c : IntInf.int, v : var_id) : linear_expr =
    if c = zero then constExpr zero
    else {vars = Vector.fromList [v], coeffs = Vector.fromList [c], offset = zero}

  fun affineExpr (c : IntInf.int, v : var_id, off : IntInf.int) : linear_expr =
    if c = zero then constExpr off
    else {vars = Vector.fromList [v], coeffs = Vector.fromList [c], offset = off}

  fun linearExpr (terms : (IntInf.int * var_id) list, off : IntInf.int) : linear_expr =
    let
      val filtered = List.filter (fn (c, _) => c <> zero) terms
    in
      {vars = Vector.fromList (List.map #2 filtered),
       coeffs = Vector.fromList (List.map #1 filtered),
       offset = off}
    end

  fun negExpr ({vars, coeffs, offset} : linear_expr) : linear_expr =
    {vars = vars, coeffs = Vector.map IntInf.~ coeffs, offset = IntInf.~ offset}

  fun addExpr (e1 : linear_expr, e2 : linear_expr) : linear_expr =
    {vars = Vector.concat [#vars e1, #vars e2],
     coeffs = Vector.concat [#coeffs e1, #coeffs e2],
     offset = IntInf.+ (#offset e1, #offset e2)}

  fun scaleExpr (k : IntInf.int, {vars, coeffs, offset} : linear_expr) : linear_expr =
    if k = zero then constExpr zero
    else if k = one then {vars = vars, coeffs = coeffs, offset = offset}
    else
      {vars = vars,
       coeffs = Vector.map (fn c => IntInf.* (k, c)) coeffs,
       offset = IntInf.* (k, offset)}

  type linear_con = {
    vars : var_id vector,
    coeffs : IntInf.int vector,
    domain : FdDomain.t
  }

  type linear_arg = {
    target : linear_expr,
    exprs : linear_expr vector
  }

  type element_con = {
    index : linear_expr,
    target : linear_expr,
    exprs : linear_expr vector
  }

  type interval_con = {
    start : linear_expr,
    endExpr : linear_expr,
    size : linear_expr
  }

  type no_overlap_2d_con = {
    xIntervals : interval_id vector,
    yIntervals : interval_id vector
  }

  type cumulative_con = {
    capacity : linear_expr,
    intervals : interval_id vector,
    demands : linear_expr vector
  }

  type reservoir_con = {
    minLevel : IntInf.int,
    maxLevel : IntInf.int,
    timeExprs : linear_expr vector,
    levelChanges : linear_expr vector,
    activeLiterals : lit vector
  }

  type circuit_con = {
    tails : int vector,
    heads : int vector,
    literals : lit vector
  }

  type routes_con = {
    tails : int vector,
    heads : int vector,
    literals : lit vector,
    dimensions : linear_expr vector vector
  }

  type table_con = {
    exprs : linear_expr vector,
    values : IntInf.int vector,
    negated : bool
  }

  type inverse_con = {
    direct : linear_expr vector,
    inverse : linear_expr vector
  }

  type automaton_con = {
    startingState : IntInf.int,
    finalStates : IntInf.int vector,
    transitionTail : IntInf.int vector,
    transitionHead : IntInf.int vector,
    transitionLabel : IntInf.int vector,
    exprs : linear_expr vector
  }

  datatype constraint_kind =
      BoolOr of lit vector
    | BoolAnd of lit vector
    | AtMostOne of lit vector
    | ExactlyOne of lit vector
    | BoolXor of lit vector
    | IntDiv of linear_arg
    | IntMod of linear_arg
    | IntProd of linear_arg
    | LinMax of linear_arg
    | Linear of linear_con
    | AllDiff of linear_expr vector
    | Element of element_con
    | Circuit of circuit_con
    | Routes of routes_con
    | Table of table_con
    | Automaton of automaton_con
    | Inverse of inverse_con
    | Reservoir of reservoir_con
    | Interval of interval_con
    | NoOverlap of interval_id vector
    | NoOverlap2D of no_overlap_2d_con
    | Cumulative of cumulative_con
    | Dummy of var_id vector

  type constraint_spec = {
    name : string,
    enforcementLiterals : lit vector,
    kind : constraint_kind
  }

  type cp_objective = {
    vars : var_id vector,
    coeffs : IntInf.int vector,
    offset : real,
    scalingFactor : real,
    domain : FdDomain.t option,
    integerBeforeOffset : IntInf.int,
    integerAfterOffset : IntInf.int,
    integerScalingFactor : IntInf.int
  }

  type float_objective = {
    vars : var_id vector,
    coeffs : real vector,
    offset : real,
    maximize : bool
  }

  datatype objective =
      NoObjective
    | IntObjective of cp_objective
    | FloatObjective of float_objective

  datatype var_selection =
      ChooseFirst
    | ChooseLowestMin
    | ChooseHighestMax
    | ChooseMinDomainSize
    | ChooseMaxDomainSize

  datatype domain_reduction =
      SelectMinValue
    | SelectMaxValue
    | SelectLowerHalf
    | SelectUpperHalf
    | SelectMedianValue
    | SelectRandomHalf

  type decision_strategy = {
    variables : var_id vector,
    exprs : linear_expr vector,
    varSelection : var_selection,
    domainReduction : domain_reduction
  }

  type solution_hint = {
    vars : int vector,
    values : IntInf.int vector
  }

  type sparse_permutation = {
    support : int vector,
    cycleSizes : int vector
  }

  type dense_matrix = {
    numRows : int,
    numCols : int,
    entries : int vector
  }

  type symmetry_info = {
    permutations : sparse_permutation vector,
    orbitopes : dense_matrix vector
  }

  type model_view = {
    name : string,
    variables : int_var vector,
    constraints : constraint_spec vector,
    objective : objective,
    searchStrategy : decision_strategy vector,
    solutionHint : solution_hint option,
    assumptions : lit vector,
    symmetry : symmetry_info option,
    limits : CpSatLimits.t
  }

  type summary = {
    name : string,
    numVars : int,
    numBoolVars : int,
    numConstraints : int,
    hasObjective : bool,
    numAssumptions : int,
    numSearchStrategies : int
  }

  (* 100% persistent immutable representation with zero mutable refs. *)
  type t = {
    name : string,
    numVars : int,
    varsMap : int_var IntMap.map,
    numCons : int,
    consRev : constraint_spec list,
    objective : objective,
    stratRev : decision_strategy list,
    numStrats : int,
    solutionHint : solution_hint option,
    assumptions : lit vector,
    symmetry : symmetry_info option,
    limits : CpSatLimits.t
  }

  fun checkDomainLimit (lim : L.t, dom : FdDomain.t) : unit =
    let
      val nIv = List.length (FdDomain.intervals dom)
    in
      if nIv > #maxDomainIntervals lim then
        E.fail (E.LimitExceeded,
          "domain interval count " ^ Int.toString nIv
          ^ " exceeds maxDomainIntervals " ^ Int.toString (#maxDomainIntervals lim))
      else ()
    end

  fun empty () : t = {
    name = "",
    numVars = 0,
    varsMap = IntMap.empty,
    numCons = 0,
    consRev = [],
    objective = NoObjective,
    stratRev = [],
    numStrats = 0,
    solutionHint = NONE,
    assumptions = Vector.fromList [],
    symmetry = NONE,
    limits = L.default
  }

  fun withName (nm : string, m : t) : t = {
    name = nm,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = #solutionHint m,
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun withLimits (lim : L.t, m : t) : t =
    let
      val () = L.validate lim
      val () =
        if #numVars m > #maxVars lim then
          E.fail (E.LimitExceeded, "model variable count exceeds maxVars")
        else if #numCons m > #maxConstraints lim then
          E.fail (E.LimitExceeded, "model constraint count exceeds maxConstraints")
        else
          IntMap.app (fn iv => checkDomainLimit (lim, #domain iv)) (#varsMap m)
    in
      {name = #name m,
       numVars = #numVars m,
       varsMap = #varsMap m,
       numCons = #numCons m,
       consRev = #consRev m,
       objective = #objective m,
       stratRev = #stratRev m,
       numStrats = #numStrats m,
       solutionHint = #solutionHint m,
       assumptions = #assumptions m,
       symmetry = #symmetry m,
       limits = lim}
    end

  fun addVar ({name, domain} : {name : string, domain : FdDomain.t}) (m : t) : int * t =
    let
      val lim = #limits m
      val idx = #numVars m
      val () =
        if idx >= #maxVars lim then
          E.fail (E.LimitExceeded,
            "variable count exceeds maxVars " ^ Int.toString (#maxVars lim))
        else ()
      val () = checkDomainLimit (lim, domain)
      val m' : t = {
        name = #name m,
        numVars = idx + 1,
        varsMap = IntMap.insert (#varsMap m, idx, {name = name, domain = domain}),
        numCons = #numCons m,
        consRev = #consRev m,
        objective = #objective m,
        stratRev = #stratRev m,
        numStrats = #numStrats m,
        solutionHint = #solutionHint m,
        assumptions = #assumptions m,
        symmetry = #symmetry m,
        limits = lim
      }
    in
      (idx, m')
    end

  fun addIntVar ({name, min, max} : {name : string, min : IntInf.int, max : IntInf.int}) (m : t) : int * t =
    addVar {name = name, domain = FdDomain.interval (FdDomain.Finite min, FdDomain.Finite max)} m

  fun addBoolVar (name : string) (m : t) : int * t =
    addVar {name = name, domain = boolDom} m

  fun addConstant (c : IntInf.int) (m : t) : int * t =
    addVar {name = "", domain = FdDomain.singleton c} m

  fun setVarDomain (v : int, dom : FdDomain.t) (m : t) : t =
    if v < 0 orelse v >= #numVars m then
      E.fail (E.InvalidVar, "variable index " ^ Int.toString v ^ " out of range")
    else
      let
        val () = checkDomainLimit (#limits m, dom)
        val cur = IntMap.lookup (#varsMap m, v)
      in
        {name = #name m,
         numVars = #numVars m,
         varsMap = IntMap.insert (#varsMap m, v, {name = #name cur, domain = dom}),
         numCons = #numCons m,
         consRev = #consRev m,
         objective = #objective m,
         stratRev = #stratRev m,
         numStrats = #numStrats m,
         solutionHint = #solutionHint m,
         assumptions = #assumptions m,
         symmetry = #symmetry m,
         limits = #limits m}
      end

  fun addConstraint (spec : constraint_spec) (m : t) : int * t =
    let
      val lim = #limits m
      val cid = #numCons m
      val () =
        if cid >= #maxConstraints lim then
          E.fail (E.LimitExceeded,
            "constraint count exceeds maxConstraints " ^ Int.toString (#maxConstraints lim))
        else ()
      val m' : t = {
        name = #name m,
        numVars = #numVars m,
        varsMap = #varsMap m,
        numCons = cid + 1,
        consRev = spec :: #consRev m,
        objective = #objective m,
        stratRev = #stratRev m,
        numStrats = #numStrats m,
        solutionHint = #solutionHint m,
        assumptions = #assumptions m,
        symmetry = #symmetry m,
        limits = lim
      }
    in
      (cid, m')
    end

  fun addConstraintWith ({name, enforcementLiterals, kind} : {
        name : string, enforcementLiterals : lit list, kind : constraint_kind
      }) (m : t) : int * t =
    addConstraint {
      name = name,
      enforcementLiterals = Vector.fromList enforcementLiterals,
      kind = kind
    } m

  fun addPlain (k : constraint_kind) (m : t) : int * t =
    addConstraint {name = "", enforcementLiterals = Vector.fromList [], kind = k} m

  fun addBoolOr (lits : lit list) (m : t) : int * t = addPlain (BoolOr (Vector.fromList lits)) m
  fun addBoolAnd (lits : lit list) (m : t) : int * t = addPlain (BoolAnd (Vector.fromList lits)) m
  fun addAtMostOne (lits : lit list) (m : t) : int * t = addPlain (AtMostOne (Vector.fromList lits)) m
  fun addExactlyOne (lits : lit list) (m : t) : int * t = addPlain (ExactlyOne (Vector.fromList lits)) m
  fun addBoolXor (lits : lit list) (m : t) : int * t = addPlain (BoolXor (Vector.fromList lits)) m

  fun addLinear ({vars, coeffs, domain} : {vars : var_id list, coeffs : IntInf.int list, domain : FdDomain.t})
                (m : t) : int * t =
    addPlain (Linear {vars = Vector.fromList vars, coeffs = Vector.fromList coeffs, domain = domain}) m

  fun addLinearExpr (expr : linear_expr, dom : FdDomain.t) (m : t) : int * t =
    addPlain (Linear {
      vars = #vars expr,
      coeffs = #coeffs expr,
      domain = FdDomain.shift (dom, IntInf.~ (#offset expr))
    }) m

  fun addIntProd (arg : linear_arg) (m : t) : int * t = addPlain (IntProd arg) m
  fun addIntDiv (arg : linear_arg) (m : t) : int * t = addPlain (IntDiv arg) m
  fun addIntMod (arg : linear_arg) (m : t) : int * t = addPlain (IntMod arg) m
  fun addLinMax (arg : linear_arg) (m : t) : int * t = addPlain (LinMax arg) m

  fun addInterval ({name, enforcementLiterals, start, size, endExpr} : {
        name : string,
        enforcementLiterals : lit list,
        start : linear_expr,
        size : linear_expr,
        endExpr : linear_expr
      }) (m : t) : interval_id * t =
    addConstraint {
      name = name,
      enforcementLiterals = Vector.fromList enforcementLiterals,
      kind = Interval {start = start, endExpr = endExpr, size = size}
    } m

  fun withObjective (obj : objective, m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = obj,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = #solutionHint m,
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun minimize (terms : (IntInf.int * var_id) list, offset : real) (m : t) : t =
    withObjective (IntObjective {
      vars = Vector.fromList (List.map #2 terms),
      coeffs = Vector.fromList (List.map #1 terms),
      offset = offset,
      scalingFactor = 1.0,
      domain = NONE,
      integerBeforeOffset = zero,
      integerAfterOffset = zero,
      integerScalingFactor = zero
    }, m)

  fun maximize (terms : (IntInf.int * var_id) list, offset : real) (m : t) : t =
    withObjective (IntObjective {
      vars = Vector.fromList (List.map #2 terms),
      coeffs = Vector.fromList (List.map (fn (c, _) => IntInf.~ c) terms),
      offset = ~offset,
      scalingFactor = ~1.0,
      domain = NONE,
      integerBeforeOffset = zero,
      integerAfterOffset = zero,
      integerScalingFactor = zero
    }, m)

  fun setIntObjective (obj : cp_objective) (m : t) : t = withObjective (IntObjective obj, m)
  fun setFloatObjective (obj : float_objective) (m : t) : t = withObjective (FloatObjective obj, m)
  fun clearObjective (m : t) : t = withObjective (NoObjective, m)

  fun addDecisionStrategy (ds : decision_strategy) (m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = ds :: #stratRev m,
    numStrats = #numStrats m + 1,
    solutionHint = #solutionHint m,
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun setSolutionHint (pairs : (int * IntInf.int) list) (m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = SOME {
      vars = Vector.fromList (List.map #1 pairs),
      values = Vector.fromList (List.map #2 pairs)
    },
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun clearSolutionHint (m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = NONE,
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun setAssumptions (lits : lit list) (m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = #solutionHint m,
    assumptions = Vector.fromList lits,
    symmetry = #symmetry m,
    limits = #limits m
  }

  fun setSymmetry (symOpt : symmetry_info option) (m : t) : t = {
    name = #name m,
    numVars = #numVars m,
    varsMap = #varsMap m,
    numCons = #numCons m,
    consRev = #consRev m,
    objective = #objective m,
    stratRev = #stratRev m,
    numStrats = #numStrats m,
    solutionHint = #solutionHint m,
    assumptions = #assumptions m,
    symmetry = symOpt,
    limits = #limits m
  }

  fun fromView (v : model_view) : t =
    let
      val lim = #limits v
      val () = L.validate lim
      val nv = Vector.length (#variables v)
      val nc = Vector.length (#constraints v)
      val () =
        if nv > #maxVars lim then
          E.fail (E.LimitExceeded, "model variable count exceeds maxVars")
        else if nc > #maxConstraints lim then
          E.fail (E.LimitExceeded, "model constraint count exceeds maxConstraints")
        else ()
      val vMap =
        Vector.foldli (fn (i, iv, acc) =>
          (checkDomainLimit (lim, #domain iv);
           IntMap.insert (acc, i, iv))) IntMap.empty (#variables v)
      val cRev = Vector.foldl (op ::) [] (#constraints v)
      val sRev = Vector.foldl (op ::) [] (#searchStrategy v)
    in
      {name = #name v,
       numVars = nv,
       varsMap = vMap,
       numCons = nc,
       consRev = cRev,
       objective = #objective v,
       stratRev = sRev,
       numStrats = Vector.length (#searchStrategy v),
       solutionHint = #solutionHint v,
       assumptions = #assumptions v,
       symmetry = #symmetry v,
       limits = lim}
    end

  fun numVars (m : t) : int = #numVars m
  fun numConstraints (m : t) : int = #numCons m

  fun varDomain (m : t, v : int) : FdDomain.t =
    case IntMap.find (#varsMap m, v) of
      SOME iv => #domain iv
    | NONE => E.fail (E.InvalidVar, "variable index " ^ Int.toString v ^ " out of range")

  fun summary (m : t) : summary =
    let
      val nBool =
        IntMap.foldl (fn (iv, acc) =>
          if FdDomain.subset (#domain iv, boolDom) then acc + 1 else acc) 0 (#varsMap m)
      val hasObj =
        case #objective m of
          NoObjective => false
        | _ => true
    in
      {name = #name m,
       numVars = #numVars m,
       numBoolVars = nBool,
       numConstraints = #numCons m,
       hasObjective = hasObj,
       numAssumptions = Vector.length (#assumptions m),
       numSearchStrategies = #numStrats m}
    end

  fun inspect (m : t) : model_view = {
    name = #name m,
    variables = Vector.tabulate (#numVars m, fn i => IntMap.lookup (#varsMap m, i)),
    constraints = Vector.fromList (List.rev (#consRev m)),
    objective = #objective m,
    searchStrategy = Vector.fromList (List.rev (#stratRev m)),
    solutionHint = #solutionHint m,
    assumptions = #assumptions m,
    symmetry = #symmetry m,
    limits = #limits m
  }
end
