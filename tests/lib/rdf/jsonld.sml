(* libraries: test/unit json rdf *)
(* Unit tests for RdfJsonLd (W3C JSON-LD 1.1 Expansion, Compaction, Flattening,
   Framing 1.1, toRdf/fromRdf, @protected, @json JCS) (docs/plans/lib/rdf.md, M7). *)
structure RdfJsonLdTests =
struct
  val check = Expect.that

  fun testExpandCompactFrameAndRdf () =
    let
      val docStr = String.concat [
        "{\n",
        "  \"@context\": {\n",
        "    \"@vocab\": \"http://example.org/\",\n",
        "    \"name\": {\"@id\": \"http://example.org/name\", \"@protected\": true},\n",
        "    \"tags\": {\"@id\": \"http://example.org/tags\", \"@container\": \"@list\"},\n",
        "    \"payload\": {\"@id\": \"http://example.org/payload\", \"@type\": \"@json\"}\n",
        "  },\n",
        "  \"@id\": \"http://example.org/item1\",\n",
        "  \"@type\": \"Artifact\",\n",
        "  \"name\": \"Rune\",\n",
        "  \"tags\": [\"sml\", \"rdf\"],\n",
        "  \"payload\": {\"z\": 1.00, \"a\": -0.0}\n",
        "}"
      ]
      val jdoc = Json.decode docStr
      val ds = RdfJsonLd.toRdf RdfJsonLd.defaultOptions jdoc
      val g = RdfGraph.defaultGraph ds
      val subj = RdfTerm.Iri "http://example.org/item1"
      val payloadObj = RdfGraph.objectOf (g, subj, RdfTerm.Iri "http://example.org/payload")
      val tagsList = Option.mapPartial (fn h => RdfGraph.readList (g, h)) (RdfGraph.objectOf (g, subj, RdfTerm.Iri "http://example.org/tags"))

      (* Roundtrip RDF -> JSON-LD -> RDF *)
      val jBack = RdfJsonLd.fromRdf RdfJsonLd.defaultOptions ds
      val dsBack = RdfJsonLd.toRdf RdfJsonLd.defaultOptions jBack

      (* Framing 1.1 *)
      val framed = RdfJsonLd.frame RdfJsonLd.defaultOptions {
        document = jdoc,
        frame = Json.decode "{\"@context\": {\"@vocab\": \"http://example.org/\"}, \"@type\": \"Artifact\", \"@explicit\": true, \"name\": {}}"
      }
      val framedStr = Json.encode framed

      (* @protected violation blocked *)
      val protBlocked =
        (ignore (RdfJsonLd.expand RdfJsonLd.defaultOptions (Json.decode
          "{\"@context\": [{\"x\": {\"@id\": \"http://ex/x\", \"@protected\": true}}, {\"x\": \"http://ex/y\"}], \"x\": \"v\"}")); false)
        handle RdfError.Error {code = "RDF-JLD-PROT", ...} => true | _ => false
    in
      check ("JSON-LD 1.1 toRdf handles @vocab, @list container, and @json RFC 8785 JCS",
             payloadObj = SOME (RdfTerm.Literal {lex = "{\"a\":0,\"z\":1}", datatypeIri = RdfVocab.rdfJson, lang = NONE, dir = NONE})
             andalso tagsList = SOME [RdfTerm.stringLit "sml", RdfTerm.stringLit "rdf"]);
      check ("JSON-LD 1.1 fromRdf -> toRdf dataset isomorphism roundtrip",
             RdfCanon.datasetIsomorphic (ds, dsBack));
      check ("JSON-LD Framing 1.1 explicit projection keeps name and drops unframed payload",
             String.isSubstring "\"name\"" framedStr andalso not (String.isSubstring "payload" framedStr));
      check ("JSON-LD 1.1 enforces @protected term definitions", protBlocked)
    end

  fun testJsonLdHardeningAndSpecEdges () =
    let
      (* Forward-referenced @prefix object term definition *)
      val fwdDoc = Json.decode (String.concat [
        "{\"@context\": {",
        "  \"title\": \"ex:title\",",
        "  \"ex\": {\"@id\": \"http://example.org/\", \"@prefix\": true}",
        "}, \"@id\": \"http://example.org/d1\", \"title\": \"Hello\"}"
      ])
      val fwdDs = RdfJsonLd.toRdf RdfJsonLd.defaultOptions fwdDoc
      val fwdOk = RdfGraph.contains (RdfGraph.defaultGraph fwdDs, {
        s = RdfTerm.Iri "http://example.org/d1",
        p = RdfTerm.Iri "http://example.org/title",
        obj = RdfTerm.stringLit "Hello"
      })

      (* Cyclic term definition rejected cleanly *)
      val cycRejected =
        (ignore (RdfJsonLd.expand RdfJsonLd.defaultOptions (Json.decode
          "{\"@context\": {\"a\": \"b:x\", \"b\": \"a:y\"}, \"a\": \"v\"}")); false)
        handle RdfError.Error {code = "RDF-JLD-CYCLE", ...} => true | _ => false

      (* Deep @nest recursion hits LimitExceeded *)
      val deepNestStr =
        String.concat (List.tabulate (40, fn _ => "{\"@nest\":"))
        ^ "{}"
        ^ String.concat (List.tabulate (40, fn _ => "}"))
      val strictOpts : RdfJsonLd.options = {
        baseIri = NONE, expandContext = NONE, documentLoader = NONE,
        rdfDirection = NONE, useNativeTypes = false, useRdfType = false,
        produceGeneralizedRdf = false, limits = RdfLimits.strict
      }
      val nestLimited =
        (ignore (RdfJsonLd.expand strictOpts (Json.decode deepNestStr)); false)
        handle RdfError.Error {kind = RdfError.LimitExceeded, ...} => true | _ => false

      (* Self-referential rdf:first list does not infinite-loop in fromRdf *)
      val selfListG = RdfGraph.fromTriples [
        {s = RdfTerm.Iri "http://ex/s", p = RdfTerm.Iri "http://ex/list", obj = RdfTerm.Blank "a"},
        {s = RdfTerm.Blank "a", p = RdfTerm.Iri RdfVocab.rdfFirst, obj = RdfTerm.Blank "a"},
        {s = RdfTerm.Blank "a", p = RdfTerm.Iri RdfVocab.rdfRest, obj = RdfTerm.Iri RdfVocab.rdfNil}
      ]
      val selfJson = RdfJsonLd.fromRdf RdfJsonLd.defaultOptions (RdfGraph.fromGraph selfListG)
      val selfBack = RdfJsonLd.toRdf RdfJsonLd.defaultOptions selfJson

      (* Framing @requireAll and @default *)
      val frameDoc = Json.decode (
        "{\"@context\": {\"@vocab\": \"http://ex/\"}, \"@graph\": ["
        ^ "{\"@id\": \"http://ex/a\", \"@type\": \"Item\", \"name\": \"A\"},"
        ^ "{\"@id\": \"http://ex/b\", \"@type\": \"Item\", \"name\": \"B\", \"tag\": \"t1\"}"
        ^ "]}"
      )
      val framedReq = RdfJsonLd.frame RdfJsonLd.defaultOptions {
        document = frameDoc,
        frame = Json.decode "{\"@context\": {\"@vocab\": \"http://ex/\"}, \"@type\": \"Item\", \"@requireAll\": true, \"name\": {}, \"tag\": {}}"
      }
      val framedReqStr = Json.encode framedReq
    in
      check ("JSON-LD resolves forward @prefix object definitions", fwdOk);
      check ("JSON-LD rejects cyclic term definitions and caps @nest recursion depth",
             cycRejected andalso nestLimited);
      check ("JSON-LD fromRdf handles self-referential rdf:first lists without infinite recursion or data loss",
             RdfCanon.graphIsomorphic (selfListG, RdfGraph.defaultGraph selfBack));
      check ("JSON-LD Framing enforces @requireAll",
             String.isSubstring "http://ex/b" framedReqStr andalso not (String.isSubstring "http://ex/a" framedReqStr))
    end

  val tests =
    Test.describe "rdf/jsonld"
      [Test.it "expand-compact-frame-and-rdf" testExpandCompactFrameAndRdf,
       Test.it "jsonld-hardening-and-edges" testJsonLdHardeningAndSpecEdges]
end

structure RdfJsonLdMain = Main (struct val name = "rdf/jsonld" val tests = RdfJsonLdTests.tests end)
val () = RdfJsonLdMain.main ()
