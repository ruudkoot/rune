(* Immutable arbitrary-precision CP-SAT model builder (`CpModel.t`).

   Represents integer variables over FdDomain.t, negative literal and
   variable references, linear expressions, half-reified constraints covering
   the full CpModelProto schema, integer and floating-point objectives,
   decision strategies, solution hints, assumptions, and symmetries with zero
   mutable `ref` state.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model.h` (`CpModelBuilder`)
   and `ortools/sat/cp_model.proto` (`CpModelProto`).

   See also: `CPSAT_ERROR`, `CPSAT_LIMITS`, `CP_MODEL_CHECKER`, `CP_SOLVER` *)
signature CP_MODEL =
sig
  (* ---- Identifiers and Literal References ---- *)

  (* 0-based variable index (`>= 0`) or negated variable reference (`~v - 1`). *)
  type var_id = int

  (* Boolean literal: `v >= 0` means `var[v] = 1`; `~v - 1` means `var[v] = 0`. *)
  type lit = int

  (* 0-based constraint index referencing an `Interval` constraint. *)
  type interval_id = int

  (* `notLit l` returns the logical negation `~l - 1` of literal `l`. *)
  val notLit : lit -> lit

  (* `litVar l` returns the underlying non-negative variable index of literal `l`. *)
  val litVar : lit -> int

  (* `litIsPositive l` returns `true` iff `l >= 0`. *)
  val litIsPositive : lit -> bool

  (* ---- Variables and Expressions ---- *)

  (* Integer variable metadata and exact FdDomain.t domain. *)
  type int_var = {
    name : string,      (* Optional human-readable variable name. *)
    domain : FdDomain.t (* Canonical sorted disjoint closed-interval domain. *)
  }

  (* Exact arbitrary-precision linear expression `sum coeffs[i] * vars[i] + offset`. *)
  type linear_expr = {
    vars : var_id vector,      (* Variable references (may include negative refs). *)
    coeffs : IntInf.int vector, (* Exact integer coefficients aligned with `vars`. *)
    offset : IntInf.int        (* Exact additive constant offset. *)
  }

  (* `constExpr c` builds the constant linear expression `c`. *)
  val constExpr : IntInf.int -> linear_expr

  (* `varExpr v` builds the unit linear expression `1 * v`. *)
  val varExpr : var_id -> linear_expr

  (* `termExpr (c, v)` builds the single-term linear expression `c * v`. *)
  val termExpr : IntInf.int * var_id -> linear_expr

  (* `affineExpr (c, v, off)` builds the affine expression `c * v + off`. *)
  val affineExpr : IntInf.int * var_id * IntInf.int -> linear_expr

  (* `linearExpr (terms, off)` builds `sum c_i * v_i + off` from `(coeff, var)` pairs. *)
  val linearExpr : (IntInf.int * var_id) list * IntInf.int -> linear_expr

  (* `negExpr e` negates every coefficient and the offset of `e`. *)
  val negExpr : linear_expr -> linear_expr

  (* `addExpr (e1, e2)` returns the linear sum `e1 + e2`. *)
  val addExpr : linear_expr * linear_expr -> linear_expr

  (* `scaleExpr (k, e)` multiplies `e` by exact integer scalar `k`. *)
  val scaleExpr : IntInf.int * linear_expr -> linear_expr

  (* ---- Constraint Payloads ---- *)

  (* Linear constraint `sum coeffs[i] * vars[i] in domain`. *)
  type linear_con = {
    vars : var_id vector,       (* Variable references. *)
    coeffs : IntInf.int vector, (* Exact integer coefficients aligned with `vars`. *)
    domain : FdDomain.t         (* Allowed exact domain for the linear sum. *)
  }

  (* Arithmetic or max constraint relating `target` to `exprs`. *)
  type linear_arg = {
    target : linear_expr,       (* Target linear expression. *)
    exprs : linear_expr vector  (* Operand linear expressions. *)
  }

  (* Element constraint `target = exprs[index]`. *)
  type element_con = {
    index : linear_expr,        (* 0-based selector index expression. *)
    target : linear_expr,       (* Selected value expression. *)
    exprs : linear_expr vector  (* Array of candidate value expressions. *)
  }

  (* Scheduling interval defined by `start`, `size`, and `endExpr`. *)
  type interval_con = {
    start : linear_expr,   (* Interval start time expression. *)
    endExpr : linear_expr, (* Interval end time expression. *)
    size : linear_expr     (* Non-negative interval duration expression. *)
  }

  (* Two-dimensional non-overlapping rectangles paired by `xIntervals` and `yIntervals`. *)
  type no_overlap_2d_con = {
    xIntervals : interval_id vector, (* Horizontal interval constraint indices. *)
    yIntervals : interval_id vector  (* Vertical interval constraint indices. *)
  }

  (* Cumulative resource capacity constraint over `intervals` and `demands`. *)
  type cumulative_con = {
    capacity : linear_expr,       (* Resource capacity expression. *)
    intervals : interval_id vector, (* Interval constraint indices. *)
    demands : linear_expr vector  (* Non-negative demand expressions per interval. *)
  }

  (* Reservoir level constraint keeping cumulative active `levelChanges` within `[minLevel, maxLevel]`. *)
  type reservoir_con = {
    minLevel : IntInf.int,              (* Minimum allowed reservoir level (`<= 0`). *)
    maxLevel : IntInf.int,              (* Maximum allowed reservoir level (`>= 0`). *)
    timeExprs : linear_expr vector,     (* Event time expressions. *)
    levelChanges : linear_expr vector,  (* Signed level delta expressions. *)
    activeLiterals : lit vector         (* Optional activation literals (empty if always active). *)
  }

  (* Hamiltonian single-circuit constraint over directed arcs `(tails[i], heads[i])`. *)
  type circuit_con = {
    tails : int vector,   (* Arc source node indices. *)
    heads : int vector,   (* Arc target node indices. *)
    literals : lit vector (* Arc presence literals. *)
  }

  (* Multi-route vehicle routing constraint anchored at depot node `0`. *)
  type routes_con = {
    tails : int vector,                        (* Arc source node indices. *)
    heads : int vector,                        (* Arc target node indices. *)
    literals : lit vector,                     (* Arc presence literals. *)
    dimensions : linear_expr vector vector     (* Optional per-dimension node expressions. *)
  }

  (* Positive or negated extensional table constraint over flattened `values`. *)
  type table_con = {
    exprs : linear_expr vector, (* Tuple expressions of arity `k`. *)
    values : IntInf.int vector, (* Flattened allowed or forbidden `k`-tuples. *)
    negated : bool              (* `true` to forbid listed tuples, `false` to allow only them. *)
  }

  (* Channeling bijection `direct[i] = j <=> inverse[j] = i`. *)
  type inverse_con = {
    direct : linear_expr vector,  (* Forward permutation expressions. *)
    inverse : linear_expr vector  (* Inverse permutation expressions. *)
  }

  (* Deterministic finite automaton constraint over transition triples and `exprs`. *)
  type automaton_con = {
    startingState : IntInf.int,           (* Initial DFA state identifier. *)
    finalStates : IntInf.int vector,      (* Accepting DFA state identifiers. *)
    transitionTail : IntInf.int vector,   (* Transition source states. *)
    transitionHead : IntInf.int vector,   (* Transition target states. *)
    transitionLabel : IntInf.int vector,  (* Transition input labels. *)
    exprs : linear_expr vector            (* Input symbol expressions per step. *)
  }

  (* Discriminated union of all `CpModelProto` constraint variants. *)
  datatype constraint_kind =
      BoolOr of lit vector                (* At least one literal is true. *)
    | BoolAnd of lit vector               (* Every literal is true. *)
    | AtMostOne of lit vector             (* At most one literal is true. *)
    | ExactlyOne of lit vector            (* Exactly one literal is true. *)
    | BoolXor of lit vector               (* An odd number of literals are true. *)
    | IntDiv of linear_arg                (* `target = trunc(exprs[0] / exprs[1])`. *)
    | IntMod of linear_arg                (* `target = rem(exprs[0], exprs[1])`. *)
    | IntProd of linear_arg               (* `target = prod_i exprs[i]`. *)
    | LinMax of linear_arg                (* `target = max_i exprs[i]`. *)
    | Linear of linear_con                (* `sum coeffs[i] * vars[i] in domain`. *)
    | AllDiff of linear_expr vector       (* All expressions take pairwise distinct values. *)
    | Element of element_con              (* `target = exprs[index]`. *)
    | Circuit of circuit_con              (* Single Hamiltonian circuit on active nodes. *)
    | Routes of routes_con                (* Vehicle routing cycles through depot node `0`. *)
    | Table of table_con                  (* Extensional allowed or forbidden tuple table. *)
    | Automaton of automaton_con          (* Deterministic finite automaton acceptance. *)
    | Inverse of inverse_con              (* Bijective inverse channeling constraint. *)
    | Reservoir of reservoir_con          (* Bounded cumulative reservoir level constraint. *)
    | Interval of interval_con            (* Scheduling interval definition. *)
    | NoOverlap of interval_id vector     (* 1D disjunctive non-overlapping intervals. *)
    | NoOverlap2D of no_overlap_2d_con    (* 2D non-overlapping rectangles. *)
    | Cumulative of cumulative_con        (* Cumulative resource capacity constraint. *)
    | Dummy of var_id vector              (* Presolve test marker rejected by validation. *)

  (* Named constraint with optional half-reification `enforcementLiterals`. *)
  type constraint_spec = {
    name : string,                  (* Optional human-readable constraint name. *)
    enforcementLiterals : lit vector, (* Constraint holds whenever all literals are true. *)
    kind : constraint_kind          (* Constraint semantics and arguments. *)
  }

  (* ---- Objectives, Search Strategies, Hints, and Symmetries ---- *)

  (* Exact integer minimization objective with display affine scaling. *)
  type cp_objective = {
    vars : var_id vector,            (* Objective variable references. *)
    coeffs : IntInf.int vector,      (* Exact integer objective coefficients. *)
    offset : real,                   (* Additive offset before `scalingFactor`. *)
    scalingFactor : real,            (* Display multiplier (`0.0` denotes `1.0`). *)
    domain : FdDomain.t option,      (* Optional allowed domain on the unscaled inner sum. *)
    integerBeforeOffset : IntInf.int, (* Internal presolve recovery offset before scaling. *)
    integerAfterOffset : IntInf.int, (* Internal presolve recovery offset after scaling. *)
    integerScalingFactor : IntInf.int (* Internal presolve integer scaling factor. *)
  }

  (* Linear floating-point objective over integer variables. *)
  type float_objective = {
    vars : var_id vector,     (* Objective variable references. *)
    coeffs : real vector,     (* Finite floating-point objective coefficients. *)
    offset : real,            (* Additive constant objective offset. *)
    maximize : bool           (* `true` to maximize, `false` to minimize. *)
  }

  (* Optimization objective attached to a `CpModel.t`. *)
  datatype objective =
      NoObjective                         (* Pure feasibility problem. *)
    | IntObjective of cp_objective        (* Exact integer linear objective. *)
    | FloatObjective of float_objective   (* Floating-point linear objective. *)

  (* Variable selection rule in `DecisionStrategyProto`. *)
  datatype var_selection =
      ChooseFirst          (* First unfixed variable in list order. *)
    | ChooseLowestMin      (* Unfixed variable with smallest lower bound. *)
    | ChooseHighestMax     (* Unfixed variable with largest upper bound. *)
    | ChooseMinDomainSize  (* Unfixed variable with smallest domain span. *)
    | ChooseMaxDomainSize  (* Unfixed variable with largest domain span. *)

  (* Domain reduction rule in `DecisionStrategyProto`. *)
  datatype domain_reduction =
      SelectMinValue     (* Branch `x = min(x)` first. *)
    | SelectMaxValue     (* Branch `x = max(x)` first. *)
    | SelectLowerHalf    (* Branch `x <= floor((min + max) / 2)` first. *)
    | SelectUpperHalf    (* Branch `x >= ceil((min + max) / 2)` first. *)
    | SelectMedianValue  (* Branch `x = median(x)` first. *)
    | SelectRandomHalf   (* Randomly choose lower or upper half split. *)

  (* Explicit branching specification over variables or affine expressions. *)
  type decision_strategy = {
    variables : var_id vector,         (* Variable list (empty when `exprs` is used). *)
    exprs : linear_expr vector,        (* Affine expression list (empty when `variables` is used). *)
    varSelection : var_selection,      (* Variable ordering heuristic. *)
    domainReduction : domain_reduction (* Value or half-domain branching rule. *)
  }

  (* Partial or complete variable value hint for search guidance. *)
  type solution_hint = {
    vars : int vector,          (* Distinct non-negative variable indices. *)
    values : IntInf.int vector  (* Hinted exact integer values aligned with `vars`. *)
  }

  (* Variable permutation encoded as disjoint cycles (`SparsePermutationProto`). *)
  type sparse_permutation = {
    support : int vector,    (* Concatenated cycle elements. *)
    cycleSizes : int vector  (* Lengths of each cycle in `support`. *)
  }

  (* Flat row-major integer matrix (`DenseMatrixProto`) representing an orbitope. *)
  type dense_matrix = {
    numRows : int,       (* Number of rows in the matrix. *)
    numCols : int,       (* Number of columns in the matrix. *)
    entries : int vector (* Row-major entries of length `numRows * numCols`. *)
  }

  (* Detected model symmetry generators and column-interchangeable orbitopes. *)
  type symmetry_info = {
    permutations : sparse_permutation vector, (* Automorphism group generators. *)
    orbitopes : dense_matrix vector           (* Detected 0-1 orbitope matrices. *)
  }

  (* Immutable structural snapshot of a `CpModel.t`. *)
  type model_view = {
    name : string,                              (* Model name. *)
    variables : int_var vector,                 (* Variables in 0-based index order. *)
    constraints : constraint_spec vector,       (* Constraints in 0-based index order. *)
    objective : objective,                      (* Attached objective or `NoObjective`. *)
    searchStrategy : decision_strategy vector,  (* Configured branching strategies. *)
    solutionHint : solution_hint option,        (* Optional partial solution hint. *)
    assumptions : lit vector,                   (* Unit assumption literals for core extraction. *)
    symmetry : symmetry_info option,            (* Optional symmetry metadata. *)
    limits : CpSatLimits.t                      (* Active resource bounds. *)
  }

  (* Compact structural summary of a `CpModel.t`. *)
  type summary = {
    name : string,            (* Model name. *)
    numVars : int,            (* Total number of variables. *)
    numBoolVars : int,        (* Variables whose domain is a subset of `[0, 1]`. *)
    numConstraints : int,     (* Total number of constraints. *)
    hasObjective : bool,      (* `true` iff an objective is attached. *)
    numAssumptions : int,     (* Number of assumption literals. *)
    numSearchStrategies : int (* Number of decision strategies. *)
  }

  (* Abstract 100% immutable CP-SAT model handle (zero mutable refs). *)
  type t

  (* ---- Immutable Model Construction ---- *)

  (* `empty ()` creates an empty CP model with `CpSatLimits.default`. *)
  val empty : unit -> t

  (* `withName (name, m)` returns a copy of `m` with model name `name`. *)
  val withName : string * t -> t

  (* `withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `lim` is invalid or exceeded by `m`. *)
  val withLimits : CpSatLimits.t * t -> t

  (* `addVar {name, domain} m` appends an integer variable and returns `(varIdx, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if variable or interval limits are exceeded. *)
  val addVar : {name : string, domain : FdDomain.t} -> t -> int * t

  (* `addIntVar {name, min, max} m` appends a variable with closed interval domain `[min, max]`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxVars` is exceeded. *)
  val addIntVar : {name : string, min : IntInf.int, max : IntInf.int} -> t -> int * t

  (* `addBoolVar name m` appends a Boolean variable with domain `[0, 1]` and returns `(varIdx, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxVars` is exceeded. *)
  val addBoolVar : string -> t -> int * t

  (* `addConstant c m` appends a fixed constant variable with singleton domain `{c}`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxVars` is exceeded. *)
  val addConstant : IntInf.int -> t -> int * t

  (* `setVarDomain (v, dom) m` replaces variable `v`'s domain with `dom`, returning a new model.

     Raises: `CpSatError.Error` (`InvalidVar` or `LimitExceeded`). *)
  val setVarDomain : int * FdDomain.t -> t -> t

  (* `addConstraint spec m` appends constraint `spec` and returns `(conIdx, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addConstraint : constraint_spec -> t -> int * t

  (* `addConstraintWith {name, enforcementLiterals, kind} m` appends a named possibly enforced constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addConstraintWith : {
    name : string,
    enforcementLiterals : lit list,
    kind : constraint_kind
  } -> t -> int * t

  (* `addBoolOr lits m` appends an unenforced `BoolOr` constraint over `lits`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addBoolOr : lit list -> t -> int * t

  (* `addBoolAnd lits m` appends an unenforced `BoolAnd` constraint over `lits`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addBoolAnd : lit list -> t -> int * t

  (* `addAtMostOne lits m` appends an unenforced `AtMostOne` constraint over `lits`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addAtMostOne : lit list -> t -> int * t

  (* `addExactlyOne lits m` appends an unenforced `ExactlyOne` constraint over `lits`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addExactlyOne : lit list -> t -> int * t

  (* `addBoolXor lits m` appends an unenforced `BoolXor` constraint over `lits`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addBoolXor : lit list -> t -> int * t

  (* `addLinear {vars, coeffs, domain} m` appends an unenforced `Linear` constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addLinear : {vars : var_id list, coeffs : IntInf.int list, domain : FdDomain.t} -> t -> int * t

  (* `addLinearExpr (expr, dom) m` appends `expr in dom` by shifting `dom` by `~ (#offset expr)`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addLinearExpr : linear_expr * FdDomain.t -> t -> int * t

  (* `addIntProd arg m` appends an unenforced `IntProd` constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addIntProd : linear_arg -> t -> int * t

  (* `addIntDiv arg m` appends an unenforced `IntDiv` constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addIntDiv : linear_arg -> t -> int * t

  (* `addIntMod arg m` appends an unenforced `IntMod` constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addIntMod : linear_arg -> t -> int * t

  (* `addLinMax arg m` appends an unenforced `LinMax` constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addLinMax : linear_arg -> t -> int * t

  (* `addInterval spec m` appends an `Interval` constraint and returns `(intervalId, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if `maxConstraints` is exceeded. *)
  val addInterval : {
    name : string,
    enforcementLiterals : lit list,
    start : linear_expr,
    size : linear_expr,
    endExpr : linear_expr
  } -> t -> interval_id * t

  (* ---- Objective, Strategy, Hint, and Assumption Setters ---- *)

  (* `minimize (terms, offset) m` sets an exact integer minimization objective `sum c_i * v_i + offset`. *)
  val minimize : (IntInf.int * var_id) list * real -> t -> t

  (* `maximize (terms, offset) m` sets an exact integer maximization objective via `scalingFactor = ~1.0`. *)
  val maximize : (IntInf.int * var_id) list * real -> t -> t

  (* `setIntObjective obj m` attaches exact integer objective `obj` to `m`. *)
  val setIntObjective : cp_objective -> t -> t

  (* `setFloatObjective obj m` attaches floating-point objective `obj` to `m`. *)
  val setFloatObjective : float_objective -> t -> t

  (* `clearObjective m` removes any attached objective, turning `m` into a feasibility model. *)
  val clearObjective : t -> t

  (* `addDecisionStrategy ds m` appends decision strategy `ds` to `m`. *)
  val addDecisionStrategy : decision_strategy -> t -> t

  (* `setSolutionHint pairs m` attaches a partial variable assignment hint `(varIdx, value)`. *)
  val setSolutionHint : (int * IntInf.int) list -> t -> t

  (* `clearSolutionHint m` removes any attached solution hint from `m`. *)
  val clearSolutionHint : t -> t

  (* `setAssumptions lits m` replaces the assumption literal list of `m`. *)
  val setAssumptions : lit list -> t -> t

  (* `setSymmetry symOpt m` attaches or clears optional symmetry metadata on `m`. *)
  val setSymmetry : symmetry_info option -> t -> t

  (* ---- Inspection and Reconstruction ---- *)

  (* `fromView view` validates limits in `view` and constructs an immutable `CpModel.t`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if limits in `view` are invalid or exceeded. *)
  val fromView : model_view -> t

  (* `numVars m` returns the number of integer variables in `m`. *)
  val numVars : t -> int

  (* `numConstraints m` returns the number of constraints in `m`. *)
  val numConstraints : t -> int

  (* `varDomain (m, v)` returns the FdDomain.t of variable `v`.

     Raises: `CpSatError.Error` with `CpSatError.InvalidVar` if `v` is out of range. *)
  val varDomain : t * int -> FdDomain.t

  (* `summary m` returns compact counts and metadata for `m`. *)
  val summary : t -> summary

  (* `inspect m` returns a complete immutable `model_view` snapshot of `m`. *)
  val inspect : t -> model_view
end
