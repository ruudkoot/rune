# signature REL_COL

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_COL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_col\_sig.sml](../../../../lib/relation/rel_col_sig.sml) |

## Synopsis

```sml
signature REL_COL
structure RelCol : REL_COL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelCol`](../str/RelCol.md) | Open extensible generative typed-column witnesses and unboxed columnar vector stores with packed validity bitmaps. | [lib/relation/rel\_col.sml](../../../../lib/relation/rel_col.sml) |

Open extensible generative typed-column witnesses and unboxed columnar
vector stores with packed validity bitmaps.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Built-In &amp; Custom Column Witnesses](#built-in--custom-column-witnesses) &middot;
[Witness Metadata &amp; Renaming](#witness-metadata--renaming) &middot;
[Building &amp; Reading Column Data](#building--reading-column-data)

## Interface

<pre>
signature REL_COL =
sig
  datatype <a href="#type-col_kind">col_kind</a> =
      <a href="#con-kint">KInt</a>
    | <a href="#con-kint64">KInt64</a>
    | <a href="#con-kreal">KReal</a>
    | <a href="#con-kbool">KBool</a>
    | <a href="#con-kstring">KString</a>
    | <a href="#con-kdate">KDate</a>
    | <a href="#con-kinstant">KInstant</a>
    | <a href="#con-krational">KRational</a>
    | <a href="#con-klist">KList</a> of col_kind
    | <a href="#con-kcustom">KCustom</a> of string
  type 'a <a href="#type-col">col</a>
  type <a href="#type-any_col">any_col</a>
  type <a href="#type-col_data">col_data</a>
  exception <a href="#exn-typemismatch">TypeMismatch</a> of string
  exception <a href="#exn-nullvalue">NullValue</a> of string
  val <a href="#val-int">int</a> : string -&gt; int col
  val <a href="#val-int64">int64</a> : string -&gt; Int64.int col
  val <a href="#val-real">real</a> : string -&gt; real col
  val <a href="#val-bool">bool</a> : string -&gt; bool col
  val <a href="#val-string">string</a> : string -&gt; string col
  val <a href="#val-date">date</a> : string -&gt; CivilDate.t col
  val <a href="#val-instant">instant</a> : string -&gt; DateTime.instant col
  val <a href="#val-rational">rational</a> : string -&gt; Rational.t col
  val <a href="#val-listof">listOf</a> : string * 'a col -&gt; 'a list col
  val <a href="#val-custom">custom</a> : {<a href="#fld-custom.name">name</a> : string, <a href="#fld-custom.ordhash">ordHash</a> : 'a OrdHash.t} -&gt; 'a col
  val <a href="#val-customtyped">customTyped</a> : {<a href="#fld-customtyped.name">name</a> : string, <a href="#fld-customtyped.typename">typeName</a> : string, <a href="#fld-customtyped.ordhash">ordHash</a> : 'a OrdHash.t} -&gt; 'a col
  val <a href="#val-rename">rename</a> : 'a col * string -&gt; 'a col
  val <a href="#val-renameany">renameAny</a> : any_col * string -&gt; any_col
  val <a href="#val-any">any</a> : 'a col -&gt; any_col
  val <a href="#val-name">name</a> : 'a col -&gt; string
  val <a href="#val-anyname">anyName</a> : any_col -&gt; string
  val <a href="#val-kind">kind</a> : 'a col -&gt; col_kind
  val <a href="#val-anykind">anyKind</a> : any_col -&gt; col_kind
  val <a href="#val-kindtostring">kindToString</a> : col_kind -&gt; string
  val <a href="#val-ordhash">ordHash</a> : 'a col -&gt; 'a OrdHash.t
  val <a href="#val-prismid">prismId</a> : 'a col -&gt; int
  val <a href="#val-anyprismid">anyPrismId</a> : any_col -&gt; int
  val <a href="#val-tabulate">tabulate</a> : 'a col -&gt; int -&gt; (int -&gt; 'a) -&gt; col_data
  val <a href="#val-tabulateopt">tabulateOpt</a> : 'a col -&gt; int -&gt; (int -&gt; 'a option) -&gt; col_data
  val <a href="#val-fromvector">fromVector</a> : 'a col -&gt; 'a vector -&gt; col_data
  val <a href="#val-fromoptvector">fromOptVector</a> : 'a col -&gt; 'a option vector -&gt; col_data
  val <a href="#val-fromlist">fromList</a> : 'a col -&gt; 'a list -&gt; col_data
  val <a href="#val-fromoptlist">fromOptList</a> : 'a col -&gt; 'a option list -&gt; col_data
  val <a href="#val-fromrealvector">fromRealVector</a> : real col -&gt; RealVector.vector -&gt; col_data
  val <a href="#val-dataname">dataName</a> : col_data -&gt; string
  val <a href="#val-datakind">dataKind</a> : col_data -&gt; col_kind
  val <a href="#val-datalen">dataLen</a> : col_data -&gt; int
  val <a href="#val-isnullat">isNullAt</a> : col_data * int -&gt; bool
  val <a href="#val-hasnulls">hasNulls</a> : col_data -&gt; bool
  val <a href="#val-nullcount">nullCount</a> : col_data -&gt; int
  val <a href="#val-get">get</a> : 'a col -&gt; col_data * int -&gt; 'a
  val <a href="#val-getopt">getOpt</a> : 'a col -&gt; col_data * int -&gt; 'a option
  val <a href="#val-tovector">toVector</a> : 'a col -&gt; col_data -&gt; 'a vector
  val <a href="#val-torealvector">toRealVector</a> : real col -&gt; col_data -&gt; RealVector.vector
  val <a href="#val-tooptvector">toOptVector</a> : 'a col -&gt; col_data -&gt; 'a option vector
  val <a href="#val-tolist">toList</a> : 'a col -&gt; col_data -&gt; 'a list
  val <a href="#val-tooptlist">toOptList</a> : 'a col -&gt; col_data -&gt; 'a option list
  val <a href="#val-showat">showAt</a> : col_data * int -&gt; string
  val <a href="#val-showoptat">showOptAt</a> : col_data * int -&gt; string option
end
</pre>

## Types &amp; Exceptions

### <a name="type-col_kind"></a>`col_kind`

```sml
datatype col_kind =
    KInt
  | KInt64
  | KReal
  | KBool
  | KString
  | KDate
  | KInstant
  | KRational
  | KList of col_kind
  | KCustom of string
```

Runtime storage tag identifying built-in unboxed representations vs. open custom ADTs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kint"></a>`KInt` |  | Unboxed 63-bit immediate `int vector`. |
| <a name="con-kint64"></a>`KInt64` |  | 64-bit `Int64.int vector`. |
| <a name="con-kreal"></a>`KReal` |  | Native VM unboxed `RealVector.vector`. |
| <a name="con-kbool"></a>`KBool` |  | Packed 1-bit-per-row `Word8Vector.vector`. |
| <a name="con-kstring"></a>`KString` |  | Dictionary-encoded or flat `string vector`. |
| <a name="con-kdate"></a>`KDate` |  | Unboxed Rata Die `int vector` (`CivilDate.t`). |
| <a name="con-kinstant"></a>`KInstant` |  | UTC instant column (`DateTime.instant`). |
| <a name="con-krational"></a>`KRational` |  | Exact rational column (`Rational.t`). |
| <a name="con-klist"></a>`KList` | `col_kind` | Nested list column for `explode`/`collect`. |
| <a name="con-kcustom"></a>`KCustom` | `string` | Arbitrary user SML '97 type via generative whole-vector store. |

### <a name="type-col"></a>`col`

```sml
type 'a col
```

Typed column witness binding a column name, storage kind, and [`OrdHash`](../str/OrdHash.md) dictionary to SML type `'a`.

### <a name="type-any_col"></a>`any_col`

```sml
type any_col
```

Existentially erased column witness for heterogeneous schema lists.

### <a name="type-col_data"></a>`col_data`

```sml
type col_data
```

Immutable columnar vector with optional packed [`Word8Vector`](../../basis/str/Word8Vector.md) validity bitmap.

### <a name="exn-typemismatch"></a>`TypeMismatch`

```sml
exception TypeMismatch of string
```

Raised when extracting a column with an incompatible typed `'a col` handle.

### <a name="exn-nullvalue"></a>`NullValue`

```sml
exception NullValue of string
```

Raised when reading a null cell via a non-optional accessor ([`get`](#val-get), [`toVector`](#val-tovector), [`toList`](#val-tolist)).

## Built-In &amp; Custom Column Witnesses

### <a name="val-int"></a>`int`

```sml
val int : string -> int col
```

`int name` creates an unboxed [`int`](#val-int) column witness named `name`.

### <a name="val-int64"></a>`int64`

```sml
val int64 : string -> Int64.int col
```

`int64 name` creates an [`Int64.int`](../../basis/sig/INTEGER.md#type-int) column witness named `name`.

### <a name="val-real"></a>`real`

```sml
val real : string -> real col
```

`real name` creates a native unboxed [`RealVector`](../../basis/str/RealVector.md) [`real`](#val-real) column witness named `name`.

### <a name="val-bool"></a>`bool`

```sml
val bool : string -> bool col
```

`bool name` creates a bit-packed [`bool`](#val-bool) column witness named `name`.

### <a name="val-string"></a>`string`

```sml
val string : string -> string col
```

`string name` creates a dictionary-capable [`string`](#val-string) column witness named `name`.

### <a name="val-date"></a>`date`

```sml
val date : string -> CivilDate.t col
```

`date name` creates a Rata Die unboxed [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t) column witness named `name`.

### <a name="val-instant"></a>`instant`

```sml
val instant : string -> DateTime.instant col
```

`instant name` creates a [`DateTime.instant`](../../calendar/sig/DATE_TIME.md#type-instant) column witness named `name`.

### <a name="val-rational"></a>`rational`

```sml
val rational : string -> Rational.t col
```

`rational name` creates an exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) column witness named `name`.

### <a name="val-listof"></a>`listOf`

```sml
val listOf : string * 'a col -> 'a list col
```

`listOf (name, elemCol)` creates a nested `'a list` column witness named `name`.

### <a name="val-custom"></a>`custom`

```sml
val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col
```

`custom {name, ordHash}` creates an open generative witness for any SML '97 type `'a` (including non-`eqtype` ADTs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custom.name"></a>`name` | `string` |  |
| <a name="fld-custom.ordhash"></a>`ordHash` | `'a OrdHash.t` |  |

### <a name="val-customtyped"></a>`customTyped`

```sml
val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col
```

`customTyped {name, typeName, ordHash}` creates a custom witness displaying `typeName` in schemas and [`Pretty`](../../pretty/str/Pretty.md) tables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customtyped.name"></a>`name` | `string` |  |
| <a name="fld-customtyped.typename"></a>`typeName` | `string` |  |
| <a name="fld-customtyped.ordhash"></a>`ordHash` | `'a OrdHash.t` |  |

## Witness Metadata &amp; Renaming

### <a name="val-rename"></a>`rename`

```sml
val rename : 'a col * string -> 'a col
```

`rename (c, newName)` returns a witness with the same type prism and `newName`.

### <a name="val-renameany"></a>`renameAny`

```sml
val renameAny : any_col * string -> any_col
```

`renameAny (c, newName)` renames an erased witness `c` to `newName`.

### <a name="val-any"></a>`any`

```sml
val any : 'a col -> any_col
```

`any c` erases `'a col` to [`any_col`](#type-any_col).

### <a name="val-name"></a>`name`

```sml
val name : 'a col -> string
```

`name c` returns the column name of `c`.

### <a name="val-anyname"></a>`anyName`

```sml
val anyName : any_col -> string
```

`anyName c` returns the column name of `c`.

### <a name="val-kind"></a>`kind`

```sml
val kind : 'a col -> col_kind
```

`kind c` returns the runtime storage kind of `c`.

### <a name="val-anykind"></a>`anyKind`

```sml
val anyKind : any_col -> col_kind
```

`anyKind c` returns the runtime storage kind of `c`.

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : col_kind -> string
```

`kindToString k` formats `k` for table headers and diagnostics.

### <a name="val-ordhash"></a>`ordHash`

```sml
val ordHash : 'a col -> 'a OrdHash.t
```

`ordHash c` returns the `'a OrdHash.t` dictionary carried by `c`.

### <a name="val-prismid"></a>`prismId`

```sml
val prismId : 'a col -> int
```

`prismId c` returns the canonical (built-in) or generative (custom) type-prism identifier of `c`.

### <a name="val-anyprismid"></a>`anyPrismId`

```sml
val anyPrismId : any_col -> int
```

`anyPrismId c` returns the type-prism identifier of erased witness `c`.

## Building &amp; Reading Column Data

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : 'a col -> int -> (int -> 'a) -> col_data
```

`tabulate c n f` builds a non-null [`col_data`](#type-col_data) of length `n` with row `i` equal to `f i`.

### <a name="val-tabulateopt"></a>`tabulateOpt`

```sml
val tabulateOpt : 'a col -> int -> (int -> 'a option) -> col_data
```

`tabulateOpt c n f` builds a nullable [`col_data`](#type-col_data) of length `n` from `f i`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : 'a col -> 'a vector -> col_data
```

`fromVector c v` builds a non-null [`col_data`](#type-col_data) from vector `v`.

### <a name="val-fromoptvector"></a>`fromOptVector`

```sml
val fromOptVector : 'a col -> 'a option vector -> col_data
```

`fromOptVector c v` builds a nullable [`col_data`](#type-col_data) from option vector `v`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : 'a col -> 'a list -> col_data
```

`fromList c xs` builds a non-null [`col_data`](#type-col_data) from list `xs`.

### <a name="val-fromoptlist"></a>`fromOptList`

```sml
val fromOptList : 'a col -> 'a option list -> col_data
```

`fromOptList c xs` builds a nullable [`col_data`](#type-col_data) from option list `xs`.

### <a name="val-fromrealvector"></a>`fromRealVector`

```sml
val fromRealVector : real col -> RealVector.vector -> col_data
```

`fromRealVector c v` builds a zero-copy unboxed [`real`](#val-real) column directly from [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

### <a name="val-dataname"></a>`dataName`

```sml
val dataName : col_data -> string
```

`dataName d` returns the column name of `d`.

### <a name="val-datakind"></a>`dataKind`

```sml
val dataKind : col_data -> col_kind
```

`dataKind d` returns the storage kind of `d`.

### <a name="val-datalen"></a>`dataLen`

```sml
val dataLen : col_data -> int
```

`dataLen d` returns the row count of `d`.

### <a name="val-isnullat"></a>`isNullAt`

```sml
val isNullAt : col_data * int -> bool
```

`isNullAt (d, i)` is `true` iff row `i` of `d` is missing.

### <a name="val-hasnulls"></a>`hasNulls`

```sml
val hasNulls : col_data -> bool
```

`hasNulls d` is `true` iff `d` contains at least one missing cell.

### <a name="val-nullcount"></a>`nullCount`

```sml
val nullCount : col_data -> int
```

`nullCount d` returns the number of missing cells in `d`.

### <a name="val-get"></a>`get`

```sml
val get : 'a col -> col_data * int -> 'a
```

`get c (d, i)` extracts the non-null value at row `i` of `d`.

**Raises** [`TypeMismatch`](#exn-typemismatch) if `c` does not match `d`; [`NullValue`](#exn-nullvalue) if row `i` is null; [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if out of bounds.

### <a name="val-getopt"></a>`getOpt`

```sml
val getOpt : 'a col -> col_data * int -> 'a option
```

`getOpt c (d, i)` extracts `SOME v` or `NONE` at row `i` of `d`.

**Raises** [`TypeMismatch`](#exn-typemismatch) if `c` does not match `d`; [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if out of bounds.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : 'a col -> col_data -> 'a vector
```

`toVector c d` materializes all non-null cells of `d` as an `'a vector`.

**Raises** [`TypeMismatch`](#exn-typemismatch) or [`NullValue`](#exn-nullvalue).

### <a name="val-torealvector"></a>`toRealVector`

```sml
val toRealVector : real col -> col_data -> RealVector.vector
```

`toRealVector c d` returns the unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) backing non-null [`real`](#val-real) column `d`.

**Raises** [`TypeMismatch`](#exn-typemismatch) or [`NullValue`](#exn-nullvalue).

### <a name="val-tooptvector"></a>`toOptVector`

```sml
val toOptVector : 'a col -> col_data -> 'a option vector
```

`toOptVector c d` materializes all cells of `d` as an `'a option vector`.

**Raises** [`TypeMismatch`](#exn-typemismatch).

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a col -> col_data -> 'a list
```

`toList c d` materializes all non-null cells of `d` as an `'a list`.

**Raises** [`TypeMismatch`](#exn-typemismatch) or [`NullValue`](#exn-nullvalue).

### <a name="val-tooptlist"></a>`toOptList`

```sml
val toOptList : 'a col -> col_data -> 'a option list
```

`toOptList c d` materializes all cells of `d` as an `'a option list`.

**Raises** [`TypeMismatch`](#exn-typemismatch).

### <a name="val-showat"></a>`showAt`

```sml
val showAt : col_data * int -> string
```

`showAt (d, i)` formats cell `i` of `d` (returning `"NULL"` when missing).

### <a name="val-showoptat"></a>`showOptAt`

```sml
val showOptAt : col_data * int -> string option
```

`showOptAt (d, i)` returns `SOME s` for non-null cell `i` or `NONE` when missing.

---

<sub>Generated by runedoc from lib/relation/rel\_col\_sig.sml; do not edit.</sub>
