(* W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and
   JSON / XML / CSV / TSV Query Results Formats.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_FORMAT`, `XDM_ATOMIC` *)
signature RDF_SPARQL =
sig
  (* A single SPARQL solution mapping from variable names (without `?`/`$`) to RDF terms. *)
  type binding = (string * RdfTerm.term) list

  (* Result of evaluating a SPARQL Query (`SELECT`, `ASK`, `CONSTRUCT`, or `DESCRIBE`). *)
  datatype query_result =
      SelectResult of {vars : string list, rows : binding list}
    | AskResult of bool
    | GraphResult of RdfGraph.graph

  (* Pluggable federated `SERVICE <endpoint> { ... }` executor callback. *)
  type service_executor = {endpoint : string, query : string} -> binding list

  (* Execution options for SPARQL queries and updates. *)
  type eval_options = {
    baseIri : string option,
    nowUtc : string option,
    serviceExecutor : service_executor option,
    limits : RdfLimits.limits
  }

  (* Parsed SPARQL 1.1/1.2 query AST (opaque). *)
  type query

  (* Parsed SPARQL 1.1/1.2 update script AST (opaque). *)
  type update

  (* Default evaluation options (`baseIri = NONE`, current UTC time, `serviceExecutor = NONE`, `RdfLimits.defaults`). *)
  val defaultOptions : eval_options

  (* `parseQuery opts s` parses a SPARQL 1.1/1.2 query string into `query`. *)
  val parseQuery : eval_options -> string -> query

  (* `evalQuery opts ds q` executes parsed query `q` against dataset `ds`. *)
  val evalQuery : eval_options -> RdfGraph.dataset -> query -> query_result

  (* `query opts ds s` parses and executes SPARQL query string `s` against dataset `ds`. *)
  val query : eval_options -> RdfGraph.dataset -> string -> query_result

  (* `queryGraph opts g s` parses and executes SPARQL query string `s` against single graph `g`. *)
  val queryGraph : eval_options -> RdfGraph.graph -> string -> query_result

  (* `parseUpdate opts s` parses a SPARQL 1.1/1.2 update script string into `update`. *)
  val parseUpdate : eval_options -> string -> update

  (* `evalUpdate opts ds u` executes parsed update `u` against `ds`, returning the updated dataset. *)
  val evalUpdate : eval_options -> RdfGraph.dataset -> update -> RdfGraph.dataset

  (* `executeUpdate opts ds s` parses and executes SPARQL update script `s` against `ds`. *)
  val executeUpdate : eval_options -> RdfGraph.dataset -> string -> RdfGraph.dataset

  (* ---- W3C SPARQL Query Results Formats (JSON, XML, CSV, TSV) ---- *)

  (* `toJsonResults res` encodes a `SelectResult` or `AskResult` as W3C `application/sparql-results+json`. *)
  val toJsonResults : query_result -> string

  (* `parseJsonResults s` decodes W3C `application/sparql-results+json` into a `query_result`. *)
  val parseJsonResults : string -> query_result

  (* `toXmlResults res` encodes a `SelectResult` or `AskResult` as W3C `application/sparql-results+xml`. *)
  val toXmlResults : query_result -> string

  (* `parseXmlResults s` decodes W3C `application/sparql-results+xml` into a `query_result`. *)
  val parseXmlResults : string -> query_result

  (* `toCsvResults res` encodes a `SelectResult` as W3C `text/csv`. *)
  val toCsvResults : query_result -> string

  (* `toTsvResults res` encodes a `SelectResult` as W3C `text/tab-separated-values`. *)
  val toTsvResults : query_result -> string
end
