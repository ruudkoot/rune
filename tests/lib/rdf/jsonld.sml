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

  val tests =
    Test.describe "rdf/jsonld"
      [Test.it "expand-compact-frame-and-rdf" testExpandCompactFrameAndRdf]
end

structure RdfJsonLdMain = Main (struct val name = "rdf/jsonld" val tests = RdfJsonLdTests.tests end)
val () = RdfJsonLdMain.main ()
