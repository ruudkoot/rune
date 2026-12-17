(* W3C RDF/XML 1.1 and RDF 1.2 (`application/rdf+xml`) parser and striped
   serializer built over `lib/xml` (`Xml`, `XmlBuild`, `Xml.canonicalNodes`
   Exclusive C14N 1.0 for `rdf:XMLLiteral`, `XmlName.isNCName`).

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `XML`, `RDF_RDFA` *)
signature RDF_XML =
sig
  (* Options controlling RDF/XML parsing. *)
  type parse_options = {
    baseIri : string option,
    profile : RdfTerm.profile,
    limits : RdfLimits.limits
  }

  (* Options controlling RDF/XML serialization. *)
  type write_options = {
    baseIri : string option,
    prefixes : (string * string) list
  }

  (* Default parse options (`baseIri = NONE`, `RdfTerm.Rdf1_2`, `RdfLimits.defaults`). *)
  val defaultParseOptions : parse_options

  (* Strict RDF 1.1 parse options. *)
  val rdf11ParseOptions : parse_options

  (* Default write options (`baseIri = NONE`, `RdfVocab.standardPrefixes`). *)
  val defaultWriteOptions : write_options

  (* `parseXml opts doc` parses an `Xml.document` as W3C RDF/XML into an `RdfGraph.graph`. *)
  val parseXml : parse_options -> Xml.document -> RdfGraph.graph

  (* `parse opts s` parses an RDF/XML string `s` into an `RdfGraph.graph`. *)
  val parse : parse_options -> string -> RdfGraph.graph

  (* `toXml opts g` serializes `g` into a striped `<rdf:RDF>` `Xml.document`. *)
  val toXml : write_options -> RdfGraph.graph -> Xml.document

  (* `toString opts g` serializes `g` as a lossless RDF/XML string. *)
  val toString : write_options -> RdfGraph.graph -> string

  (* `toPrettyString opts width g` formats `g` as pretty-printed RDF/XML. *)
  val toPrettyString : write_options -> int -> RdfGraph.graph -> string
end
