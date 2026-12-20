(* 16 MiB fixed-heap adversarial RDF bomb & O(1)-memory streaming proof
   (docs/plans/lib/rdf.md, M13: rdf/@bomb-bound). *)
structure RdfBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn RdfError.Error _ => true | _ => false
    }

  fun run () =
    let
      val lim = RdfLimits.strict

      val lolXml =
        "<!DOCTYPE rdf [<!ENTITY a \"xxxxxxxxxx\"><!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\"><!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "<!ENTITY e \"&d;&d;&d;&d;&d;&d;&d;&d;&d;&d;\"><!ENTITY f \"&e;&e;&e;&e;&e;&e;&e;&e;&e;&e;\">]>"
        ^ "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://ex/\"><rdf:Description rdf:about=\"http://ex/s\"><ex:p>&f;</ex:p></rdf:Description></rdf:RDF>"

      val k8Triples =
        List.concat (List.tabulate (8, fn i =>
          List.mapPartial (fn j =>
            if i = j then NONE
            else SOME {s = RdfTerm.Blank ("k" ^ Int.toString i), p = RdfTerm.Iri "http://ex/e", obj = RdfTerm.Blank ("k" ^ Int.toString j)})
            (List.tabulate (8, fn j => j))))
      val k8Ds = RdfGraph.fromGraph (RdfGraph.fromTriples k8Triples)

      val deepTtl =
        "@prefix ex: <http://ex/> .\n"
        ^ BombHarness.repeatStr ("[ ex:p ", 50)
        ^ "ex:end"
        ^ BombHarness.repeatStr (" ]", 50)
        ^ " ."

      val deepTt =
        BombHarness.repeatStr ("<http://ex/s> <http://ex/p> <<( ", 50)
        ^ "<http://ex/a> <http://ex/b> <http://ex/c>"
        ^ BombHarness.repeatStr (" )>>", 50)
        ^ " .\n"

      val bigG = RdfGraph.fromTriples (List.tabulate (100, fn i =>
        {s = RdfTerm.Iri ("http://ex/s" ^ Int.toString i), p = RdfTerm.Iri "http://ex/p", obj = RdfTerm.intLit (IntInf.fromInt i)}))

      fun testCyclicShacl () =
        let
          val cycShapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
            "@prefix sh: <http://www.w3.org/ns/shacl#> . @prefix ex: <http://ex/> . ex:S a sh:NodeShape ; sh:targetNode ex:a ; sh:property [ sh:path ex:p ; sh:node ex:S ] ."
          val cycData = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
            "@prefix ex: <http://ex/> . ex:a ex:p ex:a ."
          val cycRep = RdfShacl.validate {shapes = cycShapes, data = cycData, limits = lim}
        in
          #conforms cycRep
        end

      fun testStreamNTriples () =
        let
          val seen = ref 0
          val opts = RdfNTriples.defaultOptions
          fun streamLoop 0 = ()
            | streamLoop k =
                let
                  val line = "<http://example.org/s/" ^ Int.toString k ^ "> <http://example.org/p> \"val-" ^ Int.toString k ^ "\" .\n"
                in
                  RdfNTriples.streamNTriplesLine opts k line (fn _ => seen := !seen + 1);
                  streamLoop (k - 1)
                end
          val () = streamLoop 100000
        in
          !seen = 100000
        end
    in
      BombHarness.runSuite {
        suite = "rdf-bomb-bound",
        checks = [
          ("rdfxml-billion-laughs", fn () => checkReject ("RDF/XML Billion Laughs", fn () =>
            RdfXml.parse {baseIri = NONE, profile = RdfTerm.Rdf1_2, limits = lim} lolXml)),
          ("rdfc-k8-poison-clique", fn () => checkReject ("RDFC-1.0 K_8 poison clique", fn () =>
            RdfCanon.canonicalizeDataset {hashAlg = RdfCanon.Sha256, limits = lim} k8Ds)),
          ("jsonld-ssrf-context", fn () => checkReject ("JSON-LD SSRF remote @context", fn () =>
            RdfJsonLd.parseDataset RdfJsonLd.defaultOptions "{\"@context\": \"http://169.254.169.254/latest/meta-data/\", \"a\": 1}")),
          ("turtle-deep-blank-nesting", fn () => checkReject ("Turtle deep blank nesting", fn () =>
            RdfTurtle.parseTurtle {baseIri = NONE, profile = RdfTerm.Rdf1_2, generalized = false, limits = lim} deepTtl)),
          ("ntriples-triple-term-nesting", fn () => checkReject ("N-Triples deep triple-term nesting", fn () =>
            RdfNTriples.parseNTriples {profile = RdfTerm.Rdf1_2, generalized = false, limits = lim} deepTt)),
          ("sparql-cartesian-join", fn () => checkReject ("SPARQL Cartesian-join blowup", fn () =>
            RdfSparql.queryGraph {baseIri = NONE, nowUtc = NONE, serviceExecutor = NONE, limits = lim} bigG
              "SELECT ?a ?b WHERE { ?a <http://ex/p> ?x . ?b <http://ex/p> ?y }")),
          ("cyclic-shacl", testCyclicShacl),
          ("stream-100k-ntriples", testStreamNTriples)
        ]
      }
    end
end

val () = RdfBombBound.run ()
