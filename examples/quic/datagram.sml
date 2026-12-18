(* Example: QUIC v2 (RFC 9369) + RFC 9221 unreliable DATAGRAM exchange. *)
structure QuicDatagramExample =
struct
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "example-quic-dgram")
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=QUIC Dgram CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=dgram.local", dnsNames = ["dgram.local"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cTls = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientAlpn ["dgram"] (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))
      val sTls = TlsConfig.withServerAlpn ["dgram"] (TlsConfig.server {identity = {chain = [sc], privateKey = sk}})
      val cli = QuicConn.newClient {
        tls = cTls, host = SOME "dgram.local", version = TlsQuic.quicVersion2,
        transportParams = QuicTypes.defaultTransportParams, rng = rng
      }
      val t = ref (Time.fromMilliseconds (IntInf.fromInt 1000))
      fun tick () = (t := Time.+ (!t, Time.fromMilliseconds (IntInf.fromInt 5)); !t)
      val d0 = QuicConn.pollDatagrams (cli, !t)
      val hdr0 = Option.valOf (QuicPacket.peekHeader {bytes = hd d0, shortDcidLen = 8})
      val srv = QuicConn.newServer ({
        tls = sTls, version = TlsQuic.quicVersion2, transportParams = QuicTypes.defaultTransportParams,
        rng = rng, addrValidated = true
      }, {clientDcid = #dcid hdr0, clientScid = Option.valOf (#scid hdr0)})
      val () = List.app (fn d => QuicConn.feedDatagram (srv, d, tick ())) d0
      fun pump 0 = ()
        | pump k =
            let
              val os = QuicConn.pollDatagrams (srv, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (cli, d, tick ())) os
              val oc = QuicConn.pollDatagrams (cli, tick ())
              val () = List.app (fn d => QuicConn.feedDatagram (srv, d, tick ())) oc
            in if null os andalso null oc then () else pump (k - 1) end
      val () = pump 15
      val () = QuicConn.sendDatagram (cli, Byte.stringToBytes "telemetry:42")
      val () = pump 5
      val got = Option.getOpt (Option.map Byte.bytesToString (QuicConn.recvDatagram srv), "")
    in
      print ("datagram: " ^ got ^ "\n")
    end
end
val () = QuicDatagramExample.main ()
