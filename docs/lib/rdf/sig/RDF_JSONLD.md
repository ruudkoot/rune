# signature RDF_JSONLD

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_JSONLD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_jsonld\_sig.sml](../../../../lib/rdf/rdf_jsonld_sig.sml) |

## Synopsis

```sml
signature RDF_JSONLD
structure RdfJsonLd :> RDF_JSONLD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfJsonLd`](../str/RdfJsonLd.md) | W3C JSON-LD 1.1 &amp; JSON-LD Framing 1.1 Processor over lib/json (docs/plans/lib/rdf.md, M7). | [lib/rdf/rdf\_jsonld.sml](../../../../lib/rdf/rdf_jsonld.sml) |

W3C JSON-LD 1.1 (`application/ld+json`) and JSON-LD Framing 1.1 processor
built over `lib/json` (including RFC 8785 JCS `rdf:JSON`).

## Interface

<pre>
signature RDF_JSONLD =
sig
  type <a href="#type-document_loader">document_loader</a> = string -&gt; {<a href="#fld-document_loader.documenturl">documentUrl</a> : string, <a href="#fld-document_loader.document">document</a> : Json.value} option
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.baseiri">baseIri</a> : string option,
    <a href="#fld-options.expandcontext">expandContext</a> : Json.value option,
    <a href="#fld-options.documentloader">documentLoader</a> : document_loader option,
    <a href="#fld-options.rdfdirection">rdfDirection</a> : string option,
    <a href="#fld-options.usenativetypes">useNativeTypes</a> : bool,
    <a href="#fld-options.userdftype">useRdfType</a> : bool,
    <a href="#fld-options.producegeneralizedrdf">produceGeneralizedRdf</a> : bool,
    <a href="#fld-options.limits">limits</a> : RdfLimits.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-expand">expand</a> : options -&gt; Json.value -&gt; Json.value
  val <a href="#val-compact">compact</a> : options -&gt; {<a href="#fld-compact.document">document</a> : Json.value, <a href="#fld-compact.context">context</a> : Json.value} -&gt; Json.value
  val <a href="#val-flatten">flatten</a> : options -&gt; {<a href="#fld-flatten.document">document</a> : Json.value, <a href="#fld-flatten.context">context</a> : Json.value option} -&gt; Json.value
  val <a href="#val-frame">frame</a> : options -&gt; {<a href="#fld-frame.document">document</a> : Json.value, <a href="#fld-frame.frame">frame</a> : Json.value} -&gt; Json.value
  val <a href="#val-tordf">toRdf</a> : options -&gt; Json.value -&gt; RdfGraph.dataset
  val <a href="#val-fromrdf">fromRdf</a> : options -&gt; RdfGraph.dataset -&gt; Json.value
  val <a href="#val-parsedataset">parseDataset</a> : options -&gt; string -&gt; RdfGraph.dataset
  val <a href="#val-tostring">toString</a> : options -&gt; RdfGraph.dataset -&gt; string
end
</pre>

### <a name="type-document_loader"></a>`document_loader`

```sml
type document_loader = string -> {documentUrl : string, document : Json.value} option
```

Pluggable remote `@context` document loader (`NONE` denies all network and
filesystem fetches by default for SSRF safety).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document_loader.documenturl"></a>`documentUrl` | `string` |  |
| <a name="fld-document_loader.document"></a>`document` | `Json.value` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  baseIri : string option,
  expandContext : Json.value option,
  documentLoader : document_loader option,
  rdfDirection : string option,
  useNativeTypes : bool,
  useRdfType : bool,
  produceGeneralizedRdf : bool,
  limits : RdfLimits.limits
}
```

Options controlling JSON-LD 1.1 processing, framing, and RDF conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-options.expandcontext"></a>`expandContext` | `Json.value option` |  |
| <a name="fld-options.documentloader"></a>`documentLoader` | `document_loader option` |  |
| <a name="fld-options.rdfdirection"></a>`rdfDirection` | `string option` |  |
| <a name="fld-options.usenativetypes"></a>`useNativeTypes` | `bool` |  |
| <a name="fld-options.userdftype"></a>`useRdfType` | `bool` |  |
| <a name="fld-options.producegeneralizedrdf"></a>`produceGeneralizedRdf` | `bool` |  |
| <a name="fld-options.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default offline-safe JSON-LD 1.1 options (`documentLoader = NONE`).

### <a name="val-expand"></a>`expand`

```sml
val expand : options -> Json.value -> Json.value
```

`expand opts doc` runs the W3C JSON-LD 1.1 Expansion Algorithm on `doc`.

### <a name="val-compact"></a>`compact`

```sml
val compact : options -> {document : Json.value, context : Json.value} -> Json.value
```

`compact opts {document, context}` runs the W3C JSON-LD 1.1 Compaction Algorithm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compact.document"></a>`document` | `Json.value` |  |
| <a name="fld-compact.context"></a>`context` | `Json.value` |  |

### <a name="val-flatten"></a>`flatten`

```sml
val flatten : options -> {document : Json.value, context : Json.value option} -> Json.value
```

`flatten opts {document, context}` runs the W3C JSON-LD 1.1 Flattening Algorithm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flatten.document"></a>`document` | `Json.value` |  |
| <a name="fld-flatten.context"></a>`context` | `Json.value option` |  |

### <a name="val-frame"></a>`frame`

```sml
val frame : options -> {document : Json.value, frame : Json.value} -> Json.value
```

`frame opts {document, frame}` runs the W3C JSON-LD 1.1 Framing Algorithm (`@type`, `@id`, `@embed`, `@explicit`, `@omitDefault`, `@requireAll`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frame.document"></a>`document` | `Json.value` |  |
| <a name="fld-frame.frame"></a>`frame` | `Json.value` |  |

### <a name="val-tordf"></a>`toRdf`

```sml
val toRdf : options -> Json.value -> RdfGraph.dataset
```

`toRdf opts doc` expands `doc` and deserializes it into an [`RdfGraph.dataset`](../sig/RDF_GRAPH.md#type-dataset).

### <a name="val-fromrdf"></a>`fromRdf`

```sml
val fromRdf : options -> RdfGraph.dataset -> Json.value
```

`fromRdf opts ds` serializes dataset `ds` into expanded JSON-LD 1.1.

### <a name="val-parsedataset"></a>`parseDataset`

```sml
val parseDataset : options -> string -> RdfGraph.dataset
```

`parseDataset opts s` decodes JSON text `s` and converts it to an [`RdfGraph.dataset`](../sig/RDF_GRAPH.md#type-dataset).

### <a name="val-tostring"></a>`toString`

```sml
val toString : options -> RdfGraph.dataset -> string
```

`toString opts ds` serializes dataset `ds` to compact JSON-LD text.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), `JSON`, [`RDF_FORMAT`](../sig/RDF_FORMAT.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_jsonld\_sig.sml; do not edit.</sub>
