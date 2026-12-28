(* libraries: test/unit rdf *)
(* Unit tests for RdfReason (RDFS, D-entailment, OWL 2 RL) and RdfShacl
   (SHACL Core validation & sh:ValidationReport) (docs/plans/lib/rdf.md, M8-M9). *)
structure RdfReasonShaclTests =
struct
  val check = Expect.that

  fun testRdfsAndOwl2Rl () =
    let
      val ttl = String.concat [
        "@prefix ex: <http://example.org/> .\n",
        "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n",
        "@prefix owl: <http://www.w3.org/2002/07/owl#> .\n",
        "ex:Student rdfs:subClassOf ex:Person .\n",
        "ex:ancestor a owl:TransitiveProperty .\n",
        "ex:parent rdfs:subPropertyOf ex:ancestor .\n",
        "ex:hasUncle owl:propertyChainAxiom ( ex:parent ex:brother ) .\n",
        "ex:alice a ex:Student ; ex:parent ex:bob .\n",
        "ex:bob ex:parent ex:carol ; ex:brother ex:dave .\n"
      ]
      val g = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl
      val mat = RdfReason.materialize {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} g
      val concl = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://example.org/> . ex:alice a ex:Person ; ex:ancestor ex:carol ; ex:hasUncle ex:dave ."

      val badDisj = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://ex/> . @prefix owl: <http://www.w3.org/2002/07/owl#> . ex:A owl:disjointWith ex:B . ex:x a ex:A, ex:B ."
      val badLit = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://ex/> . @prefix xsd: <http://www.w3.org/2001/XMLSchema#> . ex:x ex:n \"oops\"^^xsd:integer ."
    in
      check ("OWL 2 RL + RDFS materialization infers subClassOf, TransitiveProperty, and propertyChainAxiom",
             #consistent mat
             andalso RdfReason.entails {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} {premise = g, conclusion = concl});
      check ("OWL 2 RL detects owl:disjointWith and D-entailment detects ill-typed literals",
             not (RdfReason.isConsistent {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} badDisj)
             andalso not (RdfReason.isConsistent {regime = RdfReason.DEntailment, limits = RdfLimits.defaults} badLit))
    end

  fun testShaclCore () =
    let
      val shapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (String.concat [
        "@prefix ex: <http://example.org/> .\n",
        "@prefix sh: <http://www.w3.org/ns/shacl#> .\n",
        "@prefix xsd: <http://www.w3.org/2001/XMLSchema#> .\n",
        "ex:PersonShape a sh:NodeShape ;\n",
        "  sh:targetClass ex:Person ;\n",
        "  sh:property [\n",
        "    sh:path ex:age ;\n",
        "    sh:datatype xsd:integer ;\n",
        "    sh:minCount 1 ; sh:maxCount 1 ;\n",
        "    sh:minInclusive 0 ; sh:maxInclusive 150\n",
        "  ] ;\n",
        "  sh:property [\n",
        "    sh:path ex:email ;\n",
        "    sh:pattern \"^[^@]+@[^@]+$\" ;\n",
        "    sh:minLength 5\n",
        "  ] ;\n",
        "  sh:property [\n",
        "    sh:path ex:label ;\n",
        "    sh:languageIn ( \"en\" \"fr\" ) ;\n",
        "    sh:uniqueLang true\n",
        "  ] .\n"
      ])
      val goodData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://example.org/> .\n"
        ^ "ex:alice a ex:Person ; ex:age 30 ; ex:email \"alice@ex.org\" ; ex:label \"Alice\"@en, \"Alice\"@fr ."
      )
      val badData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://example.org/> .\n"
        ^ "ex:bob a ex:Person ; ex:age 200 ; ex:email \"bad\" ; ex:label \"Bob\"@de, \"B\"@de ."
      )
      val repGood = RdfShacl.validate {shapes = shapes, data = goodData, limits = RdfLimits.defaults}
      val repBad = RdfShacl.validate {shapes = shapes, data = badData, limits = RdfLimits.defaults}
      val repGraph = RdfShacl.reportToGraph repBad
    in
      check ("SHACL Core accepts valid data graph across datatype/count/range/pattern/languageIn/uniqueLang",
             #conforms repGood andalso null (#results repGood));
      check ("SHACL Core reports violations and serializes normative sh:ValidationReport RDF graph",
             not (#conforms repBad)
             andalso length (#results repBad) >= 4
             andalso RdfGraph.contains (repGraph, {s = RdfTerm.Blank "report", p = RdfTerm.Iri (RdfVocab.sh "conforms"), obj = RdfTerm.boolLit false}))
    end

  fun testReasonAndShaclHardening () =
    let
      (* Reasoner: transitive clique respects maxInferredTriples mid-step *)
      val chainTs = List.tabulate (25, fn i =>
        {s = RdfTerm.Iri ("http://ex/n" ^ Int.toString i),
         p = RdfTerm.Iri "http://ex/r",
         obj = RdfTerm.Iri ("http://ex/n" ^ Int.toString (i + 1))})
        @ [{s = RdfTerm.Iri "http://ex/r", p = RdfTerm.Iri RdfVocab.rdfType, obj = RdfTerm.Iri RdfVocab.owlTransitiveProperty}]
      val tightLim : RdfLimits.limits = {
        maxTriples = 1000, maxInputBytes = 65536, maxNestingDepth = 16,
        maxLiteralBytes = 4096, maxIriBytes = 1024, maxBlankNodes = 500,
        maxCanonWork = 1000, maxJsonLdContextDepth = 8,
        maxReasonIterations = 32, maxInferredTriples = 50,
        maxSparqlSteps = 10000, maxSparqlResultRows = 1000, maxShaclDepth = 16
      }
      val reasonCapped =
        (ignore (RdfReason.materialize {regime = RdfReason.Owl2Rl, limits = tightLim} (RdfGraph.fromTriples chainTs)); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false

      (* Reasoner: D-entailment value equality + owl:AllDifferent + owl:maxCardinality 1 literals *)
      val dPrem = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . @prefix xsd: <http://www.w3.org/2001/XMLSchema#> . ex:a ex:n \"01\"^^xsd:integer ."
      val dConc = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . @prefix xsd: <http://www.w3.org/2001/XMLSchema#> . ex:a ex:n \"1\"^^xsd:integer ."
      val dEntails = RdfReason.entails {regime = RdfReason.DEntailment, limits = RdfLimits.defaults} {premise = dPrem, conclusion = dConc}

      val allDiffBad = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://ex/> . @prefix owl: <http://www.w3.org/2002/07/owl#> .\n"
        ^ "_:d a owl:AllDifferent ; owl:members ( ex:a ex:b ) . ex:a owl:sameAs ex:b ."
      )
      val allDiffInconsistent = not (RdfReason.isConsistent {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} allDiffBad)

      (* SHACL: cyclic sh:inversePath rejected cleanly, compound sh:inversePath over sequence works *)
      val cycPathShapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://ex/> . @prefix sh: <http://www.w3.org/ns/shacl#> .\n"
        ^ "ex:S a sh:NodeShape ; sh:targetNode ex:a ; sh:property [ sh:path _:p1 ; sh:minCount 1 ] .\n"
        ^ "_:p1 sh:inversePath _:p2 . _:p2 sh:inversePath _:p1 ."
      )
      val cycPathRejected =
        (ignore (RdfShacl.validate {shapes = cycPathShapes, data = RdfGraph.empty, limits = RdfLimits.strict}); false)
        handle RdfError.Error _ => true

      val compInvShapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://ex/> . @prefix sh: <http://www.w3.org/ns/shacl#> .\n"
        ^ "ex:S a sh:NodeShape ; sh:targetNode ex:c ; sh:property [ sh:path [ sh:inversePath ( ex:p ex:q ) ] ; sh:hasValue ex:a ] ."
      )
      val compInvData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions "@prefix ex: <http://ex/> . ex:a ex:p ex:b . ex:b ex:q ex:c ."
      val compInvOk = RdfShacl.conforms {shapes = compInvShapes, data = compInvData, limits = RdfLimits.defaults}

      (* SHACL: ill-typed integer fails sh:minInclusive, uniqueLang reports 1 result per dup tag, huge minCount doesn't Overflow *)
      val edgeShapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://ex/> . @prefix sh: <http://www.w3.org/ns/shacl#> .\n"
        ^ "ex:S a sh:NodeShape ; sh:targetNode ex:x ;\n"
        ^ "  sh:property [ sh:path ex:n ; sh:minInclusive 5 ] ;\n"
        ^ "  sh:property [ sh:path ex:lbl ; sh:uniqueLang true ] ;\n"
        ^ "  sh:property [ sh:path ex:many ; sh:minCount 99999999999999999999999 ] ."
      )
      val edgeData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions (
        "@prefix ex: <http://ex/> . @prefix xsd: <http://www.w3.org/2001/XMLSchema#> .\n"
        ^ "ex:x ex:n \"abc\"^^xsd:integer ; ex:lbl \"a\"@en, \"b\"@en, \"c\"@en ."
      )
      val edgeRep = RdfShacl.validate {shapes = edgeShapes, data = edgeData, limits = RdfLimits.defaults}
      val uniqCount = length (List.filter (fn r => #sourceConstraintComponent r = RdfVocab.sh "UniqueLangConstraintComponent") (#results edgeRep))
      val minIncCount = length (List.filter (fn r => #sourceConstraintComponent r = RdfVocab.sh "MinInclusiveConstraintComponent") (#results edgeRep))
    in
      check ("Reasoner enforces maxInferredTriples mid-step, D-entails 01=1, and detects owl:AllDifferent",
             reasonCapped andalso dEntails andalso allDiffInconsistent);
      check ("SHACL rejects cyclic property paths and evaluates compound inverse sequence paths",
             cycPathRejected andalso compInvOk);
      check ("SHACL rejects ill-typed literal on minInclusive, emits 1 uniqueLang error per tag, and avoids minCount Overflow",
             not (#conforms edgeRep) andalso uniqCount = 1 andalso minIncCount = 1)
    end

  val tests =
    Test.describe "rdf/reason_shacl"
      [Test.it "rdfs-and-owl2-rl" testRdfsAndOwl2Rl,
       Test.it "shacl-core" testShaclCore,
       Test.it "reason-and-shacl-hardening" testReasonAndShaclHardening]
end

structure RdfReasonShaclMain = Main (struct val name = "rdf/reason_shacl" val tests = RdfReasonShaclTests.tests end)
val () = RdfReasonShaclMain.main ()
