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

      (* HPACK bomb, size-update rules, Huffman EOS/padding, integer overflow, dual size update *)
      val bombEnc = HttpHpack.newEncoder {maxTableSize = 4096, useHuffman = false}
      val bigVal = CharVector.tabulate (2000, fn _ => #"a")
      val insertBlk = HttpHpack.encode (bombEnc, [{name = "x-bomb", value = bigVal, sensitive = false}])
      val bombDec = HttpHpack.newDecoder HttpLimits.strict
      val _ = HttpHpack.decode (bombDec, insertBlk)
      val bombPayload = Word8Vector.tabulate (20, fn _ => 0wxBE) (* 20x index 62 -> > 40 KiB > 16 KiB strict cap *)
      val bombBlocked =
        (ignore (HttpHpack.decode (bombDec, bombPayload)); false)
        handle HttpError.Error {kind = HttpError.LimitExceeded, ...} => true | _ => false

      fun hpackFails blk =
        (ignore (HttpHpack.decode (HttpHpack.newDecoder HttpLimits.defaults, blk)); false)
        handle HttpError.Error {kind = HttpError.HpackError, ...} => true | _ => false
      val szAfterHdr = hpackFails (unhex "8220")
      val szOverMax = hpackFails (unhex "3fe21f") (* 31 + 98 + 31*128 = 4097 > 4096 *)
      val szSpam = hpackFails (Word8Vector.tabulate (10, fn _ => 0wx20))
      val huffPadOver7 =
        (ignore (HttpHpack.huffmanDecode {maxOut = 64} (unhex "ff")); false)
        handle HttpError.Error {kind = HttpError.HpackError, ...} => true | _ => false
      val huffPadZero =
        (ignore (HttpHpack.huffmanDecode {maxOut = 64} (unhex "00")); false)
        handle HttpError.Error {kind = HttpError.HpackError, ...} => true | _ => false
      val huffEos =
        (ignore (HttpHpack.huffmanDecode {maxOut = 64} (unhex "ffffffff")); false)
        handle HttpError.Error {kind = HttpError.HpackError, ...} => true | _ => false
      val intOverflow =
        (ignore (HttpHpack.decodePrefixInt (unhex "ffffffffffffff7f", 0, 7)); false)
        handle HttpError.Error {kind = HttpError.HpackError, ...} => true | _ => false

      (* RFC 7541 s.4.2 dual size update: shrink to 0 then grow to 4096 must keep dynamic tables synced *)
      val dualEnc = HttpHpack.newEncoder {maxTableSize = 4096, useHuffman = true}
      val dualDec = HttpHpack.newDecoder HttpLimits.defaults
      val _ = HttpHpack.decode (dualDec, HttpHpack.encode (dualEnc, [{name = "x-a", value = "1", sensitive = false}]))
      val () = HttpHpack.setEncoderMaxTableSize (dualEnc, 0)
      val () = HttpHpack.setEncoderMaxTableSize (dualEnc, 4096)
      val dualBlk2 = HttpHpack.encode (dualEnc, [{name = "x-b", value = "2", sensitive = false}])
      val dualBlk3 = HttpHpack.encode (dualEnc, [{name = "x-b", value = "2", sensitive = false}])
      val dualOk =
        HttpHpack.decode (dualDec, dualBlk2) = [("x-b", "2")]
        andalso HttpHpack.decode (dualDec, dualBlk3) = [("x-b", "2")]
    in
      check ("RFC 7541 C.4.1 & C.4.2 Huffman + dynamic table KATs",
             h1 = [(":method", "GET"), (":scheme", "http"), (":path", "/"), (":authority", "www.example.com")]
             andalso h2 = [(":method", "GET"), (":scheme", "http"), (":path", "/"), (":authority", "www.example.com"), ("cache-control", "no-cache")]);
      check ("HPACK encoder/decoder roundtrip + dynamic compression gain",
             d1 = List.map (fn f => (#name f, #value f)) fields
             andalso d2 = d1
             andalso Word8Vector.length e2 < Word8Vector.length e1);
      check ("HPACK security: bomb cap, size-update order/max/spam, Huffman EOS/padding, int overflow, dual size update",
             bombBlocked andalso szAfterHdr andalso szOverMax andalso szSpam
             andalso huffPadOver7 andalso huffPadZero andalso huffEos
             andalso intOverflow andalso dualOk)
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

      (* RFC 9113 security & state machine conformance tests *)
      fun h2Frame (ftype : int, flags : int, sid : int, pay : Word8Vector.vector) : Word8Vector.vector =
        let val b = ByteBuf.new (9 + Word8Vector.length pay)
        in
          ByteBuf.pushU24BE (b, Word8Vector.length pay);
          ByteBuf.pushByte (b, Word8.fromInt ftype);
          ByteBuf.pushByte (b, Word8.fromInt flags);
          ByteBuf.pushU32BE (b, Word32.andb (Word32.fromInt sid, 0wx7FFFFFFF));
          ByteBuf.pushBytes (b, pay);
          ByteBuf.toVector b
        end
      val emptyV = Word8Vector.fromList []
      fun u32v (w : Word32.word) = let val b = ByteBuf.new 4 in ByteBuf.pushU32BE (b, w); ByteBuf.toVector b end
      fun srvReady () =
        let
          val s = Http2.newServer HttpLimits.strict
          val _ = Http2.feed (s, Word8VectorSlice.full (Word8Vector.concat [Http2.clientPreface, h2Frame (0x4, 0, 0, emptyV)]))
        in s end
      fun expectConnErr (expected : IntInf.int) f =
        (ignore (f ()); false)
        handle HttpError.Error {kind = HttpError.ConnectionError code, ...} => code = expected
             | _ => false

      val noInitSettings = expectConnErr Http2.errProtocolError (fn () =>
        let val s = Http2.newServer HttpLimits.strict
        in Http2.feed (s, Word8VectorSlice.full (Word8Vector.concat [Http2.clientPreface, h2Frame (0x6, 0, 0, Word8Vector.tabulate (8, fn _ => 0w0))])) end)
      val prioSelf = expectConnErr Http2.errProtocolError (fn () =>
        let
          val p = ByteBuf.new 5
          val () = (ByteBuf.pushU32BE (p, 0w1); ByteBuf.pushByte (p, 0w16))
        in Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x2, 0, 1, ByteBuf.toVector p))) end)
      val wuZero = expectConnErr Http2.errProtocolError (fn () =>
        Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x8, 0, 0, u32v 0w0))))
      val wuOverflow = expectConnErr Http2.errFlowControlError (fn () =>
        Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x8, 0, 0, u32v 0wx7FFFFFFF))))
      val wuIdle = expectConnErr Http2.errProtocolError (fn () =>
        Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x8, 0, 99, u32v 0w100))))
      val rstIdle = expectConnErr Http2.errProtocolError (fn () =>
        Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x3, 0, 99, u32v 0w8))))
      val evenClientSid = expectConnErr Http2.errProtocolError (fn () =>
        let
          val enc = HttpHpack.newEncoder {maxTableSize = 0, useHuffman = false}
          val blk = HttpHpack.encode (enc, [
            {name = ":method", value = "GET", sensitive = false},
            {name = ":scheme", value = "https", sensitive = false},
            {name = ":authority", value = "a.test", sensitive = false},
            {name = ":path", value = "/", sensitive = false}
          ])
        in Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x1, 0x5, 2, blk))) end)
      val upperHdrRej = expectConnErr Http2.errProtocolError (fn () =>
        let
          val enc = HttpHpack.newEncoder {maxTableSize = 0, useHuffman = false}
          val blk = HttpHpack.encode (enc, [
            {name = ":method", value = "GET", sensitive = false},
            {name = ":scheme", value = "https", sensitive = false},
            {name = ":authority", value = "a.test", sensitive = false},
            {name = ":path", value = "/", sensitive = false},
            {name = "X-Upper", value = "1", sensitive = false}
          ])
        in Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x1, 0x5, 1, blk))) end)
      val authHostMismatch = expectConnErr Http2.errProtocolError (fn () =>
        let
          val enc = HttpHpack.newEncoder {maxTableSize = 0, useHuffman = false}
          val blk = HttpHpack.encode (enc, [
            {name = ":method", value = "GET", sensitive = false},
            {name = ":scheme", value = "https", sensitive = false},
            {name = ":authority", value = "good.test", sensitive = false},
            {name = ":path", value = "/", sensitive = false},
            {name = "host", value = "evil.test", sensitive = false}
          ])
        in Http2.feed (srvReady (), Word8VectorSlice.full (h2Frame (0x1, 0x5, 1, blk))) end)
      val badPadLen = expectConnErr Http2.errProtocolError (fn () =>
        let
          val s = srvReady ()
          val enc = HttpHpack.newEncoder {maxTableSize = 0, useHuffman = false}
          val blk = HttpHpack.encode (enc, [
            {name = ":method", value = "POST", sensitive = false},
            {name = ":scheme", value = "https", sensitive = false},
            {name = ":authority", value = "a.test", sensitive = false},
            {name = ":path", value = "/", sensitive = false}
          ])
          val _ = Http2.feed (s, Word8VectorSlice.full (h2Frame (0x1, 0x4, 1, blk)))
        in Http2.feed (s, Word8VectorSlice.full (h2Frame (0x0, 0x8, 1, Word8Vector.fromList [0w5, 0w65, 0w66]))) end)
      val contFlood = expectConnErr Http2.errEnhanceYourCalm (fn () =>
        let
          val s = srvReady ()
          val frames = h2Frame (0x1, 0x0, 1, emptyV) :: List.tabulate (35, fn _ => h2Frame (0x9, 0x0, 1, emptyV))
        in Http2.feed (s, Word8VectorSlice.full (Word8Vector.concat frames)) end)
      val interim103Ok =
        let
          val c = Http2.newClient HttpLimits.defaults
          val sid = Http2.openRequest (c, req, {protocol = NONE, endStream = true})
          val enc = HttpHpack.newEncoder {maxTableSize = 0, useHuffman = false}
          val b103 = HttpHpack.encode (enc, [{name = ":status", value = "103", sensitive = false}, {name = "link", value = "</a.css>; rel=preload", sensitive = false}])
          val b200 = HttpHpack.encode (enc, [{name = ":status", value = "200", sensitive = false}])
          val wire = Word8Vector.concat [h2Frame (0x4, 0, 0, emptyV), h2Frame (0x1, 0x4, sid, b103), h2Frame (0x1, 0x5, sid, b200)]
          val evs = Http2.feed (c, Word8VectorSlice.full wire)
        in
          List.exists (fn Http2.ResponseHead {status = 103, ...} => true | _ => false) evs
          andalso List.exists (fn Http2.ResponseHead {status = 200, endStream = true, ...} => true | _ => false) evs
        end
    in
      check ("HTTP/2 1-byte chunked client<->server request/response/trailers",
             List.exists (fn Http2.RequestHead {target = "/echo", ...} => true | _ => false) (!sEvs)
             andalso List.exists (fn Http2.DataChunk {data, ...} => Byte.bytesToString data = "hello-http2-world" | _ => false) (!sEvs)
             andalso List.exists (fn Http2.ResponseHead {status = 200, ...} => true | _ => false) cEvs
             andalso List.exists (fn Http2.DataChunk {data, ...} => Byte.bytesToString data = "h2-reply-ok" | _ => false) cEvs
             andalso List.exists (fn Http2.Trailers {headers, ...} => HttpTypes.getHeader (headers, "x-trailer") = SOME "done" | _ => false) cEvs);
      check ("HTTP/2 CVE-2023-44487 Rapid Reset flood triggers ENHANCE_YOUR_CALM (0xB)", rapidBlocked);
      check ("HTTP/2 RFC 9113 hardening: init SETTINGS, PRIORITY self-dep, WINDOW_UPDATE/RST idle/overflow, parity, uppercase/Host, padding, CONTINUATION flood, 1xx",
             noInitSettings andalso prioSelf andalso wuZero andalso wuOverflow
             andalso wuIdle andalso rstIdle andalso evenClientSid andalso upperHdrRej
             andalso authHostMismatch andalso badPadLen andalso contFlood andalso interim103Ok)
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

      (* QPACK sensitive N-bit (0x20 in 01NTxxxx -> 0x70), 62-bit streamId ack, & decoder-stream validation *)
      val qSensEnc = HttpQpack.newEncoder {maxTableCapacity = 0, maxBlockedStreams = 0, useHuffman = false}
      val sensBlk = HttpQpack.encodeFieldSection (qSensEnc, {
        streamId = IntInf.fromInt 0,
        fields = [{name = "authorization", value = "Bearer secret", sensitive = true}]
      })
      val sensNBitSet = (Word8.toInt (Word8Vector.sub (sensBlk, 2)) div 32) mod 2 = 1
      val qDecBig = HttpQpack.newDecoder HttpLimits.defaults
      (* Set Dynamic Table Capacity = 256 (0x3f 0xe1 0x01) + Insert Literal "x-k":"v" (0x43 "x-k" 0x01 "v") *)
      val encInst = Word8Vector.concat [unhex "3fe10143", Byte.stringToBytes "x-k", unhex "01", Byte.stringToBytes "v"]
      val () = HttpQpack.feedEncoderStream (qDecBig, encInst)
      (* Field section with encRic=2 (ric=1), base=1 (delta=0), indexed dynamic rel=0 (0x80) *)
      val dynBlk = unhex "020080"
      val bigSid = Option.valOf (IntInf.fromString "4611686018427387900")
      val qBigSidOk =
        HttpQpack.decodeFieldSection (qDecBig, {streamId = bigSid, block = dynBlk}) = HttpQpack.Decoded [("x-k", "v")]
        andalso Word8Vector.length (HttpQpack.takeDecoderStream qDecBig) > 0
      val qDecStreamIncOvf =
        (HttpQpack.feedDecoderStream (qSensEnc, unhex "01"); false)
        handle HttpError.Error {kind = HttpError.QpackError, ...} => true | _ => false
      val qDecStreamBogusAck =
        (HttpQpack.feedDecoderStream (qSensEnc, unhex "84"); false)
        handle HttpError.Error {kind = HttpError.QpackError, ...} => true | _ => false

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

      (* HTTP/3 security: duplicate critical unidirectional control stream must fail with H3_STREAM_CREATION_ERROR (0x103) *)
      val dupCtrlSid = QuicConn.openUniStream qCli
      val () = QuicConn.writeStream (qCli, dupCtrlSid, QuicTypes.encodeVarInt (IntInf.fromInt 0x00), false)
      val dupCtrlErr = ref false
      val () =
        let
          val dOut = QuicConn.pollDatagrams (qCli, tick ())
          val () = List.app (fn d => QuicConn.feedDatagram (qSrv, d, tick ())) dOut
          val () = List.app (fn qev =>
            (ignore (Http3.onQuicEvent (h3Srv, qev)))
            handle HttpError.Error {kind = HttpError.ConnectionError code, ...} =>
              if code = Http3.errStreamCreationError then dupCtrlErr := true else ()
                 | _ => ()) (QuicConn.pollEvents qSrv)
        in () end

      (* HTTP/3 security: reserved H2 frame (0x06 PING) on request stream must fail with H3_FRAME_UNEXPECTED (0x105) *)
      val qCli2 = QuicConn.newClient {
        tls = cTls, host = SOME "h3.local", version = TlsQuic.quicVersion1,
        transportParams = QuicTypes.defaultTransportParams, rng = rng
      }
      val d0b = QuicConn.pollDatagrams (qCli2, !t)
      val hdr0b = Option.valOf (QuicPacket.peekHeader {bytes = hd d0b, shortDcidLen = 8})
      val qSrv2 = QuicConn.newServer ({
        tls = sTls, version = TlsQuic.quicVersion1, transportParams = QuicTypes.defaultTransportParams,
        rng = rng, addrValidated = true
      }, {clientDcid = #dcid hdr0b, clientScid = Option.valOf (#scid hdr0b)})
      val h3Cli2 = Http3.newClient (qCli2, HttpLimits.defaults)
      val h3Srv2 = Http3.newServer (qSrv2, HttpLimits.defaults)
      val () = List.app (fn d => QuicConn.feedDatagram (qSrv2, d, tick ())) d0b
      fun pump2 0 = ()
        | pump2 k =
            let
              val oc = QuicConn.pollDatagrams (qCli2, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (qSrv2, d, tick ())) oc
              val () = List.app (fn qev => ignore (Http3.onQuicEvent (h3Srv2, qev))) (QuicConn.pollEvents qSrv2)
              val os = QuicConn.pollDatagrams (qSrv2, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (qCli2, d, tick ())) os
              val () = List.app (fn qev => ignore (Http3.onQuicEvent (h3Cli2, qev))) (QuicConn.pollEvents qCli2)
            in if null oc andalso null os then () else pump2 (k - 1) end
      val () = pump2 20
      val badBidi = QuicConn.openBidiStream qCli2
      val () = QuicConn.writeStream (qCli2, badBidi, unhex "0600", true) (* reserved H2 PING frame type 0x06, len 0 *)
      val h3ResFrameErr = ref false
      val () =
        let
          val oc = QuicConn.pollDatagrams (qCli2, tick ())
          val () = List.app (fn d => QuicConn.feedDatagram (qSrv2, d, tick ())) oc
          val () = List.app (fn qev =>
            (ignore (Http3.onQuicEvent (h3Srv2, qev)))
            handle HttpError.Error {kind = HttpError.ConnectionError code, ...} =>
              if code = Http3.errFrameUnexpected then h3ResFrameErr := true else ()
                 | _ => ()) (QuicConn.pollEvents qSrv2)
        in () end
    in
      check ("QPACK 99-entry static + literal encode/decode + sensitive N-bit + 62-bit streamId + decoder-stream validation",
             qRes = HttpQpack.Decoded (List.map (fn f => (#name f, #value f)) fields)
             andalso sensNBitSet andalso qBigSidOk andalso qDecStreamIncOvf andalso qDecStreamBogusAck);
      check ("HTTP/3 over QUIC sans-I/O GET /h3-ping -> 200 pong-h3 + duplicate control stream & reserved H2 frame rejection",
             !sGotReq andalso !cGotResp andalso Byte.bytesToString (ByteBuf.toVector cGotBody) = "pong-h3"
             andalso !dupCtrlErr andalso !h3ResFrameErr)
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

      (* RFC 6455 security hardening: masked server frame, RSV, ctrl>125/frag, UTF-8, close codes, non-minimal/MSB lengths, handshake *)
      fun wsErr (isSrv : bool) (raw : Word8Vector.vector) : bool =
        (ignore (HttpWs.feed (HttpWs.newDecoder {isServer = isSrv, maxMessageBytes = 4096}, Word8VectorSlice.full raw)); false)
        handle HttpError.Error {kind = HttpError.WebSocketError, ...} => true | _ => false
      val maskedSrvFrame = HttpWs.encodeFrame {fin = true, opcode = HttpWs.Text, masked = true, maskKey = SOME k1, payload = Byte.stringToBytes "x"}
      val srvMaskedRej = wsErr false maskedSrvFrame
      val rsvRej = wsErr false (unhex "c100") (* FIN=1, RSV1=1, Text, unmasked, len=0 *)
      val fragCtrlRej = wsErr false (unhex "0900") (* FIN=0, Ping, len=0 *)
      val bigCtrlRej = wsErr false (Word8Vector.concat [unhex "897e007e", Word8Vector.tabulate (126, fn _ => 0w0)]) (* Ping len=126 *)
      val nonMin16Rej = wsErr false (Word8Vector.concat [unhex "827e0064", Word8Vector.tabulate (100, fn _ => 0w0)]) (* 126 with len 100 *)
      val nonMin64Rej = wsErr false (unhex "827f0000000000000100") (* 127 with len 256 *)
      val msb64Rej = wsErr false (unhex "827f8000000000000000") (* 127 with MSB set *)
      val badUtf8Overlong = wsErr false (unhex "8102c0af") (* overlong '/' *)
      val badUtf8Surrogate = wsErr false (unhex "8103eda080") (* UTF-16 surrogate U+D800 *)
      val close1Byte = wsErr false (unhex "880103")
      fun badCloseCode code =
        let val b = ByteBuf.new 4
        in ByteBuf.pushByte (b, 0wx88); ByteBuf.pushByte (b, 0wx02); ByteBuf.pushU16BE (b, code); wsErr false (ByteBuf.toVector b) end
      val badCloseCodesRej =
        List.all badCloseCode [999, 1004, 1005, 1006, 1015, 2000, 5000]
      val closeBadUtf8 = wsErr false (unhex "880503e8eda080") (* 1000 + surrogate *)
      val goodCloseOk =
        HttpWs.feed (HttpWs.newDecoder {isServer = false, maxMessageBytes = 4096}, Word8VectorSlice.full (unhex "880403e86f6b"))
        = [HttpWs.CloseMsg {code = SOME 1000, reason = "ok"}]
      val badHandshakeRej =
        not (isSome (HttpWs.serverUpgradeResponse {
          requestHeaders = HttpTypes.headersFromList [("Upgrade", "websocket"), ("Sec-WebSocket-Key", key), ("Sec-WebSocket-Version", "13")],
          selectedProtocol = NONE
        }))
        andalso not (isSome (HttpWs.serverUpgradeResponse {
          requestHeaders = HttpTypes.headersFromList [("Upgrade", "websocket"), ("Connection", "Upgrade"), ("Sec-WebSocket-Key", "not16bytes=="), ("Sec-WebSocket-Version", "13")],
          selectedProtocol = NONE
        }))
    in
      check ("RFC 6455 Sec-WebSocket-Accept KAT & HTTP/1.1 Upgrade handshake",
             acceptKat = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=" andalso upgOk andalso badHandshakeRej);
      check ("WebSocket fragmented message + interleaved Ping 1-byte decode & unmasked rejection",
             !msgs = [HttpWs.PingMsg (Byte.stringToBytes "p"), HttpWs.TextMsg "Hello WebSocket!"]
             andalso unmaskedRejected);
      check ("WebSocket RFC 6455 hardening: masked-srv, RSV, ctrl>125/frag, non-min/MSB len, UTF-8 overlong/surrogate, close codes",
             srvMaskedRej andalso rsvRej andalso fragCtrlRej andalso bigCtrlRej
             andalso nonMin16Rej andalso nonMin64Rej andalso msb64Rej
             andalso badUtf8Overlong andalso badUtf8Surrogate andalso close1Byte
             andalso badCloseCodesRej andalso closeBadUtf8 andalso goodCloseOk)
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
