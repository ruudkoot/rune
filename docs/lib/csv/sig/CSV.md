# signature CSV

[Csv](../README.md) &rsaquo; Text and terminals &rsaquo; **CSV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/csv/csv\_sig.sml](../../../../lib/csv/csv_sig.sml) |

## Synopsis

```sml
signature CSV
structure Csv :> CSV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Csv`](../str/Csv.md) | Strict RFC 4180 CSV and TSV parser, serializer, streaming row fold, zero-copy byte-slice column scanner, and automatic column-type inference. | [lib/csv/csv.sml](../../../../lib/csv/csv.sml) |

Strict RFC 4180 CSV and TSV parser, serializer, streaming row fold,
zero-copy byte-slice column scanner, and automatic column-type inference.

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Default Options](#default-options) &middot;
[Parsing &amp; Streaming](#parsing--streaming) &middot;
[Schema Inference &amp; Serialization](#schema-inference--serialization)

## Interface

<pre>
signature CSV =
sig
  datatype <a href="#type-inferred_type">inferred_type</a> =
      <a href="#con-tint">TInt</a>
    | <a href="#con-tint64">TInt64</a>
    | <a href="#con-treal">TReal</a>
    | <a href="#con-tbool">TBool</a>
    | <a href="#con-tdate">TDate</a>
    | <a href="#con-tstring">TString</a>
  type <a href="#type-inferred_col">inferred_col</a> = {
    <a href="#fld-inferred_col.name">name</a> : string,
    <a href="#fld-inferred_col.coltype">colType</a> : inferred_type,
    <a href="#fld-inferred_col.nullable">nullable</a> : bool
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.delim">delim</a> : char,
    <a href="#fld-options.quote">quote</a> : char,
    <a href="#fld-options.hasheader">hasHeader</a> : bool,
    <a href="#fld-options.trimwhitespace">trimWhitespace</a> : bool,
    <a href="#fld-options.missingtokens">missingTokens</a> : string list,
    <a href="#fld-options.maxrows">maxRows</a> : int,
    <a href="#fld-options.maxfields">maxFields</a> : int,
    <a href="#fld-options.maxcellbytes">maxCellBytes</a> : int
  }
  type <a href="#type-table">table</a> = {
    <a href="#fld-table.headers">headers</a> : string vector,
    <a href="#fld-table.rows">rows</a> : string vector vector
  }
  exception <a href="#exn-csverror">CsvError</a> of string
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-tsvoptions">tsvOptions</a> : options
  val <a href="#val-parsestring">parseString</a> : options -&gt; string -&gt; table
  val <a href="#val-parsefile">parseFile</a> : options -&gt; string -&gt; table
  val <a href="#val-foldstring">foldString</a> : options -&gt; (string vector * int * string vector * 'a -&gt; 'a) -&gt; 'a -&gt; string -&gt; 'a
  val <a href="#val-foldfile">foldFile</a> : options -&gt; (string vector * int * string vector * 'a -&gt; 'a) -&gt; 'a -&gt; string -&gt; 'a
  val <a href="#val-scanslices">scanSlices</a> : options -&gt; (int * Substring.substring vector * 'a -&gt; 'a) -&gt; 'a -&gt; string -&gt; 'a
  val <a href="#val-inferschema">inferSchema</a> : {<a href="#fld-inferschema.options">options</a> : options, <a href="#fld-inferschema.samplerows">sampleRows</a> : int} -&gt; string -&gt; inferred_col list
  val <a href="#val-ismissing">isMissing</a> : options -&gt; string -&gt; bool
  val <a href="#val-tostring">toString</a> : options -&gt; table -&gt; string
  val <a href="#val-tofile">toFile</a> : options -&gt; string -&gt; table -&gt; unit
end
</pre>

## Types &amp; Exceptions

### <a name="type-inferred_type"></a>`inferred_type`

```sml
datatype inferred_type =
    TInt
  | TInt64
  | TReal
  | TBool
  | TDate
  | TString
```

Inferred primitive column type for schema-free CSV ingestion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tint"></a>`TInt` |  | 63-bit immediate integer (`int`). |
| <a name="con-tint64"></a>`TInt64` |  | 64-bit signed integer (`Int64.int`). |
| <a name="con-treal"></a>`TReal` |  | IEEE-754 binary64 floating-point (`real`). |
| <a name="con-tbool"></a>`TBool` |  | Boolean (`true`/`false`, `1`/`0`). |
| <a name="con-tdate"></a>`TDate` |  | ISO-8601 civil date (`YYYY-MM-DD`). |
| <a name="con-tstring"></a>`TString` |  | UTF-8 or raw byte string fallback. |

### <a name="type-inferred_col"></a>`inferred_col`

```sml
type inferred_col = {
  name : string,
  colType : inferred_type,
  nullable : bool
}
```

Inferred column descriptor produced by [`inferSchema`](#val-inferschema).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inferred_col.name"></a>`name` | `string` | Column header name or synthetic `col_N`. |
| <a name="fld-inferred_col.coltype"></a>`colType` | `inferred_type` | Widest non-null type seen across sampled rows. |
| <a name="fld-inferred_col.nullable"></a>`nullable` | `bool` | `true` if any sampled cell matched a missing sentinel. |

### <a name="type-options"></a>`options`

```sml
type options = {
  delim : char,
  quote : char,
  hasHeader : bool,
  trimWhitespace : bool,
  missingTokens : string list,
  maxRows : int,
  maxFields : int,
  maxCellBytes : int
}
```

Configurable RFC 4180 parser and DoS-limit options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.delim"></a>`delim` | `char` | Field separator, e.g. `#","` or `#"\t"`. |
| <a name="fld-options.quote"></a>`quote` | `char` | Field quote character, typically `#"\""`. |
| <a name="fld-options.hasheader"></a>`hasHeader` | `bool` | `true` when the first non-empty record is a header. |
| <a name="fld-options.trimwhitespace"></a>`trimWhitespace` | `bool` | Trim leading/trailing ASCII whitespace outside quotes. |
| <a name="fld-options.missingtokens"></a>`missingTokens` | `string list` | Tokens recognized as missing during inference/typed scan. |
| <a name="fld-options.maxrows"></a>`maxRows` | `int` | Maximum data rows allowed before raising [`CsvError`](#exn-csverror). |
| <a name="fld-options.maxfields"></a>`maxFields` | `int` | Maximum fields per row allowed before raising [`CsvError`](#exn-csverror). |
| <a name="fld-options.maxcellbytes"></a>`maxCellBytes` | `int` | Maximum byte length of a single cell. |

### <a name="type-table"></a>`table`

```sml
type table = {
  headers : string vector,
  rows : string vector vector
}
```

Parsed table consisting of optional header names and data rows.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.headers"></a>`headers` | `string vector` | Column headers (empty vector when `hasHeader = false`). |
| <a name="fld-table.rows"></a>`rows` | `string vector vector` | Rectangular or ragged row payload. |

### <a name="exn-csverror"></a>`CsvError`

```sml
exception CsvError of string
```

Raised on malformed quoting, truncated escape, or DoS limit violations.

## Default Options

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Standard RFC 4180 comma-separated options with headers enabled and bounded limits.

### <a name="val-tsvoptions"></a>`tsvOptions`

```sml
val tsvOptions : options
```

Tab-separated (`#"\t"`) options with headers enabled and bounded limits.

## Parsing &amp; Streaming

### <a name="val-parsestring"></a>`parseString`

```sml
val parseString : options -> string -> table
```

`parseString opts text` parses all CSV records in `text` under `opts`.

**Raises** [`CsvError`](#exn-csverror) on malformed input or if row, field, or cell limits are exceeded.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : options -> string -> table
```

`parseFile opts path` reads and parses the CSV file at `path` under `opts`.

**Raises** [`CsvError`](#exn-csverror) on malformed input or limit violations; [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be read.

### <a name="val-foldstring"></a>`foldString`

```sml
val foldString : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a
```

`foldString opts f init text` streams records from `text` without materializing all rows, passing `(headers, rowIdx, fields, acc)` to `f`.

**Raises** [`CsvError`](#exn-csverror) on malformed input or limit violations.

### <a name="val-foldfile"></a>`foldFile`

```sml
val foldFile : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a
```

`foldFile opts f init path` streams records directly from the file at `path`, passing `(headers, rowIdx, fields, acc)` to `f`.

**Raises** [`CsvError`](#exn-csverror) on malformed input or limit violations; [`IO.Io`](../../basis/sig/IO.md#exn-io) on file errors.

### <a name="val-scanslices"></a>`scanSlices`

```sml
val scanSlices : options -> (int * Substring.substring vector * 'a -> 'a) -> 'a -> string -> 'a
```

`scanSlices opts f init text` performs single-pass zero-copy [`Substring.substring`](../../basis/sig/SUBSTRING.md#val-substring) scanning over `text` for high-throughput typed column ingest.

**Raises** [`CsvError`](#exn-csverror) on malformed input or limit violations.

## Schema Inference &amp; Serialization

### <a name="val-inferschema"></a>`inferSchema`

```sml
val inferSchema : {options : options, sampleRows : int} -> string -> inferred_col list
```

`inferSchema {options, sampleRows} text` inspects up to `sampleRows` rows of `text` and infers column names, widest primitive types, and nullability.

**Raises** [`CsvError`](#exn-csverror) on malformed input or if `sampleRows < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inferschema.options"></a>`options` | `options` |  |
| <a name="fld-inferschema.samplerows"></a>`sampleRows` | `int` |  |

### <a name="val-ismissing"></a>`isMissing`

```sml
val isMissing : options -> string -> bool
```

`isMissing opts s` is `true` iff `s` matches one of `#missingTokens opts`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : options -> table -> string
```

`toString opts tbl` serializes `tbl` as RFC 4180 CSV text using `#delim opts`, `#quote opts`, and `#hasHeader opts`.

### <a name="val-tofile"></a>`toFile`

```sml
val toFile : options -> string -> table -> unit
```

`toFile opts path tbl` writes `tbl` as RFC 4180 CSV text to `path`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/csv/csv\_sig.sml; do not edit.</sub>
