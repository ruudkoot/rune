(* libraries: test/unit rdf *)
(* Unit tests for RdfNTriples (N-Triples/N-Quads 1.1+1.2), RdfTurtle
   (Turtle/TriG 1.1+1.2), and RdfPatch (docs/plans/lib/rdf.md, M4-M5). *)
structure RdfNTriplesTurtleTrigTests =
struct
  val check = Expect.that

  fun testNTriplesAndNQuads () =
    let
      val nq =
        "<http://ex/s> <http://ex/p> \"hello\\nworld\"@en .\n"
        ^ "_:b1 <http://ex/r> <<( <http://ex/a> <http://ex/b> \"rtl\"@ar--rtl )>> <http://ex/g1> .\n"
      val ds = RdfNTriples.parseNQuads RdfNTriples.defaultOptions nq
      val rt = RdfNTriples.parseNQuads RdfNTriples.defaultOptions (RdfNTriples.toNQuads ds)
      val r11Reject =
        (ignore (RdfNTriples.parseNQuads RdfNTriples.rdf11Options nq); false)
        handle RdfError.Error _ => true
    in
      check ("N-Quads 1.2 triple term + @ar--rtl parse & canonical roundtrip",
             RdfGraph.quadCount ds = 2 andalso RdfCanon.datasetIsomorphic (ds, rt));
      check ("Strict RDF 1.1 N-Quads rejects RDF 1.2 triple terms & directional tags", r11Reject)
    end

  fun testTurtleAndTriG12 () =
    let
      val ttl = String.concat [
        "@base <http://example.org/doc/> .\n",
        "@prefix ex: <http://example.org/ns#> .\n",
        "VERSION \"1.2\"\n",
        "<alice> a ex:Person ;\n",
        "  ex:name \"Alice\"@en, \"\\u0623\\u0644\\u064A\\u0633\"@ar--rtl ;\n",
        "  ex:age 30 ;\n",
        "  ex:score 9.5 ;\n",
        "  ex:active true ;\n",
        "  ex:tags ( \"sml\" \"rdf\" ) ;\n",
        "  ex:knows [ ex:name \"Bob\" ] {| ex:since 2024 |} .\n",
        "<< <alice> ex:likes <bob> ~ ex:stmt1 >> ex:certainty 0.95 .\n"
      ]
      val g = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl
      val ser = RdfTurtle.toTurtle RdfTurtle.defaultWriteOptions g
      val g2 = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ser

      val trig =
        "PREFIX ex: <http://example.org/>\n"
        ^ "{ ex:a ex:p 1 . }\n"
        ^ "GRAPH ex:g1 { ex:b ex:q 2 . }\n"
        ^ "ex:g2 { ex:c ex:r 3 }\n"
      val ds = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions trig
      val ds2 = RdfTurtle.parseTriG RdfTurtle.defaultParseOptions (RdfTurtle.toTriG RdfTurtle.defaultWriteOptions ds)
    in
      check ("Turtle 1.2 (base, prefix, collections, blank prop list, annotations {| |}, reified << >>, roundtrip)",
             RdfGraph.size g >= 12 andalso RdfCanon.graphIsomorphic (g, g2));
      check ("TriG 1.2 default + GRAPH + bare named blocks roundtrip",
             RdfGraph.quadCount ds = 3
             andalso length (RdfGraph.namedGraphNames ds) = 2
             andalso RdfCanon.datasetIsomorphic (ds, ds2))
    end

  fun testRdfPatch () =
    let
      val g1 = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . ex:a ex:p 1, 2 ."
      val g2 = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . ex:a ex:p 2, 3 ."
      val patch = RdfPatch.diffGraphs {source = g1, target = g2}
      val txt = RdfPatch.toString patch
      val parsed = RdfPatch.parse RdfLimits.defaults txt
      val applied = RdfPatch.applyToGraph (parsed, g1)
      val aborted = RdfPatch.applyToGraph (RdfPatch.parse RdfLimits.defaults "TX .\nD <http://ex/a> <http://ex/p> \"1\"^^<http://www.w3.org/2001/XMLSchema#integer> .\nTA .\n", g1)
    in
      check ("RDF Patch diff -> serialize -> parse -> apply transforms g1 into g2",
             RdfCanon.graphIsomorphic (applied, g2));
      check ("RDF Patch TA rolls back aborted transaction",
             RdfCanon.graphIsomorphic (aborted, g1))
    end

  val tests =
    Test.describe "rdf/ntriples_turtle_trig"
      [Test.it "ntriples-and-nquads" testNTriplesAndNQuads,
       Test.it "turtle-and-trig-12" testTurtleAndTriG12,
       Test.it "rdf-patch" testRdfPatch]
end

structure RdfNTriplesTurtleTrigMain = Main (struct val name = "rdf/ntriples_turtle_trig" val tests = RdfNTriplesTurtleTrigTests.tests end)
val () = RdfNTriplesTurtleTrigMain.main ()
