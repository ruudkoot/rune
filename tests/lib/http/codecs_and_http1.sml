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
      val accBadQ = HttpTypes.parseAccept "gzip;q=0.5abc, br;q=foo, deflate;q=0.9"
      val alt = HttpTypes.parseAltSvc "h3=\":4433\"; ma=86400, h2=\"alt.example.com:8443\"; ma=3600"
      val altHugeMa = HttpTypes.parseAltSvc "h3=\":443\"; ma=99999999999999999999999999"
      val altBadMa = HttpTypes.parseAltSvc "h3=\":443\"; ma=-10"
      val altFmtRej = raisesKind HttpError.InvalidHeader (fn () =>
        HttpTypes.formatAltSvc {protocol = "h3\r\nX: 1", host = NONE, port = 443, maxAgeSec = 60})
      val rangeBad =
        not (isSome (HttpTypes.parseByteRange "bytes=0-10abc"))
        andalso not (isSome (HttpTypes.parseByteRange "bytes=+0-5"))
        andalso not (isSome (HttpTypes.parseByteRange "bytes=-+5"))
      val customMethodRej = raisesKind HttpError.InvalidHeader (fn () =>
        HttpTypes.makeRequest {
          method = HttpTypes.CustomMethod "GET /evil HTTP/1.1\r\n",
          url = "http://example.com/",
          headers = HttpTypes.emptyHeaders,
          body = HttpTypes.Empty
        })
      val cc = HttpTypes.parseCacheControl "public, max-age=3600, no-transform"
    in
      check ("Header CRLF/NUL/name injection strictly rejected", crlfRej andalso nulRej andalso nameRej);
      check ("Accept quality sorting & malformed qvalue rejection",
             (case acc of [("br", 1000), ("gzip", 800), ("deflate", 500), ("identity", 0)] => true | _ => false)
             andalso (case accBadQ of [("deflate", 900), ("gzip", 0), ("br", 0)] => true | _ => false));
      check ("Alt-Svc parsing, overflow safety, & injection rejection",
             length alt = 2 andalso #protocol (hd alt) = "h3" andalso #port (hd alt) = 4433
             andalso HttpTypes.formatAltSvc (hd alt) = "h3=\":4433\"; ma=86400"
             andalso null altHugeMa andalso null altBadMa andalso altFmtRej);
      check ("Range strict parsing & CustomMethod injection rejection",
             rangeBad andalso customMethodRej);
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

      (* RFC 6265bis: Domain suffix boundary, Path prefix boundary, __Host-/__Secure-, Leave Secure Alone, injection *)
      val evilSuffix = HttpCookie.cookiesForUrl (jar, {url = "https://evil-example.com/", now = now})
      val pathPrefixJar = HttpCookie.newJar ()
      val () = HttpCookie.store (pathPrefixJar, {
        requestUrl = "https://site.example.com/app/dashboard",
        now = now,
        setCookieHeaders = ["p1=short; Path=/", "p2=app; Path=/app"]
      })
      val pathApp = HttpCookie.cookiesForUrl (pathPrefixJar, {url = "https://site.example.com/app/page", now = now})
      val pathApplication = HttpCookie.cookiesForUrl (pathPrefixJar, {url = "https://site.example.com/application", now = now})

      val secJar = HttpCookie.newJar ()
      val () = HttpCookie.store (secJar, {
        requestUrl = "http://site.example.com/",
        now = now,
        setCookieHeaders = [
          "__Secure-bad1=1; Secure",
          "__Host-bad2=1; Path=/; Secure",
          "plainsec=1; Secure"
        ]
      })
      val () = HttpCookie.store (secJar, {
        requestUrl = "https://site.example.com/",
        now = now,
        setCookieHeaders = [
          "__Secure-nos=1",
          "__Secure-ok=yes; Secure",
          "__Host-dom=1; Domain=site.example.com; Path=/; Secure",
          "__Host-path=1; Path=/sub; Secure",
          "__Host-ok=yes; Path=/; Secure",
          "ssnone=bad; SameSite=None",
          "huge=ok; Max-Age=99999999999999999999999999"
        ]
      })
      (* Insecure origin must not overwrite existing Secure cookie *)
      val () = HttpCookie.store (secJar, {
        requestUrl = "http://site.example.com/",
        now = now,
        setCookieHeaders = ["__Secure-ok=pwned"]
      })
      val secGot = HttpCookie.cookiesForUrl (secJar, {url = "https://site.example.com/", now = now})
      val cookieInjectRej =
        raisesKind HttpError.InvalidHeader (fn () =>
          HttpCookie.formatSetCookie {
            name = "a", value = "1\r\nSet-Cookie: evil=1", domain = NONE, hostOnly = true,
            path = NONE, expires = NONE, maxAge = NONE, secure = false, httpOnly = false, sameSite = NONE
          })
        andalso raisesKind HttpError.InvalidHeader (fn () =>
          HttpCookie.formatSetCookie {
            name = "a", value = "1", domain = SOME "example.com; Secure", hostOnly = false,
            path = NONE, expires = NONE, maxAge = NONE, secure = false, httpOnly = false, sameSite = NONE
          })
        andalso raisesKind HttpError.InvalidHeader (fn () =>
          HttpCookie.formatCookieHeader [("a", "1; evil=2")])
    in
      check ("Cookie jar enforces Domain, Path, Secure, host-only, and rejects foreign domains",
             httpsMatch = [("sid", "secret123")]
             andalso null httpNoSecure
             andalso length exactHost = 2
             andalso null otherHost
             andalso null evilSuffix);
      check ("Cookie jar rejects trailing-dot public suffix domains (com., co.uk.)",
             null pslOtherComDot
             andalso null pslOtherCom
             andalso null pslReqComDot
             andalso null pslOtherCoUkDot
             andalso null pslReqCoUkDot);
      check ("Cookie Path boundary (/app vs /application) & longer-path-first ordering",
             pathApp = [("p2", "app"), ("p1", "short")]
             andalso pathApplication = [("p1", "short")]);
      check ("RFC 6265bis __Host-/__Secure- prefixes, Secure-on-HTTP, SameSite=None, Max-Age overflow, & CRLF injection",
             List.exists (fn (k, v) => k = "__Secure-ok" andalso v = "yes") secGot
             andalso List.exists (fn (k, v) => k = "__Host-ok" andalso v = "yes") secGot
             andalso List.exists (fn (k, v) => k = "huge" andalso v = "ok") secGot
             andalso length secGot = 3
             andalso cookieInjectRej)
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

      (* Multipart roundtrip + boundary hardening & embedded boundary-prefix payload *)
      val parts : HttpBody.multipart_part list = [
        {name = "field1", filename = NONE, contentType = NONE, headers = HttpTypes.emptyHeaders, data = Byte.stringToBytes "hello--RuneBoundary12345"},
        {name = "upload", filename = SOME "a.txt", contentType = SOME "text/plain", headers = HttpTypes.emptyHeaders, data = Byte.stringToBytes "file-bytes\r\n--RuneBoundary123extra\r\nline2"}
      ]
      val mpBytes = HttpBody.encodeMultipart {boundary = "RuneBoundary123", parts = parts}
      val mpParsed = HttpBody.parseMultipart {boundary = "RuneBoundary123", body = mpBytes, maxParts = 10}
      val mpBadBoundary =
        raisesKind HttpError.InvalidHeader (fn () => HttpBody.encodeMultipart {boundary = "bad\r\nX: 1", parts = []})
        andalso raisesKind HttpError.InvalidFraming (fn () => HttpBody.parseMultipart {boundary = "", body = mpBytes, maxParts = 10})
        andalso raisesKind HttpError.InvalidHeader (fn () =>
          HttpBody.encodeMultipart {
            boundary = "ok",
            parts = [{name = "x\"\r\nEvil: 1", filename = NONE, contentType = NONE, headers = HttpTypes.emptyHeaders, data = Byte.stringToBytes "a"}]
          })
        andalso not (isSome (HttpBody.extractBoundary "text/plain; boundary=foo"))

      (* SSE 1-byte chunked incremental parsing + injection & retry overflow hardening *)
      val sseWire = HttpBody.formatSseEvent {eventType = SOME "update", data = "line1\r\nline2\rline3", id = SOME "42", retryMs = SOME 2500}
                    ^ ":comment line\n"
                    ^ "id: bad\000id\nretry: 999999999999999999999999\ndata: second\n\n"
      val sseR = HttpBody.newSseReader ()
      val sseOut = ref ([] : HttpBody.sse_event list)
      val () = CharVector.app (fn c =>
        sseOut := !sseOut @ HttpBody.feedSse (sseR, String.str c)) sseWire
      val sseInjectRej =
        raisesKind HttpError.InvalidHeader (fn () =>
          HttpBody.formatSseEvent {eventType = SOME "ev\ndata: pwn", data = "x", id = NONE, retryMs = NONE})

      (* Auth + Preconditions + Range *)
      val authHdr = HttpBody.basicAuthHeader {user = "alice", password = "s3cr3t:pw"}
      val authDec = HttpBody.parseBasicAuth authHdr
      val authInjectRej =
        raisesKind HttpError.InvalidHeader (fn () => HttpBody.basicAuthHeader {user = "a:b", password = "c"})
        andalso raisesKind HttpError.InvalidHeader (fn () => HttpBody.bearerAuthHeader "tok\r\nEvil: 1")
      val pre304 = HttpBody.checkPreconditions {
        method = HttpTypes.Get,
        headers = HttpTypes.headersFromList [("If-None-Match", "\"v1,x\", \"v2\"")],
        etag = SOME "\"v1,x\"",
        lastModified = NONE
      }
      val lmSubSec = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 500000000)
      val preIusOk = HttpBody.checkPreconditions {
        method = HttpTypes.Put,
        headers = HttpTypes.headersFromList [("If-Unmodified-Since", CalendarFormat.toHttpDate lmSubSec)],
        etag = NONE,
        lastModified = SOME lmSubSec
      }
      val rng = HttpBody.applyByteRange {rangeHeader = "bytes=10-29", totalLength = IntInf.fromInt 100}
      val rngSuf = HttpBody.applyByteRange {rangeHeader = "bytes=-15", totalLength = IntInf.fromInt 100}
    in
      check ("All 5 content encodings (identity, gzip, deflate, br, zstd) roundtrip + bomb cap",
             allRt andalso bombBlocked);
      check ("Multipart/form-data roundtrip, embedded boundary-prefix safety, & injection rejection",
             length mpParsed = 2 andalso #name (hd mpParsed) = "field1"
             andalso #data (hd mpParsed) = Byte.stringToBytes "hello--RuneBoundary12345"
             andalso #filename (List.nth (mpParsed, 1)) = SOME "a.txt"
             andalso #data (List.nth (mpParsed, 1)) = Byte.stringToBytes "file-bytes\r\n--RuneBoundary123extra\r\nline2"
             andalso mpBadBoundary);
      check ("SSE 1-byte incremental parsing, CR normalization, NUL-id/retry hardening, & injection rejection",
             length (!sseOut) = 2
             andalso #eventType (hd (!sseOut)) = SOME "update"
             andalso #data (hd (!sseOut)) = "line1\nline2\nline3"
             andalso #id (hd (!sseOut)) = SOME "42"
             andalso #data (List.nth (!sseOut, 1)) = "second"
             andalso #id (List.nth (!sseOut, 1)) = SOME "42"
             andalso not (isSome (#retryMs (List.nth (!sseOut, 1))))
             andalso sseInjectRej);
      check ("Basic/Bearer auth hardening + RFC 9110 preconditions (quoted comma ETag & 1s date) + Range slicing",
             authDec = SOME {user = "alice", password = "s3cr3t:pw"}
             andalso authInjectRej
             andalso pre304 = HttpBody.NotModified304
             andalso preIusOk = HttpBody.Proceed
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
      val teHttp10 = isSmuggled "POST / HTTP/1.0\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"
      val teNonChunked = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: gzip\r\n\r\n"
      val teTrailingComma = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked, \r\n\r\n0\r\n\r\n"
      val chunkLeadWs = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n 5\r\nhello\r\n0\r\n\r\n"
      val chunkTrailWs = raisesKind HttpError.InvalidFraming (fn () =>
        Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
          Word8VectorSlice.full (Byte.stringToBytes "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n5 \r\nhello\r\n0\r\n\r\n")))
      val chunkPlus = raisesKind HttpError.InvalidFraming (fn () =>
        Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
          Word8VectorSlice.full (Byte.stringToBytes "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n+5\r\nhello\r\n0\r\n\r\n")))
      val chunkBadCrlf = raisesKind HttpError.InvalidFraming (fn () =>
        Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
          Word8VectorSlice.full (Byte.stringToBytes "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhelloXX0\r\n\r\n")))
      val chunkForbiddenTrailer = isSmuggled "POST / HTTP/1.1\r\nHost: a\r\nTransfer-Encoding: chunked\r\n\r\n0\r\nContent-Length: 5\r\n\r\n"
      val formFeedVal = raisesKind HttpError.InvalidHeader (fn () =>
        Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
          Word8VectorSlice.full (Byte.stringToBytes "GET / HTTP/1.1\r\nHost: a\r\nX-Test: \012val\r\n\r\n")))
      val badHostVal = raisesKind HttpError.InvalidHeader (fn () =>
        Http1.feedRequest (Http1.newRequestParser HttpLimits.defaults,
          Word8VectorSlice.full (Byte.stringToBytes "GET / HTTP/1.1\r\nHost: user@evil.com\r\n\r\n")))
      val absHostMismatch = isSmuggled "GET http://good.example/x HTTP/1.1\r\nHost: evil.example\r\n\r\n"
      val spaceTargetRej = raisesKind HttpError.InvalidHeader (fn () =>
        Http1.serializeRequestHead {
          version = HttpTypes.Http11, method = HttpTypes.Get, scheme = "http",
          authority = "example.com", target = "/ok HTTP/1.1",
          headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty,
          trailers = ref NONE, remoteAddr = NONE, tlsInfo = NONE
        })
      val resp204Clean =
        let
          val w = Byte.bytesToString (Http1.serializeResponseHead {
            version = HttpTypes.Http11, status = 204, reason = "No Content",
            headers = HttpTypes.headersFromList [("Content-Length", "10"), ("X-Ok", "1")],
            body = HttpTypes.Empty, trailers = ref NONE
          })
        in not (String.isSubstring "Content-Length" w) andalso String.isSubstring "X-Ok: 1" w end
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
      check ("HTTP/1.1 strict smuggling defenses (CL+TE, dup CL, obs-fold, bare LF, bare CR, space before ':', TE/1.0, chunk ws/ext/trailers, Host/FF)",
             clTe andalso dupCl andalso obsFold andalso bareLf andalso bareCr andalso spColon
             andalso teHttp10 andalso teNonChunked andalso teTrailingComma
             andalso chunkLeadWs andalso chunkTrailWs andalso chunkPlus andalso chunkBadCrlf
             andalso chunkForbiddenTrailer andalso formFeedVal andalso badHostVal
             andalso absHostMismatch andalso spaceTargetRej andalso resp204Clean);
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
