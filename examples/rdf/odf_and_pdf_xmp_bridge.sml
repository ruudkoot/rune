(* Inspect and query OASIS ODF manifest.rdf + RDFa metadata and ISO 16684-1 PDF
   XMP packets through lib/rdf and SPARQL. *)
structure OdfAndPdfXmpBridge =
struct
  fun main () =
    let
      val manifestDoc = OdfMeta.writeManifestRdf [
        {path = "meta/provenance.rdf", rdfType = OdfNs.nsOdfRdf ^ "MetadataFile", about = SOME "meta/provenance.rdf"}
      ]
      val odfG = OdfMeta.parseRdfMetadata manifestDoc
      val pkt = Pdf.buildXmpPacket {
        title = SOME "RDF Architecture", authors = ["Rune Team"], subject = NONE,
        keywords = ["rdf", "pdf"], creatorTool = SOME "Rune", producer = SOME "Rune PDF",
        createDate = NONE, modifyDate = NONE, pdfaPart = SOME (4, "")
      }
      val pdfG = PdfXmp.parseXmpRdfGraph pkt
      val res = RdfSparql.queryGraph RdfSparql.defaultOptions pdfG
        "PREFIX pdfaid: <http://www.aiim.org/pdfa/ns/id/> SELECT ?part WHERE { ?s pdfaid:part ?part }"
    in
      if RdfGraph.size odfG < 3 orelse RdfGraph.size pdfG < 4 then
        raise Fail "odf_and_pdf_xmp_bridge: unexpected graph size"
      else
        print ("rdf/odf_and_pdf_xmp_bridge: odfTriples=" ^ Int.toString (RdfGraph.size odfG)
               ^ " pdfXmpTriples=" ^ Int.toString (RdfGraph.size pdfG)
               ^ " pdfaQuery=" ^ RdfSparql.toJsonResults res ^ "\n")
    end
end

val () = OdfAndPdfXmpBridge.main ()
