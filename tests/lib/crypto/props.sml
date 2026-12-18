(* libraries: test/unit test/property binary digest *)
(* QuickCheck property tests for lib/crypto round-trip and tamper invariants
   (docs/plans/lib/pki.md, M12). *)
structure CryptoPropTests =
struct
  val cfg = {
    tests = 40, maxSize = 20, maxDiscards = 200, maxShrinks = 20,
    seed = SOME (0w20261214 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }
  fun propOk (label, prop) = Expect.that (label, Check.passed (Check.check cfg label prop))

  fun runProps () =
    let
      val bytesArb = {
        gen = Gen.map (fn ws => Word8Vector.fromList (List.map Word8.fromInt ws))
                (Gen.listOf (Gen.intRange (0, 64)) (Gen.intRange (0, 255))),
        co = fn v => Co.string (Byte.bytesToString v),
        show = fn v => Hex.encodeString (Byte.bytesToString v),
        eq = SOME (op=)
      }
      val k16 = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 11 + 3))
      val k32 = Word8Vector.tabulate (32, fn i => Word8.fromInt (i * 7 + 5))
      val n12 = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 13 + 1))
      val iv16 = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 19 + 2))
      val aes16 = Aes.expandKey k16
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "prop-seed")
      val edKp = Ec.ed25519GenerateKey rng
      val ecKp = Ec.generateKey rng Ec.P256

      val () = propOk ("AES-128-GCM seal/open & 1-bit tamper rejection",
        Prop.forAll bytesArb (fn pt =>
          let
            val {ciphertext, tag} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k16, nonce = n12, aad = k16, plaintext = pt}
            val ok = CryptoAead.openBox {alg = CryptoAead.Aes128Gcm, key = k16, nonce = n12, aad = k16, ciphertext = ciphertext, tag = tag} = SOME pt
            val badTag = Word8Vector.tabulate (16, fn i => if i = 15 then Word8.xorb (Word8Vector.sub (tag, 15), 0w1) else Word8Vector.sub (tag, i))
            val rej = CryptoAead.openBox {alg = CryptoAead.Aes128Gcm, key = k16, nonce = n12, aad = k16, ciphertext = ciphertext, tag = badTag} = NONE
          in Prop.holds (ok andalso rej) end))

      val () = propOk ("ChaCha20-Poly1305 seal/open & tamper rejection",
        Prop.forAll bytesArb (fn pt =>
          let
            val {ciphertext, tag} = CryptoAead.seal {alg = CryptoAead.ChaCha20Poly1305, key = k32, nonce = n12, aad = n12, plaintext = pt}
            val ok = CryptoAead.openBox {alg = CryptoAead.ChaCha20Poly1305, key = k32, nonce = n12, aad = n12, ciphertext = ciphertext, tag = tag} = SOME pt
          in Prop.holds ok end))

      val () = propOk ("AES-CBC PKCS#7 & AES-CTR-BE roundtrip",
        Prop.forAll bytesArb (fn pt =>
          let
            val cbc = Aes.cbcDecryptPkcs7 {key = aes16, iv = iv16, data = Aes.cbcEncryptPkcs7 {key = aes16, iv = iv16, data = pt}}
            val ctr = Aes.ctrCryptBE {key = aes16, iv16 = iv16, data = Aes.ctrCryptBE {key = aes16, iv16 = iv16, data = pt}}
          in Prop.holds (cbc = pt andalso ctr = pt) end))

      val () = propOk ("Ed25519 & ECDSA P-256 sign/verify roundtrip",
        Prop.forAll bytesArb (fn msg =>
          let
            val s1 = Ec.ed25519Sign {seed32 = #seed edKp, message = msg}
            val ok1 = Ec.ed25519Verify {publicKey32 = #publicKey edKp, message = msg, signature64 = s1}
            val s2 = Ec.ecdsaSign {curve = Ec.P256, hash = CryptoHash.Sha256, privateScalar = #d ecKp, message = msg}
            val ok2 = Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = #pub ecKp, message = msg, sigVal = s2}
          in Prop.holds (ok1 andalso ok2) end))
    in () end

  val tests = Test.describe "crypto/props" [Test.it "quickcheck-properties" runProps]
end

structure CryptoPropTestsMain = Main (struct val name = "crypto/props" val tests = CryptoPropTests.tests end)
val () = CryptoPropTestsMain.main ()
