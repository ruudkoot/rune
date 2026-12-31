# signature ORTOOLS_GLOP

[Google OR-Tools LP and PDLP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_GLOP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/lp/ortools\_glop\_sig.sml](../../../../../lib/compat/ortools/lp/ortools_glop_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_GLOP
structure OrToolsGlop :> ORTOOLS_GLOP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsGlop`](../str/OrToolsGlop.md) | Shallow vendor-isolated Google OR-Tools v10.0 Glop LP compatibility facade delegating 100% of solving, decomposition, `.lp` text, and Protobuf wire encoding/decoding to `OptLp`, `OptCodec`, and `OptProto`. | [lib/compat/ortools/lp/ortools\_glop.sml](../../../../../lib/compat/ortools/lp/ortools_glop.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 Glop LP compatibility facade.

Provides a pure immutable handle-passing `LinearProgram` builder mirroring
`operations_research::glop::LinearProgram` and delegates 100% of simplex,
sifting, warm-start, block decomposition, `.lp` text, and `MPModelProto`/
`GlopParameters` Protobuf operations to [`OptLp`](../../../math/opt/str/OptLp.md), [`OptCodec`](../../../math/opt/str/OptCodec.md), and [`OptProto`](../../../math/opt-io/str/OptProto.md).

**Equivalents** Google OR-Tools v10.0 `ortools/glop` (`LinearProgram`,
`GlopParameters`, `RevisedSimplex`, `Sifting`) and `ortools/lp_data`
(`LPDecomposer`, `lp_parser`, `proto_utils`).

## Contents

[Types](#types) &middot;
[Immutable LinearProgram Construction](#immutable-linearprogram-construction) &middot;
[Solving, Warm-Start &amp; Block Decomposition](#solving-warm-start--block-decomposition) &middot;
[Conversions, CPLEX \`.lp\`, and Protobuf Wire Codecs](#conversions-cplex-lp-and-protobuf-wire-codecs)

## Interface

<pre>
signature ORTOOLS_GLOP =
sig
  type <a href="#type-linear_program">linear_program</a>
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-method">method</a> = datatype OptLp.method
  datatype <a href="#type-basis_status">basis_status</a> = datatype OptLp.basis_status
  type <a href="#type-params">params</a> = OptLp.options
  type <a href="#type-warm_basis">warm_basis</a> = OptLp.warm_basis
  type <a href="#type-solution">solution</a> = OptLp.solution
  val <a href="#val-defaultparams">defaultParams</a> : params
  val <a href="#val-empty">empty</a> : unit -&gt; linear_program
  val <a href="#val-withname">withName</a> : string * linear_program -&gt; linear_program
  val <a href="#val-numvariables">numVariables</a> : linear_program -&gt; int
  val <a href="#val-numconstraints">numConstraints</a> : linear_program -&gt; int
  val <a href="#val-addvariable">addVariable</a> : {<a href="#fld-addvariable.name">name</a> : string, <a href="#fld-addvariable.lower">lower</a> : real, <a href="#fld-addvariable.upper">upper</a> : real} -&gt; linear_program -&gt; int * linear_program
  val <a href="#val-addconstraint">addConstraint</a> : {<a href="#fld-addconstraint.name">name</a> : string, <a href="#fld-addconstraint.lower">lower</a> : real, <a href="#fld-addconstraint.upper">upper</a> : real} -&gt; linear_program -&gt; int * linear_program
  val <a href="#val-setvariablebounds">setVariableBounds</a> : {<a href="#fld-setvariablebounds.col">col</a> : int, <a href="#fld-setvariablebounds.lower">lower</a> : real, <a href="#fld-setvariablebounds.upper">upper</a> : real} -&gt; linear_program -&gt; linear_program
  val <a href="#val-setconstraintbounds">setConstraintBounds</a> : {<a href="#fld-setconstraintbounds.row">row</a> : int, <a href="#fld-setconstraintbounds.lower">lower</a> : real, <a href="#fld-setconstraintbounds.upper">upper</a> : real} -&gt; linear_program -&gt; linear_program
  val <a href="#val-setcoefficient">setCoefficient</a> : {<a href="#fld-setcoefficient.row">row</a> : int, <a href="#fld-setcoefficient.col">col</a> : int, <a href="#fld-setcoefficient.coeff">coeff</a> : real} -&gt; linear_program -&gt; linear_program
  val <a href="#val-setobjectivecoefficient">setObjectiveCoefficient</a> : {<a href="#fld-setobjectivecoefficient.col">col</a> : int, <a href="#fld-setobjectivecoefficient.coeff">coeff</a> : real} -&gt; linear_program -&gt; linear_program
  val <a href="#val-setobjectiveoffset">setObjectiveOffset</a> : real -&gt; linear_program -&gt; linear_program
  val <a href="#val-setmaximization">setMaximization</a> : bool -&gt; linear_program -&gt; linear_program
  val <a href="#val-solve">solve</a> : linear_program -&gt; solution
  val <a href="#val-solvewithparams">solveWithParams</a> : params -&gt; linear_program -&gt; solution
  val <a href="#val-solvewarmstart">solveWarmStart</a> : params -&gt; warm_basis option -&gt; linear_program -&gt; solution
  val <a href="#val-decompose">decompose</a> : linear_program -&gt; {<a href="#fld-decompose.blocks">blocks</a> : (int vector * int vector * linear_program) list}
  val <a href="#val-solvedecomposed">solveDecomposed</a> : params -&gt; linear_program -&gt; solution
  val <a href="#val-tooptlpproblem">toOptLpProblem</a> : linear_program -&gt; OptLp.problem
  val <a href="#val-fromoptlpproblem">fromOptLpProblem</a> : OptLp.problem -&gt; linear_program
  val <a href="#val-tooptmodel">toOptModel</a> : linear_program -&gt; OptModel.t
  val <a href="#val-fromoptmodel">fromOptModel</a> : OptModel.t -&gt; linear_program
  val <a href="#val-tolpstring">toLpString</a> : linear_program -&gt; string
  val <a href="#val-fromlpstring">fromLpString</a> : OptLimits.t -&gt; string -&gt; linear_program
  val <a href="#val-tompmodelproto">toMpModelProto</a> : linear_program -&gt; Word8Vector.vector
  val <a href="#val-frommpmodelproto">fromMpModelProto</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; linear_program
  val <a href="#val-encodeparams">encodeParams</a> : params -&gt; Word8Vector.vector
  val <a href="#val-decodeparams">decodeParams</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; params
  val <a href="#val-encodesolution">encodeSolution</a> : solution -&gt; Word8Vector.vector
  val <a href="#val-decodesolution">decodeSolution</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; {
    <a href="#fld-decodesolution.status">status</a> : status,
    <a href="#fld-decodesolution.objval">objVal</a> : real,
    <a href="#fld-decodesolution.x">x</a> : RealVector.vector,
    <a href="#fld-decodesolution.y">y</a> : RealVector.vector,
    <a href="#fld-decodesolution.z">z</a> : RealVector.vector
  }
end
</pre>

## Types

### <a name="type-linear_program"></a>`linear_program`

```sml
type linear_program
```

Pure immutable linear program handle mirroring OR-Tools `LinearProgram`.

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

### <a name="type-method"></a>`method`

```sml
datatype method = datatype OptLp.method
```

LP solver algorithm selector replicated from [`OptLp.method`](../../../math/opt/sig/OPT_LP.md#type-method).

### <a name="type-basis_status"></a>`basis_status`

```sml
datatype basis_status = datatype OptLp.basis_status
```

Basic/nonbasic variable or slack status replicated from [`OptLp.basis_status`](../../../math/opt/sig/OPT_LP.md#type-basis_status).

### <a name="type-params"></a>`params`

```sml
type params = OptLp.options
```

Solver parameter record mirroring OR-Tools `GlopParameters` ([`OptLp.options`](../../../math/opt/sig/OPT_LP.md#type-options)).

### <a name="type-warm_basis"></a>`warm_basis`

```sml
type warm_basis = OptLp.warm_basis
```

Prior column and row basis status record for warm-start solves ([`OptLp.warm_basis`](../../../math/opt/sig/OPT_LP.md#type-warm_basis)).

### <a name="type-solution"></a>`solution`

```sml
type solution = OptLp.solution
```

Complete primal/dual LP solution record ([`OptLp.solution`](../../../math/opt/sig/OPT_LP.md#type-solution)).

### <a name="val-defaultparams"></a>`defaultParams`

```sml
val defaultParams : params
```

Default Glop parameters ([`OptLp.defaultOptions`](../../../math/opt/sig/OPT_LP.md#val-defaultoptions)).

## Immutable LinearProgram Construction

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> linear_program
```

`empty ()` creates an empty minimization [`linear_program`](#type-linear_program) with zero variables and constraints.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * linear_program -> linear_program
```

`withName (name, lp)` returns a copy of `lp` with its model name set to `name`.

### <a name="val-numvariables"></a>`numVariables`

```sml
val numVariables : linear_program -> int
```

`numVariables lp` returns the number of decision variables in `lp`.

### <a name="val-numconstraints"></a>`numConstraints`

```sml
val numConstraints : linear_program -> int
```

`numConstraints lp` returns the number of linear constraints in `lp`.

### <a name="val-addvariable"></a>`addVariable`

```sml
val addVariable : {name : string, lower : real, upper : real} -> linear_program -> int * linear_program
```

`addVariable {name, lower, upper} lp` appends a continuous variable and returns `(colIndex, lp')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`) on invalid bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addvariable.name"></a>`name` | `string` |  |
| <a name="fld-addvariable.lower"></a>`lower` | `real` |  |
| <a name="fld-addvariable.upper"></a>`upper` | `real` |  |

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : {name : string, lower : real, upper : real} -> linear_program -> int * linear_program
```

`addConstraint {name, lower, upper} lp` appends a linear constraint row and returns `(rowIndex, lp')`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidModel` or `NonFiniteInput`) on invalid bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addconstraint.lower"></a>`lower` | `real` |  |
| <a name="fld-addconstraint.upper"></a>`upper` | `real` |  |

### <a name="val-setvariablebounds"></a>`setVariableBounds`

```sml
val setVariableBounds : {col : int, lower : real, upper : real} -> linear_program -> linear_program
```

`setVariableBounds {col, lower, upper} lp` updates bounds of variable `col`, returning a new program.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setvariablebounds.col"></a>`col` | `int` |  |
| <a name="fld-setvariablebounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setvariablebounds.upper"></a>`upper` | `real` |  |

### <a name="val-setconstraintbounds"></a>`setConstraintBounds`

```sml
val setConstraintBounds : {row : int, lower : real, upper : real} -> linear_program -> linear_program
```

`setConstraintBounds {row, lower, upper} lp` updates bounds of constraint `row`, returning a new program.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setconstraintbounds.row"></a>`row` | `int` |  |
| <a name="fld-setconstraintbounds.lower"></a>`lower` | `real` |  |
| <a name="fld-setconstraintbounds.upper"></a>`upper` | `real` |  |

### <a name="val-setcoefficient"></a>`setCoefficient`

```sml
val setCoefficient : {row : int, col : int, coeff : real} -> linear_program -> linear_program
```

`setCoefficient {row, col, coeff} lp` sets matrix entry `(row, col)` to `coeff` (overwriting any prior entry).

Setting `coeff` to `0.0` removes the entry from the sparse row representation.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcoefficient.row"></a>`row` | `int` |  |
| <a name="fld-setcoefficient.col"></a>`col` | `int` |  |
| <a name="fld-setcoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectivecoefficient"></a>`setObjectiveCoefficient`

```sml
val setObjectiveCoefficient : {col : int, coeff : real} -> linear_program -> linear_program
```

`setObjectiveCoefficient {col, coeff} lp` sets linear objective weight `c[col]` to `coeff`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`ShapeMismatch` or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setobjectivecoefficient.col"></a>`col` | `int` |  |
| <a name="fld-setobjectivecoefficient.coeff"></a>`coeff` | `real` |  |

### <a name="val-setobjectiveoffset"></a>`setObjectiveOffset`

```sml
val setObjectiveOffset : real -> linear_program -> linear_program
```

`setObjectiveOffset offset lp` sets the additive constant objective offset of `lp`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if `offset` is non-finite.

### <a name="val-setmaximization"></a>`setMaximization`

```sml
val setMaximization : bool -> linear_program -> linear_program
```

`setMaximization isMax lp` sets sense to `Maximize` when `isMax` is `true`, else `Minimize`.

## Solving, Warm-Start &amp; Block Decomposition

### <a name="val-solve"></a>`solve`

```sml
val solve : linear_program -> solution
```

`solve lp` solves `lp` under [`defaultParams`](#val-defaultparams) by delegating to [`OptLp.solve`](../../../math/opt/sig/OPT_LP.md#val-solve).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on model validation or limit failures.

### <a name="val-solvewithparams"></a>`solveWithParams`

```sml
val solveWithParams : params -> linear_program -> solution
```

`solveWithParams params lp` solves `lp` under `params` by delegating to [`OptLp.solve`](../../../math/opt/sig/OPT_LP.md#val-solve).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on configuration, model validation, or limit failures.

### <a name="val-solvewarmstart"></a>`solveWarmStart`

```sml
val solveWarmStart : params -> warm_basis option -> linear_program -> solution
```

`solveWarmStart params basisOpt lp` solves `lp` reusing prior basis `basisOpt` via [`OptLp.solveWarmStart`](../../../math/opt/sig/OPT_LP.md#val-solvewarmstart).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on configuration, model validation, or limit failures.

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : linear_program -> {blocks : (int vector * int vector * linear_program) list}
```

`decompose lp` partitions `lp` into independent variable-constraint blocks via [`OptLp.decompose`](../../../math/opt/sig/OPT_LP.md#val-decompose).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on model validation or limit failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompose.blocks"></a>`blocks` | `(int vector * int vector * linear_program) list` |  |

### <a name="val-solvedecomposed"></a>`solveDecomposed`

```sml
val solveDecomposed : params -> linear_program -> solution
```

`solveDecomposed params lp` solves each independent block via [`OptLp.solveDecomposed`](../../../math/opt/sig/OPT_LP.md#val-solvedecomposed) and stitches solutions.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) on configuration, model validation, or limit failures.

## Conversions, CPLEX \`.lp\`, and Protobuf Wire Codecs

### <a name="val-tooptlpproblem"></a>`toOptLpProblem`

```sml
val toOptLpProblem : linear_program -> OptLp.problem
```

`toOptLpProblem lp` materializes `lp` as an [`OptLp.problem`](../../../math/opt/sig/OPT_LP.md#type-problem).

### <a name="val-fromoptlpproblem"></a>`fromOptLpProblem`

```sml
val fromOptLpProblem : OptLp.problem -> linear_program
```

`fromOptLpProblem prob` wraps an [`OptLp.problem`](../../../math/opt/sig/OPT_LP.md#type-problem) into an immutable [`linear_program`](#type-linear_program).

### <a name="val-tooptmodel"></a>`toOptModel`

```sml
val toOptModel : linear_program -> OptModel.t
```

`toOptModel lp` converts `lp` into an immutable [`OptModel.t`](../../../math/opt/sig/OPT_MODEL.md#type-t).

### <a name="val-fromoptmodel"></a>`fromOptModel`

```sml
val fromOptModel : OptModel.t -> linear_program
```

`fromOptModel model` extracts a continuous LP relaxation [`linear_program`](#type-linear_program) from `model`.

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass`) if `model` has quadratic, conic, or nonlinear terms.

### <a name="val-tolpstring"></a>`toLpString`

```sml
val toLpString : linear_program -> string
```

`toLpString lp` formats `lp` as CPLEX `.lp` text via [`OptCodec.formatLp`](../../../math/opt/sig/OPT_CODEC.md#val-formatlp).

### <a name="val-fromlpstring"></a>`fromLpString`

```sml
val fromLpString : OptLimits.t -> string -> linear_program
```

`fromLpString lim text` parses CPLEX `.lp` text via [`OptCodec.parseLp`](../../../math/opt/sig/OPT_CODEC.md#val-parselp) into a [`linear_program`](#type-linear_program).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-tompmodelproto"></a>`toMpModelProto`

```sml
val toMpModelProto : linear_program -> Word8Vector.vector
```

`toMpModelProto lp` encodes `lp` as an OR-Tools `MPModelProto` wire payload via [`OptProto.encodeMpModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodempmodel).

### <a name="val-frommpmodelproto"></a>`fromMpModelProto`

```sml
val fromMpModelProto : OptLimits.t -> Word8Vector.vector -> linear_program
```

`fromMpModelProto lim bytes` decodes an OR-Tools `MPModelProto` payload via [`OptProto.decodeMpModel`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodempmodel).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `UnsupportedProblemClass`, or `NonFiniteInput`).

### <a name="val-encodeparams"></a>`encodeParams`

```sml
val encodeParams : params -> Word8Vector.vector
```

`encodeParams params` encodes `params` as an OR-Tools `GlopParameters` wire payload via [`OptProto.encodeGlopParams`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodeglopparams).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`InvalidConfig` or `NonFiniteInput`).

### <a name="val-decodeparams"></a>`decodeParams`

```sml
val decodeParams : OptLimits.t -> Word8Vector.vector -> params
```

`decodeParams lim bytes` decodes an OR-Tools `GlopParameters` payload via [`OptProto.decodeGlopParams`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodeglopparams).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`).

### <a name="val-encodesolution"></a>`encodeSolution`

```sml
val encodeSolution : solution -> Word8Vector.vector
```

`encodeSolution sol` encodes `sol` as an OR-Tools `MPSolutionResponse` wire payload via [`OptProto.encodeMpSolution`](../../../math/opt-io/sig/OPT_PROTO.md#val-encodempsolution).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`NonFiniteInput`) if any entry is NaN.

### <a name="val-decodesolution"></a>`decodeSolution`

```sml
val decodeSolution : OptLimits.t -> Word8Vector.vector -> {
  status : status,
  objVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  z : RealVector.vector
}
```

`decodeSolution lim bytes` decodes an OR-Tools `MPSolutionResponse` payload via [`OptProto.decodeMpSolution`](../../../math/opt-io/sig/OPT_PROTO.md#val-decodempsolution).

**Raises** [`OptError.Error`](../../../math/opt/sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodesolution.status"></a>`status` | `status` |  |
| <a name="fld-decodesolution.objval"></a>`objVal` | `real` |  |
| <a name="fld-decodesolution.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-decodesolution.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-decodesolution.z"></a>`z` | `RealVector.vector` |  |

## See also

`OPT_LP`, `OPT_MODEL`, `OPT_CODEC`, `OPT_PROTO`, `OPT_LIMITS`, `OPT_ERROR`

---

<sub>Generated by runedoc from lib/compat/ortools/lp/ortools\_glop\_sig.sml; do not edit.</sub>
