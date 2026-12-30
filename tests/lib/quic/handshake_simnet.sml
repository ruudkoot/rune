(* libraries: test/unit binary collections unicode digest calendar pretty crypto pki net/addr net net/sim tls quic *)
(* End-to-end QUIC v1/v2 handshake, multiplexed streams, RFC 9221 datagrams,
   key update, stateless Retry, 3x anti-amplification, and deterministic SimNet
   20% UDP loss + reordering tests (docs/plans/lib/http.md, M3). *)
structure QuicHandshakeSimNetTests =
struct
  val check = Expect.that

  fun makeSelfSignedCert (host : string) =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes ("quic-cert-" ^ host))
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune QUIC Test CA",
        notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1,
        extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val srvCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 ("CN=" ^ host),
        dnsNames = [host],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1], Word8Vector.fromList [0w10, 0w0, 0w0, 0w2]],
        notBefore = tStart, notAfter = tEnd,
        subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rootCert, issuerKey = rk,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val trust = PkiTrustStore.fromCerts [rootCert]
      val ident : Pki.tls_identity = {chain = [srvCert], privateKey = sk}
    in (ident, trust, tNow) end

  fun makeConfigs (host : string, alpn : string list) =
    let
      val (ident, trust, now) = makeSelfSignedCert host
      val cCfg0 = TlsConfig.client {trustStore = trust}
      val cCfg = TlsConfig.withClientClock (fn () => now) (TlsConfig.withClientAlpn alpn cCfg0)
      val sCfg0 = TlsConfig.server {identity = ident}
      val sCfg = TlsConfig.withServerAlpn alpn sCfg0
    in (cCfg, sCfg) end

  fun runSansIoHandshake (ver : Word32.word) =
    let
      val (cCfg, sCfg) = makeConfigs ("quic.local", ["h3"])
      val rngC = CryptoRandom.drbgFromSeed (Byte.stringToBytes "quic-cli-rng")
      val rngS = CryptoRandom.drbgFromSeed (Byte.stringToBytes "quic-srv-rng")
      val cli = QuicConn.newClient {
        tls = cCfg, host = SOME "quic.local", version = ver,
        transportParams = QuicTypes.defaultTransportParams, rng = rngC
      }
      val t = ref (Time.fromMilliseconds (IntInf.fromInt 1000))
      fun stepTime ms = (t := Time.+ (!t, Time.fromMilliseconds (IntInf.fromInt ms)); !t)

      val d0s = QuicConn.pollDatagrams (cli, !t)
      val firstDgram = hd d0s
      val hdr0 = Option.valOf (QuicPacket.peekHeader {bytes = firstDgram, shortDcidLen = 8})
      val srv = QuicConn.newServer ({
        tls = sCfg, version = ver, transportParams = QuicTypes.defaultTransportParams,
        rng = rngS, addrValidated = false
      }, {clientDcid = #dcid hdr0, clientScid = Option.valOf (#scid hdr0)})

      val () = QuicConn.feedDatagram (srv, firstDgram, stepTime 5)
      (* Verify 3x anti-amplification before address validation *)
      val s0s = QuicConn.pollDatagrams (srv, !t)
      val ampOk = QuicConn.bytesSentUnvalidated srv <= 3 * Word8Vector.length firstDgram

      fun pump (0, pendingC, pendingS) = ()
        | pump (k, pendingC, pendingS) =
            let
              val () = List.app (fn d => QuicConn.feedDatagram (cli, d, stepTime 5)) pendingS
              val outC = QuicConn.pollDatagrams (cli, !t)
              val () = List.app (fn d => QuicConn.feedDatagram (srv, d, stepTime 5)) (pendingC @ outC)
              val outS = QuicConn.pollDatagrams (srv, !t)
            in
              if null outC andalso null outS then ()
              else pump (k - 1, [], outS)
            end
      val () = pump (20, tl d0s, s0s)

      (* Open 2 bidi streams + 1 uni stream + RFC 9221 datagram + 1-RTT key update! *)
      val sid0 = QuicConn.openBidiStream cli
      val sid4 = QuicConn.openBidiStream cli
      val sid2 = QuicConn.openUniStream cli
      val msg0 = Byte.stringToBytes "GET /hello-quic-v1-v2"
      val msg4 = Byte.stringToBytes (String.concat (List.tabulate (500, fn i => "chunk-" ^ Int.toString i ^ ";")))
      val msg2 = Byte.stringToBytes "uni-control-stream"
      val dgramPayload = Byte.stringToBytes "rfc9221-unreliable-datagram"
      val () = QuicConn.writeStream (cli, sid0, msg0, true)
      val () = QuicConn.writeStream (cli, sid4, msg4, true)
      val () = QuicConn.writeStream (cli, sid2, msg2, true)
      val () = QuicConn.sendDatagram (cli, dgramPayload)
      val () = pump (40, [], [])

      (* Initiate 1-RTT key phase update and send server reply on sid0! *)
      val () = QuicConn.initiateKeyUpdate cli
      val (sGot0, sFin0) = QuicConn.readStream (srv, sid0, 65536)
      val (sGot4, sFin4) = QuicConn.readStream (srv, sid4, 65536)
      val (sGot2, sFin2) = QuicConn.readStream (srv, sid2, 65536)
      val sDgram = QuicConn.recvDatagram srv
      val reply0 = Byte.stringToBytes "200 OK via QUIC!"
      val () = QuicConn.writeStream (srv, sid0, reply0, true)
      val () = pump (20, [], [])
      val (cGot0, cFin0) = QuicConn.readStream (cli, sid0, 65536)
      val alpnOk =
        case QuicConn.connectionInfo cli of
          SOME info => #alpnProtocol info = SOME "h3"
        | NONE => false
      val cBidi2 = QuicConn.openBidiStream cli
      val small = Byte.stringToBytes "ab"
      fun spamStream 0 = QuicConn.writeStream (cli, cBidi2, Word8Vector.fromList [], true)
        | spamStream k = (QuicConn.writeStream (cli, cBidi2, small, false); spamStream (k - 1))
      val () = spamStream 600
      val () = pump (60, [], [])
      val (b2Got, b2Fin) = QuicConn.readStream (srv, cBidi2, 65536)
    in
      (QuicConn.isEstablished cli andalso QuicConn.isEstablished srv andalso alpnOk,
       ampOk,
       sGot0 = msg0 andalso sFin0 andalso sGot4 = msg4 andalso sFin4
       andalso sGot2 = msg2 andalso sFin2 andalso sDgram = SOME dgramPayload
       andalso cGot0 = reply0 andalso cFin0
       andalso Word8Vector.length b2Got = 1200 andalso b2Fin)
    end

  fun testQuicV1AndV2 () =
    let
      val (hs1, amp1, data1) = runSansIoHandshake TlsQuic.quicVersion1
      val (hs2, amp2, data2) = runSansIoHandshake TlsQuic.quicVersion2
    in
      check ("QUIC v1 handshake + ALPN h3 + 3x anti-amplification + streams + datagram + key update",
             hs1 andalso amp1 andalso data1);
      check ("QUIC v2 (RFC 9369) handshake + ALPN h3 + streams + datagram + key update",
             hs2 andalso amp2 andalso data2)
    end

  fun testSimNetLossyAndRetry () =
    let
      val (cCfg, sCfg) = makeConfigs ("sim.quic.test", ["h3"])
      val w = SimNet.world {
        seed = 0w1337,
        latency = (Time.fromMilliseconds (IntInf.fromInt 10), Time.fromMilliseconds (IntInf.fromInt 25)),
        loss = 0.20,   (* 20% UDP packet loss! *)
        reorder = 0.25, (* 25% packet reordering! *)
        mtu = 1400
      }
      val cliIp = Option.valOf (IpAddr.fromString "10.0.0.1")
      val srvIp = Option.valOf (IpAddr.fromString "10.0.0.2")
      val cliHost = SimNet.host (w, {name = "client.test", addresses = [cliIp]})
      val srvHost = SimNet.host (w, {name = "sim.quic.test", addresses = [srvIp]})
      val srvAddr = SockAddr.ip (srvIp, 4433)
      val payload = Byte.stringToBytes (String.concat (List.tabulate (300, fn i => "simnet-lossy-packet-" ^ Int.toString i ^ "\n")))
      val lp = SimNet.loop w

      val srv = NetDriver.using (SimNet.driver (w, srvHost), fn () =>
        Quic.listen (lp, {
          addr = srvAddr,
          tls = sCfg,
          versions = [TlsQuic.quicVersion1, TlsQuic.quicVersion2],
          transportParams = QuicTypes.defaultTransportParams,
          requireRetry = true, (* Exercise stateless Retry under 20% UDP loss + 25% reordering! *)
          onConn = fn _ =>
            let val acc = ByteBuf.new 1024
            in
              fn (c, ev) =>
                case ev of
                  QuicConn.StreamReadable sid =>
                    let val (chunk, fin) = QuicConn.readStream (Quic.loopConn c, sid, 65536)
                        val () = ByteBuf.pushBytes (acc, chunk)
                    in
                      if fin then
                        (QuicConn.writeStream (Quic.loopConn c, sid, ByteBuf.toVector acc, true);
                         ByteBuf.clear acc;
                         Quic.loopFlush c)
                      else ()
                    end
                | QuicConn.StreamFinished sid =>
                    let val (chunk, _) = QuicConn.readStream (Quic.loopConn c, sid, 65536)
                        val () = ByteBuf.pushBytes (acc, chunk)
                    in
                      QuicConn.writeStream (Quic.loopConn c, sid, ByteBuf.toVector acc, true);
                      ByteBuf.clear acc;
                      Quic.loopFlush c
                    end
                | _ => ()
            end
        }))

      (* Direct-style Quic.connect on client host driving the lossy simulated network! *)
      val echoed = NetDriver.using (SimNet.driver (w, cliHost), fn () =>
        let
          val cli = Quic.connect {
            remote = srvAddr,
            host = SOME "sim.quic.test",
            tls = cCfg,
            version = TlsQuic.quicVersion1,
            transportParams = QuicTypes.defaultTransportParams,
            deadline = NetDeadline.after (Time.fromSeconds (IntInf.fromInt 25))
          }
          val sid = QuicConn.openBidiStream (Quic.clientConn cli)
          val () = QuicConn.writeStream (Quic.clientConn cli, sid, payload, true)
          val () = Quic.flush cli
          val res = Quic.readStreamAll (cli, sid, {
            maxBytes = 65536,
            deadline = NetDeadline.after (Time.fromSeconds (IntInf.fromInt 25))
          })
          val sid2 = QuicConn.openBidiStream (Quic.clientConn cli)
          val st = Quic.toStream (cli, sid2)
          val () = NetStream.writeString (st, "via-toStream")
          val () = NetStream.shutdownWrite st
          val res2 = Byte.bytesToString (NetStream.readAll {maxBytes = 65536} st)
          val () = NetStream.close st
          val () = Quic.closeClient (cli, {isApp = false, errorCode = QuicTypes.noError, reason = "done"})
        in (res, res2) end)
      val (echoed, echoed2) = echoed
      val () = NetDriver.using (SimNet.driver (w, srvHost), fn () => Quic.closeServer srv)
    in
      check ("SimNet 20% UDP packet loss + 25% reordering + stateless Retry: full stream echoed intact",
             echoed = payload andalso echoed2 = "via-toStream")
    end

  fun testQuicConnSecurityHardening () =
    let
      val (cCfg, sCfg) = makeConfigs ("sec.quic.local", ["h3"])
      val t0 = Time.fromMilliseconds (IntInf.fromInt 5000)
      val dcid = Word8Vector.fromList [0wx11, 0wx22, 0wx33, 0wx44, 0wx55, 0wx66, 0wx77, 0wx88]
      val scid = Word8Vector.fromList [0wxaa, 0wxbb, 0wxcc, 0wxdd, 0wxee, 0wxff, 0wx01, 0wx02]
      val {clientInitialSecret = cliInitSec, ...} =
        QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val cliInitCipher = QuicCrypto.preparePacketCipher {
        version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = cliInitSec
      }
      fun newFreshSrv () =
        QuicConn.newServer ({
          tls = sCfg, version = TlsQuic.quicVersion1,
          transportParams = QuicTypes.defaultTransportParams,
          rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "sec-srv-rng"),
          addrValidated = false
        }, {clientDcid = dcid, clientScid = scid})

      (* 1. Under-padded client Initial (< 1200 bytes) MUST be ignored by server (RFC 9000 s14.1) *)
      val srv1 = newFreshSrv ()
      val shortInit = QuicPacket.sealProtectedPacket {
        cipher = cliInitCipher, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 0, largestAcked = NONE,
        keyPhase = false, spinBit = false,
        payload = QuicFrame.encodeFrame QuicFrame.Ping, minTotalSize = NONE
      }
      val () = QuicConn.feedDatagram (srv1, shortInit, t0)
      val underPaddedIgnored =
        QuicConn.authenticatedPackets srv1 = 0
        andalso null (QuicConn.pollDatagrams (srv1, t0))
        andalso QuicConn.bytesSentUnvalidated srv1 = 0

      (* 2. Huge CRYPTO offset (2^62 - 10) MUST close with CRYPTO_BUFFER_EXCEEDED without Overflow *)
      val srv2 = newFreshSrv ()
      val hugeCryptoOff = IntInf.- (QuicTypes.maxVarInt, IntInf.fromInt 10)
      val hugeCryptoPkt = QuicPacket.sealProtectedPacket {
        cipher = cliInitCipher, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 0, largestAcked = NONE,
        keyPhase = false, spinBit = false,
        payload = QuicFrame.encodeFrame (QuicFrame.Crypto {offset = hugeCryptoOff, data = Byte.stringToBytes "A"}),
        minTotalSize = SOME 1200
      }
      val () = QuicConn.feedDatagram (srv2, hugeCryptoPkt, t0)
      val cryptoBufClosed =
        QuicConn.isClosed srv2
        andalso List.exists (fn QuicConn.Closed {errorCode, ...} => errorCode = QuicTypes.cryptoBufferExceeded | _ => false)
                  (QuicConn.pollEvents srv2)

      (* 3. Optimistic/fake ACK for unsent packet number MUST close with PROTOCOL_VIOLATION *)
      val srv3 = newFreshSrv ()
      val fakeAckPkt = QuicPacket.sealProtectedPacket {
        cipher = cliInitCipher, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 0, largestAcked = NONE,
        keyPhase = false, spinBit = false,
        payload = QuicFrame.encodeFrame (QuicFrame.Ack {
          largest = IntInf.fromInt 99, delay = IntInf.fromInt 0,
          firstRange = IntInf.fromInt 0, ranges = [], ecn = NONE
        }),
        minTotalSize = SOME 1200
      }
      val () = QuicConn.feedDatagram (srv3, fakeAckPkt, t0)
      val fakeAckClosed =
        QuicConn.isClosed srv3
        andalso List.exists (fn QuicConn.Closed {errorCode, ...} => errorCode = QuicTypes.protocolViolation | _ => false)
                  (QuicConn.pollEvents srv3)

      (* 4. Constant-time Stateless Reset closes client silently without emitting packets (RFC 9000 s10.3) *)
      val resetTok = Word8Vector.tabulate (16, fn i => Word8.fromInt (0xA0 + i))
      val tp0 = QuicTypes.defaultTransportParams
      val srvTpWithReset : QuicTypes.transport_params = {
        originalDcid = NONE,
        maxIdleTimeoutMs = #maxIdleTimeoutMs tp0,
        statelessResetToken = SOME resetTok,
        maxUdpPayloadSize = #maxUdpPayloadSize tp0,
        initialMaxData = #initialMaxData tp0,
        initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal tp0,
        initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote tp0,
        initialMaxStreamDataUni = #initialMaxStreamDataUni tp0,
        initialMaxStreamsBidi = #initialMaxStreamsBidi tp0,
        initialMaxStreamsUni = #initialMaxStreamsUni tp0,
        ackDelayExponent = #ackDelayExponent tp0,
        maxAckDelayMs = #maxAckDelayMs tp0,
        disableActiveMigration = false,
        activeConnectionIdLimit = 4,
        initialSourceCid = NONE,
        retrySourceCid = NONE,
        maxDatagramFrameSize = #maxDatagramFrameSize tp0
      }
      val cli4 = QuicConn.newClient {
        tls = cCfg, host = SOME "sec.quic.local", version = TlsQuic.quicVersion1,
        transportParams = tp0, rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "reset-cli")
      }
      val t = ref t0
      fun tick ms = (t := Time.+ (!t, Time.fromMilliseconds (IntInf.fromInt ms)); !t)
      val d0s = QuicConn.pollDatagrams (cli4, !t)
      val h0 = Option.valOf (QuicPacket.peekHeader {bytes = hd d0s, shortDcidLen = 8})
      val srv4 = QuicConn.newServer ({
        tls = sCfg, version = TlsQuic.quicVersion1, transportParams = srvTpWithReset,
        rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "reset-srv"), addrValidated = true
      }, {clientDcid = #dcid h0, clientScid = Option.valOf (#scid h0)})
      val () = List.app (fn d => QuicConn.feedDatagram (srv4, d, tick 5)) d0s
      fun pump4 0 = ()
        | pump4 k =
            let
              val os = QuicConn.pollDatagrams (srv4, !t)
              val () = List.app (fn d => QuicConn.feedDatagram (cli4, d, tick 5)) os
              val oc = QuicConn.pollDatagrams (cli4, !t)
              val () = List.app (fn d => QuicConn.feedDatagram (srv4, d, tick 5)) oc
            in if null os andalso null oc then () else pump4 (k - 1) end
      val () = pump4 20
      val _ = QuicConn.pollEvents cli4
      val statelessResetPkt = Word8Vector.concat [
        Word8Vector.fromList [0wx43, 0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8, 0w9, 0w10, 0w11, 0w12, 0w13, 0w14, 0w15],
        resetTok
      ]
      val () = QuicConn.feedDatagram (cli4, statelessResetPkt, tick 5)
      val resetClosedSilently =
        QuicConn.isClosed cli4
        andalso null (QuicConn.pollDatagrams (cli4, !t))
        andalso List.exists (fn QuicConn.Closed {reason, ...} => reason = "stateless reset" | _ => false)
                  (QuicConn.pollEvents cli4)

      (* 5. Server original_destination_connection_id mismatch rejected with TRANSPORT_PARAMETER_ERROR (RFC 9000 s7.3) *)
      val cli5 = QuicConn.newClient {
        tls = cCfg, host = SOME "sec.quic.local", version = TlsQuic.quicVersion1,
        transportParams = tp0, rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "cid-cli")
      }
      val d5s = QuicConn.pollDatagrams (cli5, tick 5)
      val h5 = Option.valOf (QuicPacket.peekHeader {bytes = hd d5s, shortDcidLen = 8})
      val badOrigTp : QuicTypes.transport_params = {
        originalDcid = SOME (Word8Vector.fromList [0wxDE, 0wxAD, 0wxBE, 0wxEF, 0w0, 0w0, 0w0, 0w1]),
        maxIdleTimeoutMs = #maxIdleTimeoutMs tp0,
        statelessResetToken = NONE,
        maxUdpPayloadSize = #maxUdpPayloadSize tp0,
        initialMaxData = #initialMaxData tp0,
        initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal tp0,
        initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote tp0,
        initialMaxStreamDataUni = #initialMaxStreamDataUni tp0,
        initialMaxStreamsBidi = #initialMaxStreamsBidi tp0,
        initialMaxStreamsUni = #initialMaxStreamsUni tp0,
        ackDelayExponent = #ackDelayExponent tp0,
        maxAckDelayMs = #maxAckDelayMs tp0,
        disableActiveMigration = false,
        activeConnectionIdLimit = 4,
        initialSourceCid = NONE,
        retrySourceCid = NONE,
        maxDatagramFrameSize = #maxDatagramFrameSize tp0
      }
      val srv5 = QuicConn.newServer ({
        tls = sCfg, version = TlsQuic.quicVersion1, transportParams = badOrigTp,
        rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "cid-srv"), addrValidated = true
      }, {clientDcid = #dcid h5, clientScid = Option.valOf (#scid h5)})
      val () = List.app (fn d => QuicConn.feedDatagram (srv5, d, tick 5)) d5s
      val s5s = QuicConn.pollDatagrams (srv5, !t)
      val () = List.app (fn d => QuicConn.feedDatagram (cli5, d, tick 5)) s5s
      val origCidMismatchClosed =
        QuicConn.isClosed cli5
        andalso List.exists (fn QuicConn.Closed {errorCode, ...} => errorCode = QuicTypes.transportParameterError | _ => false)
                  (QuicConn.pollEvents cli5)
    in
      check ("Under-padded (<1200B) client Initial discarded without amplification credit", underPaddedIgnored);
      check ("Huge CRYPTO offset (2^62-10) closes with CRYPTO_BUFFER_EXCEEDED without Overflow", cryptoBufClosed);
      check ("Optimistic ACK for unsent packet closes with PROTOCOL_VIOLATION", fakeAckClosed);
      check ("Stateless Reset closes client silently with zero reply packets", resetClosedSilently);
      check ("Mismatched original_destination_connection_id rejected with TRANSPORT_PARAMETER_ERROR", origCidMismatchClosed)
    end

  val tests =
    Test.describe "quic/handshake_simnet"
      [Test.it "quic-v1-and-v2-sans-io" testQuicV1AndV2,
       Test.it "quic-conn-security-hardening" testQuicConnSecurityHardening,
       Test.it "simnet-20pct-loss-and-retry" testSimNetLossyAndRetry]
end

structure QuicHandshakeSimNetMain = Main (struct val name = "quic/handshake_simnet" val tests = QuicHandshakeSimNetTests.tests end)
val () = QuicHandshakeSimNetMain.main ()
