# signature REL_IO

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_io\_sig.sml](../../../../lib/relation/rel_io_sig.sml) |

## Synopsis

```sml
signature REL_IO
structure RelIo :> REL_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelIo`](../str/RelIo.md) | Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion and serialization bridges for [`Rel.t`](../sig/REL.md#type-t). | [lib/relation/rel\_io.sml](../../../../lib/relation/rel_io.sml) |

Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion
and serialization bridges for [`Rel.t`](../sig/REL.md#type-t).

## Contents

[CSV / TSV (\`lib/csv\`)](#csv--tsv-libcsv) &middot;
[JSON &amp; NDJSON (\`lib/json\`)](#json--ndjson-libjson)

## Interface

<pre>
signature REL_IO =
sig
  val <a href="#val-fromcsvstring">fromCsvString</a> : {<a href="#fld-fromcsvstring.schema">schema</a> : RelCol.any_col list, <a href="#fld-fromcsvstring.options">options</a> : Csv.options} -&gt; string -&gt; Rel.t
  val <a href="#val-fromcsvfile">fromCsvFile</a> : {<a href="#fld-fromcsvfile.schema">schema</a> : RelCol.any_col list, <a href="#fld-fromcsvfile.options">options</a> : Csv.options} -&gt; string -&gt; Rel.t
  val <a href="#val-fromcsvinfer">fromCsvInfer</a> : {<a href="#fld-fromcsvinfer.options">options</a> : Csv.options, <a href="#fld-fromcsvinfer.samplerows">sampleRows</a> : int} -&gt; string -&gt; Rel.t
  val <a href="#val-fromcsvfileinfer">fromCsvFileInfer</a> : {<a href="#fld-fromcsvfileinfer.options">options</a> : Csv.options, <a href="#fld-fromcsvfileinfer.samplerows">sampleRows</a> : int} -&gt; string -&gt; Rel.t
  val <a href="#val-tocsvstring">toCsvString</a> : Csv.options -&gt; Rel.t -&gt; string
  val <a href="#val-tocsvfile">toCsvFile</a> : Csv.options -&gt; string -&gt; Rel.t -&gt; unit
  val <a href="#val-fromjson">fromJson</a> : RelCol.any_col list -&gt; Json.value -&gt; Rel.t
  val <a href="#val-fromjsonstring">fromJsonString</a> : RelCol.any_col list -&gt; string -&gt; Rel.t
  val <a href="#val-fromndjson">fromNdjson</a> : RelCol.any_col list -&gt; string -&gt; Rel.t
  val <a href="#val-tojson">toJson</a> : Rel.t -&gt; Json.value
  val <a href="#val-tojsonstring">toJsonString</a> : Rel.t -&gt; string
  val <a href="#val-tondjson">toNdjson</a> : Rel.t -&gt; string
end
</pre>

## CSV / TSV (\`lib/csv\`)

### <a name="val-fromcsvstring"></a>`fromCsvString`

```sml
val fromCsvString : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t
```

`fromCsvString {schema, options} text` ingests RFC 4180 CSV `text` directly into unboxed columnar [`Rel.t`](../sig/REL.md#type-t) via single-pass slice scanning.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsvstring.schema"></a>`schema` | `RelCol.any_col list` |  |
| <a name="fld-fromcsvstring.options"></a>`options` | `Csv.options` |  |

### <a name="val-fromcsvfile"></a>`fromCsvFile`

```sml
val fromCsvFile : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t
```

`fromCsvFile {schema, options} path` streams and ingests the CSV file at `path` into [`Rel.t`](../sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsvfile.schema"></a>`schema` | `RelCol.any_col list` |  |
| <a name="fld-fromcsvfile.options"></a>`options` | `Csv.options` |  |

### <a name="val-fromcsvinfer"></a>`fromCsvInfer`

```sml
val fromCsvInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t
```

`fromCsvInfer {options, sampleRows} text` infers column types automatically from up to `sampleRows` rows and ingests `text` into [`Rel.t`](../sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsvinfer.options"></a>`options` | `Csv.options` |  |
| <a name="fld-fromcsvinfer.samplerows"></a>`sampleRows` | `int` |  |

### <a name="val-fromcsvfileinfer"></a>`fromCsvFileInfer`

```sml
val fromCsvFileInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t
```

`fromCsvFileInfer {options, sampleRows} path` infers column types and ingests the CSV file at `path` into [`Rel.t`](../sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsvfileinfer.options"></a>`options` | `Csv.options` |  |
| <a name="fld-fromcsvfileinfer.samplerows"></a>`sampleRows` | `int` |  |

### <a name="val-tocsvstring"></a>`toCsvString`

```sml
val toCsvString : Csv.options -> Rel.t -> string
```

`toCsvString opts r` serializes `r` to RFC 4180 CSV text.

### <a name="val-tocsvfile"></a>`toCsvFile`

```sml
val toCsvFile : Csv.options -> string -> Rel.t -> unit
```

`toCsvFile opts path r` writes `r` as RFC 4180 CSV text to `path`.

## JSON &amp; NDJSON (\`lib/json\`)

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : RelCol.any_col list -> Json.value -> Rel.t
```

`fromJson schema v` decodes a JSON array of objects `v` into [`Rel.t`](../sig/REL.md#type-t) under `schema`.

### <a name="val-fromjsonstring"></a>`fromJsonString`

```sml
val fromJsonString : RelCol.any_col list -> string -> Rel.t
```

`fromJsonString schema text` parses JSON array text `text` into [`Rel.t`](../sig/REL.md#type-t).

### <a name="val-fromndjson"></a>`fromNdjson`

```sml
val fromNdjson : RelCol.any_col list -> string -> Rel.t
```

`fromNdjson schema text` parses newline-delimited JSON objects into [`Rel.t`](../sig/REL.md#type-t).

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : Rel.t -> Json.value
```

`toJson r` encodes `r` as a JSON array of row objects.

### <a name="val-tojsonstring"></a>`toJsonString`

```sml
val toJsonString : Rel.t -> string
```

`toJsonString r` serializes `r` as compact JSON text.

### <a name="val-tondjson"></a>`toNdjson`

```sml
val toNdjson : Rel.t -> string
```

`toNdjson r` serializes `r` as newline-delimited JSON objects.

---

<sub>Generated by runedoc from lib/relation/rel\_io\_sig.sml; do not edit.</sub>
