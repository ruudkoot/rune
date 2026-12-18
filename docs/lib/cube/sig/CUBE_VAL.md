# signature CUBE_VAL

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_VAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_val\_sig.sml](../../../../lib/cube/cube_val_sig.sml) |

## Synopsis

```sml
signature CUBE_VAL
structure CubeVal :> CUBE_VAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeVal`](../str/CubeVal.md) | Dual-precision OLAP cell values, MDX Empty-propagating arithmetic, Excel/SSAS 4-section FORMAT\_STRING rendering, and explicit DoS limits. | [lib/cube/cube\_val.sml](../../../../lib/cube/cube_val.sml) |

Dual-precision OLAP cell values ([`real`](../../basis/sig/REAL.md#val-fromint) fast-path + exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) \+
[`Int64.int`](../../basis/sig/INTEGER.md#type-int)/`string`/[`bool`](../../basis/sig/BOOL.md#type-bool)/[`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t)), explicit [`Empty`](#con-empty) and structured
`CellError` semantics, MDX Empty arithmetic, Excel/SSAS `FORMAT_STRING`
rendering, and explicit DoS resource limits.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Defaults &amp; Predicates](#defaults--predicates) &middot;
[Conversions &amp; Comparisons](#conversions--comparisons) &middot;
[MDX Empty-Propagating Arithmetic](#mdx-empty-propagating-arithmetic) &middot;
[SSAS / Excel \`FORMAT\_STRING\`](#ssas--excel-formatstring)

## Interface

<pre>
signature CUBE_VAL =
sig
  datatype <a href="#type-cell_error">cell_error</a> =
      <a href="#con-divbyzero">DivByZero</a>
    | <a href="#con-cycle">Cycle</a> of string
    | <a href="#con-typeerror">TypeError</a> of string
    | <a href="#con-overflow">Overflow</a>
    | <a href="#con-securitydenied">SecurityDenied</a>
    | <a href="#con-limitexceeded">LimitExceeded</a> of string
    | <a href="#con-evalerror">EvalError</a> of string
  datatype <a href="#type-cell_val">cell_val</a> =
      <a href="#con-empty">Empty</a>
    | <a href="#con-vreal">VReal</a> of real
    | <a href="#con-vrational">VRational</a> of Rational.t
    | <a href="#con-vint64">VInt64</a> of Int64.int
    | <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-vstring">VString</a> of string
    | <a href="#con-vdate">VDate</a> of CivilDate.t
    | <a href="#con-verror">VError</a> of cell_error
  type <a href="#type-format_spec">format_spec</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxcells">maxCells</a> : int,
    <a href="#fld-limits.maxaxistuples">maxAxisTuples</a> : int,
    <a href="#fld-limits.maxrecursiondepth">maxRecursionDepth</a> : int,
    <a href="#fld-limits.maxsetsize">maxSetSize</a> : int,
    <a href="#fld-limits.maxcuboidbytes">maxCuboidBytes</a> : int,
    <a href="#fld-limits.maxwritebackleaves">maxWritebackLeaves</a> : int,
    <a href="#fld-limits.maxschemabytes">maxSchemaBytes</a> : int,
    <a href="#fld-limits.maxxmldepth">maxXmlDepth</a> : int
  }
  exception <a href="#exn-formaterror">FormatError</a> of string
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-isempty">isEmpty</a> : cell_val -&gt; bool
  val <a href="#val-iserror">isError</a> : cell_val -&gt; bool
  val <a href="#val-isnumeric">isNumeric</a> : cell_val -&gt; bool
  val <a href="#val-torealopt">toRealOpt</a> : cell_val -&gt; real option
  val <a href="#val-torationalopt">toRationalOpt</a> : cell_val -&gt; Rational.t option
  val <a href="#val-tointopt">toIntOpt</a> : cell_val -&gt; int option
  val <a href="#val-toboolopt">toBoolOpt</a> : cell_val -&gt; bool option
  val <a href="#val-tostring">toString</a> : cell_val -&gt; string
  val <a href="#val-errortag">errorTag</a> : cell_error -&gt; string
  val <a href="#val-compare">compare</a> : cell_val * cell_val -&gt; order
  val <a href="#val-equal">equal</a> : cell_val * cell_val -&gt; bool
  val <a href="#val-add">add</a> : cell_val * cell_val -&gt; cell_val
  val <a href="#val-sub">sub</a> : cell_val * cell_val -&gt; cell_val
  val <a href="#val-mul">mul</a> : cell_val * cell_val -&gt; cell_val
  val <a href="#val-divide">divide</a> : cell_val * cell_val -&gt; cell_val
  val <a href="#val-neg">neg</a> : cell_val -&gt; cell_val
  val <a href="#val-coalesceempty">coalesceEmpty</a> : cell_val * cell_val -&gt; cell_val
  val <a href="#val-parseformat">parseFormat</a> : string -&gt; format_spec
  val <a href="#val-formatval">formatVal</a> : format_spec -&gt; cell_val -&gt; string
  val <a href="#val-formatwithstring">formatWithString</a> : string -&gt; cell_val -&gt; string
end
</pre>

## Types &amp; Exceptions

### <a name="type-cell_error"></a>`cell_error`

```sml
datatype cell_error =
    DivByZero
  | Cycle of string
  | TypeError of string
  | Overflow
  | SecurityDenied
  | LimitExceeded of string
  | EvalError of string
```

Structured OLAP/MDX formula evaluation error attached to individual cells.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-divbyzero"></a>`DivByZero` |  | Division by zero (`#DIV/0!`). |
| <a name="con-cycle"></a>`Cycle` | `string` | Cyclic calculated member or cell formula (`#CYCLE!`). |
| <a name="con-typeerror"></a>`TypeError` | `string` | Incompatible operand type in an MDX expression (`#VALUE!`). |
| <a name="con-overflow"></a>`Overflow` |  | Numeric overflow (`#NUM!`). |
| <a name="con-securitydenied"></a>`SecurityDenied` |  | Cell read blocked by role-based cell security (`#N/A`). |
| <a name="con-limitexceeded"></a>`LimitExceeded` | `string` | Explicit resource/DoS budget exceeded (`#LIMIT!`). |
| <a name="con-evalerror"></a>`EvalError` | `string` | Other MDX evaluation error (`#ERR!`). |

### <a name="type-cell_val"></a>`cell_val`

```sml
datatype cell_val =
    Empty
  | VReal of real
  | VRational of Rational.t
  | VInt64 of Int64.int
  | VBool of bool
  | VString of string
  | VDate of CivilDate.t
  | VError of cell_error
```

Dual-precision tagged cell value supporting unboxed [`real`](../../basis/sig/REAL.md#val-fromint) analytics and exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) accounting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-empty"></a>`Empty` |  | Missing/empty multidimensional cell. |
| <a name="con-vreal"></a>`VReal` | `real` | IEEE-754 binary64 floating-point measure value. |
| <a name="con-vrational"></a>`VRational` | `Rational.t` | Exact arbitrary-precision rational value (zero-drift accounting/writeback). |
| <a name="con-vint64"></a>`VInt64` | `Int64.int` | Exact 64-bit signed integer count or key value. |
| <a name="con-vbool"></a>`VBool` | `bool` | Boolean value. |
| <a name="con-vstring"></a>`VString` | `string` | Text value. |
| <a name="con-vdate"></a>`VDate` | `CivilDate.t` | Civil date value (`lib/calendar`). |
| <a name="con-verror"></a>`VError` | `cell_error` | Structured cell-level formula or security error. |

### <a name="type-format_spec"></a>`format_spec`

```sml
type format_spec
```

Compiled Excel/SSAS `FORMAT_STRING` descriptor (positive;negative;zero;empty sections).

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxCells : int,
  maxAxisTuples : int,
  maxRecursionDepth : int,
  maxSetSize : int,
  maxCuboidBytes : int,
  maxWritebackLeaves : int,
  maxSchemaBytes : int,
  maxXmlDepth : int
}
```

Explicit DoS and bounded-memory limits enforced across MDX, MOLAP, XMLA, and writeback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxcells"></a>`maxCells` | `int` | Maximum cells in one [`CellSet`](../str/CellSet.md) (default `1_000_000`). |
| <a name="fld-limits.maxaxistuples"></a>`maxAxisTuples` | `int` | Maximum tuples on a single query axis (default `100_000`). |
| <a name="fld-limits.maxrecursiondepth"></a>`maxRecursionDepth` | `int` | Maximum MDX formula / `SCOPE` / parent-child recursion depth (default `64`). |
| <a name="fld-limits.maxsetsize"></a>`maxSetSize` | `int` | Maximum intermediate set cardinality during evaluation (default `250_000`). |
| <a name="fld-limits.maxcuboidbytes"></a>`maxCuboidBytes` | `int` | Default byte budget for materialized MOLAP/HOLAP cuboids (default `8 * 1024 * 1024`). |
| <a name="fld-limits.maxwritebackleaves"></a>`maxWritebackLeaves` | `int` | Maximum leaf cells touched by one `UPDATE CUBE` allocation (default `100_000`). |
| <a name="fld-limits.maxschemabytes"></a>`maxSchemaBytes` | `int` | Maximum input size for Mondrian XML / JSON / XMLA payloads (default `16 * 1024 * 1024`). |
| <a name="fld-limits.maxxmldepth"></a>`maxXmlDepth` | `int` | Maximum XML/MDX AST nesting depth (default `128`). |

### <a name="exn-formaterror"></a>`FormatError`

```sml
exception FormatError of string
```

Raised on invalid `FORMAT_STRING` syntax.

## Defaults &amp; Predicates

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource limits tuned to remain safe within a 16 MiB bounded heap.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : cell_val -> bool
```

`isEmpty v` is `true` iff `v` is [`Empty`](#con-empty).

### <a name="val-iserror"></a>`isError`

```sml
val isError : cell_val -> bool
```

`isError v` is `true` iff `v` is `VError _`.

### <a name="val-isnumeric"></a>`isNumeric`

```sml
val isNumeric : cell_val -> bool
```

`isNumeric v` is `true` for [`VReal`](#con-vreal), [`VRational`](#con-vrational), and [`VInt64`](#con-vint64).

## Conversions &amp; Comparisons

### <a name="val-torealopt"></a>`toRealOpt`

```sml
val toRealOpt : cell_val -> real option
```

`toRealOpt v` converts numeric `v` ([`VReal`](#con-vreal), [`VRational`](#con-vrational), [`VInt64`](#con-vint64)) to `SOME r`, or `NONE` for [`Empty`](#con-empty)/non-numeric/error.

### <a name="val-torationalopt"></a>`toRationalOpt`

```sml
val toRationalOpt : cell_val -> Rational.t option
```

`toRationalOpt v` converts [`VRational`](#con-vrational) or [`VInt64`](#con-vint64) (and finite [`VReal`](#con-vreal)) to `SOME q`, or `NONE`.

### <a name="val-tointopt"></a>`toIntOpt`

```sml
val toIntOpt : cell_val -> int option
```

`toIntOpt v` extracts an exact `int` from [`VInt64`](#con-vint64) or integral [`VRational`](#con-vrational), or `NONE`.

### <a name="val-toboolopt"></a>`toBoolOpt`

```sml
val toBoolOpt : cell_val -> bool option
```

`toBoolOpt v` coerces [`VBool`](#con-vbool) or non-zero numeric `v` to `SOME b`, or `NONE`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : cell_val -> string
```

`toString v` formats `v` cleanly for plain diagnostics and unformatted display.

### <a name="val-errortag"></a>`errorTag`

```sml
val errorTag : cell_error -> string
```

`errorTag err` returns the Excel/SSAS error code string (e.g., `"#DIV/0!"`, `"#CYCLE!"`).

### <a name="val-compare"></a>`compare`

```sml
val compare : cell_val * cell_val -> order
```

`compare (a, b)` defines a deterministic total order over [`cell_val`](#type-cell_val) ([`Empty`](#con-empty) first, [`VError`](#con-verror) last).

### <a name="val-equal"></a>`equal`

```sml
val equal : cell_val * cell_val -> bool
```

`equal (a, b)` tests semantic MDX equality (treating numerically equal [`VReal`](#con-vreal)/[`VRational`](#con-vrational)/[`VInt64`](#con-vint64) consistently).

## MDX Empty-Propagating Arithmetic

### <a name="val-add"></a>`add`

```sml
val add : cell_val * cell_val -> cell_val
```

`add (a, b)` computes MDX `a + b` (`Empty + x = x`, `Empty + Empty = Empty`; preserves exact [`VRational`](#con-vrational)).

### <a name="val-sub"></a>`sub`

```sml
val sub : cell_val * cell_val -> cell_val
```

`sub (a, b)` computes MDX `a - b` (`Empty - x = -x`, `x - Empty = x`, `Empty - Empty = Empty`).

### <a name="val-mul"></a>`mul`

```sml
val mul : cell_val * cell_val -> cell_val
```

`mul (a, b)` computes MDX `a * b` (`Empty * x = Empty`, `x * Empty = Empty`).

### <a name="val-divide"></a>`divide`

```sml
val divide : cell_val * cell_val -> cell_val
```

`divide (a, b)` computes MDX `a / b` (`Empty / x = Empty`, `x / Empty = Empty`, non-empty `x / 0 = VError DivByZero`).

### <a name="val-neg"></a>`neg`

```sml
val neg : cell_val -> cell_val
```

`neg a` computes MDX unary negation `-a` (`-Empty = Empty`).

### <a name="val-coalesceempty"></a>`coalesceEmpty`

```sml
val coalesceEmpty : cell_val * cell_val -> cell_val
```

`coalesceEmpty (a, b)` returns `b` if `a = Empty`, otherwise `a`.

## SSAS / Excel \`FORMAT\_STRING\`

### <a name="val-parseformat"></a>`parseFormat`

```sml
val parseFormat : string -> format_spec
```

`parseFormat pattern` compiles an Excel/SSAS `FORMAT_STRING` (`"#,##0.00;(#,##0.00);\"-\""`, `"Percent"`, `"Currency"`, etc.).

**Raises** [`FormatError`](#exn-formaterror) if `pattern` is malformed.

### <a name="val-formatval"></a>`formatVal`

```sml
val formatVal : format_spec -> cell_val -> string
```

`formatVal spec v` formats `v` using compiled [`format_spec`](#type-format_spec) `spec`.

### <a name="val-formatwithstring"></a>`formatWithString`

```sml
val formatWithString : string -> cell_val -> string
```

`formatWithString pattern v` parses `pattern` and formats `v` in one call.

---

<sub>Generated by runedoc from lib/cube/cube\_val\_sig.sml; do not edit.</sub>
