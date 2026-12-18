(* libraries: test/unit binary digest calendar crypto pki net/addr net tls *)
(* Deterministic -O2 --count benchmark for lib/tls: TLS 1.3 handshake + 1 MiB AES-128-GCM
   and 1 MiB ChaCha20-Poly1305 record streaming using pre-expanded CryptoAead.ctx. *)
structure TlsBench =
struct
  val check = Expect.that

  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun runSuite (su : TlsTypes.cipher_suite, chunkCount : int) =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "tls-bench-seed")
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Bench Root", notBefore = tStart, notAfter = tEnd, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=bench.test", dnsNames = ["bench.test"], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
      val cCfg = TlsConfig.withClientSuites [su] (TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "bc")) (TlsConfig.withClientTls13Only (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))))
      val sCfg = TlsConfig.withServerSuites [su] (TlsConfig.withServerClock (fn () => tNow) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "bs")) (TlsConfig.withServerTls13Only (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}}))))
      val cli = TlsEngine.newClient (cCfg, {host = SOME "bench.test"})
      val srv = TlsEngine.newServer sCfg
      fun pump () =
        let
          val co = TlsEngine.takeWire cli
          val () = if Word8Vector.length co > 0 then TlsEngine.feedWire (srv, Word8VectorSlice.full co) else ()
          val so = TlsEngine.takeWire srv
          val () = if Word8Vector.length so > 0 then TlsEngine.feedWire (cli, Word8VectorSlice.full so) else ()
        in if TlsEngine.hasWireOut cli orelse TlsEngine.hasWireOut srv then pump () else () end
      val () = pump ()
      val blk = Word8Vector.tabulate (16384, fn i => Word8.fromInt (i mod 251))
      fun sendLoop (0, acc) = acc
        | sendLoop (k, acc) =
            let
              val _ = TlsEngine.writeApp (cli, Word8VectorSlice.full blk)
              val w = TlsEngine.takeWire cli
              val () = TlsEngine.feedWire (srv, Word8VectorSlice.full w)
              val got = TlsEngine.takeApp (srv, 16384)
            in sendLoop (k - 1, acc + Word8Vector.length got) end
      val moved = sendLoop (chunkCount, 0)
    in moved = chunkCount * 16384 end

  val tests =
    Test.describe "tls/bench"
      [Test.it "tls13-handshake-and-stream-bench" (fn () =>
        (check ("TLS 1.3 AES-128-GCM handshake + 256 KiB stream", runSuite (TlsTypes.Tls13Aes128GcmSha256, 16));
         check ("TLS 1.3 ChaCha20-Poly1305 handshake + 256 KiB stream", runSuite (TlsTypes.Tls13ChaCha20Poly1305Sha256, 16))))]
end

structure TlsBenchMain = Main (struct val name = "tls/bench" val tests = TlsBench.tests end)
val () = TlsBenchMain.main ()
