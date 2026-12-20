(* libraries: test/unit binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net tls quic http *)
(* Unit tests for HttpTypes, HttpCookie, HttpBody (gzip/deflate/br/zstd/form/
   multipart/SSE/auth/preconditions/Range), and Http1 (RFC 9112 + smuggling
   defenses + 1-byte chunk invariance) (docs/plans/lib/http.md, M4-M5). *)
structure HttpCodecsAnd1Tests =
struct
  val check = Expect.that

  fun raisesKind (expected : HttpError.kind) f =
    (ignore (f ()); false)
    handle HttpError.Error {kind, ...} => kind = expected | _ => false

  fun testTypesAndHeaders () =
    let
      val crlfRej = raisesKind HttpError.InvalidHeader (fn () => HttpTypes.headersFromList [("X-Bad", "ok\r\nEvil: 1")])
      val nulRej  = raisesKind HttpError.InvalidHeader (fn () => HttpTypes.headersFromList [("X-Bad", "a\000b")])
      val nameRej = raisesKind HttpError.InvalidHeader (fn () => HttpTypes.headersFromList [("Bad Name", "val")])
      val acc = HttpTypes.parseAccept "deflate;q=0.5, br;q=1.0, gzip;q=0.8, identity;q=0"
      val alt = HttpTypes.parseAltSvc "h3=\":4433\"; ma=86400, h2=\"alt.example.com:8443\"; ma=3600"
      val cc = HttpTypes.parseCacheControl "public, max-age=3600, no-transform"
    in
      check ("Header CRLF/NUL/name injection strictly rejected", crlfRej andalso nulRej andalso nameRej);
      check ("Accept quality sorting",
             case acc of [("br", 1000), ("gzip", 800), ("deflate", 500), ("identity", 0)] => true | _ => false);
      check ("Alt-Svc parsing & formatting",
             length alt = 2 andalso #protocol (hd alt) = "h3" andalso #port (hd alt) = 4433
             andalso HttpTypes.formatAltSvc (hd alt) = "h3=\":4433\"; ma=86400");
      check ("ETag strong/weak comparison & Cache-Control",
             HttpTypes.etagMatches {strong = false, a = "W/\"abc\"", b = "\"abc\""}
             andalso not (HttpTypes.etagMatches {strong = true, a = "W/\"abc\"", b = "\"abc\""})
             andalso length cc = 3)
    end

  fun testCookies () =
    let
      val now = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val jar = HttpCookie.newJar ()
      val () = HttpCookie.store (jar, {
        requestUrl = "https://api.example.com/v1/login",
        now = now,
        setCookieHeaders = [
          "sid=secret123; Domain=example.com; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=3600",
          "hostonly=xyz; Path=/v1",
          "evil=bad; Domain=other.com; Path=/"
        ]
      })
      val httpsMatch = HttpCookie.cookiesForUrl (jar, {url = "https://sub.example.com/app", now = now})
      val httpNoSecure = HttpCookie.cookiesForUrl (jar, {url = "http://sub.example.com/app", now = now})
      val exactHost = HttpCookie.cookiesForUrl (jar, {url = "https://api.example.com/v1/items", now = now})
      val otherHost = HttpCookie.cookiesForUrl (jar, {url = "https://other.com/", now = now})
      val pslJar = HttpCookie.newJar ()
      val () = HttpCookie.store (pslJar, {
        requestUrl = "http://app.example.com./",
        now = now,
        setCookieHeaders = [
          "tld=bad1; Domain=com.; Path=/",
          "tlddot=bad2; Domain=.com.; Path=/",
          "dbl=bad3; Domain=com..; Path=/"
        ]
      })
      val () = HttpCookie.store (pslJar, {
        requestUrl = "http://app.example.co.uk./",
        now = now,
        setCookieHeaders = [
          "sld=bad4; Domain=co.uk.; Path=/",
          "slddot=bad5; Domain=.co.uk.; Path=/"
        ]
      })
      val pslOtherComDot = HttpCookie.cookiesForUrl (pslJar, {url = "http://other.com./", now = now})
      val pslOtherCom = HttpCookie.cookiesForUrl (pslJar, {url = "http://other.com/", now = now})
      val pslReqComDot = HttpCookie.cookiesForUrl (pslJar, {url = "http://app.example.com./", now = now})
      val pslOtherCoUkDot = HttpCookie.cookiesForUrl (pslJar, {url = "http://other.co.uk./", now = now})
      val pslReqCoUkDot = HttpCookie.cookiesForUrl (pslJar, {url = "http://app.example.co.uk./", now = now})
    in
      check ("Cookie jar enforces Domain, Path, Secure, host-only, and rejects foreign domains",
             httpsMatch = [("sid", "secret123")]
             andalso null httpNoSecure
             andalso length exactHost = 2
             andalso null otherHost);
      check ("Cookie jar rejects trailing-dot public suffix domains (com., co.uk.)",
             null pslOtherComDot
             andalso null pslOtherCom
             andalso null pslReqComDot
             andalso null pslOtherCoUkDot
             andalso null pslReqCoUkDot)
    end

  fun testBodyEncodingsMultipartSse () =
    let
      val sample = Byte.stringToBytes (String.concat (List.tabulate (80, fn i => "HTTP/3 gzip deflate brotli zstd payload " ^ Int.toString i ^ "\n")))
      val encs = [HttpBody.Identity, HttpBody.Gzip, HttpBody.Deflate, HttpBody.Br, HttpBody.Zstd]
      val allRt = List.all (fn e =>
        let
          val comp = HttpBody.compressBytes (e, sample)
          val dec = HttpBody.decompressBytes {encoding = e, maxBytes = 65536} comp
        in dec = sample end) encs
      val bombBlocked =
        let val comp = HttpBody.compressBytes (HttpBody.Br, sample)
        in raisesKind HttpError.LimitExceeded (fn () => HttpBody.decompressBytes {encoding = HttpBody.Br, maxBytes = 64} comp) end

      (* Multipart roundtrip *)
      val parts : HttpBody.multipart_part list = [
        {name = "field1", filename = NONE, contentType = NONE, headers = HttpTypes.emptyHeaders, data = Byte.stringToBytes "hello"},
        {name = "upload", filename = SOME "a.txt", contentType = SOME "text/plain", headers = HttpTypes.emptyHeaders, data = Byte.stringToBytes "file-bytes\r\nline2"}
      ]
      val mpBytes = HttpBody.encodeMultipart {boundary = "RuneBoundary123", parts = parts}
      val mpParsed = HttpBody.parseMultipart {boundary = "RuneBoundary123", body = mpBytes, maxParts = 10}

      (* SSE 1-byte chunked incremental parsing *)
      val sseWire = HttpBody.formatSseEvent {eventType = SOME "update", data = "line1\nline2", id = SOME "42", retryMs = SOME 2500}
                    ^ ":comment line\n"
                    ^ HttpBody.formatSseEvent {eventType = NONE, data = "second", id = NONE, retryMs = NONE}
      val sseR = HttpBody.newSseReader ()
      val sseOut = ref ([] : HttpBody.sse_event list)
      val () = CharVector.app (fn c =>
        sseOut := !sseOut @ HttpBody.feedSse (sseR, String.str c)) sseWire

      (* Auth + Preconditions + Range *)
      val authHdr = HttpBody.basicAuthHeader {user = "alice", password = "s3cr3t:pw"}
      val authDec = HttpBody.parseBasicAuth authHdr
      val pre304 = HttpBody.checkPreconditions {
        method = HttpTypes.Get,
        headers = HttpTypes.headersFromList [("If-None-Match", "\"v1\", \"v2\"")],
        etag = SOME "\"v2\"",
        lastModified = NONE
      }
      val rng = HttpBody.applyByteRange {rangeHeader = "bytes=10-29", totalLength = IntInf.fromInt 100}
      val rngSuf = HttpBody.applyByteRange {rangeHeader = "bytes=-15", totalLength = IntInf.fromInt 100}
    in
      check ("All 5 content encodings (identity, gzip, deflate, br, zstd) roundtrip + bomb cap",
             allRt andalso bombBlocked);
      check ("Multipart/form-data encode/decode roundtrip",
             length mpParsed = 2 andalso #name (hd mpParsed) = "field1"
             andalso #filename (List.nth (mpParsed, 1)) = SOME "a.txt"
             andalso #data (List.nth (mpParsed, 1)) = Byte.stringToBytes "file-bytes\r\nline2");
      check ("SSE 1-byte incremental parsing",
             length (!sseOut) = 2
             andalso #eventType (hd (!sseOut)) = SOME "update"
             andalso #data (hd (!sseOut)) = "line1\nline2"
             andalso #id (hd (!sseOut)) = SOME "42"
             andalso #data (List.nth (!sseOut, 1)) = "second");
      check ("Basic auth + RFC 9110 preconditions + Range slicing",
             authDec = SOME {user = "alice", password = "s3cr3t:pw"}
             andalso pre304 = HttpBody.NotModified304
             andalso rng = SOME (IntInf.fromInt 10, IntInf.fromInt 29)
             andalso rngSuf = SOME (IntInf.fromInt 85, IntInf.fromInt 99))
    end

  fun testHttp1SmugglingAndFragmentation () =
    let
      (* 1-byte chunk invariance on pipelined chunked request with trailers *)
      val reqWire = Byte.stringToBytes (
        "POST /upload HTTP/1.1\r\nHost: example.com\r\nTransfer-Encoding: chunked\r\n\r\n"
        ^ "5\r\nHello\r\n6;ext=1\r\n World\r\n0\r\nX-Checksum: ok\r\n\r\n"
        ^ "GET /next HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n"
      )
      val p = Http1.newRequestParser HttpLimits.defaults
      val evs = ref ([] : Http1.request_head Http1.event list)
      val () = Word8Vector.appi (fn (i, _) =>
        evs := !evs @ Http1.feedRequest (p, Word8VectorSlice.slice (reqWire, i, SOME 1))) reqWire
      val heads = List.mapPartial (fn Http1.Head h => SOME h | _ => NONE) (!evs)
      val chunks = Word8Vector.concat (List.mapPartial (fn Http1.BodyChunk c => SOME c | _ => NONE) (!evs))
      val trs = List.mapPartial (fn Http1.Trailers t => SOME t | _ => NONE) (!evs)
      val dones = length (List.filter (fn Http1.MessageDone => true | _ => false) (!evs))

      fun isSmuggled raw =
        raisesKind HttpError.RequestSmuggling (fn () =>
          Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults, Word8VectorSlice.full (Byte.stringToBytes raw)))
      val clTe = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"
      val dupCl = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\nContent-Length: 6\r\n\r\nhello"
      val obsFold = isSmuggled "GET / HTTP/1.1\r\nHost: a\r\nX-A: 1\r\n continued\r\n\r\n"
      val bareLf = isSmuggled "GET / HTTP/1.1\nHost: a\n\n"
      val bareCr = isSmuggled "GET / HTTP/1.1\rHost: a\r\n\r\n"
      val spColon = isSmuggled "GET / HTTP/1.1\r\nHost : a\r\n\r\n"
      (* B1: HTTP CONNECT target/auth CRLF/NUL & Http1.serializeRequestHead target CRLF rejection *)
      val crlfTargetRej = raisesKind HttpError.InvalidHeader (fn () =>
        Http1.serializeRequestHead {
          version = HttpTypes.Http11,
          method = HttpTypes.Get,
          scheme = "http",
          authority = "example.com",
          target = "/ok\r\nX-Injected: 1",
          headers = HttpTypes.emptyHeaders,
          body = HttpTypes.Empty,
          trailers = ref NONE,
          remoteAddr = NONE,
          tlsInfo = NONE
        })
      val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses listener)))
      val cfgBadAuth = let val d = HttpClient.defaultConfig () in {
        tls = #tls d, quicVersion = #quicVersion d,
        resolver = NetResolver.static [("127.0.0.1", [IpAddr.loopbackV4])],
        protocolPolicy = HttpClient.Http1Only, enableAltSvc = false,
        cookieJar = NONE,
        proxy = HttpClient.HttpProxy {host = "127.0.0.1", port = port, auth = SOME "Basic bad\r\nEvil: 1"},
        followRedirects = false, maxRedirects = 0, autoDecompress = false,
        defaultHeaders = HttpTypes.emptyHeaders,
        connectTimeout = #connectTimeout d, requestTimeout = #requestTimeout d,
        limits = #limits d, clock = #clock d
      } end
      val cliBadAuth = HttpClient.new cfgBadAuth
      val connectCrlfRej =
        raisesKind HttpError.InvalidHeader (fn () =>
          HttpClient.get (cliBadAuth, "https://example.com/secret"))
      val cfgSpaceAuth = let val d = HttpClient.defaultConfig () in {
        tls = #tls d, quicVersion = #quicVersion d,
        resolver = NetResolver.static [("127.0.0.1", [IpAddr.loopbackV4])],
        protocolPolicy = HttpClient.Http1Only, enableAltSvc = false,
        cookieJar = NONE,
        proxy = HttpClient.HttpProxy {host = "127.0.0.1", port = port, auth = NONE},
        followRedirects = false, maxRedirects = 0, autoDecompress = false,
        defaultHeaders = HttpTypes.emptyHeaders,
        connectTimeout = #connectTimeout d, requestTimeout = #requestTimeout d,
        limits = #limits d, clock = #clock d
      } end
      val cliSpaceAuth = HttpClient.new cfgSpaceAuth
      val connectSpaceRej =
        raisesKind HttpError.InvalidHeader (fn () =>
          HttpClient.send (cliSpaceAuth, {
            version = HttpTypes.Http11,
            method = HttpTypes.Get,
            scheme = "https",
            authority = "evil.test HTTP/1.1:443",
            target = "/",
            headers = HttpTypes.emptyHeaders,
            body = HttpTypes.Empty,
            trailers = ref NONE,
            remoteAddr = NONE,
            tlsInfo = NONE
          }))
      val () = NetConn.closeListener listener
    in
      check ("HTTP/1.1 1-byte chunk invariance across pipelined chunked+trailers and keep-alive",
             length heads = 2 andalso dones = 2
             andalso Byte.bytesToString chunks = "Hello World"
             andalso length trs = 1 andalso HttpTypes.getHeader (hd trs, "x-checksum") = SOME "ok");
      check ("HTTP/1.1 strict smuggling defenses (CL+TE, dup CL, obs-fold, bare LF, bare CR, space before ':')",
             clTe andalso dupCl andalso obsFold andalso bareLf andalso bareCr andalso spColon);
      check ("B1: Http1.serializeRequestHead & HttpClient CONNECT reject CRLF and whitespace/CTL injection",
             crlfTargetRej andalso connectCrlfRej andalso connectSpaceRej)
    end

  val tests =
    Test.describe "http/codecs_and_http1"
      [Test.it "types-and-headers" testTypesAndHeaders,
       Test.it "cookies" testCookies,
       Test.it "body-encodings-multipart-sse" testBodyEncodingsMultipartSse,
       Test.it "http1-smuggling-and-1byte-invariance" testHttp1SmugglingAndFragmentation]
end

structure HttpCodecsAnd1Main = Main (struct val name = "http/codecs_and_http1" val tests = HttpCodecsAnd1Tests.tests end)
val () = HttpCodecsAnd1Main.main ()
