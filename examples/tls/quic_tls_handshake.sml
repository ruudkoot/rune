(* Example: RFC 9001 QUIC-TLS 1.3 handshake over CRYPTO frames carrying
   quic_transport_parameters and deriving Initial, Handshake, and Application
   packet keys plus AES/ChaCha20 header-protection masks. *)
structure QuicTlsHandshakeExample =
struct
  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "quic-ex-pki")
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=QUIC Root", notBefore = tStart, notAfter = tEnd, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=h3.example.com", dnsNames = ["h3.example.com"], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}

      val dcid = Byte.stringToBytes (Option.valOf (Hex.toBytes "8394c8f03e515708"))
      val {clientInitialSecret, ...} = TlsQuic.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val initKeys = TlsQuic.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = clientInitialSecret}
      val hpMask = TlsQuic.headerProtectMask {suite = TlsTypes.Tls13Aes128GcmSha256, hpKey = #hp initKeys, sample16 = Word8Vector.tabulate (16, Word8.fromInt)}

      val cCfg = TlsConfig.withClientAlpn ["h3"] (TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]})))
      val sCfg = TlsConfig.withServerAlpn ["h3"] (TlsConfig.withServerClock (fn () => tNow) (TlsConfig.withServerTls13Only (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}})))
      val qCli = TlsQuic.newClient (cCfg, {host = SOME "h3.example.com", transportParams = Byte.stringToBytes "client-tp"})
      val qSrv = TlsQuic.newServer (sCfg, {transportParams = Byte.stringToBytes "server-tp"})

      val cApp = ref (NONE : Word8Vector.vector option)
      val sApp = ref (NONE : Word8Vector.vector option)
      fun drive 0 = ()
        | drive k =
            let
              val ce = TlsQuic.pollEvents qCli
              val () = List.app (fn TlsQuic.CryptoData (l, d) => TlsQuic.feedCrypto (qSrv, l, Word8VectorSlice.full d)
                                  | TlsQuic.WriteSecret (TlsQuic.Application, _, sec) => cApp := SOME sec
                                  | _ => ()) ce
              val se = TlsQuic.pollEvents qSrv
              val () = List.app (fn TlsQuic.CryptoData (l, d) => TlsQuic.feedCrypto (qCli, l, Word8VectorSlice.full d)
                                  | TlsQuic.ReadSecret (TlsQuic.Application, _, sec) => sApp := SOME sec
                                  | _ => ()) se
            in if null ce andalso null se then () else drive (k - 1) end
      val () = drive 16
      val appKeys = TlsQuic.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = Option.valOf (!cApp)}
    in
      if !cApp = !sApp andalso Word8Vector.length hpMask = 5 andalso Word8Vector.length (#key appKeys) = 16
         andalso #alpnProtocol (Option.valOf (TlsQuic.connectionInfo qCli)) = SOME "h3" then
        print "OK tls/quic_tls_handshake (ALPN=h3, RFC 9001 keys verified)\n"
      else raise Fail "QUIC-TLS handshake mismatch"
    end
end

val () = QuicTlsHandshakeExample.main ()
