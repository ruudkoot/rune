(* Immutable composable optimization modelling suite (`OptModel.t`) backing
   NAG `E04` NOMS (`e04ra`-`e04zz`). Supports linear, quadratic, second-order
   cone, semidefinite, bilinear matrix inequality, integer/binary, and
   nonlinear objectives and constraints with zero mutable handle state,
   automatic problem classification, and conic solver dispatch.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` Optimization Modelling Suite
   (`e04ra`-`e04zz`); JuMP `Model`; CVXPY `Problem`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_LP`, `OPT_QP`, `OPT_SOCP`, `OPT_SDP`, `OPT_CODEC` *)
signature OPT_MODEL =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Abstract immutable optimization model handle (purely functional, zero mutable refs). *)
  type t

  (* Integrality classification of a decision variable shared with `OptMilp.var_kind`. *)
  datatype var_kind = datatype OptMilp.var_kind

  (* Automatically inferred mathematical programming problem class. *)
  datatype problem_class =
      ClassLp      (* Linear program (continuous, linear objective and constraints). *)
    | ClassQp      (* Quadratic program (continuous, quadratic objective, linear constraints). *)
    | ClassQcqp    (* Quadratically constrained quadratic program. *)
    | ClassSocp    (* Second-order cone program (including rotated cones and mixed QCQP/SOCP). *)
    | ClassSdp     (* Semidefinite program with linear matrix inequalities. *)
    | ClassBmiSdp  (* Semidefinite program containing bilinear matrix inequalities. *)
    | ClassNlp     (* Continuous nonlinear program with nonlinear objective or constraints. *)
    | ClassMilp    (* Mixed-integer linear program. *)
    | ClassMiqp    (* Mixed-integer quadratic or conic program. *)
    | ClassMinlp   (* Mixed-integer nonlinear program. *)

  (* Typed solver option value attached to a model via `setOption`. *)
  datatype option_val =
      OptInt of int        (* Integer option (e.g., `"maxIter"`). *)
    | OptReal of real      (* Floating-point option (e.g., `"tolFeas"`, `"tolGap"`). *)
    | OptBool of bool      (* Boolean option (e.g., `"presolve"`, `"scale"`). *)
    | OptString of string  (* String option (e.g., `"method"`). *)

  (* Second-order cone geometry selector for `addSocCon`. *)
  datatype soc_kind =
      StandardSoc  (* Lorentz cone `(a x + b)_0 >= ||(a x + b)_{1..}||_2` (`dim >= 2`). *)
    | RotatedSoc   (* Rotated cone `2 (a x + b)_0 (a x + b)_1 >= ||(a x + b)_{2..}||_2^2` (`dim >= 3`). *)

  (* Linear constraint `lower <= sum_j coeff_j * x_j <= upper`. *)
  type lin_con = {
    name : string,              (* Human-readable constraint name. *)
    coeffs : (int * real) list, (* Sparse `(varIdx, coeff)` linear terms. *)
    lower : real,               (* Lower bound (`Real.negInf` if unbounded below). *)
    upper : real                (* Upper bound (`Real.posInf` if unbounded above). *)
  }

  (* Quadratic constraint `lower <= 0.5 x^T q x + lin^T x <= upper`. *)
  type quad_con = {
    name : string,              (* Human-readable constraint name. *)
    q : SparseMat.f64,          (* Symmetric `[n, n]` quadratic matrix `Q`. *)
    lin : (int * real) list,    (* Sparse `(varIdx, coeff)` linear terms. *)
    lower : real,               (* Lower bound (`Real.negInf` if unbounded below). *)
    upper : real                (* Upper bound (`Real.posInf` if unbounded above). *)
  }

  (* Second-order cone constraint `a * x + b in K` (`StandardSoc` or `RotatedSoc`). *)
  type soc_con = {
    name : string,       (* Human-readable cone constraint name. *)
    kind : soc_kind,     (* `StandardSoc` (`Q_k`) or `RotatedSoc` (`Q_k^r`). *)
    a : SparseMat.f64,   (* Affine map matrix `[k, n]`. *)
    b : RealVector.vector (* Constant offset vector of length `k`. *)
  }

  (* Linear or bilinear matrix inequality `f0 + sum_i x_i f_i + sum_{i,j} x_i x_j b_{ij} >= 0` (PSD). *)
  type sdp_con = {
    name : string,                        (* Human-readable matrix inequality name. *)
    dim : int,                            (* Symmetric matrix dimension `d >= 1`. *)
    f0 : Tensor.f64,                      (* Constant symmetric `[d, d]` matrix `F_0`. *)
    fi : (int * Tensor.f64) list,         (* Linear symmetric `[d, d]` terms `(varIdx, F_i)`. *)
    bij : (int * int * Tensor.f64) list   (* Bilinear symmetric `[d, d]` terms `(i, j, B_{ij})`. *)
  }

  (* Nonlinear objective callback bundle with optional analytic gradient and sparse Hessian. *)
  type nonlin_obj = {
    eval : RealVector.vector -> real,                     (* Scalar objective `f(x)`. *)
    grad : (RealVector.vector -> RealVector.vector) option, (* Optional analytic gradient `grad f(x)`. *)
    hess : (RealVector.vector -> SparseMat.f64) option    (* Optional analytic sparse Hessian `H_f(x)`. *)
  }

  (* Nonlinear vector constraint `lower <= eval(x) <= upper` with optional sparse Jacobian. *)
  type nonlin_con = {
    name : string,                                        (* Human-readable nonlinear constraint block name. *)
    dim : int,                                            (* Output vector dimension `m_nl >= 1`. *)
    lower : RealVector.vector,                            (* Lower bounds of length `dim`. *)
    upper : RealVector.vector,                            (* Upper bounds of length `dim`. *)
    eval : RealVector.vector -> RealVector.vector,        (* Vector constraint map `c(x)`. *)
    jac : (RealVector.vector -> SparseMat.f64) option,    (* Optional sparse `[dim, n]` Jacobian callback. *)
    jacPattern : (int * int) list option                  (* Optional `(row, col)` Jacobian sparsity pattern. *)
  }

  (* Compact structural summary of an `OptModel.t`. *)
  type summary = {
    name : string,                (* Model name. *)
    sense : sense,                (* Optimization direction. *)
    numVars : int,                (* Total number of decision variables. *)
    numIntVars : int,             (* Number of `Integer` variables. *)
    numBinVars : int,             (* Number of `Binary` variables. *)
    numLinCons : int,             (* Number of linear constraints. *)
    numQuadCons : int,            (* Number of quadratic constraints. *)
    numSocCons : int,             (* Number of second-order cone constraints. *)
    numSdpCons : int,             (* Number of SDP/BMI matrix inequalities. *)
    hasQuadObj : bool,            (* `true` iff a quadratic objective Hessian is attached. *)
    hasNonlinObj : bool,          (* `true` iff a nonlinear objective callback is attached. *)
    numNonlinCons : int,          (* Number of nonlinear constraint blocks. *)
    problemClass : problem_class  (* Inferred problem classification. *)
  }

  (* Read-only structural snapshot of `OptModel.t` for codecs, formatters, and specialized solvers. *)
  type model_view = {
    name : string,                        (* Model name. *)
    sense : sense,                        (* Optimization direction. *)
    objOffset : real,                     (* Additive constant objective offset. *)
    varNames : string vector,             (* Variable names of length `n`. *)
    varLower : RealVector.vector,         (* Variable lower bounds of length `n`. *)
    varUpper : RealVector.vector,         (* Variable upper bounds of length `n`. *)
    varKinds : var_kind vector,           (* Variable kinds of length `n`. *)
    linObj : RealVector.vector,           (* Linear objective vector of length `n`. *)
    quadObj : SparseMat.f64 option,       (* Optional symmetric `[n, n]` quadratic objective Hessian. *)
    linCons : lin_con vector,             (* Linear constraints in insertion order. *)
    quadCons : quad_con vector,           (* Quadratic constraints in insertion order. *)
    socCons : soc_con vector,             (* Second-order cone constraints in insertion order. *)
    sdpCons : sdp_con vector,             (* SDP/BMI constraints in insertion order. *)
    nonlinObj : nonlin_obj option,        (* Optional nonlinear objective callback bundle. *)
    nonlinCons : nonlin_con vector,       (* Nonlinear constraint blocks in insertion order. *)
    options : (string * option_val) list, (* Attached `(key, value)` solver options. *)
    limits : OptLimits.t                  (* Active resource limits attached to the model. *)
  }

  (* Unified solution record returned by `solveConic`. *)
  type solution = {
    status : status,              (* Solver termination outcome. *)
    problemClass : problem_class, (* Dispatched problem class. *)
    objVal : real,                (* Primal objective value at `x`. *)
    x : RealVector.vector,        (* Optimal decision vector of length `n`. *)
    yLin : RealVector.vector,     (* Dual multipliers for linear constraints (length `numLinCons` or `0`). *)
    zVars : RealVector.vector,    (* Reduced costs / bound multipliers for variables (length `n` or `0`). *)
    sdpPrimals : Tensor.f64 list, (* Evaluated SDP/BMI slack matrices `G_k(x)` (empty for non-SDP). *)
    sdpDuals : Tensor.f64 list,   (* Dual PSD multiplier matrices `U_k >= 0` (empty for non-SDP). *)
    primalRes : real,             (* Primal feasibility residual. *)
    dualRes : real,               (* Dual stationarity residual. *)
    dualityGap : real,            (* Relative primal-dual / complementarity gap. *)
    iterations : int              (* Total solver iterations performed. *)
  }

  (* ---- MathOpt Algebraic Extensions, Incremental Edits & Callbacks ---- *)

  (* Indicator constraint `x[indicatorVar] = (if activateOnZero then 0 else 1) => lower <= coeffs^T x <= upper`. *)
  type indicator_con = {
    name : string,              (* Human-readable indicator constraint name. *)
    indicatorVar : int,         (* Binary indicator variable index (`0..n-1`). *)
    activateOnZero : bool,      (* If `true`, enforces the constraint when `x[indicatorVar] = 0`; else when `= 1`. *)
    coeffs : (int * real) list, (* Sparse `(varIdx, coeff)` terms of the implied linear constraint. *)
    lower : real,               (* Implied linear lower bound (`Real.negInf` if unbounded below). *)
    upper : real                (* Implied linear upper bound (`Real.posInf` if unbounded above). *)
  }

  (* Special Ordered Set (`SOS1` or `SOS2`) constraint over ordered variables and distinct weights. *)
  type sos_con = {
    name : string,        (* Human-readable SOS constraint name. *)
    vars : int vector,    (* Variable indices participating in the SOS set. *)
    weights : real vector (* Distinct ordering weights (empty for default `1.0, 2.0, ...`). *)
  }

  (* Auxiliary objective for hierarchical lexicographic multi-objective optimization. *)
  type aux_objective = {
    name : string,              (* Human-readable objective name. *)
    priority : int,             (* Non-negative priority level (lower number is solved first). *)
    sense : sense,              (* Optimization direction (`Minimize` or `Maximize`). *)
    coeffs : (int * real) list, (* Sparse `(varIdx, coeff)` linear objective terms. *)
    offset : real,              (* Additive constant objective offset. *)
    absTol : real,              (* Allowed absolute degradation (`>= 0.0`) when optimizing lower priorities. *)
    relTol : real               (* Allowed relative degradation (`>= 0.0`) when optimizing lower priorities. *)
  }

  (* Incremental model edit applied via `applyEdits` while preserving stable variable and constraint IDs. *)
  datatype model_edit =
      UpdateVarBounds of {idx : int, lower : real, upper : real}        (* Replace bounds of variable `idx`. *)
    | UpdateVarKind of {idx : int, kind : var_kind}                     (* Change integrality kind of variable `idx`. *)
    | UpdateLinObjCoeff of {idx : int, coeff : real}                    (* Set linear objective coefficient of `idx`. *)
    | UpdateLinConBounds of {conIdx : int, lower : real, upper : real}  (* Replace bounds of linear constraint `conIdx`. *)
    | UpdateLinConCoeff of {conIdx : int, varIdx : int, coeff : real}   (* Set matrix entry `(conIdx, varIdx)` to `coeff`. *)
    | AddVarsEdit of {
        count : int,
        names : string list option,
        lower : real,
        upper : real,
        kind : var_kind
      }                                                                 (* Append new variables with monotonic IDs. *)
    | AddLinConEdit of lin_con                                          (* Append a new linear constraint. *)
    | DeleteVar of int                                                  (* Mask and fix variable `idx` to zero. *)
    | DeleteLinCon of int                                               (* Relax and delete linear constraint `conIdx`. *)

  (* Warm-start primal solution hint and optional simplex basis attached via `setWarmHint`. *)
  type warm_hint = {
    primal : RealVector.vector option, (* Optional primal starting point / MIP solution hint of length `n`. *)
    basis : OptLp.warm_basis option    (* Optional prior LP simplex basis status for warm-started solves. *)
  }

  (* Solver event delivered to a pure functional callback, shared with `OptMilp.callback_event`. *)
  datatype callback_event = datatype OptMilp.callback_event

  (* Algebraic action returned by a pure functional callback, shared with `OptMilp.callback_action`. *)
  datatype callback_action = datatype OptMilp.callback_action

  (* Per-solve arguments passed to a pluggable optimization backend via `solveWithBackend`. *)
  type backend_args = {
    x0 : RealVector.vector option,                   (* Optional primal starting point or MIP hint. *)
    callback : (callback_event -> callback_action) option (* Optional functional solver callback. *)
  }

  (* Pluggable acyclic solver backend record invoked by `solveWithBackend`. *)
  type backend = {
    name : string,                  (* Human-readable backend identifier (e.g., `"glop"`, `"cpsat"`). *)
    solve : t * backend_args -> solution (* Pure solve function mapping `(model, args)` to a `solution`. *)
  }

  (* ---- Immutable Model Construction & Modification ---- *)

  (* `empty ()` creates an empty `Minimize` optimization model with zero variables and `OptLimits.default`. *)
  val empty : unit -> t

  (* `withName (name, m)` returns a copy of `m` with model name set to `name`. *)
  val withName : string * t -> t

  (* `withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing resource limits `lim`.

     Raises: `OptError.Error` (`LimitExceeded`) if `lim` is invalid or `m` already exceeds `lim`. *)
  val withLimits : OptLimits.t * t -> t

  (* `setSense (s, m)` returns a copy of `m` with optimization sense `s`. *)
  val setSense : sense * t -> t

  (* `addVars spec m` appends `count` variables with bounds `[lower, upper]` and `kind`, returning a new model.

     When `kind = Binary`, bounds are tightened to `[max(0.0, lower), min(1.0, upper)]`.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addVars : {
    count : int,
    names : string list option,
    lower : real,
    upper : real,
    kind : var_kind
  } -> t -> t

  (* `setBounds {idx, lower, upper} m` updates the bounds of variable `idx`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setBounds : {idx : int, lower : real, upper : real} -> t -> t

  (* `setAllBounds {lower, upper} m` replaces bounds for all variables in `m`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setAllBounds : {lower : RealVector.vector, upper : RealVector.vector} -> t -> t

  (* `setVarKind {idx, kind} m` sets variable `idx` to `Continuous`, `Integer`, or `Binary`.

     Raises: `OptError.Error` (`ShapeMismatch`) if `idx` is out of range. *)
  val setVarKind : {idx : int, kind : var_kind} -> t -> t

  (* `setLinObj {coeffs, offset} m` sets the dense linear objective `coeffs^T x + offset`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setLinObj : {coeffs : RealVector.vector, offset : real} -> t -> t

  (* `setLinObjSparse {coeffs, offset} m` sets the linear objective from sparse `(varIdx, coeff)` pairs.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setLinObjSparse : {coeffs : (int * real) list, offset : real} -> t -> t

  (* `setQuadObj q m` attaches symmetric `[n, n]` quadratic Hessian `q` (`0.5 x^T q x`), returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val setQuadObj : SparseMat.f64 -> t -> t

  (* `addLinCon con m` appends linear constraint `con`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addLinCon : lin_con -> t -> t

  (* `addQuadCon con m` appends quadratic constraint `con`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addQuadCon : quad_con -> t -> t

  (* `addSocCon con m` appends second-order cone constraint `con`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSocCon : soc_con -> t -> t

  (* `addSdpCon con m` appends linear or bilinear matrix inequality `con`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSdpCon : sdp_con -> t -> t

  (* `setNonlinObj obj m` attaches nonlinear objective callback bundle `obj`, returning a new model. *)
  val setNonlinObj : nonlin_obj -> t -> t

  (* `setNonlinCon con m` appends nonlinear constraint block `con`, returning a new model.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val setNonlinCon : nonlin_con -> t -> t

  (* `addNonlinCon con m` appends nonlinear constraint block `con`, returning a new model.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addNonlinCon : nonlin_con -> t -> t

  (* `setOption (key, value) m` attaches or overwrites solver option `key` in `m`, returning a new model. *)
  val setOption : string * option_val -> t -> t

  (* `getOption (key, m)` returns `SOME value` if option `key` is set on `m`, else `NONE`. *)
  val getOption : string * t -> option_val option

  (* ---- Inspection, Classification & Conic Dispatch ---- *)

  (* `classToString cls` returns the canonical human-readable name of problem class `cls`. *)
  val classToString : problem_class -> string

  (* `classify m` infers the tightest mathematical programming class of model `m`. *)
  val classify : t -> problem_class

  (* `summary m` returns compact counts and classification metadata for `m`. *)
  val summary : t -> summary

  (* `inspect m` returns a complete immutable `model_view` snapshot of `m`. *)
  val inspect : t -> model_view

  (* `solveConic m` dispatches LP, QP, QCQP, SOCP, SDP, and BMI-SDP models to their matching solver.

     Equivalents: NAG `E04` NOMS dispatcher (`e04mt`, `e04nf`, `e04pt`, `e04sv`).

     Raises: `OptError.Error` (`UnsupportedProblemClass` for integer or general nonlinear models, or solver validation errors). *)
  val solveConic : t -> solution

  (* `solve m` automatically classifies `m` and dispatches all problem classes (`LP`, `QP`, `QCQP`, `SOCP`, `SDP`, `BMI-SDP`, `NLP`, `MILP`, `MIQP`, `MINLP`).

     Equivalents: NAG `E04`/`H` universal NOMS dispatcher (`e04mt`, `e04nf`, `e04pt`, `e04st`, `e04sr`, `e04sv`, `h02bk`, `h02da`).

     Raises: `OptError.Error` on model validation, limit, or solver failures. *)
  val solve : t -> solution

  (* `solveWithStart x0 m` solves `m` using universal dispatch with initial primal guess `x0` for NLP, MINLP, and BMI-SDP classes.

     Raises: `OptError.Error` (`ShapeMismatch`, `NonFiniteInput`, or solver validation errors). *)
  val solveWithStart : RealVector.vector -> t -> solution

  (* ---- MathOpt Extensions: Indicators, SOS1/2, Multi-Objective, Edits & Callbacks ---- *)

  (* `addIndicatorCon con m` appends indicator constraint `con` to `m`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addIndicatorCon : indicator_con -> t -> t

  (* `indicatorCons m` returns all indicator constraints attached to `m` in insertion order. *)
  val indicatorCons : t -> indicator_con vector

  (* `addSos1Con con m` appends SOS1 constraint `con` to `m`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSos1Con : sos_con -> t -> t

  (* `addSos2Con con m` appends SOS2 constraint `con` to `m`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSos2Con : sos_con -> t -> t

  (* `sos1Cons m` returns all SOS1 constraints attached to `m` in insertion order. *)
  val sos1Cons : t -> sos_con vector

  (* `sos2Cons m` returns all SOS2 constraints attached to `m` in insertion order. *)
  val sos2Cons : t -> sos_con vector

  (* `addAuxObjective obj m` appends prioritized auxiliary objective `obj` to `m`, returning a new model.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val addAuxObjective : aux_objective -> t -> t

  (* `auxObjectives m` returns all auxiliary objectives attached to `m` in insertion order. *)
  val auxObjectives : t -> aux_objective vector

  (* `applyEdits edits m` applies incremental edits `edits` to `m` while preserving stable IDs.

     Deleted variables are fixed to zero and masked while keeping existing variable and constraint IDs
     unchanged.

     Equivalents: Google OR-Tools `MathOpt` (`ModelUpdateProto`).

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val applyEdits : model_edit list -> t -> t

  (* `setWarmHint hint m` attaches primal solution hint and optional simplex basis `hint` to `m`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setWarmHint : warm_hint -> t -> t

  (* `warmHint m` returns the attached warm-start hint of `m`, or `NONE` if unset. *)
  val warmHint : t -> warm_hint option

  (* `solveWithCallback cb m` solves `m` invoking functional callback `cb` at MIP and LP events.

     Supports lazy-constraint separation (`AddLazyConstraints`), user cutting planes (`AddUserCuts`),
     primal hints (`AddHint`), and early termination (`Terminate`).

     Equivalents: Google OR-Tools `MathOpt` solver callbacks.

     Raises: `OptError.Error` on model validation, limit, or solver failures. *)
  val solveWithCallback : (callback_event -> callback_action) -> t -> solution

  (* `solveWithBackend backend args m` validates `args` and dispatches `m` to pluggable `backend`.

     Enables acyclic multi-backend dispatchers (such as `OptDispatch`) to solve `OptModel.t` without
     introducing cyclic dependencies on higher-level solver libraries.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`) if `x0` in `args` is invalid. *)
  val solveWithBackend : backend -> backend_args -> t -> solution
end
