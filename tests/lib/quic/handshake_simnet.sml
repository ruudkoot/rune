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

  val tests =
    Test.describe "quic/handshake_simnet"
      [Test.it "quic-v1-and-v2-sans-io" testQuicV1AndV2,
       Test.it "simnet-20pct-loss-and-retry" testSimNetLossyAndRetry]
end

structure QuicHandshakeSimNetMain = Main (struct val name = "quic/handshake_simnet" val tests = QuicHandshakeSimNetTests.tests end)
val () = QuicHandshakeSimNetMain.main ()
