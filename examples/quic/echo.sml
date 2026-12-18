(* Example: QUIC v1 loopback echo client and server over NetLoop. *)
structure QuicEchoExample =
struct
  fun makeConfigs () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "example-quic-echo")
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=QUIC Echo CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=localhost", dnsNames = ["localhost"],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cCfg = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientAlpn ["echo"] (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))
      val sCfg = TlsConfig.withServerAlpn ["echo"] (TlsConfig.server {identity = {chain = [sc], privateKey = sk}})
    in (cCfg, sCfg) end

  fun main () =
    let
      val (cCfg, sCfg) = makeConfigs ()
      val lp = NetLoop.create ()
      val srv = Quic.listen (lp, {
        addr = SockAddr.ip (IpAddr.loopbackV4, 0),
        tls = sCfg, versions = [TlsQuic.quicVersion1],
        transportParams = QuicTypes.defaultTransportParams, requireRetry = false,
        onConn = fn _ => fn (lc, ev) =>
          case ev of
            QuicConn.StreamReadable sid =>
              let val (ch, fin) = QuicConn.readStream (Quic.loopConn lc, sid, 4096)
              in QuicConn.writeStream (Quic.loopConn lc, sid, ch, fin); Quic.loopFlush lc end
          | QuicConn.StreamFinished sid =>
              let val (ch, _) = QuicConn.readStream (Quic.loopConn lc, sid, 4096)
              in QuicConn.writeStream (Quic.loopConn lc, sid, ch, true); Quic.loopFlush lc end
          | _ => ()
      })
      val acc = ByteBuf.new 64
      val sent = ref false
      val cli = Quic.loopConnect (lp, {
        remote = Quic.serverAddr srv, host = SOME "localhost", tls = cCfg,
        version = TlsQuic.quicVersion1, transportParams = QuicTypes.defaultTransportParams,
        onEvent = fn (lc, ev) =>
          case ev of
            QuicConn.HandshakeComplete _ =>
              if not (!sent) then
                let val () = sent := true
                    val sid = QuicConn.openBidiStream (Quic.loopConn lc)
                in QuicConn.writeStream (Quic.loopConn lc, sid, Byte.stringToBytes "Hello QUIC!", true); Quic.loopFlush lc end
              else ()
          | QuicConn.StreamReadable sid =>
              let val (ch, fin) = QuicConn.readStream (Quic.loopConn lc, sid, 4096)
              in ByteBuf.pushBytes (acc, ch); if fin then NetLoop.stop lp else () end
          | QuicConn.StreamFinished sid =>
              let val (ch, _) = QuicConn.readStream (Quic.loopConn lc, sid, 4096)
              in ByteBuf.pushBytes (acc, ch); NetLoop.stop lp end
          | _ => ()
      })
      val () = NetLoop.runUntil (lp, NetDeadline.after (Time.fromSeconds (IntInf.fromInt 5)))
      val () = Quic.loopClose (cli, {isApp = false, errorCode = QuicTypes.noError, reason = "bye"})
      val () = Quic.closeServer srv
    in
      print ("echoed: " ^ Byte.bytesToString (ByteBuf.toVector acc) ^ "\n")
    end
end
val () = QuicEchoExample.main ()
