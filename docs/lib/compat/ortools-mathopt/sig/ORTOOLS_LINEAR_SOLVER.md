# signature ORTOOLS_LINEAR_SOLVER

[Google OR-Tools MathOpt and Linear Solver Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_LINEAR_SOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/mathopt/ortools\_linear\_solver\_sig.sml](../../../../../lib/compat/ortools/mathopt/ortools_linear_solver_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_LINEAR_SOLVER
structure OrToolsLinearSolver :> ORTOOLS_LINEAR_SOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsLinearSolver`](../str/OrToolsLinearSolver.md) | Shallow vendor-isolated Google OR-Tools v10.0 legacy `MPSolver` and `model_builder` compatibility facade delegating 100% to `OptModel`, `OptCodec`, `OptProto`, `OptDispatch`, and `OptIis`. | [lib/compat/ortools/mathopt/ortools\_linear\_solver.sml](../../../../../lib/compat/ortools/mathopt/ortools_linear_solver.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 legacy `MPSolver` and
`model_builder` compatibility facade.

Provides pure immutable handle-passing `MPSolver` construction, coefficient
and objective editing, solving, LP/MPS/MPModelProto export and import, and
IIS computation delegating 100% to [`OptModel`](../../../math/opt/str/OptModel.md), [`OptCodec`](../../../math/opt/str/OptCodec.md), [`OptProto`](../../../math/opt-io/str/OptProto.md),
[`OptDispatch`](../../../math/combopt/str/OptDispatch.md), and [`OptIis`](../../../math/opt/str/OptIis.md).

**Equivalents** Google OR-Tools v10.0 `ortools/linear_solver` (`MPSolver`,
`MPVariable`, `MPConstraint`, `MPObjective`, `MPModelProto`) and
`ortools/model_builder` (`ModelBuilder`).

## Contents

[Types](#types) &middot;
[Solver Lifecycle &amp; Introspection](#solver-lifecycle--introspection) &middot;
[Variables, Constraints &amp; Objective](#variables-constraints--objective) &middot;
[Solving &amp; Solution Accessors](#solving--solution-accessors) &middot;
[LP/MPS Export, MPModelProto Interchange &amp; IIS](#lpmps-export-mpmodelproto-interchange--iis)

## Interface

<pre>
signature ORTOOLS_LINEAR_SOLVER =
sig
  type <a href="#type-solver">solver</a>
  type <a href="#type-var_id">var_id</a> = int
  type <a href="#type-con_id">con_id</a> = int
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-solver_id">solver_id</a> =
      <a href="#con-glop">Glop</a>
    | <a href="#con-pdlp">Pdlp</a>
    | <a href="#con-scip">Scip</a>
    | <a href="#con-highs">Highs</a>
    | <a href="#con-sat">Sat</a>
    | <a href="#con-bop">Bop</a>
    | <a href="#con-cbc">Cbc</a>
    | <a href="#con-clp">Clp</a>
    | <a href="#con-auto">Auto</a>
  type <a href="#type-solution">solution</a> = OptModel.solution
  type <a href="#type-iis_result">iis_result</a> = OptIis.iis
  val <a href="#val-solveridtostring">solverIdToString</a> : solver_id -&gt; string
  val <a href="#val-solveridfromstring">solverIdFromString</a> : string -&gt; solver_id option
  val <a href="#val-createsolver">createSolver</a> : solver_id -&gt; solver
  val <a href="#val-createsolverfromname">createSolverFromName</a> : string -&gt; solver
  val <a href="#val-withname">withName</a> : string * solver -&gt; solver
  val <a href="#val-solverid">solverId</a> : solver -&gt; solver_id
  val <a href="#val-numvariables">numVariables</a> : solver -&gt; int
  val <a href="#val-numconstraints">numConstraints</a> : solver -&gt; int
  val <a href="#val-makenumvar">makeNumVar</a> : {<a href="#fld-makenumvar.name">name</a> : string, <a href="#fld-makenumvar.lower">lower</a> : real, <a href="#fld-makenumvar.upper">upper</a> : real} -&gt; solver -&gt; var_id * solver
  val <a href="#val-makeintvar">makeIntVar</a> : {<a href="#fld-makeintvar.name">name</a> : string, <a href="#fld-makeintvar.lower">lower</a> : real, <a href="#fld-makeintvar.upper">upper</a> : real} -&gt; solver -&gt; var_id * solver
  val <a href="#val-makeboolvar">makeBoolVar</a> : string -&gt; solver -&gt; var_id * solver
  val <a href="#val-setvariablebounds">setVariableBounds</a> : {<a href="#fld-setvariablebounds.var">var</a> : var_id, <a href="#fld-setvariablebounds.lower">lower</a> : real, <a href="#fld-setvariablebounds.upper">upper</a> : real} -&gt; solver -&gt; solver
  val <a href="#val-addconstraint">addConstraint</a> : {<a href="#fld-addconstraint.name">name</a> : string, <a href="#fld-addconstraint.lower">lower</a> : real, <a href="#fld-addconstraint.upper">upper</a> : real} -&gt; solver -&gt; con_id * solver
  val <a href="#val-setconstraintbounds">setConstraintBounds</a> : {<a href="#fld-setconstraintbounds.con">con</a> : con_id, <a href="#fld-setconstraintbounds.lower">lower</a> : real, <a href="#fld-setconstraintbounds.upper">upper</a> : real} -&gt; solver -&gt; solver
  val <a href="#val-setcoefficient">setCoefficient</a> : {<a href="#fld-setcoefficient.con">con</a> : con_id, <a href="#fld-setcoefficient.var">var</a> : var_id, <a href="#fld-setcoefficient.coeff">coeff</a> : real} -&gt; solver -&gt; solver
  val <a href="#val-setobjectivecoefficient">setObjectiveCoefficient</a> : {<a href="#fld-setobjectivecoefficient.var">var</a> : var_id, <a href="#fld-setobjectivecoefficient.coeff">coeff</a> : real} -&gt; solver -&gt; solver
  val <a href="#val-setobjectiveoffset">setObjectiveOffset</a> : real -&gt; solver -&gt; solver
  val <a href="#val-setminimization">setMinimization</a> : solver -&gt; solver
  val <a href="#val-setmaximization">setMaximization</a> : solver -&gt; solver
  val <a href="#val-solve">solve</a> : solver -&gt; solution
  val <a href="#val-solvewithlimits">solveWithLimits</a> : OptLimits.t -&gt; solver -&gt; solution
  val <a href="#val-objectivevalue">objectiveValue</a> : solution -&gt; real
  val <a href="#val-variablevalue">variableValue</a> : solution * var_id -&gt; real
  val <a href="#val-dualvalue">dualValue</a> : solution * con_id -&gt; real
  val <a href="#val-reducedcost">reducedCost</a> : solution * var_id -&gt; real
  val <a href="#val-exportmodelaslpformat">exportModelAsLpFormat</a> : solver -&gt; string
  val <a href="#val-exportmodelasmpsformat">exportModelAsMpsFormat</a> : solver -&gt; string
  val <a href="#val-exportmodeltoproto">exportModelToProto</a> : solver -&gt; Word8Vector.vector
  val <a href="#val-loadmodelfromproto">loadModelFromProto</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; solver -&gt; solver
  val <a href="#val-computeinfeasiblesubsystem">computeInfeasibleSubsystem</a> : solver -&gt; iis_result
  val <a href="#val-tooptmodel">toOptModel</a> : solver -&gt; OptModel.t
  val <a href="#val-fromoptmodel">fromOptModel</a> : solver_id * OptModel.t -&gt; solver
end
</pre>

## Types

### <a name="type-solver"></a>`solver`

```sml
type solver
```

Pure immutable `MPSolver` handle wrapping a solver selector and [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t).

### <a name="type-var_id"></a>`var_id`

```sml
type var_id = int
```

0-based decision variable identifier (`MPVariable` handle index).

### <a name="type-con_id"></a>`con_id`

```sml
type con_id = int
```

0-based linear constraint identifier (`MPConstraint` handle index).

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome replicated from [`OptLp.status`](../../../math/opt/sig/OPT_LP.md#type-status).

### <a name="type-solver_id"></a>`solver_id`

```sml
datatype solver_id =
    Glop
  | Pdlp
  | Scip
  | Highs
  | Sat
  | Bop
  | Cbc
  | Clp
  | Auto
```

Legacy `MPSolver` backend identifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-glop"></a>`Glop` |  | Google Glop revised simplex LP solver (`"GLOP"`). |
| <a name="con-pdlp"></a>`Pdlp` |  | First-order Primal-Dual Hybrid Gradient LP solver (`"PDLP"`). |
| <a name="con-scip"></a>`Scip` |  | SCIP-compatible branch-and-cut LP/MILP solver (`"SCIP"`). |
| <a name="con-highs"></a>`Highs` |  | HiGHS-compatible branch-and-cut LP/MILP solver (`"HIGHS"`). |
| <a name="con-sat"></a>`Sat` |  | CP-SAT integer programming solver (`"SAT"` / `"CP_SAT"`). |
| <a name="con-bop"></a>`Bop` |  | Pure 0-1 integer programming solver (`"BOP"`). |
| <a name="con-cbc"></a>`Cbc` |  | CBC-compatible branch-and-cut MILP solver (`"CBC"`). |
| <a name="con-clp"></a>`Clp` |  | CLP-compatible simplex LP solver (`"CLP"`). |
| <a name="con-auto"></a>`Auto` |  | Automatic backend selection (`"AUTO"`). |

### <a name="type-solution"></a>`solution`

```sml
type solution = OptModel.solution
```

Complete solve result ([`OptModel.solution`](../../../math/opt/sig/OPT_MODEL.md#type-solution)) queried via `MPSolver` accessors.

### <a name="type-iis_result"></a>`iis_result`

```sml
type iis_result = OptIis.iis
```

Certified infeasible subsystem ([`OptIis.iis`](../../../math/opt/sig/OPT_IIS.md#type-iis)).

## Solver Lifecycle &amp; Introspection

### <a name="val-solveridtostring"></a>`solverIdToString`

```sml
val solverIdToString : solver_id -> string
```

`solverIdToString sid` returns the canonical uppercase `MPSolver` backend name for `sid`.

### <a name="val-solveridfromstring"></a>`solverIdFromString`

```sml
val solverIdFromString : string -> solver_id option
```

`solverIdFromString name` parses a case-insensitive `MPSolver` backend name into `SOME sid` or `NONE`.

### <a name="val-createsolver"></a>`createSolver`

```sml
val createSolver : solver_id -> solver
```

`createSolver sid` creates an empty immutable `MPSolver` configured for backend `sid`.

**Equivalents** Google OR-Tools `MPSolver::CreateSolver`.

### <a name="val-createsolverfromname"></a>`createSolverFromName`

```sml
val createSolverFromName : string -> solver
```

`createSolverFromName name` creates an immutable `MPSolver` from backend string `name`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`) if `name` is not a recognized backend identifier.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * solver -> solver
```

`withName (name, s)` returns a copy of `s` with its underlying model name set to `name`.

### <a name="val-solverid"></a>`solverId`

```sml
val solverId : solver -> solver_id
```

`solverId s` returns the configured [`solver_id`](#type-solver_id) of `s`.

### <a name="val-numvariables"></a>`numVariables`

```sml
val numVariables : solver -> int
```

`numVariables s` returns the number of decision variables created in `s`.

### <a name="val-numconstraints"></a>`numConstraints`

```sml
val numConstraints : solver -> int
```

`numConstraints s` returns the number of linear constraints created in `s`.

## Variables, Constraints &amp; Objective

### <a name="val-makenumvar"></a>`makeNumVar`

```sml
val makeNumVar : {name : string, lower : real, upper : real} -> solver -> var_id * solver
```

`makeNumVar {name, lower, upper} s` appends a continuous variable and returns `(varId, s')`.

**Equivalents** Google OR-Tools `MPSolver::MakeNumVar`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makenumvar.name"></a>`name` | `string` |  |
| <a name="fld-makenumvar.lower"></a>`lower` | `real` |  |
| <a name="fld-makenumvar.upper"></a>`upper` | `real` |  |

### <a name="val-makeintvar"></a>`makeIntVar`

```sml
val makeIntVar : {name : string, lower : real, upper : real} -> solver -> var_id * solver
```

`makeIntVar {name, lower, upper} s` appends an integer variable and returns `(varId, s')`.

**Equivalents** Google OR-Tools `MPSolver::MakeIntVar`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeintvar.name"></a>`name` | `string` |  |
| <a name="fld-makeintvar.lower"></a>`lower` | `real` |  |
| <a name="fld-makeintvar.upper"></a>`upper` | `real` |  |

### <a name="val-makeboolvar"></a>`makeBoolVar`

```sml
val makeBoolVar : string -> solver -> var_id * solver
```

`makeBoolVar name s` appends a binary variable with bounds `[0, 1]` and returns `(varId, s')`.

**Equivalents** Google OR-Tools `MPSolver::MakeBoolVar`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`LimitExceeded`) if variable count exceeds `maxVars`.

### <a name="val-setvariablebounds"></a>`setVariableBounds`

```sml
val setVariableBounds : {var : var_id, lower : real, upper : real} -> solver -> solver
```

`setVariableBounds {var, lower, upper} s` replaces the bounds of variable `var`, returning a new solver.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setvariablebounds.var"></a>`var` | `var_id` |  |
| <a name="fld-setvariablebounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setvariablebounds.upper"></a>`upper` | `real` |  |

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : {name : string, lower : real, upper : real} -> solver -> con_id * solver
```

`addConstraint {name, lower, upper} s` appends an empty linear constraint row and returns `(conId, s')`.

**Equivalents** Google OR-Tools `MPSolver::MakeRowConstraint`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-setconstraintbounds"></a>`setConstraintBounds`

```sml
val setConstraintBounds : {con : con_id, lower : real, upper : real} -> solver -> solver
```

`setConstraintBounds {con, lower, upper} s` replaces the bounds of constraint `con`, returning a new solver.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setconstraintbounds.con"></a>`con` | `con_id` |  |
| <a name="fld-setconstraintbounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setconstraintbounds.upper"></a>`upper` | `real` |  |

### <a name="val-setcoefficient"></a>`setCoefficient`

```sml
val setCoefficient : {con : con_id, var : var_id, coeff : real} -> solver -> solver
```

`setCoefficient {con, var, coeff} s` sets linear constraint matrix entry `(con, var)` to `coeff`.

Overwrites any prior entry for `(con, var)`; setting `coeff = 0.0` removes the entry.

**Equivalents** Google OR-Tools `MPConstraint::SetCoefficient`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcoefficient.con"></a>`con` | `con_id` |  |
| <a name="fld-setcoefficient.var"></a>`var` | `var_id` |  |
| <a name="fld-setcoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectivecoefficient"></a>`setObjectiveCoefficient`

```sml
val setObjectiveCoefficient : {var : var_id, coeff : real} -> solver -> solver
```

`setObjectiveCoefficient {var, coeff} s` sets the linear objective coefficient of `var` to `coeff`.

**Equivalents** Google OR-Tools `MPObjective::SetCoefficient`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setobjectivecoefficient.var"></a>`var` | `var_id` |  |
| <a name="fld-setobjectivecoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectiveoffset"></a>`setObjectiveOffset`

```sml
val setObjectiveOffset : real -> solver -> solver
```

`setObjectiveOffset offset s` sets the constant additive objective offset of `s`.

**Equivalents** Google OR-Tools `MPObjective::SetOffset`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if `offset` is non-finite.

### <a name="val-setminimization"></a>`setMinimization`

```sml
val setMinimization : solver -> solver
```

`setMinimization s` sets the optimization direction of `s` to `Minimize`.

**Equivalents** Google OR-Tools `MPObjective::SetMinimization`.

### <a name="val-setmaximization"></a>`setMaximization`

```sml
val setMaximization : solver -> solver
```

`setMaximization s` sets the optimization direction of `s` to `Maximize`.

**Equivalents** Google OR-Tools `MPObjective::SetMaximization`.

## Solving &amp; Solution Accessors

### <a name="val-solve"></a>`solve`

```sml
val solve : solver -> solution
```

`solve s` solves `s` via [`OptDispatch.solve`](../../../math/combopt/sig/OPT_DISPATCH.md#val-solve) using the backend selected by `solverId s`.

**Equivalents** Google OR-Tools `MPSolver::Solve`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on model validation, class mismatch, or limit failures.

### <a name="val-solvewithlimits"></a>`solveWithLimits`

```sml
val solveWithLimits : OptLimits.t -> solver -> solution
```

`solveWithLimits lim s` solves `s` enforcing resource limits `lim` via [`OptDispatch.solve`](../../../math/combopt/sig/OPT_DISPATCH.md#val-solve).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on invalid limits, model validation, class mismatch, or limit failures.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : solution -> real
```

`objectiveValue sol` returns the objective value reported by `sol`.

**Equivalents** Google OR-Tools `MPObjective::Value`.

### <a name="val-variablevalue"></a>`variableValue`

```sml
val variableValue : solution * var_id -> real
```

`variableValue (sol, var)` returns the primal solution value of variable `var` in `sol`.

**Equivalents** Google OR-Tools `MPVariable::solution_value`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if `var` is out of range of `#x sol`.

### <a name="val-dualvalue"></a>`dualValue`

```sml
val dualValue : solution * con_id -> real
```

`dualValue (sol, con)` returns the dual multiplier of linear constraint `con` in `sol`.

Returns `0.0` when `sol` carries no LP dual vector (e.g., MIP solves).

**Equivalents** Google OR-Tools `MPConstraint::dual_value`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if `con` is negative or out of range of non-empty `#yLin sol`.

### <a name="val-reducedcost"></a>`reducedCost`

```sml
val reducedCost : solution * var_id -> real
```

`reducedCost (sol, var)` returns the reduced cost of variable `var` in `sol`.

Returns `0.0` when `sol` carries no LP reduced-cost vector.

**Equivalents** Google OR-Tools `MPVariable::reduced_cost`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`) if `var` is negative or out of range of non-empty `#zVars sol`.

## LP/MPS Export, MPModelProto Interchange &amp; IIS

### <a name="val-exportmodelaslpformat"></a>`exportModelAsLpFormat`

```sml
val exportModelAsLpFormat : solver -> string
```

`exportModelAsLpFormat s` formats `s` as CPLEX `.lp` text via [`OptCodec.formatLp`](../../../math/opt/sig/OPT_CODEC.md#val-formatlp).

**Equivalents** Google OR-Tools `MPSolver::ExportModelAsLpFormat`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass`) if `s` has quadratic constraints, conic, or nonlinear terms.

### <a name="val-exportmodelasmpsformat"></a>`exportModelAsMpsFormat`

```sml
val exportModelAsMpsFormat : solver -> string
```

`exportModelAsMpsFormat s` formats `s` as free-format MPS text via [`OptCodec.formatMps`](../../../math/opt/sig/OPT_CODEC.md#val-formatmps).

**Equivalents** Google OR-Tools `MPSolver::ExportModelAsMpsFormat`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError` or `UnsupportedProblemClass`).

### <a name="val-exportmodeltoproto"></a>`exportModelToProto`

```sml
val exportModelToProto : solver -> Word8Vector.vector
```

`exportModelToProto s` encodes `s` as an OR-Tools `MPModelProto` wire payload via [`OptProto.encodeMpModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodempmodel).

**Equivalents** Google OR-Tools `MPSolver::ExportModelToProto`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `NonFiniteInput`).

### <a name="val-loadmodelfromproto"></a>`loadModelFromProto`

```sml
val loadModelFromProto : OptLimits.t -> Word8Vector.vector -> solver -> solver
```

`loadModelFromProto lim bytes s` decodes an `MPModelProto` payload via [`OptProto.decodeMpModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodempmodel) into `s`.

Preserves `solverId s` and returns a new immutable [`solver`](#type-solver).

**Equivalents** Google OR-Tools `MPSolver::LoadModelFromProto`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-computeinfeasiblesubsystem"></a>`computeInfeasibleSubsystem`

```sml
val computeInfeasibleSubsystem : solver -> iis_result
```

`computeInfeasibleSubsystem s` extracts a certified IIS for `s` via [`OptDispatch.computeIis`](../../../math/combopt/sig/OPT_DISPATCH.md#val-computeiis).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `LimitExceeded`).

### <a name="val-tooptmodel"></a>`toOptModel`

```sml
val toOptModel : solver -> OptModel.t
```

`toOptModel s` returns the underlying Layer 1 [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t) of `s`.

### <a name="val-fromoptmodel"></a>`fromOptModel`

```sml
val fromOptModel : solver_id * OptModel.t -> solver
```

`fromOptModel (sid, m)` wraps Layer 1 [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t) `m` inside an immutable [`solver`](#type-solver) targeting `sid`.

## See also

`OPT_MODEL`, `OPT_CODEC`, `OPT_PROTO`, `OPT_DISPATCH`, `OPT_IIS`, [`ORTOOLS_MATHOPT`](../sig/ORTOOLS_MATHOPT.md)

---

<sub>Generated by runedoc from lib/compat/ortools/mathopt/ortools\_linear\_solver\_sig.sml; do not edit.</sub>
