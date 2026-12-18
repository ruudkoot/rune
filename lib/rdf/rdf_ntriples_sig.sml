(* Constant-memory streaming W3C N-Triples 1.1/1.2 (`application/n-triples`)
   and N-Quads 1.1/1.2 (`application/n-quads`) parsers and serializers.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_CANON`, `RDF_PATCH` *)
signature RDF_NTRIPLES =
sig
  (* Options controlling N-Triples / N-Quads parsing. *)
  type parse_options = {
    profile : RdfTerm.profile,
    generalized : bool,
    limits : RdfLimits.limits
  }

  (* Default options (`RdfTerm.Rdf1_2`, strict RDF positions, `RdfLimits.defaults`). *)
  val defaultOptions : parse_options

  (* Strict RDF 1.1 options (rejecting RDF 1.2 triple terms and directional language tags). *)
  val rdf11Options : parse_options

  (* ---- Streaming Parsers (O(1) memory) ---- *)

  (* `streamNTriplesLine opts lineNo line emit` parses a single N-Triples line and invokes `emit` if a triple is present. *)
  val streamNTriplesLine : parse_options -> int -> string -> (RdfTerm.triple -> unit) -> unit

  (* `streamNQuadsLine opts lineNo line emit` parses a single N-Quads line and invokes `emit` if a quad is present. *)
  val streamNQuadsLine : parse_options -> int -> string -> (RdfTerm.quad -> unit) -> unit

  (* `streamNTriples opts ins emit` streams N-Triples from `TextIO.instream` `ins` with O(1) memory. *)
  val streamNTriples : parse_options -> TextIO.instream -> (RdfTerm.triple -> unit) -> unit

  (* `streamNQuads opts ins emit` streams N-Quads from `TextIO.instream` `ins` with O(1) memory. *)
  val streamNQuads : parse_options -> TextIO.instream -> (RdfTerm.quad -> unit) -> unit

  (* ---- String Parsers ---- *)

  (* `parseNTriples opts s` parses N-Triples string `s` into an `RdfGraph.graph`. *)
  val parseNTriples : parse_options -> string -> RdfGraph.graph

  (* `parseNQuads opts s` parses N-Quads string `s` into an `RdfGraph.dataset`. *)
  val parseNQuads : parse_options -> string -> RdfGraph.dataset

  (* ---- Formatting & Streaming Serialization ---- *)

  (* `formatTerm t` serializes `t` in canonical N-Triples / N-Quads syntax. *)
  val formatTerm : RdfTerm.term -> string

  (* `formatTriple t` serializes triple `t` as one N-Triples line ending in `"\n"`. *)
  val formatTriple : RdfTerm.triple -> string

  (* `formatQuad q` serializes quad `q` as one N-Quads line ending in `"\n"`. *)
  val formatQuad : RdfTerm.quad -> string

  (* `toNTriples g` serializes graph `g` as deterministic N-Triples text. *)
  val toNTriples : RdfGraph.graph -> string

  (* `toNQuads ds` serializes dataset `ds` as deterministic N-Quads text. *)
  val toNQuads : RdfGraph.dataset -> string

  (* `writeNTriples outs g` writes graph `g` directly to `TextIO.outstream` `outs`. *)
  val writeNTriples : TextIO.outstream -> RdfGraph.graph -> unit

  (* `writeNQuads outs ds` writes dataset `ds` directly to `TextIO.outstream` `outs`. *)
  val writeNQuads : TextIO.outstream -> RdfGraph.dataset -> unit
end
