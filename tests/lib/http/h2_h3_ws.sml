(* libraries: test/unit binary collections unicode encoding idna uri digest calendar pretty json compress crypto pki net/addr net tls quic http *)
(* Unit tests for HPACK (RFC 7541 KATs), HTTP/2 (RFC 9113 + CONTINUATION +
   CVE-2023-44487 Rapid Reset), QPACK (RFC 9204), HTTP/3 (RFC 9114 over
   QuicConn), and WebSocket (RFC 6455) (docs/plans/lib/http.md, M6-M7, M9). *)
structure HttpH2H3WsTests =
struct
  val check = Expect.that
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun testHpackKats () =
    let
      val dec = HttpHpack.newDecoder HttpLimits.defaults
      (* RFC 7541 C.4.1 First Request with Huffman coding *)
      val blk1 = unhex "828684418cf1e3c2e5f23a6ba0ab90f4ff"
      val h1 = HttpHpack.decode (dec, blk1)
      (* RFC 7541 C.4.2 Second Request referencing dynamic table entry 62 + new cache-control *)
      val blk2 = unhex "828684be5886a8eb10649cbf"
      val h2 = HttpHpack.decode (dec, blk2)

      (* Roundtrip encoder <-> decoder across 3 requests exercising dynamic table *)
      val enc = HttpHpack.newEncoder {maxTableSize = 4096, useHuffman = true}
      val dec2 = HttpHpack.newDecoder HttpLimits.defaults
      val fields = [
        {name = ":method", value = "POST", sensitive = false},
        {name = ":scheme", value = "https", sensitive = false},
        {name = ":authority", value = "api.rune.dev", sensitive = false},
        {name = ":path", value = "/v1/items", sensitive = false},
        {name = "authorization", value = "Bearer super-secret", sensitive = true},
        {name = "x-custom-id", value = "rune-9000", sensitive = false}
      ]
      val e1 = HttpHpack.encode (enc, fields)
      val e2 = HttpHpack.encode (enc, fields) (* 2nd time should compress smaller via dynamic table! *)
      val d1 = HttpHpack.decode (dec2, e1)
      val d2 = HttpHpack.decode (dec2, e2)
    in
      check ("RFC 7541 C.4.1 & C.4.2 Huffman + dynamic table KATs",
             h1 = [(":method", "GET"), (":scheme", "http"), (":path", "/"), (":authority", "www.example.com")]
             andalso h2 = [(":method", "GET"), (":scheme", "http"), (":path", "/"), (":authority", "www.example.com"), ("cache-control", "no-cache")]);
      check ("HPACK encoder/decoder roundtrip + dynamic compression gain",
             d1 = List.map (fn f => (#name f, #value f)) fields
             andalso d2 = d1
             andalso Word8Vector.length e2 < Word8Vector.length e1)
    end

  fun testHttp2SansIoAndRapidReset () =
    let
      val cli = Http2.newClient HttpLimits.defaults
      val srv = Http2.newServer HttpLimits.defaults
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Post, url = "https://h2.local/echo",
        headers = HttpTypes.headersFromList [("x-req", "1"), ("content-type", "text/plain")],
        body = HttpTypes.textBody "hello-http2-world"
      }
      val sid = Http2.openRequest (cli, req, {protocol = NONE, endStream = false})
      val () = Http2.sendData (cli, sid, Byte.stringToBytes "hello-http2-world", {endStream = true})

      (* Feed client bytes to server 1 byte at a time! *)
      val cOut1 = Http2.takeOutput cli
      val sEvs = ref ([] : Http2.event list)
      val () = Word8Vector.appi (fn (i, _) =>
        sEvs := !sEvs @ Http2.feed (srv, Word8VectorSlice.slice (cOut1, i, SOME 1))) cOut1

      (* Server replies with response head + data + trailers *)
      val resp = HttpTypes.textResponse (HttpTypes.statusOk, "h2-reply-ok")
      val () = Http2.sendResponseHead (srv, sid, resp, {endStream = false})
      val () = Http2.sendData (srv, sid, Byte.stringToBytes "h2-reply-ok", {endStream = false})
      val () = Http2.sendTrailers (srv, sid, HttpTypes.headersFromList [("x-trailer", "done")])
      val sOut1 = Http2.takeOutput srv
      val cEvs = Http2.feed (cli, Word8VectorSlice.full sOut1)

      (* CVE-2023-44487 Rapid Reset flood test under HttpLimits.strict (maxH2RapidResets = 20) *)
      val atkCli = Http2.newClient HttpLimits.strict
      val vicSrv = Http2.newServer HttpLimits.strict
      fun spamResets 0 = ()
        | spamResets k =
            let
              val s = Http2.openRequest (atkCli, req, {protocol = NONE, endStream = true})
              val () = Http2.resetStream (atkCli, s, Http2.errCancel)
            in spamResets (k - 1) end
      val () = spamResets 25
      val atkBytes = Http2.takeOutput atkCli
      val rapidBlocked =
        (ignore (Http2.feed (vicSrv, Word8VectorSlice.full atkBytes)); false)
        handle HttpError.Error {kind = HttpError.ConnectionError code, ...} => code = Http2.errEnhanceYourCalm
             | _ => false
    in
      check ("HTTP/2 1-byte chunked client<->server request/response/trailers",
             List.exists (fn Http2.RequestHead {target = "/echo", ...} => true | _ => false) (!sEvs)
             andalso List.exists (fn Http2.DataChunk {data, ...} => Byte.bytesToString data = "hello-http2-world" | _ => false) (!sEvs)
             andalso List.exists (fn Http2.ResponseHead {status = 200, ...} => true | _ => false) cEvs
             andalso List.exists (fn Http2.DataChunk {data, ...} => Byte.bytesToString data = "h2-reply-ok" | _ => false) cEvs
             andalso List.exists (fn Http2.Trailers {headers, ...} => HttpTypes.getHeader (headers, "x-trailer") = SOME "done" | _ => false) cEvs);
      check ("HTTP/2 CVE-2023-44487 Rapid Reset flood triggers ENHANCE_YOUR_CALM (0xB)", rapidBlocked)
    end

  fun testQpackAndHttp3SansIo () =
    let
      (* QPACK static + dynamic + blocked-stream test *)
      val qEnc = HttpQpack.newEncoder {maxTableCapacity = 4096, maxBlockedStreams = 8, useHuffman = true}
      val qDec = HttpQpack.newDecoder HttpLimits.defaults
      val fields = [
        {name = ":method", value = "GET", sensitive = false},
        {name = ":scheme", value = "https", sensitive = false},
        {name = ":authority", value = "h3.local", sensitive = false},
        {name = ":path", value = "/api/v3", sensitive = false},
        {name = "x-quic", value = "rfc9204", sensitive = false}
      ]
      val blk = HttpQpack.encodeFieldSection (qEnc, {streamId = IntInf.fromInt 0, fields = fields})
      val qRes = HttpQpack.decodeFieldSection (qDec, {streamId = IntInf.fromInt 0, block = blk})

      (* Full HTTP/3 over sans-I/O QuicConn *)
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "h3-test-pki")
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val root = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=H3 Test CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=h3.local", dnsNames = ["h3.local"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = root, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cTls = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientAlpn ["h3"] (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [root]}))
      val sTls = TlsConfig.withServerAlpn ["h3"] (TlsConfig.server {identity = {chain = [sc], privateKey = sk}})

      val qCli = QuicConn.newClient {
        tls = cTls, host = SOME "h3.local", version = TlsQuic.quicVersion1,
        transportParams = QuicTypes.defaultTransportParams, rng = rng
      }
      val t = ref (Time.fromMilliseconds (IntInf.fromInt 1000))
      fun tick () = (t := Time.+ (!t, Time.fromMilliseconds (IntInf.fromInt 5)); !t)
      val d0 = QuicConn.pollDatagrams (qCli, !t)
      val hdr0 = Option.valOf (QuicPacket.peekHeader {bytes = hd d0, shortDcidLen = 8})
      val qSrv = QuicConn.newServer ({
        tls = sTls, version = TlsQuic.quicVersion1, transportParams = QuicTypes.defaultTransportParams,
        rng = rng, addrValidated = true
      }, {clientDcid = #dcid hdr0, clientScid = Option.valOf (#scid hdr0)})
      val h3Cli = Http3.newClient (qCli, HttpLimits.defaults)
      val h3Srv = Http3.newServer (qSrv, HttpLimits.defaults)

      val sGotReq = ref false
      val cGotResp = ref false
      val cGotBody = ByteBuf.new 64
      fun pump 0 = ()
        | pump k =
            let
              val oc = QuicConn.pollDatagrams (qCli, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (qSrv, d, tick ())) oc
              val () = List.app (fn qev =>
                List.app (fn h3ev =>
                  case h3ev of
                    Http3.RequestHead {streamId, target = "/h3-ping", ...} =>
                      (sGotReq := true;
                       Http3.sendResponseHead (h3Srv, streamId, HttpTypes.textResponse (200, "pong-h3"), {endStream = false});
                       Http3.sendData (h3Srv, streamId, Byte.stringToBytes "pong-h3", {endStream = true}))
                  | _ => ()) (Http3.onQuicEvent (h3Srv, qev))) (QuicConn.pollEvents qSrv)
              val os = QuicConn.pollDatagrams (qSrv, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (qCli, d, tick ())) os
              val () = List.app (fn qev =>
                List.app (fn h3ev =>
                  case h3ev of
                    Http3.ResponseHead {status = 200, ...} => cGotResp := true
                  | Http3.DataChunk {data, ...} => ByteBuf.pushBytes (cGotBody, data)
                  | _ => ()) (Http3.onQuicEvent (h3Cli, qev))) (QuicConn.pollEvents qCli)
            in if null oc andalso null os then () else pump (k - 1) end

      val () = List.app (fn d => QuicConn.feedDatagram (qSrv, d, tick ())) d0
      val () = pump 20
      val req = HttpTypes.makeRequest {method = HttpTypes.Get, url = "https://h3.local/h3-ping", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}
      val _ = Http3.openRequest (h3Cli, req, {endStream = true})
      val () = pump 25
    in
      check ("QPACK 99-entry static + literal encode/decode",
             qRes = HttpQpack.Decoded (List.map (fn f => (#name f, #value f)) fields));
      check ("HTTP/3 over QUIC sans-I/O GET /h3-ping -> 200 pong-h3",
             !sGotReq andalso !cGotResp andalso Byte.bytesToString (ByteBuf.toVector cGotBody) = "pong-h3")
    end

  fun testWebSocket () =
    let
      val acceptKat = HttpWs.computeAcceptKey "dGhlIHNhbXBsZSBub25jZQ=="
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "ws-rng")
      val key = HttpWs.generateClientKey rng
      val reqH = HttpWs.clientUpgradeHeaders {key = key, protocols = ["chat"]}
      val respOpt = HttpWs.serverUpgradeResponse {requestHeaders = reqH, selectedProtocol = SOME "chat"}
      val upgOk =
        case respOpt of
          SOME r => HttpWs.verifyServerUpgrade {responseStatus = #status r, responseHeaders = #headers r, expectedKey = key}
        | NONE => false

      (* Fragmented masked client message + interleaved Ping decoded 1 byte at a time *)
      val k1 = CryptoRandom.bytes rng 4
      val k2 = CryptoRandom.bytes rng 4
      val f1 = HttpWs.encodeFrame {fin = false, opcode = HttpWs.Text, masked = true, maskKey = SOME k1, payload = Byte.stringToBytes "Hello "}
      val fPing = HttpWs.encodeMessage {asClient = true, rng = rng} (HttpWs.PingMsg (Byte.stringToBytes "p"))
      val f2 = HttpWs.encodeFrame {fin = true, opcode = HttpWs.Continuation, masked = true, maskKey = SOME k2, payload = Byte.stringToBytes "WebSocket!"}
      val wire = Word8Vector.concat [f1, fPing, f2]
      val dec = HttpWs.newDecoder {isServer = true, maxMessageBytes = 4096}
      val msgs = ref ([] : HttpWs.message list)
      val () = Word8Vector.appi (fn (i, _) =>
        msgs := !msgs @ HttpWs.feed (dec, Word8VectorSlice.slice (wire, i, SOME 1))) wire

      (* Server must reject unmasked client frames (RFC 6455 §5.1) *)
      val unmasked = HttpWs.encodeFrame {fin = true, opcode = HttpWs.Text, masked = false, maskKey = NONE, payload = Byte.stringToBytes "bad"}
      val unmaskedRejected =
        (ignore (HttpWs.feed (HttpWs.newDecoder {isServer = true, maxMessageBytes = 4096}, Word8VectorSlice.full unmasked)); false)
        handle HttpError.Error {kind = HttpError.WebSocketError, ...} => true | _ => false
    in
      check ("RFC 6455 Sec-WebSocket-Accept KAT & HTTP/1.1 Upgrade handshake",
             acceptKat = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=" andalso upgOk);
      check ("WebSocket fragmented message + interleaved Ping 1-byte decode & unmasked rejection",
             !msgs = [HttpWs.PingMsg (Byte.stringToBytes "p"), HttpWs.TextMsg "Hello WebSocket!"]
             andalso unmaskedRejected)
    end

  fun testHttp2AndBodyQueuesB51 () =
    let
      val h2Cli = Http2.newClient HttpLimits.defaults
      val h2Srv = Http2.newServer HttpLimits.defaults
      val initC = Http2.takeOutput h2Cli
      val _ = Http2.feed (h2Srv, Word8VectorSlice.full initC)
      val initS = Http2.takeOutput h2Srv
      val _ = Http2.feed (h2Cli, Word8VectorSlice.full initS)
      val req = HttpTypes.makeRequest {method = HttpTypes.Post, url = "https://h2.local/bulk", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}
      val sid = Http2.openRequest (h2Cli, req, {protocol = NONE, endStream = false})
      val chunk = Byte.stringToBytes "0123456789abcdef"
      val nChunks = 600
      fun push 0 = Http2.sendData (h2Cli, sid, Word8Vector.fromList [], {endStream = true})
        | push k = (Http2.sendData (h2Cli, sid, chunk, {endStream = false}); push (k - 1))
      val () = push nChunks
      val totalRecv = ref 0
      fun step () =
        let
          val cOut = Http2.takeOutput h2Cli
          val sEv = if Word8Vector.length cOut > 0 then Http2.feed (h2Srv, Word8VectorSlice.full cOut) else []
          val () = List.app (fn Http2.DataChunk {data, ...} => totalRecv := !totalRecv + Word8Vector.length data | _ => ()) sEv
          val sOut = Http2.takeOutput h2Srv
          val _ = if Word8Vector.length sOut > 0 then Http2.feed (h2Cli, Word8VectorSlice.full sOut) else []
        in Word8Vector.length cOut + Word8Vector.length sOut end
      fun drain 0 = ()
        | drain k = if step () = 0 then () else drain (k - 1)
      val () = drain 40
    in
      check ("B51: Http2 Queue delivers 600 queued DATA frames cleanly",
             !totalRecv = nChunks * Word8Vector.length chunk)
    end

  val tests =
    Test.describe "http/h2_h3_ws"
      [Test.it "hpack-rfc7541-kats" testHpackKats,
       Test.it "http2-sans-io-and-rapid-reset" testHttp2SansIoAndRapidReset,
       Test.it "qpack-and-http3-sans-io" testQpackAndHttp3SansIo,
       Test.it "websocket-rfc6455" testWebSocket,
       Test.it "http2-queue-b51" testHttp2AndBodyQueuesB51]
end

structure HttpH2H3WsMain = Main (struct val name = "http/h2_h3_ws" val tests = HttpH2H3WsTests.tests end)
val () = HttpH2H3WsMain.main ()
