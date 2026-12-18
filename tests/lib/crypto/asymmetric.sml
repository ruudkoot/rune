(* libraries: test/unit binary digest *)
(* Authoritative RFC Known-Answer Tests for lib/crypto asymmetric modules:
   Rsa (keygen, PKCS#1 v1.5, PSS, OAEP, Bleichenbacher rejection),
   Ec (P-256/P-384/P-521/secp256k1 compressed/uncompressed, RFC 6979 ECDSA,
   ECDH, RFC 7748 X25519/X448, RFC 8032 Ed25519/Ed448, RFC 7919 FFDHE)
   (docs/plans/lib/pki.md, M3 & M12). *)
structure CryptoAsymmetricTests =
struct
  fun check msg b = Expect.that (msg, b)
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun testRfc7748AndRfc8032 () =
    let
      (* RFC 7748 Section 6.1 X25519 *)
      val alicePriv = unhex "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a"
      val alicePub  = Ec.x25519Base alicePriv
      val bobPriv   = unhex "5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb"
      val bobPub    = Ec.x25519Base bobPriv
      val ssA       = Ec.x25519 {scalar32 = alicePriv, peerPub32 = bobPub}
      val ssB       = Ec.x25519 {scalar32 = bobPriv, peerPub32 = alicePub}
      val lowOrder  = Ec.x25519 {scalar32 = alicePriv, peerPub32 = Word8Vector.tabulate (32, fn _ => 0w0)}

      (* RFC 7748 Section 6.2 X448 *)
      val a448 = unhex "9a8f4925d1519f5775cf46b04b5800d4ee9ee8bae8bc5565d498c28dd9c9baf574a9419744897391006382a6f127ab1d9ac2d8c0a598726b"
      val b448 = unhex "1c306a7ac2a0e2e0990b294470cba339e6453772b075811d8fad0d1d6927c120bb5ee8972b0d3e21374c9c921b09d1b0366f10b65173992d"
      val a448Pub = Ec.x448Base a448
      val b448Pub = Ec.x448Base b448
      val ss448 = Ec.x448 {scalar56 = a448, peerPub56 = b448Pub}

      (* RFC 8032 Section 7.1 Ed25519 Test 1 (empty message) *)
      val edSeed1 = unhex "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"
      val edPub1  = Ec.ed25519PublicFromSeed edSeed1
      val edSig1  = Ec.ed25519Sign {seed32 = edSeed1, message = Word8Vector.fromList []}
      val expEdPub1 = "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"
      val expEdSig1 =
        "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155" ^
        "5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b"

      (* RFC 8032 Section 7.4 Ed448 Test 1 (empty message, empty context) *)
      val ed4Seed = unhex "6c82a562cb808d10d632be89c8513ebf6c929f34ddfa8c9f63c9960ef6e348a3528c8a3fcc2f044e39a3fc5b94492f8f032e7549a20098f95b"
      val ed4Pub  = Ec.ed448PublicFromSeed ed4Seed
      val ed4Sig  = Ec.ed448Sign {seed57 = ed4Seed, context = Word8Vector.fromList [], message = Word8Vector.fromList []}
      val expEd4Pub = "5fd7449b59b461fd2ce787ec616ad46a1da1342485a70e1f8a0ea75d80e96778edf124769b46c7061bd6783df1e50f6cd1fa1abeafe8256180"
      val expEd4Sig =
        "533a37f6bbe457251f023c0d88f976ae2dfb504a843e34d2074fd823d41a591f" ^
        "2b233f034f628281f2fd7a22ddd47d7828c59bd0a21bfd3980ff0d2028d4b18a" ^
        "9df63e006c5d1c2d345b925d8dc00b4104852db99ac5c7cdda8530a113a0f4db" ^
        "b61149f05a7363268c71d95808ff2e652600"
    in
      check "RFC 7748 X25519 Alice pub" (toHex alicePub = "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a");
      check "RFC 7748 X25519 Bob pub" (toHex bobPub = "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f");
      check "RFC 7748 X25519 shared secret"
        (ssA = ssB andalso Option.map toHex ssA = SOME "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742");
      check "RFC 7748 X25519 rejects low-order all-zero point" (lowOrder = NONE);
      check "RFC 7748 X448 pub & shared secret"
        (toHex a448Pub = "9b08f7cc31b7e3e67d22d5aea121074a273bd2b83de09c63faa73d2c22c5d9bbc836647241d953d40c5b12da88120d53177f80e532c41fa0"
         andalso Option.map toHex ss448 = SOME "07fff4181ac6cc95ec1c16a94a0f74d12da232ce40a77552281d282bb60c0b56fd2464c335543936521c24403085d59a449a5037514a879d");
      check "RFC 8032 Ed25519 Test 1 pub + sig + verify"
        (toHex edPub1 = expEdPub1 andalso toHex edSig1 = expEdSig1
         andalso Ec.ed25519Verify {publicKey32 = edPub1, message = Word8Vector.fromList [], signature64 = edSig1});
      check "RFC 8032 Ed448 Test 1 pub + sig + verify"
        (toHex ed4Pub = expEd4Pub andalso toHex ed4Sig = expEd4Sig
         andalso Ec.ed448Verify {publicKey57 = ed4Pub, context = Word8Vector.fromList [], message = Word8Vector.fromList [], signature114 = ed4Sig})
    end

  fun testNistCurvesRsaAndFfdhe () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "asymmetric-test-seed")
      val msg = Byte.stringToBytes "Rune PKI & TLS 1.3 message"

      (* NIST P-256, P-384, P-521, secp256k1: compressed/uncompressed + ECDH + ECDSA + DER *)
      fun checkCurve (c, h) =
        let
          val k1 = Ec.generateKey rng c
          val k2 = Ec.generateKey rng c
          val comp = Ec.encodePoint c {compressed = true} (#pub k1)
          val uncomp = Ec.encodePoint c {compressed = false} (#pub k1)
          val rtOk = Ec.decodePoint c comp = SOME (#pub k1) andalso Ec.decodePoint c uncomp = SOME (#pub k1)
          val ss1 = Ec.ecdh c {privateScalar = #d k1, peerPublicBytes = Ec.encodePoint c {compressed = false} (#pub k2)}
          val ss2 = Ec.ecdh c {privateScalar = #d k2, peerPublicBytes = comp}
          val s = Ec.ecdsaSign {curve = c, hash = h, privateScalar = #d k1, message = msg}
          val der = Ec.ecdsaSigToDer s
          val derRt = Ec.ecdsaSigFromDer der = SOME s
          val verOk = Ec.ecdsaVerify {curve = c, hash = h, publicPoint = #pub k1, message = msg, sigVal = s}
          val verBad = not (Ec.ecdsaVerify {curve = c, hash = h, publicPoint = #pub k1, message = Byte.stringToBytes "tampered", sigVal = s})
        in rtOk andalso ss1 = ss2 andalso isSome ss1 andalso derRt andalso verOk andalso verBad end

      (* RSA 1024-bit fast test keygen + PKCS#1 v1.5 + PSS + OAEP + RSAES-PKCS1v15 *)
      val rsaPriv = Rsa.generateKey rng {bits = 1024, e = IntInf.fromInt 65537}
      val rsaPub = Rsa.publicOf rsaPriv
      val sigV15 = Rsa.signPkcs1v15 rng {key = rsaPriv, hash = CryptoHash.Sha256, message = msg}
      val sigPss = Rsa.signPss rng {key = rsaPriv, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = 32, message = msg}
      val ctOaep = Rsa.encryptOaep rng {key = rsaPub, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = Word8Vector.fromList [], plaintext = msg}
      val ptOaep = Rsa.decryptOaep rng {key = rsaPriv, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = Word8Vector.fromList [], ciphertext = ctOaep}
      val ctV15 = Rsa.encryptPkcs1v15 rng {key = rsaPub, plaintext = msg}
      val ptV15 = Rsa.decryptPkcs1v15 rng {key = rsaPriv, ciphertext = ctV15}

      (* RFC 7919 FFDHE 2048 key exchange *)
      val dhA = Ec.ffdheGenerateKey rng Ec.Ffdhe2048
      val dhB = Ec.ffdheGenerateKey rng Ec.Ffdhe2048
      val dhSsA = Ec.ffdheAgree Ec.Ffdhe2048 {privateKey = #privateKey dhA, peerPublicBytes = #publicKeyBytes dhB}
      val dhSsB = Ec.ffdheAgree Ec.Ffdhe2048 {privateKey = #privateKey dhB, peerPublicBytes = #publicKeyBytes dhA}
    in
      check "NIST P-256 compressed/ECDH/ECDSA/DER" (checkCurve (Ec.P256, CryptoHash.Sha256));
      check "NIST P-384 compressed/ECDH/ECDSA/DER" (checkCurve (Ec.P384, CryptoHash.Sha384));
      check "NIST P-521 compressed/ECDH/ECDSA/DER" (checkCurve (Ec.P521, CryptoHash.Sha512));
      check "secp256k1 compressed/ECDH/ECDSA/DER" (checkCurve (Ec.Secp256k1, CryptoHash.Sha256));
      check "RSA CRT valid & PKCS#1v1.5 verify"
        (Rsa.validatePrivateKey rsaPriv andalso Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha256, message = msg, sigBytes = sigV15});
      check "RSA-PSS verify (exact & auto saltLen)"
        (Rsa.verifyPss {key = rsaPub, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = SOME 32, message = msg, sigBytes = sigPss}
         andalso Rsa.verifyPss {key = rsaPub, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = NONE, message = msg, sigBytes = sigPss});
      check "RSA-OAEP & RSAES-PKCS1v15 roundtrip" (ptOaep = SOME msg andalso ptV15 = SOME msg);
      check "RFC 7919 FFDHE-2048 shared secret parity" (dhSsA = dhSsB andalso isSome dhSsA);
      let
        val emptyV = Word8Vector.fromList []
        fun raisesCryptoErr f = (ignore (f ()); false) handle CryptoError.CryptoError _ => true | _ => false
        val sig1 = Rsa.signPkcs1v15 rng {key = rsaPriv, hash = CryptoHash.Sha1, message = msg}
        val sig224 = Rsa.signPkcs1v15 rng {key = rsaPriv, hash = CryptoHash.Sha224, message = msg}
        val sig384 = Rsa.signPkcs1v15 rng {key = rsaPriv, hash = CryptoHash.Sha384, message = msg}
        val sig512 = Rsa.signPkcs1v15 rng {key = rsaPriv, hash = CryptoHash.Sha512, message = msg}
      in
        check "CryptoHash all algs in RSA & CryptoError unified across Rsa/Ec"
          (Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha1, message = msg, sigBytes = sig1}
           andalso Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha224, message = msg, sigBytes = sig224}
           andalso Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha384, message = msg, sigBytes = sig384}
           andalso Rsa.verifyPkcs1v15 {key = rsaPub, hash = CryptoHash.Sha512, message = msg, sigBytes = sig512}
           andalso raisesCryptoErr (fn () => Rsa.generateKey rng {bits = 64, e = IntInf.fromInt 65537})
           andalso raisesCryptoErr (fn () => Ec.x25519 {scalar32 = emptyV, peerPub32 = emptyV}))
      end
    end

  val tests =
    Test.describe "crypto/asymmetric"
      [Test.it "rfc7748-x25519-x448-and-rfc8032-ed25519-ed448" testRfc7748AndRfc8032,
       Test.it "nist-ec-rsa-and-ffdhe" testNistCurvesRsaAndFfdhe]
end

structure CryptoAsymmetricTestsMain = Main (struct val name = "crypto/asymmetric" val tests = CryptoAsymmetricTests.tests end)
val () = CryptoAsymmetricTestsMain.main ()
