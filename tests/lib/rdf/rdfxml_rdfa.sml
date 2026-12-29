(* libraries: test/unit xml rdf *)
(* Unit tests for RdfXml (W3C RDF/XML 1.1/1.2 + Exclusive C14N rdf:XMLLiteral)
   and RdfRdfa (W3C RDFa 1.1 Core) (docs/plans/lib/rdf.md, M6). *)
structure RdfXmlRdfaTests =
struct
  val check = Expect.that

  fun testRdfXmlFullFeatures () =
    let
      val xml = String.concat [
        "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"",
        " xmlns:ex=\"http://example.org/\" xmlns:unused=\"http://unused/\"",
        " xml:base=\"http://example.org/doc/\">\n",
        "  <ex:Book rdf:ID=\"b1\" ex:code=\"BK1\" xml:lang=\"en\">\n",
        "    <ex:title>Rune RDF</ex:title>\n",
        "    <ex:snippet rdf:parseType=\"Literal\">hi <ex:em z=\"2\" a=\"1\"/>!</ex:snippet>\n",
        "    <ex:author rdf:parseType=\"Resource\"><ex:name>Ada</ex:name></ex:author>\n",
        "    <ex:chapters rdf:parseType=\"Collection\">\n",
        "      <rdf:Description rdf:about=\"ch1\"/>\n",
        "      <rdf:Description rdf:about=\"ch2\"/>\n",
        "    </ex:chapters>\n",
        "    <rdf:li>first</rdf:li>\n",
        "    <rdf:li>second</rdf:li>\n",
        "  </ex:Book>\n",
        "</rdf:RDF>"
      ]
      val g = RdfXml.parse RdfXml.defaultParseOptions xml
      val b1 = RdfTerm.Iri "http://example.org/doc/#b1"
      val snipOpt = RdfGraph.objectOf (g, b1, RdfTerm.Iri "http://example.org/snippet")
      val chHeadOpt = RdfGraph.objectOf (g, b1, RdfTerm.Iri "http://example.org/chapters")
      val chList = Option.mapPartial (fn h => RdfGraph.readList (g, h)) chHeadOpt
      val cont = RdfGraph.readContainer (g, b1)
      val rt = RdfXml.parse RdfXml.defaultParseOptions (RdfXml.toString RdfXml.defaultWriteOptions g)

      val dupIdErr =
        (ignore (RdfXml.parse {baseIri = SOME "http://ex/", profile = RdfTerm.Rdf1_1, limits = RdfLimits.defaults}
          "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:ID=\"x\"/><rdf:Description rdf:ID=\"x\"/></rdf:RDF>"); false)
        handle RdfError.Error {code = "RDF-XML-DUPID", ...} => true | _ => false

      val badPropErr =
        (ignore (RdfXml.parse RdfXml.defaultParseOptions
          "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"http://ex/a\"><rdf:Description/></rdf:Description></rdf:RDF>"); false)
        handle RdfError.Error _ => true
    in
      check ("RDF/XML parseType=Literal produces exact Exclusive XML C14N 1.0 rdf:XMLLiteral",
             snipOpt = SOME (RdfTerm.xmlLit "hi <ex:em xmlns:ex=\"http://example.org/\" a=\"1\" z=\"2\"></ex:em>!"));
      check ("RDF/XML parseType=Collection, parseType=Resource, rdf:li numbering, and XML roundtrip",
             chList = SOME [RdfTerm.Iri "http://example.org/doc/ch1", RdfTerm.Iri "http://example.org/doc/ch2"]
             andalso length cont = 2
             andalso RdfCanon.graphIsomorphic (g, rt));
      check ("RDF/XML rejects duplicate rdf:ID and forbidden property elements",
             dupIdErr andalso badPropErr)
    end

  fun testRdfa () =
    let
      val xhtml =
        "<html xmlns=\"http://www.w3.org/1999/xhtml\" vocab=\"https://schema.org/\" xml:lang=\"en\">"
        ^ "<body about=\"http://example.org/alice\" typeof=\"Person\">"
        ^ "<span property=\"name\">Alice</span>"
        ^ "<a rel=\"knows\" href=\"http://example.org/bob\">Bob</a>"
        ^ "</body></html>"
      val g = RdfRdfa.extractString {baseIri = "http://example.org/", defaultVocab = NONE, limits = RdfLimits.defaults} xhtml
      val alice = RdfTerm.Iri "http://example.org/alice"
    in
      check ("RDFa 1.1 Core extracts typeof, property, and rel/href triples",
             RdfGraph.contains (g, {s = alice, p = RdfTerm.Iri RdfVocab.rdfType, obj = RdfTerm.Iri "https://schema.org/Person"})
             andalso RdfGraph.contains (g, {s = alice, p = RdfTerm.Iri "https://schema.org/name", obj = RdfTerm.langLit ("Alice", "en")})
             andalso RdfGraph.contains (g, {s = alice, p = RdfTerm.Iri "https://schema.org/knows", obj = RdfTerm.Iri "http://example.org/bob"}))
    end

  fun testXmlAndRdfaHardening () =
    let
      (* XXE external entity blocked *)
      val xxeDoc =
        "<!DOCTYPE rdf:RDF [ <!ENTITY xxe SYSTEM \"file:///etc/passwd\"> ]>"
        ^ "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://ex/\">"
        ^ "<rdf:Description rdf:about=\"http://ex/s\"><ex:p>&xxe;</ex:p></rdf:Description></rdf:RDF>"
      val xxeBlocked =
        (ignore (RdfXml.parse RdfXml.defaultParseOptions xxeDoc); false)
        handle RdfError.Error _ => true

      (* Deeply nested RDF/XML hits strict maxNestingDepth *)
      val deepXml =
        "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://ex/\">"
        ^ String.concat (List.tabulate (45, fn _ => "<rdf:Description><ex:p>"))
        ^ "<rdf:Description rdf:about=\"http://ex/leaf\"/>"
        ^ String.concat (List.tabulate (45, fn _ => "</ex:p></rdf:Description>"))
        ^ "</rdf:RDF>"
      val deepXmlLimited =
        (ignore (RdfXml.parse {baseIri = NONE, profile = RdfTerm.Rdf1_2, limits = RdfLimits.strict} deepXml); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false

      (* Invalid attribute combo: rdf:datatype + rdf:resource rejected *)
      val badCombo =
        (ignore (RdfXml.parse RdfXml.defaultParseOptions
          "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://ex/\"><rdf:Description rdf:about=\"http://ex/s\"><ex:p rdf:resource=\"http://ex/o\" rdf:datatype=\"http://ex/dt\"/></rdf:Description></rdf:RDF>"); false)
        handle RdfError.Error _ => true

      (* Non-NCName blank nodes roundtrip cleanly through RdfXml.toString *)
      val weirdBnG = RdfGraph.fromTriples [
        {s = RdfTerm.Blank "0", p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.Blank "a:b"},
        {s = RdfTerm.Blank "a:b", p = RdfTerm.Iri "http://ex/q", obj = RdfTerm.stringLit "ok"}
      ]
      val weirdRt = RdfXml.parse RdfXml.defaultParseOptions (RdfXml.toString RdfXml.defaultWriteOptions weirdBnG)

      (* RDFa strict nesting depth limit *)
      val deepRdfa =
        String.concat (List.tabulate (45, fn _ => "<div>"))
        ^ "x"
        ^ String.concat (List.tabulate (45, fn _ => "</div>"))
      val deepRdfaLimited =
        (ignore (RdfRdfa.extractString {baseIri = "http://ex/", defaultVocab = NONE, limits = RdfLimits.strict} deepRdfa); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false
    in
      check ("RDF/XML blocks XXE, enforces strict maxNestingDepth, and rejects invalid attribute combos",
             xxeBlocked andalso deepXmlLimited andalso badCombo);
      check ("RDF/XML serializer sanitizes non-NCName blank node IDs for lossless roundtrip",
             RdfCanon.graphIsomorphic (weirdBnG, weirdRt));
      check ("RDFa enforces strict maxNestingDepth",
             deepRdfaLimited)
    end

  val tests =
    Test.describe "rdf/rdfxml_rdfa"
      [Test.it "rdfxml-full-features" testRdfXmlFullFeatures,
       Test.it "rdfa-core" testRdfa,
       Test.it "xml-and-rdfa-hardening" testXmlAndRdfaHardening]
end

structure RdfXmlRdfaMain = Main (struct val name = "rdf/rdfxml_rdfa" val tests = RdfXmlRdfaTests.tests end)
val () = RdfXmlRdfaMain.main ()
