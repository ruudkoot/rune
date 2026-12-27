# signature FITS_TABLE

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **FITS_TABLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/fits\_table\_sig.sml](../../../../lib/astro/io/fits_table_sig.sml) |

## Synopsis

```sml
signature FITS_TABLE
structure FitsTable :> FITS_TABLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FitsTable`](../str/FitsTable.md) | Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q` 32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells) container with `TSCALn`/`TZEROn`/`TNULLn` metadata and `Pretty` formatting. | [lib/astro/io/fits\_table.sml](../../../../lib/astro/io/fits_table.sml) |

Typed columnar FITS `TABLE` (ASCII) and `BINTABLE` (binary, including `P`/`Q`
32-bit/64-bit variable-length heap arrays and `TDIMn` multidimensional cells)
container with `TSCALn`/`TZEROn`/`TNULLn` metadata and [`Pretty`](../../pretty/str/Pretty.md) formatting.

## Contents

[Types](#types) &middot;
[Construction &amp; Metadata](#construction--metadata) &middot;
[Typed Column &amp; Row Accessors](#typed-column--row-accessors)

## Interface

<pre>
signature FITS_TABLE =
sig
  datatype <a href="#type-col_type">col_type</a> =
      <a href="#con-collogical">ColLogical</a>
    | <a href="#con-colbit">ColBit</a>
    | <a href="#con-colbyte">ColByte</a>
    | <a href="#con-colint16">ColInt16</a>
    | <a href="#con-colint32">ColInt32</a>
    | <a href="#con-colint64">ColInt64</a>
    | <a href="#con-colascii">ColAscii</a>
    | <a href="#con-colfloat32">ColFloat32</a>
    | <a href="#con-colfloat64">ColFloat64</a>
    | <a href="#con-colcomplex32">ColComplex32</a>
    | <a href="#con-colcomplex64">ColComplex64</a>
  datatype <a href="#type-repeat">repeat</a> =
      <a href="#con-fixed">Fixed</a> of int
    | <a href="#con-vararray32">VarArray32</a> of int
    | <a href="#con-vararray64">VarArray64</a> of int
  type <a href="#type-column_spec">column_spec</a> = {
    <a href="#fld-column_spec.name">name</a> : string,
    <a href="#fld-column_spec.coltype">colType</a> : col_type,
    <a href="#fld-column_spec.repeat">repeat</a> : repeat,
    <a href="#fld-column_spec.tdim">tdim</a> : int list option,
    <a href="#fld-column_spec.unit">unit</a> : string option,
    <a href="#fld-column_spec.tscale">tscale</a> : real option,
    <a href="#fld-column_spec.tzero">tzero</a> : real option,
    <a href="#fld-column_spec.tnull">tnull</a> : Int64.int option,
    <a href="#fld-column_spec.tdisp">tdisp</a> : string option,
    <a href="#fld-column_spec.comment">comment</a> : string option
  }
  datatype <a href="#type-cell">cell</a> =
      <a href="#con-nullcell">NullCell</a>
    | <a href="#con-logicalcell">LogicalCell</a> of bool vector
    | <a href="#con-bitcell">BitCell</a> of bool vector
    | <a href="#con-bytecell">ByteCell</a> of Word8Vector.vector
    | <a href="#con-int16cell">Int16Cell</a> of int vector
    | <a href="#con-int32cell">Int32Cell</a> of Int32.int vector
    | <a href="#con-int64cell">Int64Cell</a> of Int64.int vector
    | <a href="#con-asciicell">AsciiCell</a> of string
    | <a href="#con-float32cell">Float32Cell</a> of real vector
    | <a href="#con-float64cell">Float64Cell</a> of real vector
    | <a href="#con-complex32cell">Complex32Cell</a> of Complex.t vector
    | <a href="#con-complex64cell">Complex64Cell</a> of Complex.t vector
  type <a href="#type-column">column</a> = {
    <a href="#fld-column.spec">spec</a> : column_spec,
    <a href="#fld-column.cells">cells</a> : cell vector
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : column_spec list -&gt; t
  val <a href="#val-fromcolumns">fromColumns</a> : column list -&gt; t
  val <a href="#val-nrows">nrows</a> : t -&gt; int
  val <a href="#val-ncols">ncols</a> : t -&gt; int
  val <a href="#val-schema">schema</a> : t -&gt; column_spec list
  val <a href="#val-columnindex">columnIndex</a> : t * string -&gt; int option
  val <a href="#val-columnspec">columnSpec</a> : t * string -&gt; column_spec option
  val <a href="#val-getcell">getCell</a> : t * int * string -&gt; cell
  val <a href="#val-getcolumn">getColumn</a> : t * string -&gt; cell vector
  val <a href="#val-getreals">getReals</a> : t * string -&gt; real option vector
  val <a href="#val-getint64s">getInt64s</a> : t * string -&gt; Int64.int option vector
  val <a href="#val-getstrings">getStrings</a> : t * string -&gt; string vector
  val <a href="#val-getbools">getBools</a> : t * string -&gt; bool option vector
  val <a href="#val-slicerows">sliceRows</a> : t * int * int -&gt; t
  val <a href="#val-filterrows">filterRows</a> : (int -&gt; bool) -&gt; t -&gt; t
  val <a href="#val-selectcolumns">selectColumns</a> : t * string list -&gt; t
  val <a href="#val-appendcolumn">appendColumn</a> : t * column -&gt; t
  val <a href="#val-formattform">formatTform</a> : col_type * repeat -&gt; string
  val <a href="#val-parsetform">parseTform</a> : string -&gt; col_type * repeat
  val <a href="#val-topretty">toPretty</a> : {<a href="#fld-topretty.maxrows">maxRows</a> : int, <a href="#fld-topretty.maxcolwidth">maxColWidth</a> : int} -&gt; t -&gt; unit Pretty.doc
end
</pre>

## Types

### <a name="type-col_type"></a>`col_type`

```sml
datatype col_type =
    ColLogical
  | ColBit
  | ColByte
  | ColInt16
  | ColInt32
  | ColInt64
  | ColAscii
  | ColFloat32
  | ColFloat64
  | ColComplex32
  | ColComplex64
```

FITS 4.0 scalar and array column element types (`TFORMn`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-collogical"></a>`ColLogical` |  | `L`: 1-byte boolean `'T'`/`'F'` (or NUL null). |
| <a name="con-colbit"></a>`ColBit` |  | `X`: packed MSB-first bit array. |
| <a name="con-colbyte"></a>`ColByte` |  | `B`: unsigned 8-bit byte. |
| <a name="con-colint16"></a>`ColInt16` |  | `I`: signed 16-bit integer. |
| <a name="con-colint32"></a>`ColInt32` |  | `J`: signed 32-bit integer. |
| <a name="con-colint64"></a>`ColInt64` |  | `K`: signed 64-bit integer. |
| <a name="con-colascii"></a>`ColAscii` |  | `A`: fixed-length ASCII string / character array. |
| <a name="con-colfloat32"></a>`ColFloat32` |  | `E`: IEEE-754 binary32 float. |
| <a name="con-colfloat64"></a>`ColFloat64` |  | `D`: IEEE-754 binary64 float. |
| <a name="con-colcomplex32"></a>`ColComplex32` |  | `C`: pair of IEEE-754 binary32 floats. |
| <a name="con-colcomplex64"></a>`ColComplex64` |  | `M`: pair of IEEE-754 binary64 floats. |

### <a name="type-repeat"></a>`repeat`

```sml
datatype repeat =
    Fixed of int
  | VarArray32 of int
  | VarArray64 of int
```

Column multiplicity: fixed repeat count (`rT`) or 32-bit `P` / 64-bit `Q` variable-length heap array.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixed"></a>`Fixed` | `int` | Fixed repeat count `r >= 0` (`1` for scalar). |
| <a name="con-vararray32"></a>`VarArray32` | `int` | `P`\-descriptor 32-bit heap pointer with max-length hint `maxLen`. |
| <a name="con-vararray64"></a>`VarArray64` | `int` | `Q`\-descriptor 64-bit heap pointer with max-length hint `maxLen`. |

### <a name="type-column_spec"></a>`column_spec`

```sml
type column_spec = {
  name : string,
  colType : col_type,
  repeat : repeat,
  tdim : int list option,
  unit : string option,
  tscale : real option,
  tzero : real option,
  tnull : Int64.int option,
  tdisp : string option,
  comment : string option
}
```

Full FITS 4.0 column schema descriptor (`TTYPEn`, `TFORMn`, `TUNITn`, `TDIMn`, `TSCALn`, `TZEROn`, `TNULLn`, `TDISPn`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column_spec.name"></a>`name` | `string` |  |
| <a name="fld-column_spec.coltype"></a>`colType` | `col_type` |  |
| <a name="fld-column_spec.repeat"></a>`repeat` | `repeat` |  |
| <a name="fld-column_spec.tdim"></a>`tdim` | `int list option` |  |
| <a name="fld-column_spec.unit"></a>`unit` | `string option` |  |
| <a name="fld-column_spec.tscale"></a>`tscale` | `real option` |  |
| <a name="fld-column_spec.tzero"></a>`tzero` | `real option` |  |
| <a name="fld-column_spec.tnull"></a>`tnull` | `Int64.int option` |  |
| <a name="fld-column_spec.tdisp"></a>`tdisp` | `string option` |  |
| <a name="fld-column_spec.comment"></a>`comment` | `string option` |  |

### <a name="type-cell"></a>`cell`

```sml
datatype cell =
    NullCell
  | LogicalCell of bool vector
  | BitCell of bool vector
  | ByteCell of Word8Vector.vector
  | Int16Cell of int vector
  | Int32Cell of Int32.int vector
  | Int64Cell of Int64.int vector
  | AsciiCell of string
  | Float32Cell of real vector
  | Float64Cell of real vector
  | Complex32Cell of Complex.t vector
  | Complex64Cell of Complex.t vector
```

Typed dynamic FITS cell value for generic row inspection and construction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullcell"></a>`NullCell` |  |  |
| <a name="con-logicalcell"></a>`LogicalCell` | `bool vector` |  |
| <a name="con-bitcell"></a>`BitCell` | `bool vector` |  |
| <a name="con-bytecell"></a>`ByteCell` | `Word8Vector.vector` |  |
| <a name="con-int16cell"></a>`Int16Cell` | `int vector` |  |
| <a name="con-int32cell"></a>`Int32Cell` | `Int32.int vector` |  |
| <a name="con-int64cell"></a>`Int64Cell` | `Int64.int vector` |  |
| <a name="con-asciicell"></a>`AsciiCell` | `string` |  |
| <a name="con-float32cell"></a>`Float32Cell` | `real vector` |  |
| <a name="con-float64cell"></a>`Float64Cell` | `real vector` |  |
| <a name="con-complex32cell"></a>`Complex32Cell` | `Complex.t vector` |  |
| <a name="con-complex64cell"></a>`Complex64Cell` | `Complex.t vector` |  |

### <a name="type-column"></a>`column`

```sml
type column = {
  spec : column_spec,
  cells : cell vector
}
```

Columnar payload paired with its [`column_spec`](#type-column_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column.spec"></a>`spec` | `column_spec` |  |
| <a name="fld-column.cells"></a>`cells` | `cell vector` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable FITS table (`TABLE` or `BINTABLE`).

## Construction &amp; Metadata

### <a name="val-empty"></a>`empty`

```sml
val empty : column_spec list -> t
```

`empty specs` builds a zero-row FITS table with schema `specs`.

### <a name="val-fromcolumns"></a>`fromColumns`

```sml
val fromColumns : column list -> t
```

`fromColumns cols` builds a FITS table from equal-row-count columns.

### <a name="val-nrows"></a>`nrows`

```sml
val nrows : t -> int
```

`nrows tbl` returns the number of rows (`NAXIS2`).

### <a name="val-ncols"></a>`ncols`

```sml
val ncols : t -> int
```

`ncols tbl` returns the number of columns (`TFIELDS`).

### <a name="val-schema"></a>`schema`

```sml
val schema : t -> column_spec list
```

`schema tbl` returns the ordered list of [`column_spec`](#type-column_spec) descriptors.

### <a name="val-columnindex"></a>`columnIndex`

```sml
val columnIndex : t * string -> int option
```

`columnIndex (tbl, name)` looks up the 0-based column index matching `name` (case-insensitive per FITS convention).

### <a name="val-columnspec"></a>`columnSpec`

```sml
val columnSpec : t * string -> column_spec option
```

`columnSpec (tbl, name)` returns the [`column_spec`](#type-column_spec) for column `name`.

## Typed Column &amp; Row Accessors

### <a name="val-getcell"></a>`getCell`

```sml
val getCell : t * int * string -> cell
```

`getCell (tbl, row, colName)` reads cell `(row, colName)`.

### <a name="val-getcolumn"></a>`getColumn`

```sml
val getColumn : t * string -> cell vector
```

`getColumn (tbl, colName)` returns the raw `cell vector` of column `colName`.

### <a name="val-getreals"></a>`getReals`

```sml
val getReals : t * string -> real option vector
```

`getReals (tbl, colName)` extracts a scalar numeric column as `real option vector` with `TSCALn`/`TZEROn` applied (`NONE` for `TNULLn`/`NaN`).

### <a name="val-getint64s"></a>`getInt64s`

```sml
val getInt64s : t * string -> Int64.int option vector
```

`getInt64s (tbl, colName)` extracts a scalar integer column as `Int64.int option vector` (`NONE` for `TNULLn`).

### <a name="val-getstrings"></a>`getStrings`

```sml
val getStrings : t * string -> string vector
```

`getStrings (tbl, colName)` extracts an `A`\-column as trimmed `string vector`.

### <a name="val-getbools"></a>`getBools`

```sml
val getBools : t * string -> bool option vector
```

`getBools (tbl, colName)` extracts a scalar `L`\-column as `bool option vector`.

### <a name="val-slicerows"></a>`sliceRows`

```sml
val sliceRows : t * int * int -> t
```

`sliceRows (tbl, start, len)` extracts contiguous rows `[start .. start + len - 1]`.

### <a name="val-filterrows"></a>`filterRows`

```sml
val filterRows : (int -> bool) -> t -> t
```

`filterRows pred tbl` keeps only rows where `pred rowIdx` returns `true`.

### <a name="val-selectcolumns"></a>`selectColumns`

```sml
val selectColumns : t * string list -> t
```

`selectColumns (tbl, names)` projects `tbl` onto the named subset of columns in order.

### <a name="val-appendcolumn"></a>`appendColumn`

```sml
val appendColumn : t * column -> t
```

`appendColumn (tbl, col)` appends a new equal-length column to `tbl`.

### <a name="val-formattform"></a>`formatTform`

```sml
val formatTform : col_type * repeat -> string
```

`formatTform (colType, repeat)` formats a canonical FITS `TFORMn` string (e.g. `"1D"`, `"16A"`, `"1PJ(120)"`).

### <a name="val-parsetform"></a>`parseTform`

```sml
val parseTform : string -> col_type * repeat
```

`parseTform text` parses a FITS `BINTABLE` `TFORMn` string into `(colType, repeat)`.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : {maxRows : int, maxColWidth : int} -> t -> unit Pretty.doc
```

`toPretty {maxRows, maxColWidth} tbl` formats `tbl` as an aligned [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topretty.maxrows"></a>`maxRows` | `int` |  |
| <a name="fld-topretty.maxcolwidth"></a>`maxColWidth` | `int` |  |

---

<sub>Generated by runedoc from lib/astro/io/fits\_table\_sig.sml; do not edit.</sub>
