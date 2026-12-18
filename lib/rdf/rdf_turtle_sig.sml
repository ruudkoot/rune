(* W3C Turtle 1.1/1.2 (`text/turtle`) and TriG 1.1/1.2 (`application/trig`)
   parsers and compact `lib/pretty` serializers.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_NTRIPLES`, `RDF_FORMAT` *)
signature RDF_TURTLE =
sig
  (* Options controlling Turtle / TriG parsing. *)
  type parse_options = {
    baseIri : string option,
    profile : RdfTerm.profile,
    generalized : bool,
    limits : RdfLimits.limits
  }

  (* Options controlling compact Turtle / TriG serialization. *)
  type write_options = {
    baseIri : string option,
    prefixes : (string * string) list,
    width : int
  }

  (* Default parse options (`baseIri = NONE`, `RdfTerm.Rdf1_2`, strict RDF, `RdfLimits.defaults`). *)
  val defaultParseOptions : parse_options

  (* Strict RDF 1.1 parse options. *)
  val rdf11ParseOptions : parse_options

  (* Default write options (`baseIri = NONE`, `RdfVocab.standardPrefixes`, width `80`). *)
  val defaultWriteOptions : write_options

  (* `parseTurtle opts s` parses a Turtle 1.1/1.2 document into an `RdfGraph.graph`. *)
  val parseTurtle : parse_options -> string -> RdfGraph.graph

  (* `parseTriG opts s` parses a TriG 1.1/1.2 document into an `RdfGraph.dataset`. *)
  val parseTriG : parse_options -> string -> RdfGraph.dataset

  (* `toTurtle opts g` formats graph `g` as compact pretty-printed Turtle. *)
  val toTurtle : write_options -> RdfGraph.graph -> string

  (* `toTriG opts ds` formats dataset `ds` as compact pretty-printed TriG. *)
  val toTriG : write_options -> RdfGraph.dataset -> string
end
