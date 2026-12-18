# signature RDF_FORMAT

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_format\_sig.sml](../../../../lib/rdf/rdf_format_sig.sml) |

## Synopsis

```sml
signature RDF_FORMAT
structure RdfFormat :> RDF_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfFormat`](../str/RdfFormat.md) | Unified W3C RDF format detection, parsing, serialization, and conversion facade (docs/plans/lib/rdf.md, M10). | [lib/rdf/rdf\_format.sml](../../../../lib/rdf/rdf_format.sml) |

Unified RDF serialization format enum, MIME type / file extension detection,
and cross-format conversion facade across N-Triples, N-Quads, Turtle, TriG,
RDF/XML, JSON-LD 1.1, and RDFa 1.1.

## Interface

<pre>
signature RDF_FORMAT =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-ntriples">NTriples</a>
    | <a href="#con-nquads">NQuads</a>
    | <a href="#con-turtle">Turtle</a>
    | <a href="#con-trig">TriG</a>
    | <a href="#con-rdfxml">RdfXml</a>
    | <a href="#con-jsonld">JsonLd</a>
    | <a href="#con-rdfa">Rdfa</a>
  val <a href="#val-mimetype">mimeType</a> : format -&gt; string
  val <a href="#val-frommimetype">fromMimeType</a> : string -&gt; format option
  val <a href="#val-fromfilename">fromFilename</a> : string -&gt; format option
  val <a href="#val-parsedataset">parseDataset</a> : {
    <a href="#fld-parsedataset.format">format</a> : format,
    <a href="#fld-parsedataset.baseiri">baseIri</a> : string option,
    <a href="#fld-parsedataset.profile">profile</a> : RdfTerm.profile,
    <a href="#fld-parsedataset.limits">limits</a> : RdfLimits.limits
  } -&gt; string -&gt; RdfGraph.dataset
  val <a href="#val-parsegraph">parseGraph</a> : {
    <a href="#fld-parsegraph.format">format</a> : format,
    <a href="#fld-parsegraph.baseiri">baseIri</a> : string option,
    <a href="#fld-parsegraph.profile">profile</a> : RdfTerm.profile,
    <a href="#fld-parsegraph.limits">limits</a> : RdfLimits.limits
  } -&gt; string -&gt; RdfGraph.graph
  val <a href="#val-serializedataset">serializeDataset</a> : {
    <a href="#fld-serializedataset.format">format</a> : format,
    <a href="#fld-serializedataset.baseiri">baseIri</a> : string option,
    <a href="#fld-serializedataset.prefixes">prefixes</a> : (string * string) list
  } -&gt; RdfGraph.dataset -&gt; string
  val <a href="#val-convert">convert</a> : {
    <a href="#fld-convert.from">from</a> : format,
    <a href="#fld-convert.to">to</a> : format,
    <a href="#fld-convert.baseiri">baseIri</a> : string option,
    <a href="#fld-convert.prefixes">prefixes</a> : (string * string) list,
    <a href="#fld-convert.profile">profile</a> : RdfTerm.profile,
    <a href="#fld-convert.limits">limits</a> : RdfLimits.limits
  } -&gt; string -&gt; string
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    NTriples
  | NQuads
  | Turtle
  | TriG
  | RdfXml
  | JsonLd
  | Rdfa
```

Supported W3C RDF serialization format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ntriples"></a>`NTriples` |  |  |
| <a name="con-nquads"></a>`NQuads` |  |  |
| <a name="con-turtle"></a>`Turtle` |  |  |
| <a name="con-trig"></a>`TriG` |  |  |
| <a name="con-rdfxml"></a>`RdfXml` |  |  |
| <a name="con-jsonld"></a>`JsonLd` |  |  |
| <a name="con-rdfa"></a>`Rdfa` |  |  |

### <a name="val-mimetype"></a>`mimeType`

```sml
val mimeType : format -> string
```

`mimeType fmt` returns the canonical IANA media type of `fmt`.

**Example** `RdfFormat.mimeType RdfFormat.Turtle = "text/turtle"`

### <a name="val-frommimetype"></a>`fromMimeType`

```sml
val fromMimeType : string -> format option
```

`fromMimeType ct` resolves an HTTP `Content-Type` or `Accept` media type to a [`format`](#type-format).

**Example** `RdfFormat.fromMimeType "application/ld+json; charset=utf-8" = SOME RdfFormat.JsonLd`

### <a name="val-fromfilename"></a>`fromFilename`

```sml
val fromFilename : string -> format option
```

`fromFilename path` guesses a [`format`](#type-format) from the file extension of `path`.

**Example** `RdfFormat.fromFilename "ontology.ttl" = SOME RdfFormat.Turtle`

### <a name="val-parsedataset"></a>`parseDataset`

```sml
val parseDataset : {
  format : format,
  baseIri : string option,
  profile : RdfTerm.profile,
  limits : RdfLimits.limits
} -> string -> RdfGraph.dataset
```

`parseDataset {format, baseIri, profile, limits} s` parses `s` in `format` into an [`RdfGraph.dataset`](../sig/RDF_GRAPH.md#type-dataset).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsedataset.format"></a>`format` | `format` |  |
| <a name="fld-parsedataset.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-parsedataset.profile"></a>`profile` | `RdfTerm.profile` |  |
| <a name="fld-parsedataset.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-parsegraph"></a>`parseGraph`

```sml
val parseGraph : {
  format : format,
  baseIri : string option,
  profile : RdfTerm.profile,
  limits : RdfLimits.limits
} -> string -> RdfGraph.graph
```

`parseGraph {format, baseIri, profile, limits} s` parses `s` in `format` into its default [`RdfGraph.graph`](../sig/RDF_GRAPH.md#type-graph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsegraph.format"></a>`format` | `format` |  |
| <a name="fld-parsegraph.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-parsegraph.profile"></a>`profile` | `RdfTerm.profile` |  |
| <a name="fld-parsegraph.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-serializedataset"></a>`serializeDataset`

```sml
val serializeDataset : {
  format : format,
  baseIri : string option,
  prefixes : (string * string) list
} -> RdfGraph.dataset -> string
```

`serializeDataset {format, baseIri, prefixes} ds` serializes `ds` into `format`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serializedataset.format"></a>`format` | `format` |  |
| <a name="fld-serializedataset.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-serializedataset.prefixes"></a>`prefixes` | `(string * string) list` |  |

### <a name="val-convert"></a>`convert`

```sml
val convert : {
  from : format,
  to : format,
  baseIri : string option,
  prefixes : (string * string) list,
  profile : RdfTerm.profile,
  limits : RdfLimits.limits
} -> string -> string
```

`convert {from, to, baseIri, prefixes, profile, limits} s` parses `s` as `from` and serializes it as `to`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convert.from"></a>`from` | `format` |  |
| <a name="fld-convert.to"></a>`to` | `format` |  |
| <a name="fld-convert.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-convert.prefixes"></a>`prefixes` | `(string * string) list` |  |
| <a name="fld-convert.profile"></a>`profile` | `RdfTerm.profile` |  |
| <a name="fld-convert.limits"></a>`limits` | `RdfLimits.limits` |  |

## See also

[`RDF_NTRIPLES`](../sig/RDF_NTRIPLES.md), [`RDF_TURTLE`](../sig/RDF_TURTLE.md), [`RDF_XML`](../sig/RDF_XML.md), [`RDF_JSONLD`](../sig/RDF_JSONLD.md), [`RDF_RDFA`](../sig/RDF_RDFA.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_format\_sig.sml; do not edit.</sub>
