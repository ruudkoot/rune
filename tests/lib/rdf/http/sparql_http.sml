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
      val blockedIp = loader "http://127.0.0.1/secret.jsonld"
      val blockedUserinfo1 = loader "http://allowed.example@127.0.0.1/secret.jsonld"
      val blockedUserinfo2 = loader "http://user:pass@allowed.example/secret.jsonld"
      val blockedTrailDot = loader "http://allowed.example./ctx.jsonld"
      val blockedPctHost = loader "http://%61llowed.example/ctx.jsonld"
      val blockedFile = loader "file:///etc/passwd"
      val zeroLoader = RdfHttp.httpDocumentLoader {client = cli, allowedHosts = ["allowed.example"], maxBytes = 0}
      val blockedZero = zeroLoader "http://allowed.example/ctx.jsonld"

      (* Client endpoint & GSP graph IRI validation *)
      val badEndpointRejected =
        (ignore (RdfHttp.queryRemote (cli, {endpoint = "file:///etc/passwd", query = "ASK {}", accept = NONE})); false)
        handle RdfError.Error {kind = RdfError.IriError, ...} => true
             | _ => false
      val userinfoEndpointRejected =
        (ignore (RdfHttp.queryRemote (cli, {endpoint = "http://user:pass@localhost/sparql", query = "ASK {}", accept = NONE})); false)
        handle RdfError.Error {kind = RdfError.IriError, ...} => true
             | _ => false
      val badGspGraphRejected =
        (ignore (RdfHttp.graphStoreGet (cli, {endpoint = "http://localhost/graph-store", graphIri = SOME "not a valid iri", format = RdfFormat.Turtle})); false)
        handle RdfError.Error {kind = RdfError.IriError, ...} => true
             | _ => false
      val () = HttpClient.close cli
    in
      check ("httpDocumentLoader blocks non-allowlisted hosts, userinfo, trailing dot, pct-host, non-http, and zero cap",
             not (Option.isSome blockedIp)
             andalso not (Option.isSome blockedUserinfo1)
             andalso not (Option.isSome blockedUserinfo2)
             andalso not (Option.isSome blockedTrailDot)
             andalso not (Option.isSome blockedPctHost)
             andalso not (Option.isSome blockedFile)
             andalso not (Option.isSome blockedZero));
      check ("RdfHttp client rejects non-HTTP(S) endpoints, userinfo URLs, and invalid GSP graph IRIs",
             badEndpointRejected andalso userinfoEndpointRejected andalso badGspGraphRejected)
    end

  fun testProtocolSecurityAndNegotiation () =
    let
      val dsRef = ref (RdfTurtle.parseTriG RdfTurtle.defaultParseOptions
        "PREFIX ex: <http://example.org/> ex:alice ex:name \"Alice\" . _:b0 ex:tag \"existing\" .")
      val baseLim = RdfLimits.defaults
      val tightLim : RdfLimits.limits = {
        maxTriples = #maxTriples baseLim,
        maxInputBytes = 256,
        maxNestingDepth = #maxNestingDepth baseLim,
        maxLiteralBytes = #maxLiteralBytes baseLim,
        maxIriBytes = #maxIriBytes baseLim,
        maxBlankNodes = #maxBlankNodes baseLim,
        maxCanonWork = #maxCanonWork baseLim,
        maxJsonLdContextDepth = #maxJsonLdContextDepth baseLim,
        maxReasonIterations = #maxReasonIterations baseLim,
        maxInferredTriples = #maxInferredTriples baseLim,
        maxSparqlSteps = #maxSparqlSteps baseLim,
        maxSparqlResultRows = #maxSparqlResultRows baseLim,
        maxShaclDepth = #maxShaclDepth baseLim
      }
      val handlerRw = HttpRouter.toHandler (RdfHttp.sparqlRouter {dataset = dsRef, allowUpdate = true, limits = tightLim})
      val handlerRo = HttpRouter.toHandler (RdfHttp.sparqlRouter {dataset = dsRef, allowUpdate = false, limits = tightLim})

      (* 1. GET must never execute SPARQL UPDATE *)
      val rGetUpd = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get,
        url = "http://localhost/sparql?update=" ^ Uri.encodeForUri "DROP ALL",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      (* 2. Duplicate query param rejected *)
      val rDupQ = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get,
        url = "http://localhost/sparql?query=ASK%20%7B%7D&query=ASK%20%7B%7D",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      (* 3. POST /sparql with text/plain or missing Content-Type rejected with 415 (CSRF defense) *)
      val rPostPlain = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "text/plain")],
        body = HttpTypes.textBody "ASK {}"
      })
      val rPostNoCt = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.emptyHeaders,
        body = HttpTypes.textBody "ASK {}"
      })
      (* 4. POST /sparql with application/sparql-query succeeds *)
      val rPostQuery = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "application/sparql-query; charset=utf-8")],
        body = HttpTypes.textBody "ASK { <http://example.org/alice> <http://example.org/name> \"Alice\" }"
      })
      (* 5. Form POST with both query and update rejected with 400 *)
      val rFormBoth = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "application/x-www-form-urlencoded")],
        body = HttpTypes.textBody "query=ASK+%7B%7D&update=DROP+ALL"
      })
      (* 6. Read-only router blocks SPARQL UPDATE & GSP writes with 403 *)
      val rRoUpd = handlerRo (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "application/sparql-update")],
        body = HttpTypes.textBody "DROP ALL"
      })
      val rRoGsp = handlerRo (HttpTypes.makeRequest {
        method = HttpTypes.Delete, url = "http://localhost/graph-store?default",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      (* 7. Oversized POST body returns 413 Payload Too Large *)
      val bigBody = CharVector.tabulate (512, fn _ => #" ")
      val rTooBig = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/sparql",
        headers = HttpTypes.headersFromList [("Content-Type", "application/sparql-query")],
        body = HttpTypes.textBody bigBody
      })
      (* 8. Accept negotiation: */* -> JSON, q-values respected, q=0 respected, unacceptable -> 406 *)
      val qUrl = "http://localhost/sparql?query=" ^ Uri.encodeForUri "SELECT ?n WHERE { <http://example.org/alice> <http://example.org/name> ?n }"
      fun ctOf r = Option.getOpt (HttpTypes.getHeader (#headers r, "content-type"), "")
      val rAccWild = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = qUrl,
        headers = HttpTypes.headersFromList [("Accept", "*/*")], body = HttpTypes.Empty
      })
      val rAccQ = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = qUrl,
        headers = HttpTypes.headersFromList [("Accept", "application/sparql-results+json;q=1.0, application/sparql-results+xml;q=0.5")],
        body = HttpTypes.Empty
      })
      val rAccQ0 = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = qUrl,
        headers = HttpTypes.headersFromList [("Accept", "application/sparql-results+xml;q=0, */*;q=0.5")],
        body = HttpTypes.Empty
      })
      val rAccXml = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = qUrl,
        headers = HttpTypes.headersFromList [("Accept", "application/sparql-results+xml")],
        body = HttpTypes.Empty
      })
      val rAcc406 = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = qUrl,
        headers = HttpTypes.headersFromList [("Accept", "image/png")],
        body = HttpTypes.Empty
      })
      (* 9. GSP parameter validation, Content-Type enforcement, blank-node-safe POST merge, DELETE 404 *)
      val rGspBoth = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://localhost/graph-store?default&graph=http%3A%2F%2Fex%2Fg",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      val rGspBadIri = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://localhost/graph-store?graph=not-an-iri",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      val rGspDefVal = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://localhost/graph-store?default=1",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      val rGspBadCt = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Put, url = "http://localhost/graph-store?default",
        headers = HttpTypes.headersFromList [("Content-Type", "text/plain")],
        body = HttpTypes.textBody "<http://ex/a> <http://ex/p> \"x\" ."
      })
      val rGspDelMissing = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Delete, url = "http://localhost/graph-store?graph=" ^ Uri.encodeForUri "http://example.org/does-not-exist",
        headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty
      })
      (* POST merge with colliding _:b0 blank node must keep both blank nodes distinct! *)
      val rGspPostBnode = handlerRw (HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "http://localhost/graph-store?default",
        headers = HttpTypes.headersFromList [("Content-Type", "text/turtle")],
        body = HttpTypes.textBody "_:b0 <http://example.org/tag> \"incoming\" ."
      })
      val bnodeCountAfterMerge = length (RdfGraph.blankNodes (RdfGraph.defaultGraph (!dsRef)))
    in
      check ("GET /sparql?update=... rejected with 405 and Allow: POST; duplicate query rejected with 400",
             #status rGetUpd = 405
             andalso HttpTypes.getHeader (#headers rGetUpd, "allow") = SOME "POST"
             andalso #status rDupQ = 400);
      check ("POST /sparql enforces SPARQL Content-Type (415 on text/plain or missing), allows application/sparql-query, rejects query+update",
             #status rPostPlain = 415 andalso #status rPostNoCt = 415
             andalso #status rPostQuery = 200 andalso #status rFormBoth = 400);
      check ("allowUpdate=false enforces 403 and body > maxInputBytes returns 413",
             #status rRoUpd = 403 andalso #status rRoGsp = 403 andalso #status rTooBig = 413);
      check ("Accept negotiation respects */*, q-weights, q=0, XML, and returns 406 on unacceptable",
             String.isPrefix "application/sparql-results+json" (ctOf rAccWild)
             andalso String.isPrefix "application/sparql-results+json" (ctOf rAccQ)
             andalso String.isPrefix "application/sparql-results+json" (ctOf rAccQ0)
             andalso String.isPrefix "application/sparql-results+xml" (ctOf rAccXml)
             andalso #status rAcc406 = 406);
      check ("GSP validates ?default/?graph params, enforces Content-Type 415, returns 404 on missing DELETE, and merges blank nodes apart",
             #status rGspBoth = 400 andalso #status rGspBadIri = 400 andalso #status rGspDefVal = 400
             andalso #status rGspBadCt = 415 andalso #status rGspDelMissing = 404
             andalso #status rGspPostBnode = 204 andalso bnodeCountAfterMerge = 2)
    end

  val tests =
    Test.describe "rdf/http/sparql_http"
      [Test.it "sparql-and-gsp-router" testSparqlAndGspRouter,
       Test.it "allowlisted-document-loader" testAllowlistedDocumentLoader,
       Test.it "protocol-security-and-negotiation" testProtocolSecurityAndNegotiation]
end

structure RdfHttpMain = Main (struct val name = "rdf/http/sparql_http" val tests = RdfHttpTests.tests end)
val () = RdfHttpMain.main ()
