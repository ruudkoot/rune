(* W3C JSON-LD 1.1 (`application/ld+json`) and JSON-LD Framing 1.1 processor
   built over `lib/json` (including RFC 8785 JCS `rdf:JSON`).

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `JSON`, `RDF_FORMAT` *)
signature RDF_JSONLD =
sig
  (* Pluggable remote `@context` document loader (`NONE` denies all network and
     filesystem fetches by default for SSRF safety). *)
  type document_loader = string -> {documentUrl : string, document : Json.value} option

  (* Options controlling JSON-LD 1.1 processing, framing, and RDF conversion. *)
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

  (* Default offline-safe JSON-LD 1.1 options (`documentLoader = NONE`). *)
  val defaultOptions : options

  (* `expand opts doc` runs the W3C JSON-LD 1.1 Expansion Algorithm on `doc`. *)
  val expand : options -> Json.value -> Json.value

  (* `compact opts {document, context}` runs the W3C JSON-LD 1.1 Compaction Algorithm. *)
  val compact : options -> {document : Json.value, context : Json.value} -> Json.value

  (* `flatten opts {document, context}` runs the W3C JSON-LD 1.1 Flattening Algorithm. *)
  val flatten : options -> {document : Json.value, context : Json.value option} -> Json.value

  (* `frame opts {document, frame}` runs the W3C JSON-LD 1.1 Framing Algorithm (`@type`, `@id`, `@embed`, `@explicit`, `@omitDefault`, `@requireAll`). *)
  val frame : options -> {document : Json.value, frame : Json.value} -> Json.value

  (* `toRdf opts doc` expands `doc` and deserializes it into an `RdfGraph.dataset`. *)
  val toRdf : options -> Json.value -> RdfGraph.dataset

  (* `fromRdf opts ds` serializes dataset `ds` into expanded JSON-LD 1.1. *)
  val fromRdf : options -> RdfGraph.dataset -> Json.value

  (* `parseDataset opts s` decodes JSON text `s` and converts it to an `RdfGraph.dataset`. *)
  val parseDataset : options -> string -> RdfGraph.dataset

  (* `toString opts ds` serializes dataset `ds` to compact JSON-LD text. *)
  val toString : options -> RdfGraph.dataset -> string
end
