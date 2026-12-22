# signature DBF

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **DBF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/dbf\_sig.sml](../../../../lib/gis/io/dbf_sig.sml) |

## Synopsis

```sml
signature DBF
structure Dbf :> DBF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dbf`](../str/Dbf.md) | dBase III/IV/V (`.dbf`) tabular reader, writer, and O(1)-memory row streamer with `.cpg` and LDID character encoding support via `lib/encoding`. | [lib/gis/io/dbf.sml](../../../../lib/gis/io/dbf.sml) |

dBase III/IV/V (`.dbf`) tabular reader, writer, and O(1)-memory row streamer
with `.cpg` and LDID character encoding support via `lib/encoding`.

## Contents

[Codepage and LDID mapping](#codepage-and-ldid-mapping) &middot;
[Schema and value helpers](#schema-and-value-helpers) &middot;
[Whole-table decoding and encoding](#whole-table-decoding-and-encoding) &middot;
[O(1)-memory streaming reader and writer](#o1-memory-streaming-reader-and-writer)

## Interface

<pre>
signature DBF =
sig
  datatype <a href="#type-field_type">field_type</a> =
      <a href="#con-charfield">CharField</a>
    | <a href="#con-numericfield">NumericField</a>
    | <a href="#con-floatfield">FloatField</a>
    | <a href="#con-logicalfield">LogicalField</a>
    | <a href="#con-datefield">DateField</a>
    | <a href="#con-memofield">MemoField</a>
  type <a href="#type-field_desc">field_desc</a> = {
    <a href="#fld-field_desc.name">name</a> : string,
    <a href="#fld-field_desc.fieldtype">fieldType</a> : field_type,
    <a href="#fld-field_desc.length">length</a> : int,
    <a href="#fld-field_desc.decimals">decimals</a> : int
  }
  datatype <a href="#type-value">value</a> =
      <a href="#con-dbfnull">DbfNull</a>
    | <a href="#con-dbfstring">DbfString</a> of string
    | <a href="#con-dbfint">DbfInt</a> of IntInf.int
    | <a href="#con-dbffloat">DbfFloat</a> of real
    | <a href="#con-dbfbool">DbfBool</a> of bool
    | <a href="#con-dbfdate">DbfDate</a> of {<a href="#fld-dbfdate.year">year</a> : int, <a href="#fld-dbfdate.month">month</a> : int, <a href="#fld-dbfdate.day">day</a> : int}
    | <a href="#con-dbfmemo">DbfMemo</a> of string
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.version">version</a> : int,
    <a href="#fld-header.lastupdate">lastUpdate</a> : {year : int, month : int, day : int},
    <a href="#fld-header.recordcount">recordCount</a> : int,
    <a href="#fld-header.headerbytes">headerBytes</a> : int,
    <a href="#fld-header.recordbytes">recordBytes</a> : int,
    <a href="#fld-header.ldid">ldid</a> : Word8.word,
    <a href="#fld-header.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-header.fields">fields</a> : field_desc vector
  }
  type <a href="#type-row">row</a> = {
    <a href="#fld-row.deleted">deleted</a> : bool,
    <a href="#fld-row.values">values</a> : value vector
  }
  type <a href="#type-table">table</a> = {
    <a href="#fld-table.header">header</a> : header,
    <a href="#fld-table.rows">rows</a> : row vector
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-read_options.cpg">cpg</a> : string option,
    <a href="#fld-read_options.defaultencoding">defaultEncoding</a> : Encoding.scheme,
    <a href="#fld-read_options.includedeleted">includeDeleted</a> : bool,
    <a href="#fld-read_options.memo">memo</a> : ByteSource.source option
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.version">version</a> : int,
    <a href="#fld-write_options.lastupdate">lastUpdate</a> : {year : int, month : int, day : int} option,
    <a href="#fld-write_options.memosink">memoSink</a> : ByteSink.sink option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-parsecodepage">parseCodepage</a> : string -&gt; Encoding.scheme option
  val <a href="#val-codepagename">codepageName</a> : Encoding.scheme -&gt; string
  val <a href="#val-schemefromldid">schemeFromLdid</a> : Word8.word -&gt; Encoding.scheme option
  val <a href="#val-schemetoldid">schemeToLdid</a> : Encoding.scheme -&gt; Word8.word
  val <a href="#val-makefield">makeField</a> : string * field_type * int * int -&gt; field_desc
  val <a href="#val-rowtoassoc">rowToAssoc</a> : field_desc vector * row -&gt; (string * value) list
  val <a href="#val-valuetojson">valueToJson</a> : value -&gt; Json.value
  val <a href="#val-equalvalue">equalValue</a> : value * value -&gt; bool
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; table
  val <a href="#val-decodewith">decodeWith</a> : read_options -&gt; Word8Vector.vector -&gt; table
  val <a href="#val-readsource">readSource</a> : read_options -&gt; ByteSource.source -&gt; table
  val <a href="#val-encode">encode</a> : field_desc vector * row list -&gt; Word8Vector.vector
  val <a href="#val-encodewith">encodeWith</a> : write_options -&gt; field_desc vector * row list -&gt; Word8Vector.vector
  val <a href="#val-writetosink">writeToSink</a> : write_options -&gt; ByteSink.sink -&gt; field_desc vector * row list -&gt; unit
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-openreader">openReader</a> : read_options -&gt; ByteSource.source -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; header
  val <a href="#val-nextrow">nextRow</a> : reader -&gt; row option
  val <a href="#val-readrowat">readRowAt</a> : reader * int -&gt; row
  val <a href="#val-foldrows">foldRows</a> : read_options -&gt; ByteSource.source -&gt; (row * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : write_options -&gt; ByteSink.sink -&gt; field_desc vector -&gt; writer
  val <a href="#val-writerow">writeRow</a> : writer * row -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

### <a name="type-field_type"></a>`field_type`

```sml
datatype field_type =
    CharField
  | NumericField
  | FloatField
  | LogicalField
  | DateField
  | MemoField
```

Supported dBase field types.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-charfield"></a>`CharField` |  | `'C'` fixed-width character string. |
| <a name="con-numericfield"></a>`NumericField` |  | `'N'` decimal integer or fixed-point number. |
| <a name="con-floatfield"></a>`FloatField` |  | `'F'` ASCII floating-point number. |
| <a name="con-logicalfield"></a>`LogicalField` |  | `'L'` single-byte boolean (`T`/`F`/`?`). |
| <a name="con-datefield"></a>`DateField` |  | `'D'` 8-byte `YYYYMMDD` calendar date. |
| <a name="con-memofield"></a>`MemoField` |  | `'M'` 10-byte block pointer into optional `.dbt` memo file. |

### <a name="type-field_desc"></a>`field_desc`

```sml
type field_desc = {
  name : string,
  fieldType : field_type,
  length : int,
  decimals : int
}
```

Schema descriptor for one dBase column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_desc.name"></a>`name` | `string` |  |
| <a name="fld-field_desc.fieldtype"></a>`fieldType` | `field_type` |  |
| <a name="fld-field_desc.length"></a>`length` | `int` |  |
| <a name="fld-field_desc.decimals"></a>`decimals` | `int` |  |

### <a name="type-value"></a>`value`

```sml
datatype value =
    DbfNull
  | DbfString of string
  | DbfInt of IntInf.int
  | DbfFloat of real
  | DbfBool of bool
  | DbfDate of {year : int, month : int, day : int}
  | DbfMemo of string
```

Typed cell value decoded from or encoded into a dBase record.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dbfnull"></a>`DbfNull` |  |  |
| <a name="con-dbfstring"></a>`DbfString` | `string` |  |
| <a name="con-dbfint"></a>`DbfInt` | `IntInf.int` |  |
| <a name="con-dbffloat"></a>`DbfFloat` | `real` |  |
| <a name="con-dbfbool"></a>`DbfBool` | `bool` |  |
| <a name="con-dbfdate"></a>`DbfDate` | `{year : int, month : int, day : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dbfdate.year"></a>`year` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dbfdate.month"></a>`month` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dbfdate.day"></a>`day` | `int` |  |
| <a name="con-dbfmemo"></a>`DbfMemo` | `string` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  version : int,
  lastUpdate : {year : int, month : int, day : int},
  recordCount : int,
  headerBytes : int,
  recordBytes : int,
  ldid : Word8.word,
  encoding : Encoding.scheme,
  fields : field_desc vector
}
```

Header metadata of a dBase table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.version"></a>`version` | `int` |  |
| <a name="fld-header.lastupdate"></a>`lastUpdate` | `{year : int, month : int, day : int}` |  |
| <a name="fld-header.recordcount"></a>`recordCount` | `int` |  |
| <a name="fld-header.headerbytes"></a>`headerBytes` | `int` |  |
| <a name="fld-header.recordbytes"></a>`recordBytes` | `int` |  |
| <a name="fld-header.ldid"></a>`ldid` | `Word8.word` |  |
| <a name="fld-header.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-header.fields"></a>`fields` | `field_desc vector` |  |

### <a name="type-row"></a>`row`

```sml
type row = {
  deleted : bool,
  values : value vector
}
```

A single dBase table row with deletion flag and column-aligned values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-row.deleted"></a>`deleted` | `bool` |  |
| <a name="fld-row.values"></a>`values` | `value vector` |  |

### <a name="type-table"></a>`table`

```sml
type table = {
  header : header,
  rows : row vector
}
```

Complete in-memory dBase table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.header"></a>`header` | `header` |  |
| <a name="fld-table.rows"></a>`rows` | `row vector` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : GisLimits.limits,
  cpg : string option,
  defaultEncoding : Encoding.scheme,
  includeDeleted : bool,
  memo : ByteSource.source option
}
```

Options for reading a `.dbf` file with optional `.cpg` codepage and `.dbt` memo source.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-read_options.cpg"></a>`cpg` | `string option` |  |
| <a name="fld-read_options.defaultencoding"></a>`defaultEncoding` | `Encoding.scheme` |  |
| <a name="fld-read_options.includedeleted"></a>`includeDeleted` | `bool` |  |
| <a name="fld-read_options.memo"></a>`memo` | `ByteSource.source option` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  encoding : Encoding.scheme,
  version : int,
  lastUpdate : {year : int, month : int, day : int} option,
  memoSink : ByteSink.sink option
}
```

Options for writing a `.dbf` file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.version"></a>`version` | `int` |  |
| <a name="fld-write_options.lastupdate"></a>`lastUpdate` | `{year : int, month : int, day : int} option` |  |
| <a name="fld-write_options.memosink"></a>`memoSink` | `ByteSink.sink option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults), [`Encoding.Windows1252`](../../encoding/sig/ENCODING.md#con-windows1252) fallback, skipping deleted rows.

**Example** `not (#includeDeleted Dbf.defaultReadOptions)`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options using [`Encoding.Utf8`](../../encoding/sig/ENCODING.md#con-utf8) and dBase III version `0x03`.

**Example** `#version Dbf.defaultWriteOptions = 0x03`

## Codepage and LDID mapping

### <a name="val-parsecodepage"></a>`parseCodepage`

```sml
val parseCodepage : string -> Encoding.scheme option
```

`parseCodepage text` resolves a `.cpg` codepage string (e.g. `"UTF-8"`, `"CP1252"`, `"SJIS"`) to [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme).

**Example** `Dbf.parseCodepage "UTF-8" = SOME Encoding.Utf8 andalso Dbf.parseCodepage "CP1252" = SOME Encoding.Windows1252`

### <a name="val-codepagename"></a>`codepageName`

```sml
val codepageName : Encoding.scheme -> string
```

`codepageName enc` returns the canonical `.cpg` identifier string for `enc`.

**Example** `Dbf.codepageName Encoding.Utf8 = "UTF-8"`

### <a name="val-schemefromldid"></a>`schemeFromLdid`

```sml
val schemeFromLdid : Word8.word -> Encoding.scheme option
```

`schemeFromLdid b` maps a dBase header LDID byte `b` to an [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme), or `NONE` if unset/unknown.

**Example** `Dbf.schemeFromLdid 0wx03 = SOME Encoding.Windows1252`

### <a name="val-schemetoldid"></a>`schemeToLdid`

```sml
val schemeToLdid : Encoding.scheme -> Word8.word
```

`schemeToLdid enc` returns the dBase LDID byte for `enc` (`0wx00` when represented via `.cpg` such as UTF-8).

**Example** `Dbf.schemeToLdid Encoding.Windows1252 = 0wx03`

## Schema and value helpers

### <a name="val-makefield"></a>`makeField`

```sml
val makeField : string * field_type * int * int -> field_desc
```

`makeField (name, ftype, len, dec)` validates and constructs a [`field_desc`](#type-field_desc).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid field name, length, or decimal count.

**Example** `#length (Dbf.makeField ("NAME", Dbf.CharField, 32, 0)) = 32`

### <a name="val-rowtoassoc"></a>`rowToAssoc`

```sml
val rowToAssoc : field_desc vector * row -> (string * value) list
```

`rowToAssoc (fields, r)` pairs column names with cell values for row `r`.

### <a name="val-valuetojson"></a>`valueToJson`

```sml
val valueToJson : value -> Json.value
```

`valueToJson v` converts a [`Dbf.value`](#type-value) to its corresponding [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-equalvalue"></a>`equalValue`

```sml
val equalValue : value * value -> bool
```

`equalValue (a, b)` compares two [`Dbf.value`](#type-value) values using [`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) for floats.

**Example** `Dbf.equalValue (Dbf.DbfFloat 1.5, Dbf.DbfFloat 1.5)`

## Whole-table decoding and encoding

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> table
```

`decode bytes` decodes a `.dbf` byte vector using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `let val fs = Vector.fromList [Dbf.makeField ("ID", Dbf.NumericField, 5, 0)] val bytes = Dbf.encode (fs, [{deleted = false, values = Vector.fromList [Dbf.DbfInt (IntInf.fromInt 42)]}]) val t = Dbf.decode bytes in Vector.length (#rows t) = 1 end`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : read_options -> Word8Vector.vector -> table
```

`decodeWith opts bytes` decodes a `.dbf` byte vector under explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : read_options -> ByteSource.source -> table
```

`readSource opts src` reads an entire `.dbf` table from [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encode"></a>`encode`

```sml
val encode : field_desc vector * row list -> Word8Vector.vector
```

`encode (fields, rows)` encodes `fields` and `rows` into a `.dbf` byte vector using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on schema or value mismatch.

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : write_options -> field_desc vector * row list -> Word8Vector.vector
```

`encodeWith opts (fields, rows)` encodes `fields` and `rows` into a `.dbf` byte vector under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on schema or value mismatch.

### <a name="val-writetosink"></a>`writeToSink`

```sml
val writeToSink : write_options -> ByteSink.sink -> field_desc vector * row list -> unit
```

`writeToSink opts sink (fields, rows)` writes `fields` and `rows` to `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on schema or value mismatch.

## O(1)-memory streaming reader and writer

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Pull-based constant-memory `.dbf` row reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Push-based constant-memory `.dbf` row writer.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_options -> ByteSource.source -> reader
```

`openReader opts src` parses the `.dbf` header from `src` and verifies table size bounds before reading rows.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> header
```

`readerHeader r` returns the parsed header metadata of `r`.

### <a name="val-nextrow"></a>`nextRow`

```sml
val nextRow : reader -> row option
```

`nextRow r` reads and decodes the next row from `r`, or `NONE` at EOF.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if record bytes are malformed.

### <a name="val-readrowat"></a>`readRowAt`

```sml
val readRowAt : reader * int -> row
```

`readRowAt (r, index)` seeks directly to 0-based record `index` in `r` and decodes it.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if `index` is out of range or `r` is closed.

### <a name="val-foldrows"></a>`foldRows`

```sml
val foldRows : read_options -> ByteSource.source -> (row * 'a -> 'a) -> 'a -> 'a
```

`foldRows opts src f init` folds `f` left-to-right over every row in `src` in O(1) memory.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` marks `r` closed (idempotent; does not close caller's [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source)).

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : write_options -> ByteSink.sink -> field_desc vector -> writer
```

`openWriter opts sink fields` writes the `.dbf` header and field descriptors to `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid schema.

### <a name="val-writerow"></a>`writeRow`

```sml
val writeRow : writer * row -> unit
```

`writeRow (w, r)` encodes and appends row `r` to `w`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if `w` is closed or row length mismatches schema.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` appends the `0x1A` EOF marker, backpatches `recordCount` if `sink` is seekable, and flushes.

## See also

[`SHAPEFILE`](../sig/SHAPEFILE.md), `GIS_LIMITS`, `ENCODING`

---

<sub>Generated by runedoc from lib/gis/io/dbf\_sig.sml; do not edit.</sub>
