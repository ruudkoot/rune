# signature RDF_SPARQL

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_SPARQL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_sparql\_sig.sml](../../../../lib/rdf/rdf_sparql_sig.sml) |

## Synopsis

```sml
signature RDF_SPARQL
structure RdfSparql :> RDF_SPARQL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfSparql`](../str/RdfSparql.md) | W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and JSON / XML / CSV / TSV Query Results Formats (docs/plans/lib/rdf.md, M10). | [lib/rdf/rdf\_sparql.sml](../../../../lib/rdf/rdf_sparql.sml) |

W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and
JSON / XML / CSV / TSV Query Results Formats.

## Contents

[W3C SPARQL Query Results Formats (JSON, XML, CSV, TSV)](#w3c-sparql-query-results-formats-json-xml-csv-tsv)

## Interface

<pre>
signature RDF_SPARQL =
sig
  type <a href="#type-binding">binding</a> = (string * RdfTerm.term) list
  datatype <a href="#type-query_result">query_result</a> =
      <a href="#con-selectresult">SelectResult</a> of {<a href="#fld-selectresult.vars">vars</a> : string list, <a href="#fld-selectresult.rows">rows</a> : binding list}
    | <a href="#con-askresult">AskResult</a> of bool
    | <a href="#con-graphresult">GraphResult</a> of RdfGraph.graph
  type <a href="#type-service_executor">service_executor</a> = {<a href="#fld-service_executor.endpoint">endpoint</a> : string, <a href="#fld-service_executor.query">query</a> : string} -&gt; binding list
  type <a href="#type-eval_options">eval_options</a> = {
    <a href="#fld-eval_options.baseiri">baseIri</a> : string option,
    <a href="#fld-eval_options.nowutc">nowUtc</a> : string option,
    <a href="#fld-eval_options.serviceexecutor">serviceExecutor</a> : service_executor option,
    <a href="#fld-eval_options.limits">limits</a> : RdfLimits.limits
  }
  type <a href="#type-query">query</a>
  type <a href="#type-update">update</a>
  val <a href="#val-defaultoptions">defaultOptions</a> : eval_options
  val <a href="#val-parsequery">parseQuery</a> : eval_options -&gt; string -&gt; query
  val <a href="#val-evalquery">evalQuery</a> : eval_options -&gt; RdfGraph.dataset -&gt; query -&gt; query_result
  val <a href="#val-query">query</a> : eval_options -&gt; RdfGraph.dataset -&gt; string -&gt; query_result
  val <a href="#val-querygraph">queryGraph</a> : eval_options -&gt; RdfGraph.graph -&gt; string -&gt; query_result
  val <a href="#val-parseupdate">parseUpdate</a> : eval_options -&gt; string -&gt; update
  val <a href="#val-evalupdate">evalUpdate</a> : eval_options -&gt; RdfGraph.dataset -&gt; update -&gt; RdfGraph.dataset
  val <a href="#val-executeupdate">executeUpdate</a> : eval_options -&gt; RdfGraph.dataset -&gt; string -&gt; RdfGraph.dataset
  val <a href="#val-tojsonresults">toJsonResults</a> : query_result -&gt; string
  val <a href="#val-parsejsonresults">parseJsonResults</a> : string -&gt; query_result
  val <a href="#val-toxmlresults">toXmlResults</a> : query_result -&gt; string
  val <a href="#val-parsexmlresults">parseXmlResults</a> : string -&gt; query_result
  val <a href="#val-tocsvresults">toCsvResults</a> : query_result -&gt; string
  val <a href="#val-totsvresults">toTsvResults</a> : query_result -&gt; string
end
</pre>

### <a name="type-binding"></a>`binding`

```sml
type binding = (string * RdfTerm.term) list
```

A single SPARQL solution mapping from variable names (without `?`/`$`) to RDF terms.

### <a name="type-query_result"></a>`query_result`

```sml
datatype query_result =
    SelectResult of {vars : string list, rows : binding list}
  | AskResult of bool
  | GraphResult of RdfGraph.graph
```

Result of evaluating a SPARQL Query (`SELECT`, `ASK`, `CONSTRUCT`, or `DESCRIBE`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-selectresult"></a>`SelectResult` | `{vars : string list, rows : binding list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectresult.vars"></a>`vars` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-selectresult.rows"></a>`rows` | `binding list` |  |
| <a name="con-askresult"></a>`AskResult` | `bool` |  |
| <a name="con-graphresult"></a>`GraphResult` | `RdfGraph.graph` |  |

### <a name="type-service_executor"></a>`service_executor`

```sml
type service_executor = {endpoint : string, query : string} -> binding list
```

Pluggable federated `SERVICE <endpoint> { ... }` executor callback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-service_executor.endpoint"></a>`endpoint` | `string` |  |
| <a name="fld-service_executor.query"></a>`query` | `string` |  |

### <a name="type-eval_options"></a>`eval_options`

```sml
type eval_options = {
  baseIri : string option,
  nowUtc : string option,
  serviceExecutor : service_executor option,
  limits : RdfLimits.limits
}
```

Execution options for SPARQL queries and updates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_options.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-eval_options.nowutc"></a>`nowUtc` | `string option` |  |
| <a name="fld-eval_options.serviceexecutor"></a>`serviceExecutor` | `service_executor option` |  |
| <a name="fld-eval_options.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="type-query"></a>`query`

```sml
type query
```

Parsed SPARQL 1.1/1.2 query AST (opaque).

### <a name="type-update"></a>`update`

```sml
type update
```

Parsed SPARQL 1.1/1.2 update script AST (opaque).

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : eval_options
```

Default evaluation options (`baseIri = NONE`, current UTC time, `serviceExecutor = NONE`, [`RdfLimits.defaults`](../sig/RDF_LIMITS.md#val-defaults)).

### <a name="val-parsequery"></a>`parseQuery`

```sml
val parseQuery : eval_options -> string -> query
```

`parseQuery opts s` parses a SPARQL 1.1/1.2 query string into [`query`](#val-query).

### <a name="val-evalquery"></a>`evalQuery`

```sml
val evalQuery : eval_options -> RdfGraph.dataset -> query -> query_result
```

`evalQuery opts ds q` executes parsed query `q` against dataset `ds`.

### <a name="val-query"></a>`query`

```sml
val query : eval_options -> RdfGraph.dataset -> string -> query_result
```

`query opts ds s` parses and executes SPARQL query string `s` against dataset `ds`.

### <a name="val-querygraph"></a>`queryGraph`

```sml
val queryGraph : eval_options -> RdfGraph.graph -> string -> query_result
```

`queryGraph opts g s` parses and executes SPARQL query string `s` against single graph `g`.

### <a name="val-parseupdate"></a>`parseUpdate`

```sml
val parseUpdate : eval_options -> string -> update
```

`parseUpdate opts s` parses a SPARQL 1.1/1.2 update script string into [`update`](#type-update).

### <a name="val-evalupdate"></a>`evalUpdate`

```sml
val evalUpdate : eval_options -> RdfGraph.dataset -> update -> RdfGraph.dataset
```

`evalUpdate opts ds u` executes parsed update `u` against `ds`, returning the updated dataset.

### <a name="val-executeupdate"></a>`executeUpdate`

```sml
val executeUpdate : eval_options -> RdfGraph.dataset -> string -> RdfGraph.dataset
```

`executeUpdate opts ds s` parses and executes SPARQL update script `s` against `ds`.

## W3C SPARQL Query Results Formats (JSON, XML, CSV, TSV)

### <a name="val-tojsonresults"></a>`toJsonResults`

```sml
val toJsonResults : query_result -> string
```

`toJsonResults res` encodes a [`SelectResult`](#con-selectresult) or [`AskResult`](#con-askresult) as W3C `application/sparql-results+json`.

### <a name="val-parsejsonresults"></a>`parseJsonResults`

```sml
val parseJsonResults : string -> query_result
```

`parseJsonResults s` decodes W3C `application/sparql-results+json` into a [`query_result`](#type-query_result).

### <a name="val-toxmlresults"></a>`toXmlResults`

```sml
val toXmlResults : query_result -> string
```

`toXmlResults res` encodes a [`SelectResult`](#con-selectresult) or [`AskResult`](#con-askresult) as W3C `application/sparql-results+xml`.

### <a name="val-parsexmlresults"></a>`parseXmlResults`

```sml
val parseXmlResults : string -> query_result
```

`parseXmlResults s` decodes W3C `application/sparql-results+xml` into a [`query_result`](#type-query_result).

### <a name="val-tocsvresults"></a>`toCsvResults`

```sml
val toCsvResults : query_result -> string
```

`toCsvResults res` encodes a [`SelectResult`](#con-selectresult) as W3C `text/csv`.

### <a name="val-totsvresults"></a>`toTsvResults`

```sml
val toTsvResults : query_result -> string
```

`toTsvResults res` encodes a [`SelectResult`](#con-selectresult) as W3C `text/tab-separated-values`.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), [`RDF_FORMAT`](../sig/RDF_FORMAT.md), `XDM_ATOMIC`

---

<sub>Generated by runedoc from lib/rdf/rdf\_sparql\_sig.sml; do not edit.</sub>
