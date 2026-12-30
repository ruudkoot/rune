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

  fun testParserHardeningAndSpecEdgeCases () =
    let
      (* N-Triples: reject trailing double dot, lone surrogate, accept CR-only EOL *)
      val ntBadDot =
        (ignore (RdfNTriples.parseNTriples RdfNTriples.defaultOptions "_:a.. <http://ex/p> <http://ex/o> .\n"); false)
        handle RdfError.Error _ => true
      val ntBadSurr =
        (ignore (RdfNTriples.parseNTriples RdfNTriples.defaultOptions "<http://ex/s> <http://ex/p> \"\\uD800\" .\n"); false)
        handle RdfError.Error _ => true
      val ntCrOnly = RdfNTriples.parseNTriples RdfNTriples.defaultOptions
        "<http://ex/s1> <http://ex/p> \"1\" .\r<http://ex/s2> <http://ex/p> \"2\" ."

      (* Turtle: prefixes named base:/prefix:/graph:, 4/5-quote long strings, blank-node collision safety *)
      val ttlSpecial = String.concat [
        "@prefix base: <http://example.org/b/> .\n",
        "@prefix graph: <http://example.org/g/> .\n",
        "base:s graph:q \"\"\"hello\"\"\"\" .\n",
        "base:s graph:q2 \"\"\"world\"\"\"\"\" .\n",
        "_:b0 base:p \"explicit\" .\n",
        "[ base:q \"anon\" ] .\n"
      ]
      val gSpec = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttlSpecial
      val q1 = RdfGraph.objectOf (gSpec, RdfTerm.Iri "http://example.org/b/s", RdfTerm.Iri "http://example.org/g/q")
      val q2 = RdfGraph.objectOf (gSpec, RdfTerm.Iri "http://example.org/b/s", RdfTerm.Iri "http://example.org/g/q2")

      (* Turtle: reject empty [] . and deep nesting hits LimitExceeded *)
      val emptyBrackErr =
        (ignore (RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "[] ."); false)
        handle RdfError.Error _ => true
      val deepTtl =
        String.concat (List.tabulate (50, fn _ => "[ <http://ex/p> "))
        ^ "<http://ex/o>"
        ^ String.concat (List.tabulate (50, fn _ => " ]")) ^ " ."
      val deepHitLimit =
        (ignore (RdfTurtle.parseTurtle {baseIri = NONE, profile = RdfTerm.Rdf1_2, generalized = false, limits = RdfLimits.strict} deepTtl); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false

      (* Turtle: invalid integer lexical form is not serialized bare *)
      val badIntG = RdfGraph.fromTriples [
        {s = RdfTerm.Iri "http://ex/s", p = RdfTerm.Iri "http://ex/p",
         obj = RdfTerm.Literal {lex = "1-2", datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE}}
      ]
      val badIntSer = RdfTurtle.toTurtle RdfTurtle.defaultWriteOptions badIntG
      val badIntRt = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions badIntSer

      (* RDF Patch: uncommitted TX rolls back at EOF and empty A fails *)
      val g0 = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . ex:a ex:p 1 ."
      val uncomm = RdfPatch.applyToGraph (RdfPatch.parse RdfLimits.defaults "TX .\nD <http://ex/a> <http://ex/p> \"1\"^^<http://www.w3.org/2001/XMLSchema#integer> .\n", g0)
      val badPatchA =
        (ignore (RdfPatch.parse RdfLimits.defaults "A # comment\n"); false)
        handle RdfError.Error _ => true
    in
      check ("N-Triples rejects _:a.. and lone surrogate \\uD800 and accepts CR-only EOL",
             ntBadDot andalso ntBadSurr andalso RdfGraph.size ntCrOnly = 2);
      check ("Turtle handles base:/graph: prefixes, 4/5-quote long strings, and disjoint _:b0 vs [ ]",
             q1 = SOME (RdfTerm.stringLit "hello\"")
             andalso q2 = SOME (RdfTerm.stringLit "world\"\"")
             andalso length (RdfGraph.blankNodes gSpec) = 2);
      check ("Turtle rejects bare [] . and enforces maxNestingDepth on deep blank-node nesting",
             emptyBrackErr andalso deepHitLimit);
      check ("Turtle serializer quotes non-canonical integer lexeme 1-2 safely",
             RdfCanon.graphIsomorphic (badIntG, badIntRt));
      check ("RDF Patch rolls back uncommitted TX at EOF and rejects empty A line",
             RdfCanon.graphIsomorphic (uncomm, g0) andalso badPatchA)
    end

  val tests =
    Test.describe "rdf/ntriples_turtle_trig"
      [Test.it "ntriples-and-nquads" testNTriplesAndNQuads,
       Test.it "turtle-and-trig-12" testTurtleAndTriG12,
       Test.it "rdf-patch" testRdfPatch,
       Test.it "parser-hardening-and-edges" testParserHardeningAndSpecEdgeCases]
end

structure RdfNTriplesTurtleTrigMain = Main (struct val name = "rdf/ntriples_turtle_trig" val tests = RdfNTriplesTurtleTrigTests.tests end)
val () = RdfNTriplesTurtleTrigMain.main ()
