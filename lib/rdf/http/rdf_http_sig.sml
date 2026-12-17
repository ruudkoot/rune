(* W3C SPARQL 1.1/1.2 Protocol client and `HttpRouter` server, Graph Store HTTP
   Protocol, allowlist-guarded JSON-LD remote `@context` loader, and federated
   SPARQL `SERVICE` executor over `lib/http` and `lib/rdf`.

   Area: XML and Web

   See also: `RDF_SPARQL`, `RDF_FORMAT`, `HTTP_CLIENT`, `HTTP_ROUTER` *)
signature RDF_HTTP =
sig
  (* `queryRemote (cli, {endpoint, query, accept})` executes a SPARQL 1.1/1.2 query against remote HTTP endpoint `endpoint`. *)
  val queryRemote : HttpClient.client * {
    endpoint : string,
    query : string,
    accept : string option
  } -> RdfSparql.query_result

  (* `updateRemote (cli, {endpoint, update})` executes a SPARQL 1.1/1.2 update against remote HTTP endpoint `endpoint`. *)
  val updateRemote : HttpClient.client * {
    endpoint : string,
    update : string
  } -> unit

  (* `graphStoreGet (cli, {endpoint, graphIri, format})` fetches a graph via W3C SPARQL 1.1 Graph Store HTTP Protocol (`?default` or `?graph=<iri>`). *)
  val graphStoreGet : HttpClient.client * {
    endpoint : string,
    graphIri : string option,
    format : RdfFormat.format
  } -> RdfGraph.graph

  (* `graphStorePut (cli, {endpoint, graphIri, format, graph})` replaces a graph via Graph Store HTTP `PUT`. *)
  val graphStorePut : HttpClient.client * {
    endpoint : string,
    graphIri : string option,
    format : RdfFormat.format,
    graph : RdfGraph.graph
  } -> unit

  (* `graphStorePost (cli, {endpoint, graphIri, format, graph})` merges triples into a graph via Graph Store HTTP `POST`. *)
  val graphStorePost : HttpClient.client * {
    endpoint : string,
    graphIri : string option,
    format : RdfFormat.format,
    graph : RdfGraph.graph
  } -> unit

  (* `graphStoreDelete (cli, {endpoint, graphIri})` deletes a graph via Graph Store HTTP `DELETE`. *)
  val graphStoreDelete : HttpClient.client * {
    endpoint : string,
    graphIri : string option
  } -> unit

  (* `sparqlRouter {dataset, allowUpdate, limits}` builds a unified `HttpRouter.router` for SPARQL Protocol and Graph Store HTTP Protocol.

     Exposes `/sparql` (GET/POST query + optional POST update with MIME
     negotiation) and `/graph-store` (GET/PUT/POST/DELETE). *)
  val sparqlRouter : {
    dataset : RdfGraph.dataset ref,
    allowUpdate : bool,
    limits : RdfLimits.limits
  } -> HttpRouter.router

  (* `httpDocumentLoader {client, allowedHosts, maxBytes}` creates an allowlist-guarded `RdfJsonLd.document_loader` for fetching remote JSON-LD `@context` documents. *)
  val httpDocumentLoader : {
    client : HttpClient.client,
    allowedHosts : string list,
    maxBytes : int
  } -> RdfJsonLd.document_loader

  (* `httpServiceExecutor cli` creates a federated `RdfSparql.service_executor` executing `SERVICE <endpoint>` clauses over `cli`. *)
  val httpServiceExecutor : HttpClient.client -> RdfSparql.service_executor
end
