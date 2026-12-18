(* libraries: test/unit uri http rdf rdf/http *)
(* Unit tests for lib/rdf/http: W3C SPARQL 1.1/1.2 Protocol & Graph Store HTTP
   Protocol router + MIME negotiation + SSRF-safe JSON-LD document loader
   (docs/plans/lib/rdf.md, M11). *)
structure RdfHttpTests =
struct
  val check = Expect.that

  fun testSparqlAndGspRouter () =
    let
      val dsRef = ref (RdfTurtle.parseTriG RdfTurtle.defaultParseOptions
        "PREFIX ex: <http://example.org/> ex:alice ex:name \"Alice\" .")
      val router = RdfHttp.sparqlRouter {dataset = dsRef, allowUpdate = true, limits = RdfLimits.defaults}
      val handler = HttpRouter.toHandler router

      (* 1. GET /sparql?query=... with Accept: application/sparql-results+json *)
      val req1 = HttpTypes.makeRequest {
        method = HttpTypes.Get,
        url = "http://localhost/sparql?query=" ^ Uri.encodeForUri "PREFIX ex: <http://example.org/> SELECT ?n WHERE { ex:alice ex:name ?n }",
        headers = HttpTypes.headersFromList [("Accept", "application/sparql-results+json")],
        body = HttpTypes.Empty
      }
      val resp1 = handler req1
      val body1 = HttpTypes.readBodyText {maxBytes = 65536} (#body resp1)
      val res1 = RdfSparql.parseJsonResults body1

      (* 2. POST /sparql with application/sparql-update *)
      val req2 = HttpTypes.makeRequest {
        method = HttpTypes.Post,
        url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "application/sparql-update")],
        body = HttpTypes.textBody "PREFIX ex: <http://example.org/> INSERT DATA { ex:bob ex:name \"Bob\" }"
      }
      val resp2 = handler req2

      (* 3. Graph Store Protocol: PUT /graph-store?graph=... then GET then DELETE *)
      val gUrl = "http://localhost/graph-store?graph=" ^ Uri.encodeForUri "http://example.org/g1"
      val respPut = handler (HttpTypes.makeRequest {
        method = HttpTypes.Put, url = gUrl,
        headers = HttpTypes.headersFromList [("Content-Type", "text/turtle")],
        body = HttpTypes.textBody "<http://ex/x> <http://ex/p> \"ok\" ."
      })
      val respGet = handler (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = gUrl,
        headers = HttpTypes.headersFromList [("Accept", "application/n-triples")],
        body = HttpTypes.Empty
      })
      val gBody = HttpTypes.readBodyText {maxBytes = 65536} (#body respGet)
      val respDel = handler (HttpTypes.makeRequest {
        method = HttpTypes.Delete, url = gUrl,
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      val respMissing = handler (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = gUrl,
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
    in
      check ("SPARQL Protocol GET /sparql returns W3C JSON results",
             #status resp1 = 200
             andalso (case res1 of RdfSparql.SelectResult {rows = [r], ...} =>
                        List.exists (fn (k, v) => k = "n" andalso RdfTerm.lexicalForm v = "Alice") r | _ => false));
      check ("SPARQL Protocol POST /sparql update mutates dataset",
             #status resp2 = 204
             andalso RdfGraph.size (RdfGraph.defaultGraph (!dsRef)) = 2);
      check ("Graph Store Protocol PUT/GET/DELETE roundtrips named graph with MIME negotiation",
             #status respPut = 204 andalso #status respGet = 200
             andalso String.isSubstring "<http://ex/x>" gBody
             andalso #status respDel = 204 andalso #status respMissing = 404)
    end

  fun testAllowlistedDocumentLoader () =
    let
      val cli = HttpClient.new (HttpClient.defaultConfig ())
      val loader = RdfHttp.httpDocumentLoader {client = cli, allowedHosts = ["allowed.example"], maxBytes = 65536}
      val blocked = loader "http://127.0.0.1/secret.jsonld"
      val () = HttpClient.close cli
    in
      check ("httpDocumentLoader blocks non-allowlisted hosts (SSRF defense)", not (Option.isSome blocked))
    end

  val tests =
    Test.describe "rdf/http/sparql_http"
      [Test.it "sparql-and-gsp-router" testSparqlAndGspRouter,
       Test.it "allowlisted-document-loader" testAllowlistedDocumentLoader]
end

structure RdfHttpMain = Main (struct val name = "rdf/http/sparql_http" val tests = RdfHttpTests.tests end)
val () = RdfHttpMain.main ()
