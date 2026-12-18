(* W3C RDFa 1.1 Core extractor over `Xml.document` (XHTML, SVG, and ODF `xhtml:*`
   metadata attributes).

   Area: XML and Web

   See also: `RDF_XML`, `RDF_GRAPH`, `XML` *)
signature RDF_RDFA =
sig
  (* Options controlling RDFa 1.1 extraction. *)
  type extract_options = {
    baseIri : string,
    defaultVocab : string option,
    limits : RdfLimits.limits
  }

  (* `extractXml opts doc` extracts RDFa 1.1 triples from `Xml.document` `doc`. *)
  val extractXml : extract_options -> Xml.document -> RdfGraph.graph

  (* `extractString opts s` parses XML/XHTML string `s` and extracts RDFa 1.1 triples. *)
  val extractString : extract_options -> string -> RdfGraph.graph
end
