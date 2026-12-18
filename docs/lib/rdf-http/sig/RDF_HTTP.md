# signature RDF_HTTP

[RDF HTTP Protocol](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_HTTP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/rdf/http/rdf\_http\_sig.sml](../../../../lib/rdf/http/rdf_http_sig.sml) |

## Synopsis

```sml
signature RDF_HTTP
structure RdfHttp :> RDF_HTTP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfHttp`](../str/RdfHttp.md) | W3C SPARQL 1.1/1.2 Protocol, Graph Store HTTP Protocol, JSON-LD loader, and federated SERVICE executor over lib/http (docs/plans/lib/rdf.md, M11). | [lib/rdf/http/rdf\_http.sml](../../../../lib/rdf/http/rdf_http.sml) |

W3C SPARQL 1.1/1.2 Protocol client and [`HttpRouter`](../../http/str/HttpRouter.md) server, Graph Store HTTP
Protocol, allowlist-guarded JSON-LD remote `@context` loader, and federated
SPARQL `SERVICE` executor over `lib/http` and `lib/rdf`.

## Interface

<pre>
signature RDF_HTTP =
sig
  val <a href="#val-queryremote">queryRemote</a> : HttpClient.client * {
    <a href="#fld-queryremote.endpoint">endpoint</a> : string,
    <a href="#fld-queryremote.query">query</a> : string,
    <a href="#fld-queryremote.accept">accept</a> : string option
  } -&gt; RdfSparql.query_result
  val <a href="#val-updateremote">updateRemote</a> : HttpClient.client * {
    <a href="#fld-updateremote.endpoint">endpoint</a> : string,
    <a href="#fld-updateremote.update">update</a> : string
  } -&gt; unit
  val <a href="#val-graphstoreget">graphStoreGet</a> : HttpClient.client * {
    <a href="#fld-graphstoreget.endpoint">endpoint</a> : string,
    <a href="#fld-graphstoreget.graphiri">graphIri</a> : string option,
    <a href="#fld-graphstoreget.format">format</a> : RdfFormat.format
  } -&gt; RdfGraph.graph
  val <a href="#val-graphstoreput">graphStorePut</a> : HttpClient.client * {
    <a href="#fld-graphstoreput.endpoint">endpoint</a> : string,
    <a href="#fld-graphstoreput.graphiri">graphIri</a> : string option,
    <a href="#fld-graphstoreput.format">format</a> : RdfFormat.format,
    <a href="#fld-graphstoreput.graph">graph</a> : RdfGraph.graph
  } -&gt; unit
  val <a href="#val-graphstorepost">graphStorePost</a> : HttpClient.client * {
    <a href="#fld-graphstorepost.endpoint">endpoint</a> : string,
    <a href="#fld-graphstorepost.graphiri">graphIri</a> : string option,
    <a href="#fld-graphstorepost.format">format</a> : RdfFormat.format,
    <a href="#fld-graphstorepost.graph">graph</a> : RdfGraph.graph
  } -&gt; unit
  val <a href="#val-graphstoredelete">graphStoreDelete</a> : HttpClient.client * {
    <a href="#fld-graphstoredelete.endpoint">endpoint</a> : string,
    <a href="#fld-graphstoredelete.graphiri">graphIri</a> : string option
  } -&gt; unit
  val <a href="#val-sparqlrouter">sparqlRouter</a> : {
    <a href="#fld-sparqlrouter.dataset">dataset</a> : RdfGraph.dataset ref,
    <a href="#fld-sparqlrouter.allowupdate">allowUpdate</a> : bool,
    <a href="#fld-sparqlrouter.limits">limits</a> : RdfLimits.limits
  } -&gt; HttpRouter.router
  val <a href="#val-httpdocumentloader">httpDocumentLoader</a> : {
    <a href="#fld-httpdocumentloader.client">client</a> : HttpClient.client,
    <a href="#fld-httpdocumentloader.allowedhosts">allowedHosts</a> : string list,
    <a href="#fld-httpdocumentloader.maxbytes">maxBytes</a> : int
  } -&gt; RdfJsonLd.document_loader
  val <a href="#val-httpserviceexecutor">httpServiceExecutor</a> : HttpClient.client -&gt; RdfSparql.service_executor
end
</pre>

### <a name="val-queryremote"></a>`queryRemote`

```sml
val queryRemote : HttpClient.client * {
  endpoint : string,
  query : string,
  accept : string option
} -> RdfSparql.query_result
```

`queryRemote (cli, {endpoint, query, accept})` executes a SPARQL 1.1/1.2 query against remote HTTP endpoint `endpoint`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-queryremote.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-queryremote.query"></a>`query` | `string` |  |
| <a name="fld-queryremote.accept"></a>`accept` | `string option` |  |

### <a name="val-updateremote"></a>`updateRemote`

```sml
val updateRemote : HttpClient.client * {
  endpoint : string,
  update : string
} -> unit
```

`updateRemote (cli, {endpoint, update})` executes a SPARQL 1.1/1.2 update against remote HTTP endpoint `endpoint`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-updateremote.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-updateremote.update"></a>`update` | `string` |  |

### <a name="val-graphstoreget"></a>`graphStoreGet`

```sml
val graphStoreGet : HttpClient.client * {
  endpoint : string,
  graphIri : string option,
  format : RdfFormat.format
} -> RdfGraph.graph
```

`graphStoreGet (cli, {endpoint, graphIri, format})` fetches a graph via W3C SPARQL 1.1 Graph Store HTTP Protocol (`?default` or `?graph=<iri>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graphstoreget.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-graphstoreget.graphiri"></a>`graphIri` | `string option` |  |
| <a name="fld-graphstoreget.format"></a>`format` | `RdfFormat.format` |  |

### <a name="val-graphstoreput"></a>`graphStorePut`

```sml
val graphStorePut : HttpClient.client * {
  endpoint : string,
  graphIri : string option,
  format : RdfFormat.format,
  graph : RdfGraph.graph
} -> unit
```

`graphStorePut (cli, {endpoint, graphIri, format, graph})` replaces a graph via Graph Store HTTP `PUT`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graphstoreput.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-graphstoreput.graphiri"></a>`graphIri` | `string option` |  |
| <a name="fld-graphstoreput.format"></a>`format` | `RdfFormat.format` |  |
| <a name="fld-graphstoreput.graph"></a>`graph` | `RdfGraph.graph` |  |

### <a name="val-graphstorepost"></a>`graphStorePost`

```sml
val graphStorePost : HttpClient.client * {
  endpoint : string,
  graphIri : string option,
  format : RdfFormat.format,
  graph : RdfGraph.graph
} -> unit
```

`graphStorePost (cli, {endpoint, graphIri, format, graph})` merges triples into a graph via Graph Store HTTP `POST`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graphstorepost.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-graphstorepost.graphiri"></a>`graphIri` | `string option` |  |
| <a name="fld-graphstorepost.format"></a>`format` | `RdfFormat.format` |  |
| <a name="fld-graphstorepost.graph"></a>`graph` | `RdfGraph.graph` |  |

### <a name="val-graphstoredelete"></a>`graphStoreDelete`

```sml
val graphStoreDelete : HttpClient.client * {
  endpoint : string,
  graphIri : string option
} -> unit
```

`graphStoreDelete (cli, {endpoint, graphIri})` deletes a graph via Graph Store HTTP `DELETE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graphstoredelete.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-graphstoredelete.graphiri"></a>`graphIri` | `string option` |  |

### <a name="val-sparqlrouter"></a>`sparqlRouter`

```sml
val sparqlRouter : {
  dataset : RdfGraph.dataset ref,
  allowUpdate : bool,
  limits : RdfLimits.limits
} -> HttpRouter.router
```

`sparqlRouter {dataset, allowUpdate, limits}` builds a unified [`HttpRouter.router`](../../http/sig/HTTP_ROUTER.md#type-router) for SPARQL Protocol and Graph Store HTTP Protocol.

Exposes `/sparql` (GET/POST query + optional POST update with MIME
negotiation) and `/graph-store` (GET/PUT/POST/DELETE).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparqlrouter.dataset"></a>`dataset` | `RdfGraph.dataset ref` |  |
| <a name="fld-sparqlrouter.allowupdate"></a>`allowUpdate` | `bool` |  |
| <a name="fld-sparqlrouter.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-httpdocumentloader"></a>`httpDocumentLoader`

```sml
val httpDocumentLoader : {
  client : HttpClient.client,
  allowedHosts : string list,
  maxBytes : int
} -> RdfJsonLd.document_loader
```

`httpDocumentLoader {client, allowedHosts, maxBytes}` creates an allowlist-guarded [`RdfJsonLd.document_loader`](../../rdf/sig/RDF_JSONLD.md#type-document_loader) for fetching remote JSON-LD `@context` documents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-httpdocumentloader.client"></a>`client` | `HttpClient.client` |  |
| <a name="fld-httpdocumentloader.allowedhosts"></a>`allowedHosts` | `string list` |  |
| <a name="fld-httpdocumentloader.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-httpserviceexecutor"></a>`httpServiceExecutor`

```sml
val httpServiceExecutor : HttpClient.client -> RdfSparql.service_executor
```

`httpServiceExecutor cli` creates a federated [`RdfSparql.service_executor`](../../rdf/sig/RDF_SPARQL.md#type-service_executor) executing `SERVICE <endpoint>` clauses over `cli`.

## See also

`RDF_SPARQL`, `RDF_FORMAT`, `HTTP_CLIENT`, `HTTP_ROUTER`

---

<sub>Generated by runedoc from lib/rdf/http/rdf\_http\_sig.sml; do not edit.</sub>
