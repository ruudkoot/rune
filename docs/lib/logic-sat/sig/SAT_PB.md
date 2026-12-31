# signature SAT_PB

[Propositional SAT, Pseudo-Boolean, and MaxSAT](../README.md) &rsaquo; Logic and solvers &rsaquo; **SAT_PB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/logic/sat/sat\_pb\_sig.sml](../../../../lib/logic/sat/sat_pb_sig.sml) |

## Synopsis

```sml
signature SAT_PB
structure SatPb :> SAT_PB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SatPb`](../str/SatPb.md) | Exact arbitrary-precision (`IntInf.int`) Pseudo-Boolean (PB) constraints. | [lib/logic/sat/sat\_pb.sml](../../../../lib/logic/sat/sat_pb.sml) |

Exact arbitrary-precision ([`IntInf.int`](../../basis/sig/INTEGER.md#type-int)) Pseudo-Boolean (PB) constraints.

Provides canonical PB normalization, cardinality helpers, linear-to-CNF
encodings, PB decision/optimization solving, and OPB format codecs over
[`SatCore`](../str/SatCore.md).

**Equivalents** Google OR-Tools v10.0 `ortools/sat/pb_constraint.h`,
`ortools/sat/opb_reader.h`; RoundingSat; Open-WBO.

## Interface

<pre>
signature SAT_PB =
sig
  type <a href="#type-lit">lit</a> = SatCore.lit
  datatype <a href="#type-rel">rel</a> =
      <a href="#con-ge">Ge</a>
    | <a href="#con-le">Le</a>
    | <a href="#con-eq">Eq</a>
  type <a href="#type-pb_constraint">pb_constraint</a> = {
    <a href="#fld-pb_constraint.terms">terms</a> : (IntInf.int * lit) list,
    <a href="#fld-pb_constraint.rel">rel</a> : rel,
    <a href="#fld-pb_constraint.rhs">rhs</a> : IntInf.int
  }
  type <a href="#type-norm_pb">norm_pb</a> = {
    <a href="#fld-norm_pb.terms">terms</a> : (IntInf.int * lit) vector,
    <a href="#fld-norm_pb.rhs">rhs</a> : IntInf.int
  }
  type <a href="#type-pb_problem">pb_problem</a> = {
    <a href="#fld-pb_problem.numvars">numVars</a> : int,
    <a href="#fld-pb_problem.objective">objective</a> : (IntInf.int * lit) list,
    <a href="#fld-pb_problem.constraints">constraints</a> : pb_constraint list
  }
  datatype <a href="#type-pb_result">pb_result</a> =
      <a href="#con-pboptimal">PbOptimal</a> of {<a href="#fld-pboptimal.model">model</a> : SatCore.model, <a href="#fld-pboptimal.objval">objVal</a> : IntInf.int, <a href="#fld-pboptimal.conflicts">conflicts</a> : int}
    | <a href="#con-pbfeasible">PbFeasible</a> of {<a href="#fld-pbfeasible.model">model</a> : SatCore.model, <a href="#fld-pbfeasible.objval">objVal</a> : IntInf.int, <a href="#fld-pbfeasible.bestbound">bestBound</a> : IntInf.int, <a href="#fld-pbfeasible.conflicts">conflicts</a> : int}
    | <a href="#con-pbunsat">PbUnsat</a> of {<a href="#fld-pbunsat.conflicts">conflicts</a> : int}
    | <a href="#con-pbunknown">PbUnknown</a> of {<a href="#fld-pbunknown.reason">reason</a> : string, <a href="#fld-pbunknown.conflicts">conflicts</a> : int}
  val <a href="#val-normalize">normalize</a> : pb_constraint -&gt; norm_pb list
  val <a href="#val-atmostone">atMostOne</a> : lit list -&gt; pb_constraint
  val <a href="#val-exactlyone">exactlyOne</a> : lit list -&gt; pb_constraint
  val <a href="#val-atleastk">atLeastK</a> : IntInf.int * lit list -&gt; pb_constraint
  val <a href="#val-atmostk">atMostK</a> : IntInf.int * lit list -&gt; pb_constraint
  val <a href="#val-encodetocnf">encodeToCnf</a> : SatCore.limits -&gt; pb_problem -&gt; SatCore.cnf
  val <a href="#val-solve">solve</a> : SatCore.options -&gt; pb_problem -&gt; pb_result
  val <a href="#val-verifypb">verifyPb</a> : pb_problem * SatCore.model -&gt; bool
  val <a href="#val-parseopb">parseOpb</a> : SatCore.limits -&gt; string -&gt; pb_problem
  val <a href="#val-formatopb">formatOpb</a> : pb_problem -&gt; string
end
</pre>

### <a name="type-lit"></a>`lit`

```sml
type lit = SatCore.lit
```

Signed 1-based Boolean literal shared with [`SatCore.lit`](../sig/SAT_CORE.md#type-lit).

### <a name="type-rel"></a>`rel`

```sml
datatype rel =
    Ge
  | Le
  | Eq
```

Comparison operator for a pseudo-Boolean constraint.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ge"></a>`Ge` |  | Greater-than-or-equal (`sum c_i * l_i >= rhs`). |
| <a name="con-le"></a>`Le` |  | Less-than-or-equal (`sum c_i * l_i <= rhs`). |
| <a name="con-eq"></a>`Eq` |  | Equality (`sum c_i * l_i = rhs`). |

### <a name="type-pb_constraint"></a>`pb_constraint`

```sml
type pb_constraint = {
  terms : (IntInf.int * lit) list,
  rel : rel,
  rhs : IntInf.int
}
```

Pseudo-Boolean linear constraint over Boolean literals with exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pb_constraint.terms"></a>`terms` | `(IntInf.int * lit) list` | Weighted Boolean literal terms `(coeff, lit)`. |
| <a name="fld-pb_constraint.rel"></a>`rel` | `rel` | Constraint relation ([`Ge`](#con-ge), [`Le`](#con-le), or [`Eq`](#con-eq)). |
| <a name="fld-pb_constraint.rhs"></a>`rhs` | `IntInf.int` | Exact right-hand-side threshold. |

### <a name="type-norm_pb"></a>`norm_pb`

```sml
type norm_pb = {
  terms : (IntInf.int * lit) vector,
  rhs : IntInf.int
}
```

Canonical normalized PB constraint `sum c_i * l_i >= rhs` with `c_i > 0` sorted ascending.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-norm_pb.terms"></a>`terms` | `(IntInf.int * lit) vector` | Positive-coefficient unique-literal terms. |
| <a name="fld-norm_pb.rhs"></a>`rhs` | `IntInf.int` | Normalized lower bound (after GCD saturation). |

### <a name="type-pb_problem"></a>`pb_problem`

```sml
type pb_problem = {
  numVars : int,
  objective : (IntInf.int * lit) list,
  constraints : pb_constraint list
}
```

Complete pseudo-Boolean optimization or decision instance (OPB model).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pb_problem.numvars"></a>`numVars` | `int` | Total Boolean variables `1..numVars`. |
| <a name="fld-pb_problem.objective"></a>`objective` | `(IntInf.int * lit) list` | Optional linear objective to minimize (empty for decision). |
| <a name="fld-pb_problem.constraints"></a>`constraints` | `pb_constraint list` | List of PB constraints. |

### <a name="type-pb_result"></a>`pb_result`

```sml
datatype pb_result =
    PbOptimal of {model : SatCore.model, objVal : IntInf.int, conflicts : int}
  | PbFeasible of {model : SatCore.model, objVal : IntInf.int, bestBound : IntInf.int, conflicts : int}
  | PbUnsat of {conflicts : int}
  | PbUnknown of {reason : string, conflicts : int}
```

Outcome of solving a pseudo-Boolean decision or optimization instance.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pboptimal"></a>`PbOptimal` | `{model : SatCore.model, objVal : IntInf.int, conflicts : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pboptimal.model"></a>`model` | `SatCore.model` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pboptimal.objval"></a>`objVal` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pboptimal.conflicts"></a>`conflicts` | `int` |  |
| <a name="con-pbfeasible"></a>`PbFeasible` | `{model : SatCore.model, objVal : IntInf.int, bestBound : IntInf.int, conflicts : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbfeasible.model"></a>`model` | `SatCore.model` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbfeasible.objval"></a>`objVal` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbfeasible.bestbound"></a>`bestBound` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbfeasible.conflicts"></a>`conflicts` | `int` |  |
| <a name="con-pbunsat"></a>`PbUnsat` | `{conflicts : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbunsat.conflicts"></a>`conflicts` | `int` |  |
| <a name="con-pbunknown"></a>`PbUnknown` | `{reason : string, conflicts : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbunknown.reason"></a>`reason` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pbunknown.conflicts"></a>`conflicts` | `int` |  |

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : pb_constraint -> norm_pb list
```

`normalize pb` converts `pb` into one (for [`Ge`](#con-ge)/[`Le`](#con-le)) or two (for [`Eq`](#con-eq)) canonical [`norm_pb`](#type-norm_pb) forms.

Eliminates negative coefficients via literal complementation, merges duplicate
literals, divides by term GCD, and saturates coefficients exceeding `rhs`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral`) if any literal is zero.

### <a name="val-atmostone"></a>`atMostOne`

```sml
val atMostOne : lit list -> pb_constraint
```

`atMostOne lits` constructs the PB constraint `sum l_i <= 1`.

### <a name="val-exactlyone"></a>`exactlyOne`

```sml
val exactlyOne : lit list -> pb_constraint
```

`exactlyOne lits` constructs the PB constraint `sum l_i = 1`.

### <a name="val-atleastk"></a>`atLeastK`

```sml
val atLeastK : IntInf.int * lit list -> pb_constraint
```

`atLeastK (k, lits)` constructs the cardinality constraint `sum l_i >= k`.

### <a name="val-atmostk"></a>`atMostK`

```sml
val atMostK : IntInf.int * lit list -> pb_constraint
```

`atMostK (k, lits)` constructs the cardinality constraint `sum l_i <= k`.

### <a name="val-encodetocnf"></a>`encodeToCnf`

```sml
val encodeToCnf : SatCore.limits -> pb_problem -> SatCore.cnf
```

`encodeToCnf lim prob` translates PB constraints of `prob` into an equisatisfiable [`SatCore.cnf`](../sig/SAT_CORE.md#type-cnf).

Uses pairwise/commander encoding for [`atMostOne`](#val-atmostone), sequential counters for small
cardinalities, and binary-adder/BDD-threshold networks for weighted PB terms.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`).

### <a name="val-solve"></a>`solve`

```sml
val solve : SatCore.options -> pb_problem -> pb_result
```

`solve opts prob` solves PB decision or optimization problem `prob` with exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) objective.

**Equivalents** OR-Tools `ortools/sat/pb_constraint.h` \+ `opb_reader`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) on invalid problem, options, or limits.

### <a name="val-verifypb"></a>`verifyPb`

```sml
val verifyPb : pb_problem * SatCore.model -> bool
```

`verifyPb (prob, m)` returns `true` iff Boolean assignment `m` satisfies every PB constraint in `prob`.

### <a name="val-parseopb"></a>`parseOpb`

```sml
val parseOpb : SatCore.limits -> string -> pb_problem
```

`parseOpb lim text` parses a standard PB Competition `.opb` text string bounded by `lim`.

**Equivalents** OR-Tools `OpbReader`.

**Raises** [`SatError.Error`](../sig/SAT_ERROR.md#exn-error) (`CodecError`, `InvalidLiteral`, or `LimitExceeded`).

### <a name="val-formatopb"></a>`formatOpb`

```sml
val formatOpb : pb_problem -> string
```

`formatOpb prob` formats `prob` in canonical `.opb` text syntax.

## See also

[`SAT_ERROR`](../sig/SAT_ERROR.md), [`SAT_CORE`](../sig/SAT_CORE.md), [`SAT_MAX`](../sig/SAT_MAX.md)

---

<sub>Generated by runedoc from lib/logic/sat/sat\_pb\_sig.sml; do not edit.</sub>
