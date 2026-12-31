(* Shallow vendor-isolated Google OR-Tools v10.0 `CpModelBuilder` facade.

   Provides a pure immutable handle-passing CP-SAT model builder mirroring
   Google OR-Tools `CpModelBuilder` (variables, intervals, linear/Boolean/
   global/scheduling/routing/arithmetic constraints, objectives, hints,
   assumptions, and `onlyEnforceIf`) delegating 100% to `CpModel`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model.h`
   (`CpModelBuilder`, `IntVar`, `BoolVar`, `IntervalVar`, `LinearExpr`).

   See also: `CP_MODEL`, `ORTOOLS_CP_SOLVER`, `ORTOOLS_CP_PROTO` *)
signature ORTOOLS_CP_MODEL =
sig
  (* ---- Handle and Expression Types ---- *)

  (* Pure immutable OR-Tools CP-SAT model builder handle. *)
  type t

  (* Integer variable reference aliasing `CpModel.var_id`. *)
  type int_var = CpModel.var_id

  (* Boolean literal reference aliasing `CpModel.lit`. *)
  type bool_var = CpModel.lit

  (* Scheduling interval handle aliasing `CpModel.interval_id`. *)
  type interval_var = CpModel.interval_id

  (* 0-based constraint reference handle used with `onlyEnforceIf`. *)
  type constraint_ref = int

  (* Exact arbitrary-precision linear expression aliasing `CpModel.linear_expr`. *)
  type linear_expr = CpModel.linear_expr

  (* ---- Linear Expression Helpers ---- *)

  (* `constExpr c` builds the constant linear expression `c`. *)
  val constExpr : IntInf.int -> linear_expr

  (* `varExpr v` builds the unit linear expression `1 * v`. *)
  val varExpr : int_var -> linear_expr

  (* `termExpr (c, v)` builds the single-term linear expression `c * v`. *)
  val termExpr : IntInf.int * int_var -> linear_expr

  (* `affineExpr (c, v, off)` builds the affine expression `c * v + off`. *)
  val affineExpr : IntInf.int * int_var * IntInf.int -> linear_expr

  (* `linearExpr (terms, off)` builds `sum c_i * v_i + off`. *)
  val linearExpr : (IntInf.int * int_var) list * IntInf.int -> linear_expr

  (* `addExpr (e1, e2)` returns the linear sum `e1 + e2`. *)
  val addExpr : linear_expr * linear_expr -> linear_expr

  (* `negExpr e` negates every term and offset of `e`. *)
  val negExpr : linear_expr -> linear_expr

  (* `scaleExpr (k, e)` multiplies `e` by exact integer scalar `k`. *)
  val scaleExpr : IntInf.int * linear_expr -> linear_expr

  (* `notBool b` returns the negated Boolean literal of `b`. *)
  val notBool : bool_var -> bool_var

  (* ---- Model & Variable Construction ---- *)

  (* `newModel ()` creates an empty immutable OR-Tools CP-SAT model builder. *)
  val newModel : unit -> t

  (* `withName (name, m)` returns a copy of `m` with model name `name`. *)
  val withName : string * t -> t

  (* `newIntVar {name, lb, ub} m` adds an integer variable over `[lb, ub]` and returns `(v, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if variable limits are exceeded. *)
  val newIntVar : {name : string, lb : IntInf.int, ub : IntInf.int} -> t -> int_var * t

  (* `newIntVarFromDomain {name, domain} m` adds an integer variable with `domain` and returns `(v, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if variable or domain limits are exceeded. *)
  val newIntVarFromDomain : {name : string, domain : FdDomain.t} -> t -> int_var * t

  (* `newBoolVar name m` adds a Boolean variable `[0, 1]` named `name` and returns `(b, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if variable limits are exceeded. *)
  val newBoolVar : string -> t -> bool_var * t

  (* `newConstant c m` adds a fixed constant variable `{c}` and returns `(v, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if variable limits are exceeded. *)
  val newConstant : IntInf.int -> t -> int_var * t

  (* `newIntervalVar spec m` adds a mandatory scheduling interval and returns `(iv, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val newIntervalVar : {
    name : string,
    start : linear_expr,
    size : linear_expr,
    endExpr : linear_expr
  } -> t -> interval_var * t

  (* `newOptionalIntervalVar spec m` adds an optional interval gated by `isPresent` and returns `(iv, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val newOptionalIntervalVar : {
    name : string,
    start : linear_expr,
    size : linear_expr,
    endExpr : linear_expr,
    isPresent : bool_var
  } -> t -> interval_var * t

  (* ---- Constraint Builders ---- *)

  (* `addLinearConstraint {expr, lb, ub} m` posts `lb <= expr <= ub` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addLinearConstraint : {expr : linear_expr, lb : IntInf.int, ub : IntInf.int} -> t -> constraint_ref * t

  (* `addLinearConstraintInDomain {expr, domain} m` posts `expr in domain` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addLinearConstraintInDomain : {expr : linear_expr, domain : FdDomain.t} -> t -> constraint_ref * t

  (* `addBoolOr lits m` posts a Boolean disjunction over `lits` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addBoolOr : bool_var list -> t -> constraint_ref * t

  (* `addBoolAnd lits m` posts a Boolean conjunction over `lits` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addBoolAnd : bool_var list -> t -> constraint_ref * t

  (* `addAtMostOne lits m` posts an at-most-one constraint over `lits` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addAtMostOne : bool_var list -> t -> constraint_ref * t

  (* `addExactlyOne lits m` posts an exactly-one constraint over `lits` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addExactlyOne : bool_var list -> t -> constraint_ref * t

  (* `addBoolXor lits m` posts an odd-parity XOR constraint over `lits` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addBoolXor : bool_var list -> t -> constraint_ref * t

  (* `addAllDifferent exprs m` constrains all expressions in `exprs` to be pairwise distinct.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addAllDifferent : linear_expr list -> t -> constraint_ref * t

  (* `addElement {index, exprs, target} m` posts `target = exprs[index]` (0-based) and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addElement : {index : linear_expr, exprs : linear_expr list, target : linear_expr} -> t -> constraint_ref * t

  (* `addAllowedAssignments {exprs, tuples} m` posts a positive table constraint over `tuples`.

     Raises: `CpSatError.Error` (`InvalidConstraint` or `LimitExceeded`) on ragged tuples or limit failure. *)
  val addAllowedAssignments : {exprs : linear_expr list, tuples : IntInf.int list list} -> t -> constraint_ref * t

  (* `addForbiddenAssignments {exprs, tuples} m` posts a negated table constraint forbidding `tuples`.

     Raises: `CpSatError.Error` (`InvalidConstraint` or `LimitExceeded`) on ragged tuples or limit failure. *)
  val addForbiddenAssignments : {exprs : linear_expr list, tuples : IntInf.int list list} -> t -> constraint_ref * t

  (* `addAutomaton spec m` posts a DFA acceptance constraint over `(tail, label, head)` transitions.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addAutomaton : {
    exprs : linear_expr list,
    startingState : IntInf.int,
    finalStates : IntInf.int list,
    transitions : (IntInf.int * IntInf.int * IntInf.int) list
  } -> t -> constraint_ref * t

  (* `addInverse {direct, inverse} m` posts channeling bijection `direct[i] = j <=> inverse[j] = i`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addInverse : {direct : linear_expr list, inverse : linear_expr list} -> t -> constraint_ref * t

  (* `addCircuit arcs m` posts a single Hamiltonian circuit over `(tail, head, lit)` arcs.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addCircuit : (int * int * bool_var) list -> t -> constraint_ref * t

  (* `addMultipleCircuit {arcs, dimensions} m` posts multi-route cycles anchored at depot node `0`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addMultipleCircuit : {
    arcs : (int * int * bool_var) list,
    dimensions : linear_expr list list
  } -> t -> constraint_ref * t

  (* `addNoOverlap intervals m` posts a 1D disjunctive no-overlap constraint over `intervals`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addNoOverlap : interval_var list -> t -> constraint_ref * t

  (* `addNoOverlap2D rects m` posts a 2D non-overlapping rectangles constraint over `(xIv, yIv)` pairs.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addNoOverlap2D : (interval_var * interval_var) list -> t -> constraint_ref * t

  (* `addCumulative {intervals, demands, capacity} m` posts a cumulative resource capacity constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addCumulative : {
    intervals : interval_var list,
    demands : linear_expr list,
    capacity : linear_expr
  } -> t -> constraint_ref * t

  (* `addReservoirConstraint spec m` posts a bounded cumulative reservoir level constraint.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addReservoirConstraint : {
    times : linear_expr list,
    levelChanges : linear_expr list,
    activeLiterals : bool_var list,
    minLevel : IntInf.int,
    maxLevel : IntInf.int
  } -> t -> constraint_ref * t

  (* `addMultiplicationEquality {target, exprs} m` posts `target = prod exprs` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addMultiplicationEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t

  (* `addDivisionEquality {target, numerator, denominator} m` posts `target = trunc(numerator / denominator)`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addDivisionEquality : {
    target : linear_expr,
    numerator : linear_expr,
    denominator : linear_expr
  } -> t -> constraint_ref * t

  (* `addModuloEquality {target, dividend, modulus} m` posts `target = rem(dividend, modulus)`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addModuloEquality : {
    target : linear_expr,
    dividend : linear_expr,
    modulus : linear_expr
  } -> t -> constraint_ref * t

  (* `addMaxEquality {target, exprs} m` posts `target = max exprs` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addMaxEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t

  (* `addMinEquality {target, exprs} m` posts `target = min exprs` and returns `(cid, m')`.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if constraint limits are exceeded. *)
  val addMinEquality : {target : linear_expr, exprs : linear_expr list} -> t -> constraint_ref * t

  (* ---- Objective, Strategy, Hint, Assumptions, Reification & Conversions ---- *)

  (* `minimize expr m` sets the exact integer objective to minimize `expr`. *)
  val minimize : linear_expr -> t -> t

  (* `maximize expr m` sets the exact integer objective to maximize `expr`. *)
  val maximize : linear_expr -> t -> t

  (* `addDecisionStrategy spec m` appends an explicit branching strategy over `variables`. *)
  val addDecisionStrategy : {
    variables : int_var list,
    varSelection : CpModel.var_selection,
    domainReduction : CpModel.domain_reduction
  } -> t -> t

  (* `addHint (v, value) m` records or updates a solution hint for variable `v` in `m`. *)
  val addHint : (int_var * IntInf.int) -> t -> t

  (* `addAssumptions lits m` appends unit assumption literals `lits` to `m`. *)
  val addAssumptions : bool_var list -> t -> t

  (* `onlyEnforceIf (cid, lits) m` attaches half-reification enforcement literals `lits` to constraint `cid`.

     Raises: `CpSatError.Error` with `CpSatError.InvalidConstraint` if `cid` is out of range. *)
  val onlyEnforceIf : (constraint_ref * bool_var list) -> t -> t

  (* `toCpModel m` materializes `m` as a Layer 1 `CpModel.t`. *)
  val toCpModel : t -> CpModel.t

  (* `fromCpModel model` wraps an existing Layer 1 `CpModel.t` into an `OrToolsCpModel.t`. *)
  val fromCpModel : CpModel.t -> t
end
