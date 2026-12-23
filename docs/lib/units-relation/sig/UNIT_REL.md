# signature UNIT_REL

[Unit-Tagged Columnar DataFrames](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/units/relation/unit\_rel\_sig.sml](../../../../lib/units/relation/unit_rel_sig.sml) |

## Synopsis

```sml
signature UNIT_REL
structure UnitRel :> UNIT_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitRel`](../str/UnitRel.md) | Unit-tagged columnar DataFrames and unit-aligned relational operations bridging `lib/units` and `lib/relation` (`Rel.t`, `RelCol.col`). | [lib/units/relation/unit\_rel.sml](../../../../lib/units/relation/unit_rel.sml) |

Unit-tagged columnar DataFrames and unit-aligned relational operations
bridging `lib/units` and `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t), [`RelCol.col`](../../relation/sig/REL_COL.md#type-col)).

## Contents

[Schema Management](#schema-management) &middot;
[Construction &amp; Extraction](#construction--extraction) &middot;
[Unit-Checked Column Transformations &amp; Joins](#unit-checked-column-transformations--joins) &middot;
[CF / UDUNITS Metadata &amp; Pretty Formatting](#cf--udunits-metadata--pretty-formatting)

## Interface

<pre>
signature UNIT_REL =
sig
  type <a href="#type-unit_schema">unit_schema</a>
  type <a href="#type-t">t</a>
  val <a href="#val-emptyschema">emptySchema</a> : unit_schema
  val <a href="#val-bindunit">bindUnit</a> : string * Unit.t * unit_schema -&gt; unit_schema
  val <a href="#val-unbindunit">unbindUnit</a> : string * unit_schema -&gt; unit_schema
  val <a href="#val-lookupunit">lookupUnit</a> : unit_schema * string -&gt; Unit.t option
  val <a href="#val-schemabindings">schemaBindings</a> : unit_schema -&gt; (string * Unit.t) list
  val <a href="#val-attach">attach</a> : Rel.t * unit_schema -&gt; t
  val <a href="#val-rel">rel</a> : t -&gt; Rel.t
  val <a href="#val-schema">schema</a> : t -&gt; unit_schema
  val <a href="#val-fromquantityvec">fromQuantityVec</a> : real RelCol.col * QuantityVec.t -&gt; t
  val <a href="#val-toquantityvec">toQuantityVec</a> : t * real RelCol.col -&gt; QuantityVec.t
  val <a href="#val-toquantities">toQuantities</a> : t * real RelCol.col -&gt; Quantity.t option vector
  val <a href="#val-convertcol">convertCol</a> : t * real RelCol.col * Unit.t -&gt; t
  val <a href="#val-convertcolwith">convertColWith</a> : UnitConvert.policy -&gt; t * real RelCol.col * Unit.t -&gt; t
  val <a href="#val-deriveadd">deriveAdd</a> : {<a href="#fld-deriveadd.ur">ur</a> : t, <a href="#fld-deriveadd.left">left</a> : real RelCol.col, <a href="#fld-deriveadd.right">right</a> : real RelCol.col, <a href="#fld-deriveadd.dst">dst</a> : real RelCol.col} -&gt; t
  val <a href="#val-derivesub">deriveSub</a> : {<a href="#fld-derivesub.ur">ur</a> : t, <a href="#fld-derivesub.left">left</a> : real RelCol.col, <a href="#fld-derivesub.right">right</a> : real RelCol.col, <a href="#fld-derivesub.dst">dst</a> : real RelCol.col} -&gt; t
  val <a href="#val-derivemul">deriveMul</a> : {<a href="#fld-derivemul.ur">ur</a> : t, <a href="#fld-derivemul.left">left</a> : real RelCol.col, <a href="#fld-derivemul.right">right</a> : real RelCol.col, <a href="#fld-derivemul.dst">dst</a> : real RelCol.col} -&gt; t
  val <a href="#val-derivediv">deriveDiv</a> : {<a href="#fld-derivediv.ur">ur</a> : t, <a href="#fld-derivediv.left">left</a> : real RelCol.col, <a href="#fld-derivediv.right">right</a> : real RelCol.col, <a href="#fld-derivediv.dst">dst</a> : real RelCol.col} -&gt; t
  val <a href="#val-alignjoin">alignJoin</a> : {
    <a href="#fld-alignjoin.left">left</a> : t,
    <a href="#fld-alignjoin.right">right</a> : t,
    <a href="#fld-alignjoin.leftkey">leftKey</a> : real RelCol.col,
    <a href="#fld-alignjoin.rightkey">rightKey</a> : real RelCol.col
  } -&gt; t
  val <a href="#val-sumcol">sumCol</a> : t * real RelCol.col -&gt; Quantity.t
  val <a href="#val-meancol">meanCol</a> : t * real RelCol.col -&gt; Quantity.t
  val <a href="#val-fromudunitsmeta">fromUdunitsMeta</a> : (string * string) list -&gt; unit_schema
  val <a href="#val-toudunitsmeta">toUdunitsMeta</a> : unit_schema -&gt; (string * string) list
  val <a href="#val-pretty">pretty</a> : {<a href="#fld-pretty.maxrows">maxRows</a> : int, <a href="#fld-pretty.fmtconfig">fmtConfig</a> : UnitFormat.fmt_config} -&gt; t -&gt; unit Pretty.doc
end
</pre>

### <a name="type-unit_schema"></a>`unit_schema`

```sml
type unit_schema
```

Immutable schema mapping column names to their physical [`Unit.t`](../../units/sig/UNIT.md#type-t).

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable columnar [`Rel.t`](../../relation/sig/REL.md#type-t) paired with its validated [`unit_schema`](#type-unit_schema).

## Schema Management

### <a name="val-emptyschema"></a>`emptySchema`

```sml
val emptySchema : unit_schema
```

Empty unit schema with no column unit bindings.

### <a name="val-bindunit"></a>`bindUnit`

```sml
val bindUnit : string * Unit.t * unit_schema -> unit_schema
```

`bindUnit (colName, u, schema)` associates column `colName` with `u` in `schema`.

### <a name="val-unbindunit"></a>`unbindUnit`

```sml
val unbindUnit : string * unit_schema -> unit_schema
```

`unbindUnit (colName, schema)` removes any unit binding for `colName`.

### <a name="val-lookupunit"></a>`lookupUnit`

```sml
val lookupUnit : unit_schema * string -> Unit.t option
```

`lookupUnit (schema, colName)` returns the bound [`Unit.t`](../../units/sig/UNIT.md#type-t) for `colName`, if any.

### <a name="val-schemabindings"></a>`schemaBindings`

```sml
val schemaBindings : unit_schema -> (string * Unit.t) list
```

`schemaBindings schema` returns all `(colName, unit)` bindings in deterministic sorted order.

## Construction &amp; Extraction

### <a name="val-attach"></a>`attach`

```sml
val attach : Rel.t * unit_schema -> t
```

`attach (r, schema)` pairs relation `r` with `schema`, verifying every bound column exists in `r`.

### <a name="val-rel"></a>`rel`

```sml
val rel : t -> Rel.t
```

`rel ur` returns the underlying [`Rel.t`](../../relation/sig/REL.md#type-t).

### <a name="val-schema"></a>`schema`

```sml
val schema : t -> unit_schema
```

`schema ur` returns the [`unit_schema`](#type-unit_schema) of `ur`.

### <a name="val-fromquantityvec"></a>`fromQuantityVec`

```sml
val fromQuantityVec : real RelCol.col * QuantityVec.t -> t
```

`fromQuantityVec (col, qv)` creates a single-column [`UnitRel.t`](#type-t) from `qv` bound to `col`.

### <a name="val-toquantityvec"></a>`toQuantityVec`

```sml
val toQuantityVec : t * real RelCol.col -> QuantityVec.t
```

`toQuantityVec (ur, col)` extracts real column `col` with its bound unit as a [`QuantityVec.t`](../../units/sig/QUANTITY_VEC.md#type-t).

### <a name="val-toquantities"></a>`toQuantities`

```sml
val toQuantities : t * real RelCol.col -> Quantity.t option vector
```

`toQuantities (ur, col)` extracts real column `col` as a `Quantity.t option vector` preserving nulls.

## Unit-Checked Column Transformations &amp; Joins

### <a name="val-convertcol"></a>`convertCol`

```sml
val convertCol : t * real RelCol.col * Unit.t -> t
```

`convertCol (ur, col, dst)` converts all non-null values in `col` to `dst` and updates `schema ur`.

### <a name="val-convertcolwith"></a>`convertColWith`

```sml
val convertColWith : UnitConvert.policy -> t * real RelCol.col * Unit.t -> t
```

`convertColWith policy (ur, col, dst)` converts `col` to `dst` under `policy` (e.g., equivalency context).

### <a name="val-deriveadd"></a>`deriveAdd`

```sml
val deriveAdd : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t
```

`deriveAdd {ur, left, right, dst}` computes `dst = left + right` (converting `right` to `left`'s unit) and records the unit on `dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriveadd.ur"></a>`ur` | `t` |  |
| <a name="fld-deriveadd.left"></a>`left` | `real RelCol.col` |  |
| <a name="fld-deriveadd.right"></a>`right` | `real RelCol.col` |  |
| <a name="fld-deriveadd.dst"></a>`dst` | `real RelCol.col` |  |

### <a name="val-derivesub"></a>`deriveSub`

```sml
val deriveSub : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t
```

`deriveSub {ur, left, right, dst}` computes `dst = left - right` with automatic unit conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivesub.ur"></a>`ur` | `t` |  |
| <a name="fld-derivesub.left"></a>`left` | `real RelCol.col` |  |
| <a name="fld-derivesub.right"></a>`right` | `real RelCol.col` |  |
| <a name="fld-derivesub.dst"></a>`dst` | `real RelCol.col` |  |

### <a name="val-derivemul"></a>`deriveMul`

```sml
val deriveMul : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t
```

`deriveMul {ur, left, right, dst}` computes `dst = left * right` with product unit `Unit.mul (uL, uR)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivemul.ur"></a>`ur` | `t` |  |
| <a name="fld-derivemul.left"></a>`left` | `real RelCol.col` |  |
| <a name="fld-derivemul.right"></a>`right` | `real RelCol.col` |  |
| <a name="fld-derivemul.dst"></a>`dst` | `real RelCol.col` |  |

### <a name="val-derivediv"></a>`deriveDiv`

```sml
val deriveDiv : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t
```

`deriveDiv {ur, left, right, dst}` computes `dst = left / right` with quotient unit `Unit.divOp (uL, uR)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivediv.ur"></a>`ur` | `t` |  |
| <a name="fld-derivediv.left"></a>`left` | `real RelCol.col` |  |
| <a name="fld-derivediv.right"></a>`right` | `real RelCol.col` |  |
| <a name="fld-derivediv.dst"></a>`dst` | `real RelCol.col` |  |

### <a name="val-alignjoin"></a>`alignJoin`

```sml
val alignJoin : {
  left : t,
  right : t,
  leftKey : real RelCol.col,
  rightKey : real RelCol.col
} -> t
```

`alignJoin {left, right, leftKey, rightKey}` aligns `rightKey` to `leftKey`'s unit before performing an equi-join and merges both schemas.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alignjoin.left"></a>`left` | `t` |  |
| <a name="fld-alignjoin.right"></a>`right` | `t` |  |
| <a name="fld-alignjoin.leftkey"></a>`leftKey` | `real RelCol.col` |  |
| <a name="fld-alignjoin.rightkey"></a>`rightKey` | `real RelCol.col` |  |

### <a name="val-sumcol"></a>`sumCol`

```sml
val sumCol : t * real RelCol.col -> Quantity.t
```

`sumCol (ur, col)` computes the sum of non-null entries in `col` as a [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t).

### <a name="val-meancol"></a>`meanCol`

```sml
val meanCol : t * real RelCol.col -> Quantity.t
```

`meanCol (ur, col)` computes the mean of non-null entries in `col` as a [`Quantity.t`](../../units/sig/QUANTITY_POLY.md#type-t).

## CF / UDUNITS Metadata &amp; Pretty Formatting

### <a name="val-fromudunitsmeta"></a>`fromUdunitsMeta`

```sml
val fromUdunitsMeta : (string * string) list -> unit_schema
```

`fromUdunitsMeta pairs` parses `(colName, udunitsSpec)` metadata pairs into a [`unit_schema`](#type-unit_schema).

### <a name="val-toudunitsmeta"></a>`toUdunitsMeta`

```sml
val toUdunitsMeta : unit_schema -> (string * string) list
```

`toUdunitsMeta schema` exports `schema` as `(colName, udunitsSpec)` metadata pairs.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : {maxRows : int, fmtConfig : UnitFormat.fmt_config} -> t -> unit Pretty.doc
```

`pretty {maxRows, fmtConfig} ur` renders `ur` as a `unit Pretty.doc` table showing unit annotations in column headers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pretty.maxrows"></a>`maxRows` | `int` |  |
| <a name="fld-pretty.fmtconfig"></a>`fmtConfig` | `UnitFormat.fmt_config` |  |

---

<sub>Generated by runedoc from lib/units/relation/unit\_rel\_sig.sml; do not edit.</sub>
