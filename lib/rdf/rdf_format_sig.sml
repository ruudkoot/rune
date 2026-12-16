(* Unified RDF serialization format enum, MIME type / file extension detection,
   and cross-format conversion facade across N-Triples, N-Quads, Turtle, TriG,
   RDF/XML, JSON-LD 1.1, and RDFa 1.1.

   Area: XML and Web

   See also: `RDF_NTRIPLES`, `RDF_TURTLE`, `RDF_XML`, `RDF_JSONLD`, `RDF_RDFA` *)
signature RDF_FORMAT =
sig
  (* Supported W3C RDF serialization format. *)
  datatype format =
      NTriples
    | NQuads
    | Turtle
    | TriG
    | RdfXml
    | JsonLd
    | Rdfa

  (* `mimeType fmt` returns the canonical IANA media type of `fmt`.

     Example: `RdfFormat.mimeType RdfFormat.Turtle = "text/turtle"` *)
  val mimeType : format -> string

  (* `fromMimeType ct` resolves an HTTP `Content-Type` or `Accept` media type to a `format`.

     Example: `RdfFormat.fromMimeType "application/ld+json; charset=utf-8" = SOME RdfFormat.JsonLd` *)
  val fromMimeType : string -> format option

  (* `fromFilename path` guesses a `format` from the file extension of `path`.

     Example: `RdfFormat.fromFilename "ontology.ttl" = SOME RdfFormat.Turtle` *)
  val fromFilename : string -> format option

  (* `parseDataset {format, baseIri, profile, limits} s` parses `s` in `format` into an `RdfGraph.dataset`. *)
  val parseDataset : {
    format : format,
    baseIri : string option,
    profile : RdfTerm.profile,
    limits : RdfLimits.limits
  } -> string -> RdfGraph.dataset

  (* `parseGraph {format, baseIri, profile, limits} s` parses `s` in `format` into its default `RdfGraph.graph`. *)
  val parseGraph : {
    format : format,
    baseIri : string option,
    profile : RdfTerm.profile,
    limits : RdfLimits.limits
  } -> string -> RdfGraph.graph

  (* `serializeDataset {format, baseIri, prefixes} ds` serializes `ds` into `format`. *)
  val serializeDataset : {
    format : format,
    baseIri : string option,
    prefixes : (string * string) list
  } -> RdfGraph.dataset -> string

  (* `convert {from, to, baseIri, prefixes, profile, limits} s` parses `s` as `from` and serializes it as `to`. *)
  val convert : {
    from : format,
    to : format,
    baseIri : string option,
    prefixes : (string * string) list,
    profile : RdfTerm.profile,
    limits : RdfLimits.limits
  } -> string -> string
end
