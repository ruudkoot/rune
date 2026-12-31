# signature ORTOOLS_MATHOPT

[Google OR-Tools MathOpt and Linear Solver Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_MATHOPT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 53 of 53 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/mathopt/ortools\_mathopt\_sig.sml](../../../../../lib/compat/ortools/mathopt/ortools_mathopt_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_MATHOPT
structure OrToolsMathOpt :> ORTOOLS_MATHOPT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsMathOpt`](../str/OrToolsMathOpt.md) | Shallow vendor-isolated Google OR-Tools v10.0 MathOpt compatibility facade delegating 100% of algebraic modeling, multi-backend dispatch, incremental warm-start sessions, IIS extraction, and Protobuf serialization to `OptModel`, `OptDispatch`, `OptIis`, and `OptProto`. | [lib/compat/ortools/mathopt/ortools\_mathopt.sml](../../../../../lib/compat/ortools/mathopt/ortools_mathopt.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 MathOpt compatibility facade.

Provides a pure immutable handle-passing `MathOpt` model and incremental
solver API delegating 100% of algebraic modeling, multi-backend dispatch,
IIS extraction, and `ModelProto`/`ModelUpdateProto`/`SolveResultProto` wire
codecs to [`OptModel`](../../../math/opt/str/OptModel.md), [`OptDispatch`](../../../math/combopt/str/OptDispatch.md), [`OptIis`](../../../math/opt/str/OptIis.md), and [`OptProto`](../../../math/opt-io/str/OptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/math_opt` (`Model`, `Solve`,
`NewIncrementalSolver`, `ComputeInfeasibleSubsystem`, `ModelProto`,
`ModelUpdateProto`, `SolveResultProto`).

## Contents

[Types](#types) &middot;
[Immutable Model Construction](#immutable-model-construction) &middot;
[Solving, Incremental Sessions &amp; IIS](#solving-incremental-sessions--iis) &middot;
[Protobuf Wire Codecs &amp; Layer 1 Conversions](#protobuf-wire-codecs--layer-1-conversions)

## Interface

<pre>
signature ORTOOLS_MATHOPT =
sig
  type <a href="#type-model">model</a>
  type <a href="#type-incremental_solver">incremental_solver</a>
  type <a href="#type-var_id">var_id</a> = int
  type <a href="#type-con_id">con_id</a> = int
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-var_kind">var_kind</a> = datatype OptMilp.var_kind
  datatype <a href="#type-soc_kind">soc_kind</a> = datatype OptModel.soc_kind
  datatype <a href="#type-model_edit">model_edit</a> = datatype OptModel.model_edit
  datatype <a href="#type-bound_side">bound_side</a> = datatype OptIis.bound_side
  datatype <a href="#type-callback_event">callback_event</a> = datatype OptMilp.callback_event
  datatype <a href="#type-callback_action">callback_action</a> = datatype OptMilp.callback_action
  datatype <a href="#type-solver_type">solver_type</a> =
      <a href="#con-auto">Auto</a>
    | <a href="#con-glop">Glop</a>
    | <a href="#con-pdlp">Pdlp</a>
    | <a href="#con-cpsat">CpSat</a>
    | <a href="#con-highs">Highs</a>
    | <a href="#con-gscip">Gscip</a>
    | <a href="#con-milp">Milp</a>
    | <a href="#con-mincostflow">MinCostFlow</a>
    | <a href="#con-ipm">Ipm</a>
    | <a href="#con-bop">Bop</a>
    | <a href="#con-qp">Qp</a>
    | <a href="#con-socp">Socp</a>
    | <a href="#con-sdp">Sdp</a>
    | <a href="#con-nlp">Nlp</a>
    | <a href="#con-minlp">Minlp</a>
  type <a href="#type-solve_params">solve_params</a> = {
    <a href="#fld-solve_params.limits">limits</a> : OptLimits.t,
    <a href="#fld-solve_params.cplimits">cpLimits</a> : CpSatLimits.t,
    <a href="#fld-solve_params.maxtimesteps">maxTimeSteps</a> : int,
    <a href="#fld-solve_params.maxconflicts">maxConflicts</a> : int,
    <a href="#fld-solve_params.scalefactor">scaleFactor</a> : int,
    <a href="#fld-solve_params.enablenetworkdetection">enableNetworkDetection</a> : bool,
    <a href="#fld-solve_params.callback">callback</a> : (callback_event -&gt; callback_action) option
  }
  type <a href="#type-solve_result">solve_result</a> = OptModel.solution
  type <a href="#type-iis_result">iis_result</a> = OptIis.iis
  val <a href="#val-defaultsolveparams">defaultSolveParams</a> : solve_params
  val <a href="#val-solvertypetostring">solverTypeToString</a> : solver_type -&gt; string
  val <a href="#val-empty">empty</a> : unit -&gt; model
  val <a href="#val-withname">withName</a> : string * model -&gt; model
  val <a href="#val-numvariables">numVariables</a> : model -&gt; int
  val <a href="#val-numlinearconstraints">numLinearConstraints</a> : model -&gt; int
  val <a href="#val-addcontinuousvariable">addContinuousVariable</a> : {<a href="#fld-addcontinuousvariable.name">name</a> : string, <a href="#fld-addcontinuousvariable.lower">lower</a> : real, <a href="#fld-addcontinuousvariable.upper">upper</a> : real} -&gt; model -&gt; var_id * model
  val <a href="#val-addintegervariable">addIntegerVariable</a> : {<a href="#fld-addintegervariable.name">name</a> : string, <a href="#fld-addintegervariable.lower">lower</a> : real, <a href="#fld-addintegervariable.upper">upper</a> : real} -&gt; model -&gt; var_id * model
  val <a href="#val-addbinaryvariable">addBinaryVariable</a> : string -&gt; model -&gt; var_id * model
  val <a href="#val-addlinearconstraint">addLinearConstraint</a> : {
    <a href="#fld-addlinearconstraint.name">name</a> : string,
    <a href="#fld-addlinearconstraint.coeffs">coeffs</a> : (var_id * real) list,
    <a href="#fld-addlinearconstraint.lower">lower</a> : real,
    <a href="#fld-addlinearconstraint.upper">upper</a> : real
  } -&gt; model -&gt; con_id * model
  val <a href="#val-addquadraticconstraint">addQuadraticConstraint</a> : {
    <a href="#fld-addquadraticconstraint.name">name</a> : string,
    <a href="#fld-addquadraticconstraint.q">q</a> : SparseMat.f64,
    <a href="#fld-addquadraticconstraint.lin">lin</a> : (var_id * real) list,
    <a href="#fld-addquadraticconstraint.lower">lower</a> : real,
    <a href="#fld-addquadraticconstraint.upper">upper</a> : real
  } -&gt; model -&gt; con_id * model
  val <a href="#val-addsocconstraint">addSocConstraint</a> : {
    <a href="#fld-addsocconstraint.name">name</a> : string,
    <a href="#fld-addsocconstraint.kind">kind</a> : soc_kind,
    <a href="#fld-addsocconstraint.a">a</a> : SparseMat.f64,
    <a href="#fld-addsocconstraint.b">b</a> : RealVector.vector
  } -&gt; model -&gt; con_id * model
  val <a href="#val-addindicatorconstraint">addIndicatorConstraint</a> : {
    <a href="#fld-addindicatorconstraint.name">name</a> : string,
    <a href="#fld-addindicatorconstraint.indicatorvar">indicatorVar</a> : var_id,
    <a href="#fld-addindicatorconstraint.activateonzero">activateOnZero</a> : bool,
    <a href="#fld-addindicatorconstraint.coeffs">coeffs</a> : (var_id * real) list,
    <a href="#fld-addindicatorconstraint.lower">lower</a> : real,
    <a href="#fld-addindicatorconstraint.upper">upper</a> : real
  } -&gt; model -&gt; con_id * model
  val <a href="#val-addsos1constraint">addSos1Constraint</a> : {
    <a href="#fld-addsos1constraint.name">name</a> : string,
    <a href="#fld-addsos1constraint.vars">vars</a> : var_id vector,
    <a href="#fld-addsos1constraint.weights">weights</a> : real vector
  } -&gt; model -&gt; con_id * model
  val <a href="#val-addsos2constraint">addSos2Constraint</a> : {
    <a href="#fld-addsos2constraint.name">name</a> : string,
    <a href="#fld-addsos2constraint.vars">vars</a> : var_id vector,
    <a href="#fld-addsos2constraint.weights">weights</a> : real vector
  } -&gt; model -&gt; con_id * model
  val <a href="#val-minimize">minimize</a> : {<a href="#fld-minimize.coeffs">coeffs</a> : (var_id * real) list, <a href="#fld-minimize.offset">offset</a> : real} -&gt; model -&gt; model
  val <a href="#val-maximize">maximize</a> : {<a href="#fld-maximize.coeffs">coeffs</a> : (var_id * real) list, <a href="#fld-maximize.offset">offset</a> : real} -&gt; model -&gt; model
  val <a href="#val-setquadraticobjective">setQuadraticObjective</a> : SparseMat.f64 -&gt; model -&gt; model
  val <a href="#val-addauxiliaryobjective">addAuxiliaryObjective</a> : OptModel.aux_objective -&gt; model -&gt; model
  val <a href="#val-setwarmstart">setWarmStart</a> : OptModel.warm_hint -&gt; model -&gt; model
  val <a href="#val-applyedits">applyEdits</a> : model_edit list -&gt; model -&gt; model
  val <a href="#val-solve">solve</a> : solver_type -&gt; solve_params -&gt; model -&gt; solve_result
  val <a href="#val-newincrementalsolver">newIncrementalSolver</a> : solver_type -&gt; solve_params -&gt; model -&gt; incremental_solver
  val <a href="#val-solveincremental">solveIncremental</a> : incremental_solver -&gt; solve_result * incremental_solver
  val <a href="#val-updateandsolve">updateAndSolve</a> : model_edit list * incremental_solver -&gt; solve_result * incremental_solver
  val <a href="#val-incrementalmodel">incrementalModel</a> : incremental_solver -&gt; model
  val <a href="#val-computeinfeasiblesubsystem">computeInfeasibleSubsystem</a> : solver_type -&gt; solve_params -&gt; model -&gt; iis_result
  val <a href="#val-exportmodelproto">exportModelProto</a> : model -&gt; Word8Vector.vector
  val <a href="#val-importmodelproto">importModelProto</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; model
  val <a href="#val-exportupdateproto">exportUpdateProto</a> : model * model_edit list -&gt; Word8Vector.vector
  val <a href="#val-importupdateproto">importUpdateProto</a> : OptLimits.t -&gt; model -&gt; Word8Vector.vector -&gt; model_edit list
  val <a href="#val-exportresultproto">exportResultProto</a> : solve_result -&gt; Word8Vector.vector
  val <a href="#val-importresultproto">importResultProto</a> : OptLimits.t -&gt; model -&gt; Word8Vector.vector -&gt; solve_result
  val <a href="#val-exportiisproto">exportIisProto</a> : iis_result -&gt; Word8Vector.vector
  val <a href="#val-importiisproto">importIisProto</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; iis_result
  val <a href="#val-tooptmodel">toOptModel</a> : model -&gt; OptModel.t
  val <a href="#val-fromoptmodel">fromOptModel</a> : OptModel.t -&gt; model
end
</pre>

## Types

### <a name="type-model"></a>`model`

```sml
type model
```

Pure immutable MathOpt optimization model backed directly by [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t).

### <a name="type-incremental_solver"></a>`incremental_solver`

```sml
type incremental_solver
```

Immutable incremental MathOpt solver session backed by [`OptDispatch.session`](../../../math/combopt/sig/OPT_DISPATCH.md#type-session).

### <a name="type-var_id"></a>`var_id`

```sml
type var_id = int
```

0-based stable decision variable identifier.

### <a name="type-con_id"></a>`con_id`

```sml
type con_id = int
```

0-based stable constraint identifier within its constraint family.

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome replicated from [`OptLp.status`](../../../math/opt/sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction replicated from [`OptLp.sense`](../../../math/opt/sig/OPT_LP.md#type-sense).

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind = datatype OptMilp.var_kind
```

Integrality kind replicated from [`OptMilp.var_kind`](../../../math/opt/sig/OPT_MILP.md#type-var_kind).

### <a name="type-soc_kind"></a>`soc_kind`

```sml
datatype soc_kind = datatype OptModel.soc_kind
```

Second-order cone geometry replicated from [`OptModel.soc_kind`](../../../math/opt/sig/OPT_MODEL.md#type-soc_kind).

### <a name="type-model_edit"></a>`model_edit`

```sml
datatype model_edit = datatype OptModel.model_edit
```

Incremental model edit replicated from [`OptModel.model_edit`](../../../math/opt/sig/OPT_MODEL.md#type-model_edit).

### <a name="type-bound_side"></a>`bound_side`

```sml
datatype bound_side = datatype OptIis.bound_side
```

Variable bound side in an IIS replicated from [`OptIis.bound_side`](../../../math/opt/sig/OPT_IIS.md#type-bound_side).

### <a name="type-callback_event"></a>`callback_event`

```sml
datatype callback_event = datatype OptMilp.callback_event
```

Solver callback event replicated from [`OptMilp.callback_event`](../../../math/opt/sig/OPT_MILP.md#type-callback_event).

### <a name="type-callback_action"></a>`callback_action`

```sml
datatype callback_action = datatype OptMilp.callback_action
```

Solver callback action replicated from [`OptMilp.callback_action`](../../../math/opt/sig/OPT_MILP.md#type-callback_action).

### <a name="type-solver_type"></a>`solver_type`

```sml
datatype solver_type =
    Auto
  | Glop
  | Pdlp
  | CpSat
  | Highs
  | Gscip
  | Milp
  | MinCostFlow
  | Ipm
  | Bop
  | Qp
  | Socp
  | Sdp
  | Nlp
  | Minlp
```

OR-Tools MathOpt solver backend selector mapped onto [`OptDispatch.backend`](../../../math/combopt/sig/OPT_DISPATCH.md#type-backend).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auto"></a>`Auto` |  | Automatic classification and backend selection (`OptDispatch.BackendAuto`). |
| <a name="con-glop"></a>`Glop` |  | Revised simplex LP solver (`OptDispatch.BackendGlop`). |
| <a name="con-pdlp"></a>`Pdlp` |  | Matrix-free first-order PDLP solver (`OptDispatch.BackendPdlp`). |
| <a name="con-cpsat"></a>`CpSat` |  | LCG CP-SAT solver with native indicators (`OptDispatch.BackendCpSat`). |
| <a name="con-highs"></a>`Highs` |  | HiGHS-compatible LP/MILP branch-and-cut solver (`OptDispatch.BackendMilp`). |
| <a name="con-gscip"></a>`Gscip` |  | SCIP-compatible LP/MILP branch-and-cut solver (`OptDispatch.BackendMilp`). |
| <a name="con-milp"></a>`Milp` |  | Native branch-and-cut MILP solver (`OptDispatch.BackendMilp`). |
| <a name="con-mincostflow"></a>`MinCostFlow` |  | Exact integer min-cost network flow LP solver (`OptDispatch.BackendMinCostFlow`). |
| <a name="con-ipm"></a>`Ipm` |  | Mehrotra interior-point LP solver (`OptDispatch.BackendIpm`). |
| <a name="con-bop"></a>`Bop` |  | Pure 0-1 linear binary portfolio optimizer (`OptDispatch.BackendBop`). |
| <a name="con-qp"></a>`Qp` |  | Convex/indefinite QP solver (`OptDispatch.BackendQp`). |
| <a name="con-socp"></a>`Socp` |  | Second-order cone and QCQP solver (`OptDispatch.BackendSocp`). |
| <a name="con-sdp"></a>`Sdp` |  | Semidefinite and BMI-SDP solver (`OptDispatch.BackendSdp`). |
| <a name="con-nlp"></a>`Nlp` |  | Smooth nonlinear programming solver (`OptDispatch.BackendNlp`). |
| <a name="con-minlp"></a>`Minlp` |  | Mixed-integer nonlinear and MIQP solver (`OptDispatch.BackendMinlp`). |

### <a name="type-solve_params"></a>`solve_params`

```sml
type solve_params = {
  limits : OptLimits.t,
  cpLimits : CpSatLimits.t,
  maxTimeSteps : int,
  maxConflicts : int,
  scaleFactor : int,
  enableNetworkDetection : bool,
  callback : (callback_event -> callback_action) option
}
```

MathOpt solve parameters forwarded to [`OptDispatch.options`](../../../math/combopt/sig/OPT_DISPATCH.md#type-options).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_params.limits"></a>`limits` | `OptLimits.t` | Pre-allocation and iteration bounds for `lib/math/opt`. |
| <a name="fld-solve_params.cplimits"></a>`cpLimits` | `CpSatLimits.t` | Resource and search ceilings for `CpSolver` and [`Bop`](#con-bop). |
| <a name="fld-solve_params.maxtimesteps"></a>`maxTimeSteps` | `int` | Maximum solver iterations or IIS checks (`> 0`). |
| <a name="fld-solve_params.maxconflicts"></a>`maxConflicts` | `int` | Maximum CDCL/LCG conflicts for CP-SAT and BOP (`> 0`). |
| <a name="fld-solve_params.scalefactor"></a>`scaleFactor` | `int` | Integer scaling factor for fractional CP-SAT/MCF terms (`> 0`). |
| <a name="fld-solve_params.enablenetworkdetection"></a>`enableNetworkDetection` | `bool` | Enable automatic network-flow LP detection under [`Auto`](#con-auto). |
| <a name="fld-solve_params.callback"></a>`callback` | `(callback_event -> callback_action) option` | Optional pure functional MIP/LP solver callback. |

### <a name="type-solve_result"></a>`solve_result`

```sml
type solve_result = OptModel.solution
```

Unified MathOpt solve result ([`OptModel.solution`](../../../math/opt/sig/OPT_MODEL.md#type-solution)).

### <a name="type-iis_result"></a>`iis_result`

```sml
type iis_result = OptIis.iis
```

Certified infeasible subsystem result ([`OptIis.iis`](../../../math/opt/sig/OPT_IIS.md#type-iis)).

### <a name="val-defaultsolveparams"></a>`defaultSolveParams`

```sml
val defaultSolveParams : solve_params
```

Default MathOpt solve parameters matching [`OptDispatch.defaultOptions`](../../../math/combopt/sig/OPT_DISPATCH.md#val-defaultoptions).

### <a name="val-solvertypetostring"></a>`solverTypeToString`

```sml
val solverTypeToString : solver_type -> string
```

`solverTypeToString st` returns the canonical uppercase MathOpt name of `st`.

## Immutable Model Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> model
```

`empty ()` creates an empty minimization MathOpt [`model`](#type-model) with zero variables.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * model -> model
```

`withName (name, m)` returns a copy of `m` with model name set to `name`.

### <a name="val-numvariables"></a>`numVariables`

```sml
val numVariables : model -> int
```

`numVariables m` returns the number of decision variables in `m`.

### <a name="val-numlinearconstraints"></a>`numLinearConstraints`

```sml
val numLinearConstraints : model -> int
```

`numLinearConstraints m` returns the number of linear constraints in `m`.

### <a name="val-addcontinuousvariable"></a>`addContinuousVariable`

```sml
val addContinuousVariable : {name : string, lower : real, upper : real} -> model -> var_id * model
```

`addContinuousVariable {name, lower, upper} m` appends a continuous variable and returns `(varId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcontinuousvariable.name"></a>`name` | `string` |  |
| <a name="fld-addcontinuousvariable.lower"></a>`lower` | `real` |  |
| <a name="fld-addcontinuousvariable.upper"></a>`upper` | `real` |  |

### <a name="val-addintegervariable"></a>`addIntegerVariable`

```sml
val addIntegerVariable : {name : string, lower : real, upper : real} -> model -> var_id * model
```

`addIntegerVariable {name, lower, upper} m` appends an integer variable and returns `(varId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addintegervariable.name"></a>`name` | `string` |  |
| <a name="fld-addintegervariable.lower"></a>`lower` | `real` |  |
| <a name="fld-addintegervariable.upper"></a>`upper` | `real` |  |

### <a name="val-addbinaryvariable"></a>`addBinaryVariable`

```sml
val addBinaryVariable : string -> model -> var_id * model
```

`addBinaryVariable name m` appends a binary variable with bounds `[0, 1]` and returns `(varId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`LimitExceeded`) if variable count exceeds `maxVars`.

### <a name="val-addlinearconstraint"></a>`addLinearConstraint`

```sml
val addLinearConstraint : {
  name : string,
  coeffs : (var_id * real) list,
  lower : real,
  upper : real
} -> model -> con_id * model
```

`addLinearConstraint spec m` appends a two-sided linear constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addlinearconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addlinearconstraint.coeffs"></a>`coeffs` | `(var_id * real) list` |  |
| <a name="fld-addlinearconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addlinearconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-addquadraticconstraint"></a>`addQuadraticConstraint`

```sml
val addQuadraticConstraint : {
  name : string,
  q : SparseMat.f64,
  lin : (var_id * real) list,
  lower : real,
  upper : real
} -> model -> con_id * model
```

`addQuadraticConstraint spec m` appends a quadratic constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addquadraticconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addquadraticconstraint.q"></a>`q` | `SparseMat.f64` |  |
| <a name="fld-addquadraticconstraint.lin"></a>`lin` | `(var_id * real) list` |  |
| <a name="fld-addquadraticconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addquadraticconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-addsocconstraint"></a>`addSocConstraint`

```sml
val addSocConstraint : {
  name : string,
  kind : soc_kind,
  a : SparseMat.f64,
  b : RealVector.vector
} -> model -> con_id * model
```

`addSocConstraint spec m` appends a second-order cone constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsocconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addsocconstraint.kind"></a>`kind` | `soc_kind` |  |
| <a name="fld-addsocconstraint.a"></a>`a` | `SparseMat.f64` |  |
| <a name="fld-addsocconstraint.b"></a>`b` | `RealVector.vector` |  |

### <a name="val-addindicatorconstraint"></a>`addIndicatorConstraint`

```sml
val addIndicatorConstraint : {
  name : string,
  indicatorVar : var_id,
  activateOnZero : bool,
  coeffs : (var_id * real) list,
  lower : real,
  upper : real
} -> model -> con_id * model
```

`addIndicatorConstraint spec m` appends an indicator constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addindicatorconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addindicatorconstraint.indicatorvar"></a>`indicatorVar` | `var_id` |  |
| <a name="fld-addindicatorconstraint.activateonzero"></a>`activateOnZero` | `bool` |  |
| <a name="fld-addindicatorconstraint.coeffs"></a>`coeffs` | `(var_id * real) list` |  |
| <a name="fld-addindicatorconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addindicatorconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-addsos1constraint"></a>`addSos1Constraint`

```sml
val addSos1Constraint : {
  name : string,
  vars : var_id vector,
  weights : real vector
} -> model -> con_id * model
```

`addSos1Constraint spec m` appends an SOS1 constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsos1constraint.name"></a>`name` | `string` |  |
| <a name="fld-addsos1constraint.vars"></a>`vars` | `var_id vector` |  |
| <a name="fld-addsos1constraint.weights"></a>`weights` | `real vector` |  |

### <a name="val-addsos2constraint"></a>`addSos2Constraint`

```sml
val addSos2Constraint : {
  name : string,
  vars : var_id vector,
  weights : real vector
} -> model -> con_id * model
```

`addSos2Constraint spec m` appends an SOS2 constraint and returns `(conId, m')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsos2constraint.name"></a>`name` | `string` |  |
| <a name="fld-addsos2constraint.vars"></a>`vars` | `var_id vector` |  |
| <a name="fld-addsos2constraint.weights"></a>`weights` | `real vector` |  |

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : {coeffs : (var_id * real) list, offset : real} -> model -> model
```

`minimize {coeffs, offset} m` sets the primary linear minimization objective on `m`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimize.coeffs"></a>`coeffs` | `(var_id * real) list` |  |
| <a name="fld-minimize.offset"></a>`offset` | `real` |  |

### <a name="val-maximize"></a>`maximize`

```sml
val maximize : {coeffs : (var_id * real) list, offset : real} -> model -> model
```

`maximize {coeffs, offset} m` sets the primary linear maximization objective on `m`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maximize.coeffs"></a>`coeffs` | `(var_id * real) list` |  |
| <a name="fld-maximize.offset"></a>`offset` | `real` |  |

### <a name="val-setquadraticobjective"></a>`setQuadraticObjective`

```sml
val setQuadraticObjective : SparseMat.f64 -> model -> model
```

`setQuadraticObjective q m` attaches symmetric `[n, n]` quadratic Hessian `q` (`0.5 x^T q x`) to `m`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-addauxiliaryobjective"></a>`addAuxiliaryObjective`

```sml
val addAuxiliaryObjective : OptModel.aux_objective -> model -> model
```

`addAuxiliaryObjective obj m` appends a prioritized auxiliary objective for lexicographic solving.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-setwarmstart"></a>`setWarmStart`

```sml
val setWarmStart : OptModel.warm_hint -> model -> model
```

`setWarmStart hint m` attaches a primal solution hint and optional simplex basis to `m`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

### <a name="val-applyedits"></a>`applyEdits`

```sml
val applyEdits : model_edit list -> model -> model
```

`applyEdits edits m` applies incremental `edits` to `m` via [`OptModel.applyEdits`](../../../math/opt/sig/OPT_MODEL.md#val-applyedits).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

## Solving, Incremental Sessions &amp; IIS

### <a name="val-solve"></a>`solve`

```sml
val solve : solver_type -> solve_params -> model -> solve_result
```

`solve solverType params m` solves `m` on the backend selected by `solverType` via [`OptDispatch.solve`](../../../math/combopt/sig/OPT_DISPATCH.md#val-solve).

**Equivalents** Google OR-Tools `MathOpt` (`Solve`).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `UnsupportedProblemClass`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-newincrementalsolver"></a>`newIncrementalSolver`

```sml
val newIncrementalSolver : solver_type -> solve_params -> model -> incremental_solver
```

`newIncrementalSolver solverType params m` creates an immutable incremental solver session via [`OptDispatch.newSession`](../../../math/combopt/sig/OPT_DISPATCH.md#val-newsession).

**Equivalents** Google OR-Tools `MathOpt` (`NewIncrementalSolver`).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) if `params` is invalid.

### <a name="val-solveincremental"></a>`solveIncremental`

```sml
val solveIncremental : incremental_solver -> solve_result * incremental_solver
```

`solveIncremental sess` solves the session's current model with warm-start reuse via [`OptDispatch.solveSession`](../../../math/combopt/sig/OPT_DISPATCH.md#val-solvesession).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on model validation, class mismatch, or limit failures.

### <a name="val-updateandsolve"></a>`updateAndSolve`

```sml
val updateAndSolve : model_edit list * incremental_solver -> solve_result * incremental_solver
```

`updateAndSolve (edits, sess)` applies `edits` and re-solves with warm-start reuse via [`OptDispatch.updateAndSolve`](../../../math/combopt/sig/OPT_DISPATCH.md#val-updateandsolve).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on invalid edits, model validation, class mismatch, or limit failures.

### <a name="val-incrementalmodel"></a>`incrementalModel`

```sml
val incrementalModel : incremental_solver -> model
```

`incrementalModel sess` returns the current immutable [`model`](#type-model) held inside `sess`.

### <a name="val-computeinfeasiblesubsystem"></a>`computeInfeasibleSubsystem`

```sml
val computeInfeasibleSubsystem : solver_type -> solve_params -> model -> iis_result
```

`computeInfeasibleSubsystem solverType params m` computes a certified IIS via [`OptDispatch.computeIis`](../../../math/combopt/sig/OPT_DISPATCH.md#val-computeiis).

**Equivalents** Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`).

## Protobuf Wire Codecs &amp; Layer 1 Conversions

### <a name="val-exportmodelproto"></a>`exportModelProto`

```sml
val exportModelProto : model -> Word8Vector.vector
```

`exportModelProto m` encodes `m` as an OR-Tools MathOpt `ModelProto` via [`OptProto.encodeMathOptModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodemathoptmodel).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` or `NonFiniteInput`).

### <a name="val-importmodelproto"></a>`importModelProto`

```sml
val importModelProto : OptLimits.t -> Word8Vector.vector -> model
```

`importModelProto lim bytes` decodes a MathOpt `ModelProto` payload into a [`model`](#type-model) via [`OptProto.decodeMathOptModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodemathoptmodel).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-exportupdateproto"></a>`exportUpdateProto`

```sml
val exportUpdateProto : model * model_edit list -> Word8Vector.vector
```

`exportUpdateProto (baseModel, edits)` encodes `edits` as a MathOpt `ModelUpdateProto` via [`OptProto.encodeMathOptUpdate`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodemathoptupdate).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

### <a name="val-importupdateproto"></a>`importUpdateProto`

```sml
val importUpdateProto : OptLimits.t -> model -> Word8Vector.vector -> model_edit list
```

`importUpdateProto lim baseModel bytes` decodes a MathOpt `ModelUpdateProto` via [`OptProto.decodeMathOptUpdate`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodemathoptupdate).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-exportresultproto"></a>`exportResultProto`

```sml
val exportResultProto : solve_result -> Word8Vector.vector
```

`exportResultProto res` encodes `res` as a MathOpt `SolveResultProto` via [`OptProto.encodeMathOptResult`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodemathoptresult).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`).

### <a name="val-importresultproto"></a>`importResultProto`

```sml
val importResultProto : OptLimits.t -> model -> Word8Vector.vector -> solve_result
```

`importResultProto lim m bytes` decodes a MathOpt `SolveResultProto` aligned with `m` via [`OptProto.decodeMathOptResult`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodemathoptresult).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `ShapeMismatch`, or `NonFiniteInput`).

### <a name="val-exportiisproto"></a>`exportIisProto`

```sml
val exportIisProto : iis_result -> Word8Vector.vector
```

`exportIisProto iis` encodes `iis` as a MathOpt `ComputeInfeasibleSubsystemResultProto` via [`OptProto.encodeMathOptIis`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodemathoptiis).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel`) if any ID in `iis` is negative.

### <a name="val-importiisproto"></a>`importIisProto`

```sml
val importIisProto : OptLimits.t -> Word8Vector.vector -> iis_result
```

`importIisProto lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` via [`OptProto.decodeMathOptIis`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodemathoptiis).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError` or `LimitExceeded`).

### <a name="val-tooptmodel"></a>`toOptModel`

```sml
val toOptModel : model -> OptModel.t
```

`toOptModel m` returns the underlying Layer 1 [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t) of `m`.

### <a name="val-fromoptmodel"></a>`fromOptModel`

```sml
val fromOptModel : OptModel.t -> model
```

`fromOptModel m` wraps a Layer 1 [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t) as an immutable MathOpt [`model`](#type-model).

## See also

`OPT_MODEL`, `OPT_DISPATCH`, `OPT_IIS`, `OPT_PROTO`, [`ORTOOLS_LINEAR_SOLVER`](../sig/ORTOOLS_LINEAR_SOLVER.md)

---

<sub>Generated by runedoc from lib/compat/ortools/mathopt/ortools\_mathopt\_sig.sml; do not edit.</sub>
