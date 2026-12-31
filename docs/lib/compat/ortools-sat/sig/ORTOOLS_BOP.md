# signature ORTOOLS_BOP

[Google OR-Tools CP-SAT and BOP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_BOP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/sat/ortools\_bop\_sig.sml](../../../../../lib/compat/ortools/sat/ortools_bop_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_BOP
structure OrToolsBop :> ORTOOLS_BOP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsBop`](../str/OrToolsBop.md) | Shallow vendor-isolated Google OR-Tools v10.0 BOP 0-1 optimizer facade. | [lib/compat/ortools/sat/ortools\_bop.sml](../../../../../lib/compat/ortools/sat/ortools_bop.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 BOP 0-1 optimizer facade.

Provides a pure immutable builder for LinearBooleanProblem instances and
delegates 100% of 0-1 portfolio optimization, checking, and Protobuf wire
I/O to [`Bop`](../../../math/cpsat/str/Bop.md), [`CpSatProto`](../../../math/cpsat-io/str/CpSatProto.md), and [`CpSatIo`](../../../math/cpsat-io/str/CpSatIo.md).

**Equivalents** Google OR-Tools v10.0 `ortools/bop/bop_solver.h`
(`BopSolver`, `LinearBooleanProblem`).

## Interface

<pre>
signature ORTOOLS_BOP =
sig
  type <a href="#type-builder">builder</a>
  type <a href="#type-problem">problem</a> = Bop.problem
  type <a href="#type-options">options</a> = Bop.options
  type <a href="#type-solution">solution</a> = Bop.solution
  datatype <a href="#type-status">status</a> = datatype Bop.status
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-poslit">posLit</a> : int -&gt; Bop.lit
  val <a href="#val-neglit">negLit</a> : int -&gt; Bop.lit
  val <a href="#val-newbuilder">newBuilder</a> : string -&gt; builder
  val <a href="#val-addvariable">addVariable</a> : string -&gt; builder -&gt; int * builder
  val <a href="#val-addconstraint">addConstraint</a> : {
    <a href="#fld-addconstraint.name">name</a> : string,
    <a href="#fld-addconstraint.literals">literals</a> : Bop.lit list,
    <a href="#fld-addconstraint.coefficients">coefficients</a> : IntInf.int list,
    <a href="#fld-addconstraint.lowerbound">lowerBound</a> : IntInf.int option,
    <a href="#fld-addconstraint.upperbound">upperBound</a> : IntInf.int option
  } -&gt; builder -&gt; builder
  val <a href="#val-setobjective">setObjective</a> : {
    <a href="#fld-setobjective.literals">literals</a> : Bop.lit list,
    <a href="#fld-setobjective.coefficients">coefficients</a> : IntInf.int list,
    <a href="#fld-setobjective.offset">offset</a> : real,
    <a href="#fld-setobjective.scalingfactor">scalingFactor</a> : real
  } -&gt; builder -&gt; builder
  val <a href="#val-setassignment">setAssignment</a> : Bop.lit list -&gt; builder -&gt; builder
  val <a href="#val-setoriginalnumvars">setOriginalNumVars</a> : int -&gt; builder -&gt; builder
  val <a href="#val-build">build</a> : builder -&gt; problem
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solvedefault">solveDefault</a> : problem -&gt; solution
  val <a href="#val-checksolution">checkSolution</a> : problem * bool vector -&gt; string option
  val <a href="#val-objectivevalue">objectiveValue</a> : problem * bool vector -&gt; real
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-encodeproblem">encodeProblem</a> : problem -&gt; Word8Vector.vector
  val <a href="#val-decodeproblem">decodeProblem</a> : CpSatLimits.t -&gt; Word8Vector.vector -&gt; problem
  val <a href="#val-exporttofile">exportToFile</a> : {<a href="#fld-exporttofile.compress">compress</a> : bool} -&gt; string * problem -&gt; unit
  val <a href="#val-importfromfile">importFromFile</a> : CpSatLimits.t -&gt; string -&gt; problem
end
</pre>

### <a name="type-builder"></a>`builder`

```sml
type builder
```

Pure immutable builder handle for constructing a [`Bop.problem`](../../../math/cpsat/sig/BOP.md#type-problem).

### <a name="type-problem"></a>`problem`

```sml
type problem = Bop.problem
```

0-1 linear Boolean problem type aliasing [`Bop.problem`](../../../math/cpsat/sig/BOP.md#type-problem).

### <a name="type-options"></a>`options`

```sml
type options = Bop.options
```

Portfolio solver configuration aliasing [`Bop.options`](../../../math/cpsat/sig/BOP.md#type-options).

### <a name="type-solution"></a>`solution`

```sml
type solution = Bop.solution
```

Portfolio solve result aliasing [`Bop.solution`](../../../math/cpsat/sig/BOP.md#type-solution).

### <a name="type-status"></a>`status`

```sml
datatype status = datatype Bop.status
```

Termination status replicated from [`Bop.status`](../../../math/cpsat/sig/BOP.md#type-status).

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default BOP portfolio options ([`Bop.defaultOptions`](../../../math/cpsat/sig/BOP.md#val-defaultoptions)).

### <a name="val-poslit"></a>`posLit`

```sml
val posLit : int -> Bop.lit
```

`posLit v` returns the positive 1-based literal `v + 1` for 0-based variable `v`.

### <a name="val-neglit"></a>`negLit`

```sml
val negLit : int -> Bop.lit
```

`negLit v` returns the negated 1-based literal `~(v + 1)` for 0-based variable `v`.

### <a name="val-newbuilder"></a>`newBuilder`

```sml
val newBuilder : string -> builder
```

`newBuilder name` creates an empty immutable BOP problem builder named `name`.

### <a name="val-addvariable"></a>`addVariable`

```sml
val addVariable : string -> builder -> int * builder
```

`addVariable name b` appends a named Boolean variable and returns `(varIdx, b')`.

### <a name="val-addconstraint"></a>`addConstraint`

```sml
val addConstraint : {
  name : string,
  literals : Bop.lit list,
  coefficients : IntInf.int list,
  lowerBound : IntInf.int option,
  upperBound : IntInf.int option
} -> builder -> builder
```

`addConstraint spec b` appends a linear Boolean constraint to `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addconstraint.name"></a>`name` | `string` |  |
| <a name="fld-addconstraint.literals"></a>`literals` | `Bop.lit list` |  |
| <a name="fld-addconstraint.coefficients"></a>`coefficients` | `IntInf.int list` |  |
| <a name="fld-addconstraint.lowerbound"></a>`lowerBound` | `IntInf.int option` |  |
| <a name="fld-addconstraint.upperbound"></a>`upperBound` | `IntInf.int option` |  |

### <a name="val-setobjective"></a>`setObjective`

```sml
val setObjective : {
  literals : Bop.lit list,
  coefficients : IntInf.int list,
  offset : real,
  scalingFactor : real
} -> builder -> builder
```

`setObjective spec b` attaches a scaled linear minimization objective to `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setobjective.literals"></a>`literals` | `Bop.lit list` |  |
| <a name="fld-setobjective.coefficients"></a>`coefficients` | `IntInf.int list` |  |
| <a name="fld-setobjective.offset"></a>`offset` | `real` |  |
| <a name="fld-setobjective.scalingfactor"></a>`scalingFactor` | `real` |  |

### <a name="val-setassignment"></a>`setAssignment`

```sml
val setAssignment : Bop.lit list -> builder -> builder
```

`setAssignment lits b` attaches an optional partial or complete literal assignment to `b`.

### <a name="val-setoriginalnumvars"></a>`setOriginalNumVars`

```sml
val setOriginalNumVars : int -> builder -> builder
```

`setOriginalNumVars n b` records the original variable count `n` on `b`.

### <a name="val-build"></a>`build`

```sml
val build : builder -> problem
```

`build b` materializes `b` as a [`Bop.problem`](../../../math/cpsat/sig/BOP.md#type-problem).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves `prob` under `opts` by delegating to [`Bop.solve`](../../../math/cpsat/sig/BOP.md#val-solve).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on invalid options or exceeded resource limits.

### <a name="val-solvedefault"></a>`solveDefault`

```sml
val solveDefault : problem -> solution
```

`solveDefault prob` solves `prob` under [`defaultOptions`](#val-defaultoptions).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on exceeded resource limits.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : problem * bool vector -> string option
```

`checkSolution (prob, sol)` returns `NONE` iff `sol` satisfies all constraints of `prob`.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : problem * bool vector -> real
```

`objectiveValue (prob, sol)` returns the displayed objective value of `prob` at `sol`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidModel`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-invalidmodel) on assignment length mismatch.

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase name of `st`.

### <a name="val-encodeproblem"></a>`encodeProblem`

```sml
val encodeProblem : problem -> Word8Vector.vector
```

`encodeProblem prob` encodes `prob` to binary LinearBooleanProblem bytes via [`CpSatProto`](../../../math/cpsat-io/str/CpSatProto.md).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on wire range overflow.

### <a name="val-decodeproblem"></a>`decodeProblem`

```sml
val decodeProblem : CpSatLimits.t -> Word8Vector.vector -> problem
```

`decodeProblem lim bytes` decodes binary LinearBooleanProblem `bytes` enforcing `lim`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on codec or resource limit failures.

### <a name="val-exporttofile"></a>`exportToFile`

```sml
val exportToFile : {compress : bool} -> string * problem -> unit
```

`exportToFile {compress} (path, prob)` writes `prob` as plain or Gzip LinearBooleanProblem.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on wire range overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exporttofile.compress"></a>`compress` | `bool` |  |

### <a name="val-importfromfile"></a>`importFromFile`

```sml
val importFromFile : CpSatLimits.t -> string -> problem
```

`importFromFile lim path` reads a plain or Gzip LinearBooleanProblem file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on codec or resource limit failures.

## See also

`BOP`, `CPSAT_PROTO`, `CPSAT_IO`

---

<sub>Generated by runedoc from lib/compat/ortools/sat/ortools\_bop\_sig.sml; do not edit.</sub>
