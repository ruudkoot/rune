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

  fun testRfc6979AndEcWycheproof () =
    let
      fun hexInt s = Option.valOf (StringCvt.scanString (IntInf.scan StringCvt.HEX) s)
      val sample = Byte.stringToBytes "sample"

      (* RFC 6979 Appendix A.2.5 (P-256 / SHA-256) *)
      val d256 = hexInt "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721"
      val s256 = Ec.ecdsaSign {curve = Ec.P256, hash = CryptoHash.Sha256, privateScalar = d256, message = sample}
      val ok256 =
        #r s256 = hexInt "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716"
        andalso #s s256 = hexInt "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8"
        andalso Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = Ec.publicFromScalar Ec.P256 d256, message = sample, sigVal = s256}

      (* RFC 6979 Appendix A.2.6 (P-384 / SHA-384) *)
      val d384 = hexInt "6B9D3DAD2E1B8C1C05B19875B6659F4DE23C3B667BF297BA9AA47740787137D896D5724E4C70A825F872C9EA60D2EDF5"
      val s384 = Ec.ecdsaSign {curve = Ec.P384, hash = CryptoHash.Sha384, privateScalar = d384, message = sample}
      val ok384 =
        #r s384 = hexInt "94edbb92a5ecb8aad4736e56c691916b3f88140666ce9fa73d64c4ea95ad133c81a648152e44acf96e36dd1e80fabe46"
        andalso #s s384 = hexInt "99ef4aeb15f178cea1fe40db2603138f130e740a19624526203b6351d0a3a94fa329c145786e679e7b82c71a38628ac8"
        andalso Ec.ecdsaVerify {curve = Ec.P384, hash = CryptoHash.Sha384, publicPoint = Ec.publicFromScalar Ec.P384 d384, message = sample, sigVal = s384}

      (* RFC 6979 Appendix A.2.7 (P-521 / SHA-512) *)
      val d521 = hexInt "0FAD06DAA62BA3B25D2FB40133DA757205DE67F5BB0018FEE8C86E1B68C7E75CAA896EB32F1F47C70855836A6D16FCC1466F6D8FBEC67DB89EC0C08B0E996B83538"
      val s521 = Ec.ecdsaSign {curve = Ec.P521, hash = CryptoHash.Sha512, privateScalar = d521, message = sample}
      val ok521 =
        #r s521 = hexInt "00c328fafcbd79dd77850370c46325d987cb525569fb63c5d3bc53950e6d4c5f174e25a1ee9017b5d450606add152b534931d7d4e8455cc91f9b15bf05ec36e377fa"
        andalso #s s521 = hexInt "00617cce7cf5064806c467f678d3b4080d6f1cc50af26ca209417308281b68af282623eaa63e5b5c0723d8b8c37ff0777b1a20f8ccb1dccc43997f1ee0e44da4a67a"
        andalso Ec.ecdsaVerify {curve = Ec.P521, hash = CryptoHash.Sha512, publicPoint = Ec.publicFromScalar Ec.P521 d521, message = sample, sigVal = s521}

      (* Invalid-curve / infinity / off-curve / malformed DER rejections *)
      val pub256 = Ec.publicFromScalar Ec.P256 d256
      val offCurvePt = {x = #x pub256, y = IntInf.+ (#y pub256, IntInf.fromInt 1)}
      val offCurveBytes = Ec.encodePoint Ec.P256 {compressed = false} offCurvePt
      val n256 = Ec.curveOrder Ec.P256
      val ecBadRej =
        Ec.decodePoint Ec.P256 offCurveBytes = NONE
        andalso Ec.decodePoint Ec.P256 (Word8Vector.fromList [0w0]) = NONE
        andalso Ec.ecdh Ec.P256 {privateScalar = d256, peerPublicBytes = offCurveBytes} = NONE
        andalso Ec.ecdh Ec.P256 {privateScalar = IntInf.fromInt 0, peerPublicBytes = Ec.encodePoint Ec.P256 {compressed = false} pub256} = NONE
        andalso not (Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = pub256, message = sample, sigVal = {r = IntInf.fromInt 0, s = #s s256}})
        andalso not (Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = pub256, message = sample, sigVal = {r = #r s256, s = n256}})
        andalso not (Ec.ecdsaVerify {curve = Ec.P256, hash = CryptoHash.Sha256, publicPoint = offCurvePt, message = sample, sigVal = s256})
        (* DER: negative integer, trailing byte, non-minimal length *)
        andalso Ec.ecdsaSigFromDer (unhex "3006020180020101") = NONE
        andalso Ec.ecdsaSigFromDer (unhex "300602010102010100") = NONE
        andalso Ec.ecdsaSigFromDer (unhex "308106020101020101") = NONE
    in
      check "RFC 6979 Appendix A.2.5 P-256/SHA-256 KAT" ok256;
      check "RFC 6979 Appendix A.2.6 P-384/SHA-384 KAT" ok384;
      check "RFC 6979 Appendix A.2.7 P-521/SHA-512 KAT" ok521;
      check "EC invalid-curve, infinity, range, and DER malleability rejections" ecBadRej
    end

  fun testX25519Ed25519Ed448Wycheproof () =
    let
      val alicePriv = unhex "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a"
      val alicePub  = Ec.x25519Base alicePriv

      (* RFC 7748 X25519 non-canonical u >= p and MSB-masked u, plus low-order rejections *)
      val uNonCanon9 = unhex "f6ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f"
      val uMsb9      = unhex "0900000000000000000000000000000000000000000000000000000000000080"
      val uPrime     = unhex "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f"
      val uPrimeP1   = unhex "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f"
      val uOne       = Word8Vector.tabulate (32, fn i => if i = 0 then 0w1 else 0w0)
      val x25519EdgeOk =
        Ec.x25519 {scalar32 = alicePriv, peerPub32 = uNonCanon9} = SOME alicePub
        andalso Ec.x25519 {scalar32 = alicePriv, peerPub32 = uMsb9} = SOME alicePub
        andalso Ec.x25519 {scalar32 = alicePriv, peerPub32 = uPrime} = NONE
        andalso Ec.x25519 {scalar32 = alicePriv, peerPub32 = uPrimeP1} = NONE
        andalso Ec.x25519 {scalar32 = alicePriv, peerPub32 = uOne} = NONE

      (* RFC 8032 Section 7.3 Ed25519ph KAT + Ed25519ctx non-empty context rules *)
      val phSeed = unhex "833fe62409237b9d62ec77587520911e9a759cec1d19755b7da901b96dca3d42"
      val phPub  = Ec.ed25519PublicFromSeed phSeed
      val phSig  = Ec.ed25519CtxSign {seed32 = phSeed, context = Word8Vector.fromList [], prehash = true, message = Byte.stringToBytes "abc"}
      val expPhSig =
        "98a70222f0b8121aa9d30f813d683f809e462b469c7ff87639499bb94e6dae41" ^
        "31f85042463c2a355a2003d062adf5aaa10b8c61e636062aaad11c2a26083406"
      val ctxSig = Ec.ed25519CtxSign {seed32 = phSeed, context = Byte.stringToBytes "foo", prehash = false, message = Byte.stringToBytes "abc"}
      val ctxEmptySignRej =
        (ignore (Ec.ed25519CtxSign {seed32 = phSeed, context = Word8Vector.fromList [], prehash = false, message = Byte.stringToBytes "abc"}); false)
        handle CryptoError.CryptoError {code = "ED25519-CTX", ...} => true | _ => false
      val ctxEmptyVerRej = not (Ec.ed25519CtxVerify {publicKey32 = phPub, context = Word8Vector.fromList [], prehash = false, message = Byte.stringToBytes "abc", signature64 = ctxSig})
      val ctxOver255VerRej = not (Ec.ed25519CtxVerify {publicKey32 = phPub, context = Word8Vector.tabulate (256, fn _ => 0w1), prehash = true, message = Byte.stringToBytes "abc", signature64 = phSig})

      (* Ed25519 small-order public key & small-order R forgery rejection (all 8 torsion points!) *)
      val idPt = unhex "0100000000000000000000000000000000000000000000000000000000000000"
      val zeroS = Word8Vector.tabulate (32, fn _ => 0w0)
      val forgedIdSig = Word8Vector.concat [idPt, zeroS]
      val torsionPts = List.map unhex [
        "0100000000000000000000000000000000000000000000000000000000000000",
        "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
        "0000000000000000000000000000000000000000000000000000000000000000",
        "0000000000000000000000000000000000000000000000000000000000000080",
        "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a",
        "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac03fa",
        "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05",
        "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc85"
      ]
      val allTorsionRej = List.all (fn pk =>
        not (Ec.ed25519Verify {publicKey32 = pk, message = Byte.stringToBytes "forged", signature64 = forgedIdSig})
        andalso not (Ec.ed25519Verify {publicKey32 = pk, message = Byte.stringToBytes "forged", signature64 = Word8Vector.concat [pk, zeroS]})) torsionPts
      (* Non-canonical x = 0 with sign = 1 (0100...80) and y >= p (edff...7f) rejected *)
      val nonCanonZeroSign = unhex "0100000000000000000000000000000000000000000000000000000000000080"
      val nonCanonYGeP = unhex "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f"
      val nonCanonRej =
        not (Ec.ed25519Verify {publicKey32 = nonCanonZeroSign, message = Word8Vector.fromList [], signature64 = forgedIdSig})
        andalso not (Ec.ed25519Verify {publicKey32 = nonCanonYGeP, message = Word8Vector.fromList [], signature64 = forgedIdSig})
      (* Malleability S + L rejected *)
      val edSeed1 = unhex "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"
      val edPub1 = Ec.ed25519PublicFromSeed edSeed1
      val edSig1 = Ec.ed25519Sign {seed32 = edSeed1, message = Word8Vector.fromList []}
      val edL = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w252), Option.valOf (StringCvt.scanString (IntInf.scan StringCvt.HEX) "14def9dea2f79cd65812631a5cf5d3ed"))
      val sOrig = BigIntCrypto.os2ipLE (Word8VectorSlice.vector (Word8VectorSlice.slice (edSig1, 32, SOME 32)))
      val malleableSig = Word8Vector.concat [Word8VectorSlice.vector (Word8VectorSlice.slice (edSig1, 0, SOME 32)),
                                             BigIntCrypto.i2ospLE (IntInf.+ (sOrig, edL), 32)]
      val malleabilityRej = not (Ec.ed25519Verify {publicKey32 = edPub1, message = Word8Vector.fromList [], signature64 = malleableSig})

      (* Ed448 small-order identity key rejection + non-empty context roundtrip *)
      val ed4Id = Word8Vector.tabulate (57, fn i => if i = 0 then 0w1 else 0w0)
      val ed4Forged = Word8Vector.concat [ed4Id, Word8Vector.tabulate (57, fn _ => 0w0)]
      val ed4SmallRej = not (Ec.ed448Verify {publicKey57 = ed4Id, context = Word8Vector.fromList [], message = Byte.stringToBytes "forged", signature114 = ed4Forged})
      val ed4Seed = unhex "6c82a562cb808d10d632be89c8513ebf6c929f34ddfa8c9f63c9960ef6e348a3528c8a3fcc2f044e39a3fc5b94492f8f032e7549a20098f95b"
      val ed4Pub = Ec.ed448PublicFromSeed ed4Seed
      val ed4CtxSig = Ec.ed448Sign {seed57 = ed4Seed, context = Byte.stringToBytes "ctx448", message = Byte.stringToBytes "msg"}
      val ed4CtxOk =
        Ec.ed448Verify {publicKey57 = ed4Pub, context = Byte.stringToBytes "ctx448", message = Byte.stringToBytes "msg", signature114 = ed4CtxSig}
        andalso not (Ec.ed448Verify {publicKey57 = ed4Pub, context = Byte.stringToBytes "other", message = Byte.stringToBytes "msg", signature114 = ed4CtxSig})
        andalso not (Ec.ed448Verify {publicKey57 = ed4Pub, context = Word8Vector.tabulate (256, fn _ => 0w1), message = Byte.stringToBytes "msg", signature114 = ed4CtxSig})
    in
      check "RFC 7748 X25519 non-canonical u>=p, MSB mask, and low-order rejections" x25519EdgeOk;
      check "RFC 8032 Ed25519ph KAT + Ed25519ctx context enforcement"
        (toHex phPub = "ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf"
         andalso toHex phSig = expPhSig
         andalso Ec.ed25519CtxVerify {publicKey32 = phPub, context = Word8Vector.fromList [], prehash = true, message = Byte.stringToBytes "abc", signature64 = phSig}
         andalso Ec.ed25519CtxVerify {publicKey32 = phPub, context = Byte.stringToBytes "foo", prehash = false, message = Byte.stringToBytes "abc", signature64 = ctxSig}
         andalso ctxEmptySignRej andalso ctxEmptyVerRej andalso ctxOver255VerRej);
      check "Ed25519 rejects all 8 small-order torsion keys, non-canonical points, and S+L malleability"
        (allTorsionRej andalso nonCanonRej andalso malleabilityRej);
      check "Ed448 rejects small-order identity key & enforces context" (ed4SmallRej andalso ed4CtxOk)
    end

  fun testRsaWycheproofAndFfdheParity () =
    let
      fun hexInt s = Option.valOf (StringCvt.scanString (IntInf.scan StringCvt.HEX) s)
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "rsa-wycheproof-seed")

      (* 1025-bit RSA-PSS key (modBits == 1 mod 8, OpenSSL/cryptography parity!) *)
      val n1025 = hexInt "19f0bb54aaffece228052ac3f27d73e4af88c1e28a61fbcf90e777d76873d5a5901f12584b5d2d1e23ab7c0e18d50d4cc147013800a48febcf6b262d08dc6d8955ef27183f3a9a6f674e36f8950a630985a4d3301d9a5ebc40e94dce11aa05c007db7f513996a7333265b5872fc937892d2af49d2a74e2a19c7bd5247367264fb"
      val p1025 = hexInt "1c03e74ff754a6c07f0d0c0fa6eac211e3bf66a26f406c2cc6dccb6838fe866040d259adb1354f3b61895ca3e1b7d7cbbe793fd75bd6185fe6dbd6215e5167015"
      val q1025 = hexInt "ed0a372261a92fb3d32a573c848a3b821682a0242b0bd968420cf0d19c4d138f77f42bca443be2e929e57c4a8bb404a107afc9c4e232a1702ee6bc9aa943b4cf"
      val d1025 = hexInt "4135fcb90c67f3895632272011296f7f260815e0fb20f777063fddf596901c36e9e832a5e44f886c8c1f3cedf35f24e01fc1f03e68df492ef56fd7b8bedde43f402cd57771dd646c47496a16e5d9612b924752524b8443b6da027e0a4b5e7dcef34d1f2c71aa3840c047ff689b1bb654c033af2425eaa2eab3edd4be32110559"
      val priv1025 = Rsa.fromCrt {n = n1025, e = IntInf.fromInt 65537, d = d1025, p = p1025, q = q1025}
      val pub1025 = Rsa.publicOf priv1025
      val msgPss = Byte.stringToBytes "modBits == 1 (mod 8) Wycheproof PSS edge case"
      val osslPssSig = unhex "00c1d38dac1496ac8c9fdbcee0365a2780b8fb7d66a5e3c3007cfa28fe2520c683c1a13a099b91d7a028ff9a48e46f3ee4c269ff797ca0fb6222be00e0d2581d4a51442bf7a92fc5486d43bfec15d9d2e8adc4d2a5704661837e4d9f9e84dbc0989eda0854adfb12209344352a3de8be7bf1d3516485d932094228d805c5790c48"
      val ownPssSig = Rsa.signPss rng {key = priv1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = 32, message = msgPss}
      val pss1025Ok =
        Rsa.keyBits pub1025 = 1025
        andalso Rsa.validatePrivateKey priv1025
        andalso Rsa.verifyPss {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = SOME 32, message = msgPss, sigBytes = osslPssSig}
        andalso Rsa.verifyPss {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = NONE, message = msgPss, sigBytes = osslPssSig}
        andalso not (Rsa.verifyPss {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = SOME 20, message = msgPss, sigBytes = osslPssSig})
        andalso not (Rsa.verifyPss {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = SOME ~1, message = msgPss, sigBytes = osslPssSig})
        andalso Rsa.verifyPss {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = SOME 32, message = msgPss, sigBytes = ownPssSig}

      (* RSA public-key validation: reject e=1 forgery, e=2, even n *)
      val forgedEm = Word8Vector.concat [
        Word8Vector.fromList [0wx00, 0wx01],
        Word8Vector.tabulate (129 - 51 - 3, fn _ => 0wxFF),
        Word8Vector.fromList [0wx00],
        unhex "3031300d060960864801650304020105000420",
        Sha256.digest msgPss
      ]
      val badE1Pub = {n = n1025, e = IntInf.fromInt 1}
      val badEvenNPub = {n = IntInf.- (n1025, IntInf.fromInt 1), e = IntInf.fromInt 65537}
      val rsaKeyGuards =
        not (Rsa.verifyPkcs1v15 {key = badE1Pub, hash = CryptoHash.Sha256, message = msgPss, sigBytes = forgedEm})
        andalso not (Rsa.verifyPss {key = badE1Pub, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, saltLen = NONE, message = msgPss, sigBytes = osslPssSig})
        andalso not (Rsa.verifyPkcs1v15 {key = badEvenNPub, hash = CryptoHash.Sha256, message = msgPss, sigBytes = forgedEm})
        andalso ((ignore (Rsa.encryptOaep rng {key = badE1Pub, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = Word8Vector.fromList [], plaintext = Byte.stringToBytes "x"}); false)
                 handle CryptoError.CryptoError {code = "RSA-KEY", ...} => true | _ => false)
        andalso ((ignore (Rsa.encryptPkcs1v15 rng {key = badE1Pub, plaintext = Byte.stringToBytes "x"}); false)
                 handle CryptoError.CryptoError {code = "RSA-KEY", ...} => true | _ => false)

      (* RSA validatePrivateKey p=1 (no Div!), bad d, and Bellcore CRT fault check *)
      val p1Priv : Rsa.private_key = {
        n = n1025, e = IntInf.fromInt 65537, d = d1025,
        p = SOME (IntInf.fromInt 1), q = SOME n1025,
        dP = SOME (IntInf.fromInt 1), dQ = SOME (IntInf.fromInt 1), qInv = SOME (IntInf.fromInt 1)
      }
      val badDPriv : Rsa.private_key = {
        n = n1025, e = IntInf.fromInt 65537, d = IntInf.fromInt 7,
        p = NONE, q = NONE, dP = NONE, dQ = NONE, qInv = NONE
      }
      val badCrtPriv : Rsa.private_key = {
        n = n1025, e = IntInf.fromInt 65537, d = d1025,
        p = #p priv1025, q = #q priv1025,
        dP = SOME (IntInf.+ (Option.valOf (#dP priv1025), IntInf.fromInt 1)),
        dQ = #dQ priv1025, qInv = #qInv priv1025
      }
      val bellcoreCaught =
        (ignore (Rsa.signPkcs1v15 rng {key = badCrtPriv, hash = CryptoHash.Sha256, message = msgPss}); false)
        handle CryptoError.CryptoError {code = "RSA-CRT", ...} => true | _ => false
      val oaepLbl = Byte.stringToBytes "oaep-label"
      val oaepCt = Rsa.encryptOaep rng {key = pub1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = oaepLbl, plaintext = Byte.stringToBytes "secret"}
      val oaepLblOk =
        Rsa.decryptOaep rng {key = priv1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = oaepLbl, ciphertext = oaepCt} = SOME (Byte.stringToBytes "secret")
        andalso Rsa.decryptOaep rng {key = priv1025, hash = CryptoHash.Sha256, mgfHash = CryptoHash.Sha256, label = Byte.stringToBytes "wrong", ciphertext = oaepCt} = NONE

      (* BigIntCrypto.modSqrt edge cases (no infinite loop on odd composite p=9, Domain on even/0, valid Tonelli-Shanks p=17) *)
      val sqrt17Ok =
        case BigIntCrypto.modSqrt (IntInf.fromInt 2, IntInf.fromInt 17) of
          SOME r => IntInf.mod (IntInf.* (r, r), IntInf.fromInt 17) = IntInf.fromInt 2
        | NONE => false
      val sqrtSafe =
        ((ignore (BigIntCrypto.modSqrt (IntInf.fromInt 1, IntInf.fromInt 0)); false) handle Domain => true)
        andalso ((ignore (BigIntCrypto.modSqrt (IntInf.fromInt 1, IntInf.fromInt 4)); false) handle Domain => true)
        andalso BigIntCrypto.modSqrt (IntInf.fromInt 1, IntInf.fromInt 9) = NONE
        andalso sqrt17Ok

      (* RFC 7919 FFDHE 2048 / 3072 / 4096 exact OpenSSL 3.0.13 prime parity! *)
      fun checkFfdhe (g, expPubHash, expSsHash) =
        let
          val bl = Ec.ffdheByteLen g
          val gen2 = BigIntCrypto.i2osp (IntInf.fromInt 2, bl)
          val bad0 = BigIntCrypto.i2osp (IntInf.fromInt 0, bl)
          val bad1 = BigIntCrypto.i2osp (IntInf.fromInt 1, bl)
          val badMax = Word8Vector.tabulate (bl, fn _ => 0wxFF)
          val pubOpt = Ec.ffdheAgree g {privateKey = IntInf.fromInt 12345, peerPublicBytes = gen2}
          val ssOpt =
            case pubOpt of
              SOME pub => Ec.ffdheAgree g {privateKey = IntInf.fromInt 67890, peerPublicBytes = pub}
            | NONE => NONE
          val guardsOk =
            Ec.ffdheAgree g {privateKey = IntInf.fromInt 12345, peerPublicBytes = bad0} = NONE
            andalso Ec.ffdheAgree g {privateKey = IntInf.fromInt 12345, peerPublicBytes = bad1} = NONE
            andalso Ec.ffdheAgree g {privateKey = IntInf.fromInt 12345, peerPublicBytes = badMax} = NONE
            andalso Ec.ffdheAgree g {privateKey = IntInf.fromInt 0, peerPublicBytes = gen2} = NONE
            andalso Ec.ffdheAgree g {privateKey = IntInf.fromInt ~5, peerPublicBytes = gen2} = NONE
        in
          guardsOk
          andalso Option.map (fn v => toHex (Sha256.digest v)) pubOpt = SOME expPubHash
          andalso Option.map (fn v => toHex (Sha256.digest v)) ssOpt = SOME expSsHash
        end
    in
      check "RSA-PSS 1025-bit (modBits == 1 mod 8) OpenSSL parity & saltLen validation" pss1025Ok;
      check "RSA public key validation blocks e=1 forgery and even modulus" rsaKeyGuards;
      check "RSA validatePrivateKey (p=1, bad d), Bellcore CRT fault check, and OAEP label"
        (not (Rsa.validatePrivateKey p1Priv) andalso not (Rsa.validatePrivateKey badDPriv)
         andalso not (Rsa.validatePrivateKey badCrtPriv) andalso bellcoreCaught andalso oaepLblOk);
      check "BigIntCrypto.modSqrt handles p=0, even p, and composite p=9 safely" sqrtSafe;
      check "RFC 7919 FFDHE-2048 OpenSSL prime & agreement parity"
        (checkFfdhe (Ec.Ffdhe2048, "e0f3118955f98f23d2990e51fe76b3270ef00d778a0d8fb31377471861f097d1",
                                   "b6f5707758c199d84bdc152f33c4beb8bd392f8fb261ee14587c1f26b1ecde60"));
      check "RFC 7919 FFDHE-3072 OpenSSL prime & agreement parity"
        (checkFfdhe (Ec.Ffdhe3072, "5cdfe76883264c8e727125070b4f7090ffb965e20f6dacaaf5e083510457e3b9",
                                   "0c1473bbe5c87042d11603c923799d8754b143f152a89c7f44a0d64b5520c7f9"));
      check "RFC 7919 FFDHE-4096 OpenSSL prime & agreement parity"
        (checkFfdhe (Ec.Ffdhe4096, "3359004ed4c725106fb0e2d4e6d542259c4e61aef5bb327228542c1fd83f8268",
                                   "c1332e1d2c5badb259e7c0c6e96100332c3616af64bab2dff70b96a41d73cd33"))
    end

  val tests =
    Test.describe "crypto/asymmetric"
      [Test.it "rfc7748-x25519-x448-and-rfc8032-ed25519-ed448" testRfc7748AndRfc8032,
       Test.it "nist-ec-rsa-and-ffdhe" testNistCurvesRsaAndFfdhe,
       Test.it "rfc6979-and-ec-wycheproof" testRfc6979AndEcWycheproof,
       Test.it "x25519-ed25519-ed448-wycheproof" testX25519Ed25519Ed448Wycheproof,
       Test.it "rsa-wycheproof-and-ffdhe-parity" testRsaWycheproofAndFfdheParity]
end

structure CryptoAsymmetricTestsMain = Main (struct val name = "crypto/asymmetric" val tests = CryptoAsymmetricTests.tests end)
val () = CryptoAsymmetricTestsMain.main ()
