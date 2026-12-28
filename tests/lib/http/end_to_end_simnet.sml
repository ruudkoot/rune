(* libraries: test/unit binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net net/sim tls quic http *)
(* End-to-end SimNet tests for HttpClient, HttpServer (HTTP/1.1, h2c, HTTPS h2,
   HTTP/3 QUIC, dual-stack listenAll + Alt-Svc upgrade), HttpRouter +
   middlewares + jailed staticDir, and cross-origin redirect credential
   stripping (docs/plans/lib/http.md, M8-M10). *)
structure HttpEndToEndSimNetTests =
struct
  val check = Expect.that

  fun makePki () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "http-simnet-pki")
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val root = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune HTTP Test CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=app.rune.test",
        dnsNames = ["app.rune.test", "other.rune.test"],
        ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = root, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cTls = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [root]})
      val sTls = TlsConfig.server {identity = {chain = [sc], privateKey = sk}}
    in (cTls, sTls, tNow) end

  fun testDualStackH1H2H3AndAltSvc () =
    let
      val (cTls, sTls, tNow) = makePki ()
      val w = SimNet.world {
        seed = 0w4242,
        latency = (Time.fromMilliseconds (IntInf.fromInt 5), Time.fromMilliseconds (IntInf.fromInt 10)),
        loss = 0.0, reorder = 0.0, mtu = 1400
      }
      val cliIp = Option.valOf (IpAddr.fromString "10.1.0.1")
      val appIp = Option.valOf (IpAddr.fromString "10.1.0.2")
      val othIp = Option.valOf (IpAddr.fromString "10.1.0.3")
      val cliHost = SimNet.host (w, {name = "client.test", addresses = [cliIp]})
      val appHost = SimNet.host (w, {name = "app.rune.test", addresses = [appIp]})
      val othHost = SimNet.host (w, {name = "other.rune.test", addresses = [othIp]})
      val lp = SimNet.loop w
      val res = SimNet.resolver w

      (* Build unified HttpRouter with params, compression, security headers, and redirect *)
      val r0 = HttpRouter.empty
      val r1 = HttpRouter.get ("/users/:id", fn ctx =>
        let
          val id = Option.getOpt (HttpRouter.param (ctx, "id"), "none")
          val ver = HttpTypes.versionToString (#version (#req ctx))
          val big = String.concat (List.tabulate (10, fn _ => "user=" ^ id ^ ";ver=" ^ ver ^ ";"))
        in HttpTypes.textResponse (HttpTypes.statusOk, big) end) r0
      val r2 = HttpRouter.get ("/redir-cross", fn _ =>
        HttpTypes.makeResponse {
          status = HttpTypes.statusFound,
          headers = HttpTypes.headersFromList [("Location", "http://other.rune.test:8081/check-auth")],
          body = HttpTypes.Empty
        }) r1
      val r3 = HttpRouter.use (HttpRouter.securityHeaders ()) (HttpRouter.use (HttpRouter.compress ()) r2)
      val appHandler = HttpRouter.toHandler r3

      val othSawAuth = ref true
      val othSawHost = ref ""
      val othHandler : HttpServer.handler = fn req =>
        (othSawAuth := (HttpTypes.hasHeader (#headers req, "authorization") orelse HttpTypes.hasHeader (#headers req, "cookie"));
         othSawHost := Option.getOpt (HttpTypes.getHeader (#headers req, "host"), "");
         HttpTypes.textResponse (HttpTypes.statusOk, "arrived-at-other"))

      val sCfg0 = HttpServer.defaultConfig ()
      val sCfg : HttpServer.server_config = {
        tls = SOME sTls, enableHttp1 = true, enableHttp2 = true, enableHttp3 = true,
        advertiseAltSvc = true, autoCompress = false, requireQuicRetry = false,
        limits = #limits sCfg0, clock = fn () => tNow
      }

      (* Start dual-stack HTTPS (h1+h2) + HTTP/3 (QUIC) on app.rune.test:8443 AND plain HTTP on other.rune.test:8081 *)
      val appSrv = NetDriver.using (SimNet.driver (w, appHost), fn () =>
        HttpServer.listenAll (lp, {addr = SockAddr.ip (appIp, 8443), config = sCfg, handler = appHandler}))
      val othSrv = NetDriver.using (SimNet.driver (w, othHost), fn () =>
        HttpServer.listenHttp (lp, {addr = SockAddr.ip (othIp, 8081), config = sCfg0, handler = othHandler}))

      val (v1Ok, v2Ok, altUpgradedH3, redirStripped) =
        NetDriver.using (SimNet.driver (w, cliHost), fn () =>
          let
            fun mkClient pol =
              let val c0 = HttpClient.defaultConfig ()
              in
                HttpClient.new {
                  tls = SOME cTls, quicVersion = TlsQuic.quicVersion1, resolver = res,
                  protocolPolicy = pol, enableAltSvc = true, cookieJar = NONE,
                  proxy = HttpClient.NoProxy, followRedirects = true, maxRedirects = 5,
                  autoDecompress = true, defaultHeaders = #defaultHeaders c0,
                  connectTimeout = Time.fromSeconds (IntInf.fromInt 10),
                  requestTimeout = Time.fromSeconds (IntInf.fromInt 10),
                  limits = #limits c0, clock = fn () => tNow
                }
              end
            (* 1. Force HTTP/1.1 over HTTPS (with auto Brotli/Gzip decompression!) *)
            val cli1 = mkClient HttpClient.Http1Only
            val r1 = HttpClient.get (cli1, "https://app.rune.test:8443/users/42")
            val b1 = HttpTypes.readBodyText {maxBytes = 65536} (#body r1)
            val ok1 = #status r1 = 200 andalso #version r1 = HttpTypes.Http11
                      andalso String.isPrefix "user=42;ver=HTTP/1.1;" b1
                      andalso HttpTypes.getHeader (#headers r1, "x-content-type-options") = SOME "nosniff"
                      andalso isSome (HttpTypes.getHeader (#headers r1, "alt-svc"))

            (* 2. Auto client: 1st request negotiates HTTP/2 via ALPN & learns Alt-Svc h3=":8443";
                  2nd request on SAME client AUTOMATICALLY upgrades to HTTP/3 over QUIC!! *)
            val cliAuto = mkClient HttpClient.Auto
            val r2 = HttpClient.get (cliAuto, "https://app.rune.test:8443/users/7")
            val b2 = HttpTypes.readBodyText {maxBytes = 65536} (#body r2)
            val ok2 = #status r2 = 200 andalso #version r2 = HttpTypes.Http2
                      andalso String.isPrefix "user=7;ver=HTTP/2;" b2

            val r3 = HttpClient.get (cliAuto, "https://app.rune.test:8443/users/99")
            val b3 = HttpTypes.readBodyText {maxBytes = 65536} (#body r3)
            val ok3 = #status r3 = 200 andalso #version r3 = HttpTypes.Http3
                      andalso String.isPrefix "user=99;ver=HTTP/3;" b3

            (* 3. Cross-origin redirect must strip Authorization, Cookie, explicit Host, AND defaultHeaders credentials! *)
            val c0d = HttpClient.defaultConfig ()
            val cliCredDefault = HttpClient.new {
              tls = SOME cTls, quicVersion = TlsQuic.quicVersion1, resolver = res,
              protocolPolicy = HttpClient.Http1Only, enableAltSvc = false, cookieJar = NONE,
              proxy = HttpClient.NoProxy, followRedirects = true, maxRedirects = 5,
              autoDecompress = true,
              defaultHeaders = HttpTypes.headersFromList [("User-Agent", "rune-http/1.0"), ("Authorization", "Bearer default-secret")],
              connectTimeout = Time.fromSeconds (IntInf.fromInt 10),
              requestTimeout = Time.fromSeconds (IntInf.fromInt 10),
              limits = #limits c0d, clock = fn () => tNow
            }
            val redirReq = HttpTypes.makeRequest {
              method = HttpTypes.Get, url = "https://app.rune.test:8443/redir-cross",
              headers = HttpTypes.headersFromList [("Host", "app.rune.test:8443"), ("Authorization", "Bearer top-secret"), ("Cookie", "sid=1")],
              body = HttpTypes.Empty
            }
            val rRedir = HttpClient.send (cliCredDefault, redirReq)
            val bRedir = HttpTypes.readBodyText {maxBytes = 4096} (#body rRedir)
            val okRedir = #status rRedir = 200 andalso bRedir = "arrived-at-other"
                          andalso not (!othSawAuth)
                          andalso !othSawHost = "other.rune.test:8081"
          in (ok1, ok2, ok3, okRedir) end)

      val () = NetDriver.using (SimNet.driver (w, appHost), fn () => HttpServer.shutdown appSrv)
      val () = NetDriver.using (SimNet.driver (w, othHost), fn () => HttpServer.shutdown othSrv)
    in
      check ("Dual-stack server HTTP/1.1 + TLS + compression + security headers + Alt-Svc", v1Ok);
      check ("Dual-stack server HTTP/2 ALPN negotiation + unified router", v2Ok);
      check ("Automatic RFC 7838 Alt-Svc upgrade to HTTP/3 over QUIC on second request", altUpgradedH3);
      check ("Cross-origin redirect strips Authorization and Cookie headers", redirStripped)
    end

  fun testStaticDirAndRouterMiddlewares () =
    let
      val dir = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove dir handle _ => ())
      val () = OS.FileSys.mkDir dir
      val fPath = OS.Path.concat (dir, "hello.txt")
      val out = BinIO.openOut fPath
      val () = BinIO.output (out, Byte.stringToBytes "0123456789abcdefghij")
      val () = BinIO.closeOut out

      val r =
        HttpRouter.use (HttpRouter.basicAuth {realm = "test\"quote\r\nEvil: 1", verify = fn {user, password} => user = "u" andalso password = "p"})
          (HttpRouter.head ("/items", fn _ => HttpTypes.makeResponse {status = 200, headers = HttpTypes.headersFromList [("X-Head", "explicit")], body = HttpTypes.Empty})
            (HttpRouter.get ("/items", fn _ => HttpTypes.textResponse (200, "get-items"))
              (HttpRouter.get ("/files/*path", HttpRouter.staticDir {root = dir, indexFile = NONE}) HttpRouter.empty)))
      val h = HttpRouter.toHandler r

      val reqNoAuth = HttpTypes.makeRequest {method = HttpTypes.Get, url = "http://x/files/hello.txt", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}
      val authHdr = HttpTypes.headersFromList [("Authorization", HttpBody.basicAuthHeader {user = "u", password = "p"})]
      val reqHeadItems = HttpTypes.makeRequest {method = HttpTypes.Head, url = "http://x/items", headers = authHdr, body = HttpTypes.Empty}
      val respHeadItems = h reqHeadItems
      val reqTrav = HttpTypes.makeRequest {method = HttpTypes.Get, url = "http://x/files/../etc/passwd", headers = authHdr, body = HttpTypes.Empty}
      val reqOk = HttpTypes.makeRequest {method = HttpTypes.Get, url = "http://x/files/hello.txt", headers = authHdr, body = HttpTypes.Empty}
      val respOk = h reqOk
      val etag = Option.valOf (HttpTypes.getHeader (#headers respOk, "etag"))
      val req304 = HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://x/files/hello.txt",
        headers = HttpTypes.addHeader (authHdr, "If-None-Match", etag), body = HttpTypes.Empty
      }
      val req206 = HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://x/files/hello.txt",
        headers = HttpTypes.addHeader (authHdr, "Range", "bytes=5-9"), body = HttpTypes.Empty
      }
      val resp206 = h req206
      val respNoAuth = h reqNoAuth
      val rNoAuthSt = #status respNoAuth
      val realmEscaped = HttpTypes.getHeader (#headers respNoAuth, "www-authenticate") = SOME "Basic realm=\"test\\\"quoteEvil: 1\""
      val rTravSt = #status (h reqTrav)
      val r304St = #status (h req304)
      val b206 = HttpTypes.readBodyText {maxBytes = 100} (#body resp206)
      val () = (OS.FileSys.remove fPath handle _ => (); OS.FileSys.rmDir dir handle _ => ())
    in
      check ("Basic auth blocks unauthenticated requests (401) & escapes realm quotes/CRLF + explicit HEAD route priority",
             rNoAuthSt = 401 andalso realmEscaped
             andalso HttpTypes.getHeader (#headers respHeadItems, "x-head") = SOME "explicit");
      check ("Static file server strictly blocks path traversal (403)", rTravSt = 403);
      check ("Static file server serves 200, 304 Not Modified on ETag, and 206 Partial Content on Range",
             #status respOk = 200
             andalso r304St = 304
             andalso #status resp206 = 206
             andalso b206 = "56789")
    end

  val tests =
    Test.describe "http/end_to_end_simnet"
      [Test.it "dual-stack-h1-h2-h3-altsvc-and-redirect-security" testDualStackH1H2H3AndAltSvc,
       Test.it "static-dir-jail-etag-range-and-auth" testStaticDirAndRouterMiddlewares]
end

structure HttpEndToEndSimNetMain = Main (struct val name = "http/end_to_end_simnet" val tests = HttpEndToEndSimNetTests.tests end)
val () = HttpEndToEndSimNetMain.main ()
