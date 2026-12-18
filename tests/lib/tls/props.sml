(* libraries: test/unit test/property binary digest calendar crypto pki net/addr net tls *)
(* QuickCheck property tests for TlsWire, TlsRecord, and chunk-boundary fragmentation invariance. *)
structure TlsPropsTests =
struct
  val cfg = {
    tests = 25, maxSize = 32, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261214 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }
  val cfgSmall = {
    tests = 12, maxSize = 32, maxDiscards = 100, maxShrinks = 5,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  val fix =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "tls-props-pki")
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Props CA", notBefore = tStart, notAfter = tEnd, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=prop.test", dnsNames = ["prop.test"], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
    in {store = PkiTrustStore.fromCerts [rc], srvId = {privateKey = sk, chain = [sc]}} end

  fun feedInChunks (e : TlsEngine.engine, data : Word8Vector.vector, step : int) =
    let
      val n = Word8Vector.length data
      val s = Int.max (1, step)
      fun lp off =
        if off >= n then ()
        else
          let val take = Int.min (s, n - off)
          in TlsEngine.feedWire (e, Word8VectorSlice.slice (data, off, SOME take)); lp (off + take) end
    in lp 0 end

  fun testRecordAndFragmentationProperties () =
    let
      val bytesArb : Word8Vector.vector Arb.arb = {
        gen = Gen.map (fn xs => Word8Vector.fromList (List.map Word8.fromInt xs))
                (Gen.listOf (Gen.intRange (0, 128)) (Gen.intRange (0, 255))),
        co = Co.string o Byte.bytesToString,
        show = fn v => Hex.encodeString (Byte.bytesToString v),
        eq = SOME (op=)
      }
      val padArb = Arb.intRange (0, 64)
      val chunkArb = Arb.intRange (1, 73)

      val recProp =
        Prop.forAll (Arb.pair (bytesArb, padArb)) (fn (pt, pad) =>
          let
            val k = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 7 + 3))
            val iv = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 11 + 5))
            val enc = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k, iv = iv}
            val dec = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k, iv = iv}
            val wire = TlsRecord.sealRecord {state = enc, contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = pt, padLen = pad}
            val df = TlsRecord.newDeframer {maxCiphertextLen = TlsRecord.maxTls13CiphertextLen}
            val () = TlsRecord.feedDeframer (df, Word8VectorSlice.full wire)
            val opened = TlsRecord.openRecord {state = dec, maxFragmentLen = 16384, rawRecord = Option.valOf (TlsRecord.nextRecord df)}
          in Prop.holds (#fragment opened = pt andalso #contentType opened = TlsWire.CtApplicationData) end)

      val fragProp =
        Prop.forAll (Arb.pair (bytesArb, chunkArb)) (fn (payload, step) =>
          let
            val cCfg = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "pc")) (TlsConfig.client {trustStore = #store fix}))
            val sCfg = TlsConfig.withServerClock (fn () => tNow) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "ps")) (TlsConfig.server {identity = #srvId fix}))
            val cli = TlsEngine.newClient (cCfg, {host = SOME "prop.test"})
            val srv = TlsEngine.newServer sCfg
            fun pump 0 = ()
              | pump k =
                  let
                    val co = TlsEngine.takeWire cli
                    val () = if Word8Vector.length co > 0 then feedInChunks (srv, co, step) else ()
                    val so = TlsEngine.takeWire srv
                    val () = if Word8Vector.length so > 0 then feedInChunks (cli, so, step) else ()
                  in if TlsEngine.hasWireOut cli orelse TlsEngine.hasWireOut srv then pump (k - 1) else () end
            val () = pump 20
            val _ = TlsEngine.writeApp (cli, Word8VectorSlice.full payload)
            val () = pump 20
            val got = TlsEngine.takeApp (srv, Word8Vector.length payload + 16)
          in Prop.holds (TlsEngine.isEstablished cli andalso TlsEngine.isEstablished srv andalso got = payload) end)
    in
      Expect.that ("Property: TLS 1.3 record seal/open + arbitrary padding roundtrips",
                   Check.passed (Check.check cfg "tls13-record" recProp));
      Expect.that ("Property: TLS 1.3 handshake + data invariant under 1..73B chunk splitting",
                   Check.passed (Check.check cfgSmall "tls13-frag" fragProp))
    end

  val tests =
    Test.describe "tls/props"
      [Test.it "record-and-chunk-fragmentation-props" testRecordAndFragmentationProperties]
end

structure TlsPropsTestsMain = Main (struct val name = "tls/props" val tests = TlsPropsTests.tests end)
val () = TlsPropsTestsMain.main ()
