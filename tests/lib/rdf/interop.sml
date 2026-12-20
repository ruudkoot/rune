(* libraries: test/unit xml odf/package odf pdf/xmp pdf rdf *)
(* Cross-library unification tests for M12: OdfMeta (manifest.rdf + RDF/XML +
   RDFa) and Pdf (ISO 16684-1 XMP packet + xmpRdfGraph + SPARQL over XMP)
   (docs/plans/lib/rdf.md, M12). *)
structure RdfInteropTests =
struct
  val check = Expect.that

  fun testOdfMetaRdfAndRdfa () =
    let
      val parts = [
        {path = "meta/custom.rdf", rdfType = OdfNs.nsOdfRdf ^ "MetadataFile", about = SOME "meta/custom.rdf"},
        {path = "content.xml", rdfType = OdfNs.nsOdfRdf ^ "ContentFile", about = SOME "content.xml"}
      ]
      val mDoc = OdfMeta.writeManifestRdf parts
      val parsedParts = OdfMeta.parseManifestRdf mDoc
      val mGraph = OdfMeta.parseRdfMetadata mDoc
      val rdfaXml = Xml.parse
        "<office:text xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" xmlns:xhtml=\"http://www.w3.org/1999/xhtml\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><span xhtml:about=\"http://example.org/doc1\" xhtml:property=\"dc:title\">ODF RDFa Title</span></office:text>"
      val rdfaGraph = OdfMeta.extractRdfa {baseIri = "http://example.org/"} rdfaXml
    in
      check ("OdfMeta manifest.rdf write/parse delegated onto lib/rdf preserves all parts",
             length parsedParts = 2
             andalso List.exists (fn p => #path p = "meta/custom.rdf") parsedParts
             andalso RdfGraph.size mGraph >= 4);
      check ("OdfMeta.extractRdfa extracts ODF xhtml:about / xhtml:property triples",
             RdfGraph.contains (rdfaGraph, {
               s = RdfTerm.Iri "http://example.org/doc1",
               p = RdfTerm.Iri (RdfVocab.nsDc ^ "title"),
               obj = RdfTerm.stringLit "ODF RDFa Title"
             }))
    end

  fun testPdfXmpRdfBridge () =
    let
      val xmp : Pdf.xmp_info = {
        title = SOME "Semantic PDF",
        authors = ["Ada Lovelace", "Alan Turing"],
        subject = SOME "RDF in XMP",
        keywords = ["rdf", "xmp", "pdf"],
        creatorTool = SOME "Rune",
        producer = SOME "Rune PDF 2.0",
        createDate = SOME "2026-12-16T00:00:00Z",
        modifyDate = NONE,
        pdfaPart = SOME (4, "")
      }
      val pkt = Pdf.buildXmpPacket xmp
      val parsed = Pdf.parseXmpPacket pkt
      val xmpParsed2 = PdfXmp.parseXmpPacket pkt
      val xmpG = PdfXmp.parseXmpRdfGraph pkt
      val qRes = RdfSparql.queryGraph RdfSparql.defaultOptions xmpG
        "PREFIX pdf: <http://ns.adobe.com/pdf/1.3/> SELECT ?prod WHERE { ?s pdf:Producer ?prod }"

      (* Custom XMP schema roundtrip via withXmpRdfGraph / xmpRdfGraph *)
      val customG = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://example.org/xmp/> . <urn:xmp:document> ex:reviewer \"Grace Hopper\" ."
      val doc0 = Pdf.empty ()
      val doc1 = PdfXmp.withXmpRdfGraph customG doc0
      val rawBytesOpt = Pdf.xmpRawBytes doc1
      val backG = Option.valOf (PdfXmp.xmpRdfGraph doc1)
    in
      check ("Pdf.parseXmpPacket & PdfXmp.parseXmpPacket roundtrip xmp_info identically",
             #title parsed = SOME "Semantic PDF"
             andalso #title xmpParsed2 = #title parsed
             andalso #authors xmpParsed2 = #authors parsed
             andalso #authors parsed = ["Ada Lovelace", "Alan Turing"]
             andalso #keywords parsed = ["rdf", "xmp", "pdf"]
             andalso #pdfaPart parsed = SOME (4, "")
             andalso isSome rawBytesOpt);
      check ("SPARQL queries ISO 16684-1 XMP packet parsed via Pdf.parseXmpRdfGraph",
             case qRes of
               RdfSparql.SelectResult {rows = [row], ...} =>
                 List.exists (fn (k, v) => k = "prod" andalso RdfTerm.lexicalForm v = "Rune PDF 2.0") row
             | _ => false);
      check ("Pdf.withXmpRdfGraph / xmpRdfGraph preserves custom XMP RDF schemas",
             RdfGraph.contains (backG, {
               s = RdfTerm.Iri "urn:xmp:document",
               p = RdfTerm.Iri "http://example.org/xmp/reviewer",
               obj = RdfTerm.stringLit "Grace Hopper"
             }))
    end

  val tests =
    Test.describe "rdf/interop"
      [Test.it "odf-meta-rdf-and-rdfa" testOdfMetaRdfAndRdfa,
       Test.it "pdf-xmp-rdf-bridge" testPdfXmpRdfBridge]
end

structure RdfInteropMain = Main (struct val name = "rdf/interop" val tests = RdfInteropTests.tests end)
val () = RdfInteropMain.main ()
