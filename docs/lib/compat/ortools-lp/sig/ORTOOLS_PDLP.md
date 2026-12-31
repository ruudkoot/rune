# signature ORTOOLS_PDLP

[Google OR-Tools LP and PDLP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_PDLP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/lp/ortools\_pdlp\_sig.sml](../../../../../lib/compat/ortools/lp/ortools_pdlp_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_PDLP
structure OrToolsPdlp :> ORTOOLS_PDLP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsPdlp`](../str/OrToolsPdlp.md) | Shallow vendor-isolated Google OR-Tools v10.0 PDLP compatibility facade delegating 100% of matrix-free PDHG solving and Protobuf parameter codecs to `OptPdlp` and `OptProto`. | [lib/compat/ortools/lp/ortools\_pdlp.sml](../../../../../lib/compat/ortools/lp/ortools_pdlp.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 PDLP compatibility facade.

Provides a pure immutable handle-passing `QuadraticProgram` builder
mirroring `operations_research::pdlp::QuadraticProgram` and delegates 100%
of matrix-free Primal-Dual Hybrid Gradient solving and parameter wire
codecs to [`OptPdlp`](../../../math/opt/str/OptPdlp.md) and [`OptProto`](../../../math/opt-io/str/OptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/pdlp` (`QuadraticProgram`,
`PrimalDualHybridGradient`, `PrimalDualHybridGradientParams`).

## Contents

[Types](#types) &middot;
[Immutable QuadraticProgram Construction](#immutable-quadraticprogram-construction) &middot;
[Solving &amp; Parameter Protobuf Codecs](#solving--parameter-protobuf-codecs) &middot;
[Conversions &amp; MPModelProto Interchange](#conversions--mpmodelproto-interchange)

## Interface

<pre>
signature ORTOOLS_PDLP =
sig
  type <a href="#type-quadratic_program">quadratic_program</a>
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-optimality_norm">optimality_norm</a> = datatype OptPdlp.optimality_norm
  datatype <a href="#type-step_rule">step_rule</a> = datatype OptPdlp.step_rule
  datatype <a href="#type-restart_scheme">restart_scheme</a> = datatype OptPdlp.restart_scheme
  type <a href="#type-params">params</a> = OptPdlp.options
  type <a href="#type-solution">solution</a> = OptPdlp.solution
  val <a href="#val-defaultparams">defaultParams</a> : params
  val <a href="#val-empty">empty</a> : unit -&gt; quadratic_program
  val <a href="#val-withname">withName</a> : string * quadratic_program -&gt; quadratic_program
  val <a href="#val-numvariables">numVariables</a> : quadratic_program -&gt; int
  val <a href="#val-numconstraints">numConstraints</a> : quadratic_program -&gt; int
  val <a href="#val-addvariable">addVariable</a> : {<a href="#fld-addvariable.name">name</a> : string, <a href="#fld-addvariable.lower">lower</a> : real, <a href="#fld-addvariable.upper">upper</a> : real} -&gt; quadratic_program -&gt; int * quadratic_program
  val <a href="#val-addconstraint">addConstraint</a> : {<a href="#fld-addconstraint.name">name</a> : string, <a href="#fld-addconstraint.lower">lower</a> : real, <a href="#fld-addconstraint.upper">upper</a> : real} -&gt; quadratic_program -&gt; int * quadratic_program
  val <a href="#val-setvariablebounds">setVariableBounds</a> : {<a href="#fld-setvariablebounds.col">col</a> : int, <a href="#fld-setvariablebounds.lower">lower</a> : real, <a href="#fld-setvariablebounds.upper">upper</a> : real} -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setconstraintbounds">setConstraintBounds</a> : {<a href="#fld-setconstraintbounds.row">row</a> : int, <a href="#fld-setconstraintbounds.lower">lower</a> : real, <a href="#fld-setconstraintbounds.upper">upper</a> : real} -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setcoefficient">setCoefficient</a> : {<a href="#fld-setcoefficient.row">row</a> : int, <a href="#fld-setcoefficient.col">col</a> : int, <a href="#fld-setcoefficient.coeff">coeff</a> : real} -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setobjectivecoefficient">setObjectiveCoefficient</a> : {<a href="#fld-setobjectivecoefficient.col">col</a> : int, <a href="#fld-setobjectivecoefficient.coeff">coeff</a> : real} -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setobjectivediagonalquad">setObjectiveDiagonalQuad</a> : {<a href="#fld-setobjectivediagonalquad.col">col</a> : int, <a href="#fld-setobjectivediagonalquad.coeff">coeff</a> : real} -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setobjectiveoffset">setObjectiveOffset</a> : real -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-setmaximization">setMaximization</a> : bool -&gt; quadratic_program -&gt; quadratic_program
  val <a href="#val-primaldualhybridgradient">primalDualHybridGradient</a> : params -&gt; quadratic_program -&gt; solution
  val <a href="#val-primaldualhybridgradientfromstart">primalDualHybridGradientFromStart</a> : params -&gt; {<a href="#fld-primaldualhybridgradientfromstart.x0">x0</a> : RealVector.vector, <a href="#fld-primaldualhybridgradientfromstart.y0">y0</a> : RealVector.vector} -&gt; quadratic_program -&gt; solution
  val <a href="#val-solve">solve</a> : quadratic_program -&gt; solution
  val <a href="#val-encodeparams">encodeParams</a> : params -&gt; Word8Vector.vector
  val <a href="#val-decodeparams">decodeParams</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; params
  val <a href="#val-tooptpdlpproblem">toOptPdlpProblem</a> : quadratic_program -&gt; OptPdlp.problem
  val <a href="#val-fromoptpdlpproblem">fromOptPdlpProblem</a> : OptPdlp.problem -&gt; quadratic_program
  val <a href="#val-fromoptlpproblem">fromOptLpProblem</a> : OptLp.problem -&gt; quadratic_program
  val <a href="#val-tooptmodel">toOptModel</a> : quadratic_program -&gt; OptModel.t
  val <a href="#val-fromoptmodel">fromOptModel</a> : OptModel.t -&gt; quadratic_program
  val <a href="#val-tompmodelproto">toMpModelProto</a> : quadratic_program -&gt; Word8Vector.vector
  val <a href="#val-frommpmodelproto">fromMpModelProto</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; quadratic_program
end
</pre>

## Types

### <a name="type-quadratic_program"></a>`quadratic_program`

```sml
type quadratic_program
```

Pure immutable LP or diagonal QP handle mirroring OR-Tools `QuadraticProgram`.

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome replicated from [`OptLp.status`](../../../math/opt/sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization sense replicated from [`OptLp.sense`](../../../math/opt/sig/OPT_LP.md#type-sense).

### <a name="type-optimality_norm"></a>`optimality_norm`

```sml
datatype optimality_norm = datatype OptPdlp.optimality_norm
```

Optimality residual norm replicated from [`OptPdlp.optimality_norm`](../../../math/opt/sig/OPT_PDLP.md#type-optimality_norm).

### <a name="type-step_rule"></a>`step_rule`

```sml
datatype step_rule = datatype OptPdlp.step_rule
```

Step-size update rule replicated from [`OptPdlp.step_rule`](../../../math/opt/sig/OPT_PDLP.md#type-step_rule).

### <a name="type-restart_scheme"></a>`restart_scheme`

```sml
datatype restart_scheme = datatype OptPdlp.restart_scheme
```

Restart strategy replicated from [`OptPdlp.restart_scheme`](../../../math/opt/sig/OPT_PDLP.md#type-restart_scheme).

### <a name="type-params"></a>`params`

```sml
type params = OptPdlp.options
```

Solver parameter record mirroring `PrimalDualHybridGradientParams` ([`OptPdlp.options`](../../../math/opt/sig/OPT_PDLP.md#type-options)).

### <a name="type-solution"></a>`solution`

```sml
type solution = OptPdlp.solution
```

Complete primal/dual PDLP solution record ([`OptPdlp.solution`](../../../math/opt/sig/OPT_PDLP.md#type-solution)).

### <a name="val-defaultparams"></a>`defaultParams`

```sml
val defaultParams : params
```

Default PDLP parameters ([`OptPdlp.defaultOptions`](../../../math/opt/sig/OPT_PDLP.md#val-defaultoptions)).

## Immutable QuadraticProgram Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> quadratic_program
```

`empty ()` creates an empty minimization [`quadratic_program`](#type-quadratic_program) with zero variables and constraints.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * quadratic_program -> quadratic_program
```

`withName (name, qp)` returns a copy of `qp` with its model name set to `name`.

### <a name="val-numvariables"></a>`numVariables`

```sml
val numVariables : quadratic_program -> int
```

`numVariables qp` returns the number of decision variables in `qp`.

### <a name="val-numconstraints"></a>`numConstraints`

```sml
val numConstraints : quadratic_program -> int
```

`numConstraints qp` returns the number of linear constraints in `qp`.

### <a name="val-addvariable"></a>`addVariable`

```sml
val addVariable : {name : string, lower : real, upper : real} -> quadratic_program -> int * quadratic_program
```

`addVariable {name, lower, upper} qp` appends a variable and returns `(colIndex, qp')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`) on invalid bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addvariable.name"></a>`name` | `string` |  |
| <a name="fld-addvariable.lower"></a>`lower` | `real` |  |
| <a name="fld-addvariable.upper"></a>`upper` | `real` |  |

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : {name : string, lower : real, upper : real} -> quadratic_program -> int * quadratic_program
```

`addConstraint {name, lower, upper} qp` appends a linear constraint row and returns `(rowIndex, qp')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`) on invalid bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-setvariablebounds"></a>`setVariableBounds`

```sml
val setVariableBounds : {col : int, lower : real, upper : real} -> quadratic_program -> quadratic_program
```

`setVariableBounds {col, lower, upper} qp` updates bounds of variable `col`, returning a new program.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setvariablebounds.col"></a>`col` | `int` |  |
| <a name="fld-setvariablebounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setvariablebounds.upper"></a>`upper` | `real` |  |

### <a name="val-setconstraintbounds"></a>`setConstraintBounds`

```sml
val setConstraintBounds : {row : int, lower : real, upper : real} -> quadratic_program -> quadratic_program
```

`setConstraintBounds {row, lower, upper} qp` updates bounds of constraint `row`, returning a new program.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setconstraintbounds.row"></a>`row` | `int` |  |
| <a name="fld-setconstraintbounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setconstraintbounds.upper"></a>`upper` | `real` |  |

### <a name="val-setcoefficient"></a>`setCoefficient`

```sml
val setCoefficient : {row : int, col : int, coeff : real} -> quadratic_program -> quadratic_program
```

`setCoefficient {row, col, coeff} qp` sets constraint matrix entry `(row, col)` to `coeff`.

Setting `coeff` to `0.0` removes the entry from the sparse row representation.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcoefficient.row"></a>`row` | `int` |  |
| <a name="fld-setcoefficient.col"></a>`col` | `int` |  |
| <a name="fld-setcoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectivecoefficient"></a>`setObjectiveCoefficient`

```sml
val setObjectiveCoefficient : {col : int, coeff : real} -> quadratic_program -> quadratic_program
```

`setObjectiveCoefficient {col, coeff} qp` sets linear objective coefficient `c[col]` to `coeff`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setobjectivecoefficient.col"></a>`col` | `int` |  |
| <a name="fld-setobjectivecoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectivediagonalquad"></a>`setObjectiveDiagonalQuad`

```sml
val setObjectiveDiagonalQuad : {col : int, coeff : real} -> quadratic_program -> quadratic_program
```

`setObjectiveDiagonalQuad {col, coeff} qp` sets diagonal quadratic objective entry `q[col]` (`0.5 * q[col] * x[col]^2`).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setobjectivediagonalquad.col"></a>`col` | `int` |  |
| <a name="fld-setobjectivediagonalquad.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectiveoffset"></a>`setObjectiveOffset`

```sml
val setObjectiveOffset : real -> quadratic_program -> quadratic_program
```

`setObjectiveOffset offset qp` sets the additive constant objective offset of `qp`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if `offset` is non-finite.

### <a name="val-setmaximization"></a>`setMaximization`

```sml
val setMaximization : bool -> quadratic_program -> quadratic_program
```

`setMaximization isMax qp` sets sense to `Maximize` when `isMax` is `true`, else `Minimize`.

## Solving &amp; Parameter Protobuf Codecs

### <a name="val-primaldualhybridgradient"></a>`primalDualHybridGradient`

```sml
val primalDualHybridGradient : params -> quadratic_program -> solution
```

`primalDualHybridGradient params qp` solves `qp` via [`OptPdlp.solve`](../../../math/opt/sig/OPT_PDLP.md#val-solve).

**Equivalents** Google OR-Tools `operations_research::pdlp::PrimalDualHybridGradient`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`).

### <a name="val-primaldualhybridgradientfromstart"></a>`primalDualHybridGradientFromStart`

```sml
val primalDualHybridGradientFromStart : params -> {x0 : RealVector.vector, y0 : RealVector.vector} -> quadratic_program -> solution
```

`primalDualHybridGradientFromStart params start qp` warm-starts PDLP from projected `(x0, y0)` via [`OptPdlp.solveFromStart`](../../../math/opt/sig/OPT_PDLP.md#val-solvefromstart).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-primaldualhybridgradientfromstart.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-primaldualhybridgradientfromstart.y0"></a>`y0` | `RealVector.vector` |  |

### <a name="val-solve"></a>`solve`

```sml
val solve : quadratic_program -> solution
```

`solve qp` solves `qp` under [`defaultParams`](#val-defaultparams) via [`primalDualHybridGradient`](#val-primaldualhybridgradient).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on validation, convexity, or limit failures.

### <a name="val-encodeparams"></a>`encodeParams`

```sml
val encodeParams : params -> Word8Vector.vector
```

`encodeParams params` encodes `params` as an OR-Tools `PrimalDualHybridGradientParams` wire payload via [`OptProto.encodePdlpParams`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodepdlpparams).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `NonFiniteInput`).

### <a name="val-decodeparams"></a>`decodeParams`

```sml
val decodeParams : OptLimits.t -> Word8Vector.vector -> params
```

`decodeParams lim bytes` decodes an OR-Tools `PrimalDualHybridGradientParams` wire payload via [`OptProto.decodePdlpParams`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodepdlpparams).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`).

## Conversions &amp; MPModelProto Interchange

### <a name="val-tooptpdlpproblem"></a>`toOptPdlpProblem`

```sml
val toOptPdlpProblem : quadratic_program -> OptPdlp.problem
```

`toOptPdlpProblem qp` materializes `qp` as an [`OptPdlp.problem`](../../../math/opt/sig/OPT_PDLP.md#type-problem).

### <a name="val-fromoptpdlpproblem"></a>`fromOptPdlpProblem`

```sml
val fromOptPdlpProblem : OptPdlp.problem -> quadratic_program
```

`fromOptPdlpProblem prob` wraps an [`OptPdlp.problem`](../../../math/opt/sig/OPT_PDLP.md#type-problem) into an immutable [`quadratic_program`](#type-quadratic_program).

### <a name="val-fromoptlpproblem"></a>`fromOptLpProblem`

```sml
val fromOptLpProblem : OptLp.problem -> quadratic_program
```

`fromOptLpProblem prob` lifts an [`OptLp.problem`](../../../math/opt/sig/OPT_LP.md#type-problem) into a linear [`quadratic_program`](#type-quadratic_program).

### <a name="val-tooptmodel"></a>`toOptModel`

```sml
val toOptModel : quadratic_program -> OptModel.t
```

`toOptModel qp` converts `qp` into an immutable [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t).

### <a name="val-fromoptmodel"></a>`fromOptModel`

```sml
val fromOptModel : OptModel.t -> quadratic_program
```

`fromOptModel model` extracts an LP or diagonal QP [`quadratic_program`](#type-quadratic_program) from `model`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass`) if `model` has off-diagonal quadratic, conic, or nonlinear terms.

### <a name="val-tompmodelproto"></a>`toMpModelProto`

```sml
val toMpModelProto : quadratic_program -> Word8Vector.vector
```

`toMpModelProto qp` encodes `qp` as an OR-Tools `MPModelProto` wire payload via [`OptProto.encodeMpModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodempmodel).

### <a name="val-frommpmodelproto"></a>`fromMpModelProto`

```sml
val fromMpModelProto : OptLimits.t -> Word8Vector.vector -> quadratic_program
```

`fromMpModelProto lim bytes` decodes an OR-Tools `MPModelProto` payload into a [`quadratic_program`](#type-quadratic_program).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`).

## See also

`OPT_PDLP`, `OPT_LP`, `OPT_MODEL`, `OPT_PROTO`, `OPT_LIMITS`, `OPT_ERROR`, [`ORTOOLS_GLOP`](../sig/ORTOOLS_GLOP.md)

---

<sub>Generated by runedoc from lib/compat/ortools/lp/ortools\_pdlp\_sig.sml; do not edit.</sub>
