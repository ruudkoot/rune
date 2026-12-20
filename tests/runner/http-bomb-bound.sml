(* 16 MiB fixed-heap adversarial HTTP/1.1, HTTP/2, HTTP/3, HPACK, QPACK,
   Brotli/Gzip/Zstd decompression bomb & O(1)-memory streaming proof
   (docs/plans/lib/http.md, M10: http/@bomb-bound). *)
structure HttpBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn HttpError.Error _ => true | _ => false
    }

  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun run () =
    let
      val lim = HttpLimits.strict

      fun feedSmug raw = Http1.feedRequest (Http1.newRequestParser lim, Word8VectorSlice.full (Byte.stringToBytes raw))

      val hugeLine = "GET /" ^ CharVector.tabulate (5000, fn _ => #"a") ^ " HTTP/1.1\r\nHost: a\r\n\r\n"
      val manyHdrs = "GET / HTTP/1.1\r\nHost: a\r\n" ^ String.concat (List.tabulate (80, fn i => "X-H" ^ Int.toString i ^ ": v\r\n")) ^ "\r\n"

      val brBomb10M = unhex "cbffff3ff82700e2b14020f7fe2fffff3ff04f00c4611180eefd07"
      val zeros256k = Word8Vector.tabulate (262144, fn _ => 0w0)
      val gzBomb = HttpBody.compressBytes (HttpBody.Gzip, zeros256k)
      val dfBomb = HttpBody.compressBytes (HttpBody.Deflate, zeros256k)
      val zsBomb = HttpBody.compressBytes (HttpBody.Zstd, zeros256k)

      val hpackBomb = Word8Vector.tabulate (200, fn _ => 0wx82)
      val qpackBomb = Word8Vector.concat [Word8Vector.fromList [0w0, 0w0], Word8Vector.tabulate (200, fn _ => 0wxD1)]

      fun testRapidReset () =
        let
          val req = HttpTypes.makeRequest {method = HttpTypes.Get, url = "https://bomb.test/", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}
          val cli = Http2.newClient lim
          val srv = Http2.newServer lim
          fun spam 0 = ()
            | spam k = (let val s = Http2.openRequest (cli, req, {protocol = NONE, endStream = true}) in Http2.resetStream (cli, s, Http2.errCancel) end; spam (k - 1))
          val () = spam 25
        in
          checkReject ("HTTP/2 Rapid Reset flood", fn () => Http2.feed (srv, Word8VectorSlice.full (Http2.takeOutput cli)))
        end

      val wsHuge = Word8Vector.fromList [0wx82, 0wxFF, 0w0, 0w0, 0w0, 0w0, 0wx10, 0w0, 0w0, 0w0, 0w1, 0w2, 0w3, 0w4]

      fun testStream32M () =
        let
          val bigLim : HttpLimits.limits = {
            maxRequestLineBytes = #maxRequestLineBytes lim, maxHeaderCount = #maxHeaderCount lim,
            maxHeaderBytes = #maxHeaderBytes lim, maxBodyBytes = 67108864,
            maxDecompressedBytes = #maxDecompressedBytes lim, maxChunkLineBytes = #maxChunkLineBytes lim,
            maxHpackTableSize = #maxHpackTableSize lim, maxH2FrameSize = #maxH2FrameSize lim,
            maxH2ConcurrentStreams = #maxH2ConcurrentStreams lim, maxH2RapidResets = #maxH2RapidResets lim,
            maxH2ControlFrames = #maxH2ControlFrames lim, maxQpackTableSize = #maxQpackTableSize lim,
            maxQpackBlockedStreams = #maxQpackBlockedStreams lim, maxWsMessageBytes = #maxWsMessageBytes lim,
            maxRedirects = #maxRedirects lim
          }
          val p = Http1.newResponseParser (bigLim, {requestMethod = HttpTypes.Get})
          val _ = Http1.feedResponse (p, Word8VectorSlice.full (Byte.stringToBytes "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"))
          val chunk16k = Http1.encodeChunk (Word8Vector.tabulate (16384, fn i => Word8.fromInt (i mod 251)))
          val totalSeen = ref 0
          fun streamLoop 0 = ()
            | streamLoop k =
                let val evs = Http1.feedResponse (p, Word8VectorSlice.full chunk16k)
                    val () = List.app (fn Http1.BodyChunk b => totalSeen := !totalSeen + Word8Vector.length b | _ => ()) evs
                in streamLoop (k - 1) end
          val () = streamLoop 2048 (* 2048 * 16 KiB = 32 MiB inside 16 MiB fixed heap! *)
          val finEvs = Http1.feedResponse (p, Word8VectorSlice.full (Http1.finalChunk NONE))
        in
          !totalSeen = 33554432 andalso List.exists (fn Http1.MessageDone => true | _ => false) finEvs
        end
      fun testConnectCrlf () =
        let
          val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
          val port = Option.valOf (SockAddr.port (List.hd (NetConn.listenerAddresses listener)))
          val d = HttpClient.defaultConfig ()
          fun mkCli authOpt = HttpClient.new {
            tls = #tls d, quicVersion = #quicVersion d,
            resolver = NetResolver.static [("127.0.0.1", [IpAddr.loopbackV4])],
            protocolPolicy = HttpClient.Http1Only, enableAltSvc = false,
            cookieJar = NONE,
            proxy = HttpClient.HttpProxy {host = "127.0.0.1", port = port, auth = authOpt},
            followRedirects = false, maxRedirects = 0, autoDecompress = false,
            defaultHeaders = HttpTypes.emptyHeaders,
            connectTimeout = #connectTimeout d, requestTimeout = #requestTimeout d,
            limits = #limits d, clock = #clock d
          }
          val cliBadAuth = mkCli (SOME "Basic bad\r\nEvil: 1")
          val cliClean = mkCli NONE
          val badReq : HttpTypes.request = {
            version = HttpTypes.Http11,
            method = HttpTypes.Get,
            scheme = "https",
            authority = "evil.test\r\nX-Injected: 1:443",
            target = "/",
            headers = HttpTypes.emptyHeaders,
            body = HttpTypes.Empty,
            trailers = ref NONE,
            remoteAddr = NONE,
            tlsInfo = NONE
          }
          val badReqSpace : HttpTypes.request = {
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
          }
          val ok =
            (BombHarness.expectReject {
               name = "connect-proxy-auth-crlf",
               run = fn () => HttpClient.get (cliBadAuth, "https://example.com/"),
               isExpected = fn HttpError.Error {kind = HttpError.InvalidHeader, ...} => true | _ => false
             }
             andalso BombHarness.expectReject {
               name = "connect-target-auth-crlf",
               run = fn () => HttpClient.send (cliClean, badReq),
               isExpected = fn HttpError.Error {kind = HttpError.InvalidHeader, ...} => true | _ => false
             }
             andalso BombHarness.expectReject {
               name = "connect-target-auth-space",
               run = fn () => HttpClient.send (cliClean, badReqSpace),
               isExpected = fn HttpError.Error {kind = HttpError.InvalidHeader, ...} => true | _ => false
             })
            handle ex => ((NetConn.closeListener listener handle _ => ()); raise ex)
          val () = NetConn.closeListener listener handle _ => ()
        in
          ok
        end
    in
      BombHarness.runSuite {
        suite = "http-bomb-bound",
        checks = [
          ("CL+TE-smuggling", fn () => checkReject ("CL+TE smuggling", fn () => feedSmug "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")),
          ("conflicting-CL", fn () => checkReject ("conflicting CL", fn () => feedSmug "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\nContent-Length: 5\r\n\r\n1234")),
          ("obs-fold", fn () => checkReject ("obs-fold", fn () => feedSmug "GET / HTTP/1.1\r\nHost: a\r\nX-A: 1\r\n 2\r\n\r\n")),
          ("bare-LF", fn () => checkReject ("bare LF", fn () => feedSmug "GET / HTTP/1.1\nHost: a\n\n")),
          ("space-before-colon", fn () => checkReject ("space before colon", fn () => feedSmug "GET / HTTP/1.1\r\nHost : a\r\n\r\n")),
          ("huge-request-line", fn () => checkReject ("huge request line", fn () => feedSmug hugeLine)),
          ("header-count-bomb", fn () => checkReject ("header count bomb", fn () => feedSmug manyHdrs)),
          ("10mib-brotli-bomb", fn () => checkReject ("10 MiB Brotli bomb", fn () => HttpBody.decompressBytes {encoding = HttpBody.Br, maxBytes = 65536} brBomb10M)),
          ("gzip-bomb", fn () => checkReject ("Gzip bomb", fn () => HttpBody.decompressBytes {encoding = HttpBody.Gzip, maxBytes = 4096} gzBomb)),
          ("deflate-bomb", fn () => checkReject ("Deflate bomb", fn () => HttpBody.decompressBytes {encoding = HttpBody.Deflate, maxBytes = 4096} dfBomb)),
          ("zstd-bomb", fn () => checkReject ("Zstd bomb", fn () => HttpBody.decompressBytes {encoding = HttpBody.Zstd, maxBytes = 4096} zsBomb)),
          ("hpack-header-bomb", fn () => checkReject ("HPACK header count bomb", fn () => HttpHpack.decode (HttpHpack.newDecoder lim, hpackBomb))),
          ("qpack-header-bomb", fn () => checkReject ("QPACK header count bomb", fn () => HttpQpack.decodeFieldSection (HttpQpack.newDecoder lim, {streamId = IntInf.fromInt 0, block = qpackBomb}))),
          ("http2-rapid-reset", testRapidReset),
          ("ws-length-bomb", fn () => checkReject ("WebSocket length bomb", fn () => HttpWs.feed (HttpWs.newDecoder {isServer = true, maxMessageBytes = 4096}, Word8VectorSlice.full wsHuge))),
          ("stream-32mib-chunked", testStream32M),
          ("connect-crlf-injection", testConnectCrlf)
        ]
      }
    end
end

val () = HttpBombBound.run ()
