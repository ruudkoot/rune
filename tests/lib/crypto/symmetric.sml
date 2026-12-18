(* libraries: test/unit binary digest *)
(* Authoritative NIST & RFC Known-Answer Tests for lib/crypto symmetric, AEAD,
   KDF, CSPRNG, and legacy cipher modules (docs/plans/lib/pki.md, M2 & M12). *)
structure CryptoSymmetricTests =
struct
  fun check msg b = Expect.that (msg, b)
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun testAesFips197AndModes () =
    let
      (* FIPS 197 Appendix B AES-128 *)
      val k128 = Aes.expandKey (unhex "2b7e151628aed2a6abf7158809cf4f3c")
      val p128 = unhex "3243f6a8885a308d313198a2e0370734"
      val c128 = Aes.encryptBlock (k128, p128)
      val d128 = Aes.decryptBlock (k128, c128)

      (* FIPS 197 Appendix C.3 AES-256 *)
      val k256 = Aes.expandKey (unhex "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
      val p256 = unhex "00112233445566778899aabbccddeeff"
      val c256 = Aes.encryptBlock (k256, p256)
      val d256 = Aes.decryptBlock (k256, c256)

      (* NIST SP 800-38D GCM Test Case 4 (AES-128, 96-bit IV, AAD + PT) *)
      val gKey = Aes.expandKey (unhex "feffe9928665731c6d6a8f9467308308")
      val gIv  = unhex "cafebabefacedbaddecaf888"
      val gAad = unhex "feedfacedeadbeeffeedfacedeadbeefabaddad2"
      val gPt  = unhex "d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39"
      val gRes = Aes.gcmEncrypt {key = gKey, iv = gIv, aad = gAad, plaintext = gPt}
      val gDec = Aes.gcmDecrypt {key = gKey, iv = gIv, aad = gAad, ciphertext = #ciphertext gRes, tag = #tag gRes}

      (* RFC 3610 Packet Vector #1 (AES-128-CCM, tagLen = 8, nonceLen = 13) *)
      val ccmK = Aes.expandKey (unhex "c0c1c2c3c4c5c6c7c8c9cacbcccdcecf")
      val ccmN = unhex "00000003020100a0a1a2a3a4a5"
      val ccmA = unhex "0001020304050607"
      val ccmP = unhex "08090a0b0c0d0e0f101112131415161718191a1b1c1d1e"
      val ccmR = Aes.ccmEncrypt {key = ccmK, nonce = ccmN, aad = ccmA, plaintext = ccmP, tagLen = 8}
      val ccmD = Aes.ccmDecrypt {key = ccmK, nonce = ccmN, aad = ccmA, ciphertext = #ciphertext ccmR, tag = #tag ccmR}

      (* RFC 3394 Section 4.1 AES-128 Key Wrap *)
      val kwKek = Aes.expandKey (unhex "000102030405060708090a0b0c0d0e0f")
      val kwPt  = unhex "00112233445566778899aabbccddeeff"
      val kwCt  = Aes.keyWrap {kek = kwKek, plaintext = kwPt}
      val kwDec = Aes.keyUnwrap {kek = kwKek, ciphertext = kwCt}

      (* RFC 5649 Section 6 AES-KWP *)
      val kwpKek = Aes.expandKey (unhex "5840df6e29b02af1ab493b705bf16ea1ae8338f4dcc176a8")
      val kwpPt  = unhex "c37b7e6492584340bed12207808941155068f738"
      val kwpCt  = Aes.keyWrapPad {kek = kwpKek, plaintext = kwpPt}
      val kwpDec = Aes.keyUnwrapPad {kek = kwpKek, ciphertext = kwpCt}

      (* CBC PKCS#7 constant-time unpad & bad-pad rejection *)
      val iv16 = unhex "000102030405060708090a0b0c0d0e0f"
      val cbcCt = Aes.cbcEncryptPkcs7 {key = k128, iv = iv16, data = Byte.stringToBytes "Hello PKCS#7!"}
      val cbcPt = Aes.cbcDecryptPkcs7 {key = k128, iv = iv16, data = cbcCt}
      val cbcBad = Word8Vector.tabulate (Word8Vector.length cbcCt, fn i =>
        if i = Word8Vector.length cbcCt - 1 then Word8.xorb (Word8Vector.sub (cbcCt, i), 0w1) else Word8Vector.sub (cbcCt, i))
      val badPadCaught =
        (ignore (Aes.cbcDecryptPkcs7 {key = k128, iv = iv16, data = cbcBad}); false)
        handle CryptoError.CryptoError {code = "AES-PAD", ...} => true
    in
      check "FIPS 197 AES-128 enc/dec" (toHex c128 = "3925841d02dc09fbdc118597196a0b32" andalso d128 = p128);
      check "FIPS 197 AES-256 enc/dec" (toHex c256 = "8ea2b7ca516745bfeafc49904b496089" andalso d256 = p256);
      check "SP 800-38D AES-128-GCM TC4 CT"
        (toHex (#ciphertext gRes) = "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091");
      check "SP 800-38D AES-128-GCM TC4 Tag + decrypt"
        (toHex (#tag gRes) = "5bc94fbc3221a5db94fae95ae7121a47" andalso gDec = gPt);
      check "RFC 3610 AES-128-CCM #1 CT+Tag+decrypt"
        (toHex (#ciphertext ccmR) = "588c979a61c663d2f066d0c2c0f989806d5f6b61dac384"
         andalso toHex (#tag ccmR) = "17e8d12cfdf926e0" andalso ccmD = ccmP);
      check "RFC 3394 AES-128-KW" (toHex kwCt = "1fa68b0a8112b447aef34bd8fb5a7b829d3e862371d2cfe5" andalso kwDec = kwPt);
      check "RFC 5649 AES-192-KWP" (toHex kwpCt = "138bdeaa9b8fa7fc61f97742e72248ee5ae6ae5360d1ae6a5f54f373fa543b6a" andalso kwpDec = kwpPt);
      check "AES-CBC PKCS#7 roundtrip + bad-pad rejected" (cbcPt = Byte.stringToBytes "Hello PKCS#7!" andalso badPadCaught)
    end

  fun testChaCha20Poly1305AndAead () =
    let
      (* RFC 8439 Section 2.8.2 AEAD test vector *)
      val key = unhex "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f"
      val nonce = unhex "070000004041424344454647"
      val aad = unhex "50515253c0c1c2c3c4c5c6c7"
      val pt = Byte.stringToBytes "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it."
      val r = ChaCha20.aeadEncrypt {key = key, nonce12 = nonce, aad = aad, plaintext = pt}
      val dec = ChaCha20.aeadDecrypt {key = key, nonce12 = nonce, aad = aad, ciphertext = #ciphertext r, tag = #tag r}
      val expCt =
        "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d6" ^
        "3dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b36" ^
        "92ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc" ^
        "3ff4def08e4b7a9de576d26586cec64b6116"
      val expTag = "1ae10b594f09e26a7e902ecbd0600691"

      (* All 5 TLS 1.3 CryptoAead suites *)
      val suites = [CryptoAead.Aes128Gcm, CryptoAead.Aes256Gcm, CryptoAead.ChaCha20Poly1305, CryptoAead.Aes128Ccm, CryptoAead.Aes128Ccm8]
      val allSuitesOk = List.all (fn a =>
        let
          val k = Word8Vector.tabulate (CryptoAead.keyLen a, Word8.fromInt)
          val n = Word8Vector.tabulate (CryptoAead.nonceLen a, Word8.fromInt)
          val m = Byte.stringToBytes "TLS 1.3 record payload"
          val {ciphertext, tag} = CryptoAead.seal {alg = a, key = k, nonce = n, aad = aad, plaintext = m}
          val ok = CryptoAead.openBox {alg = a, key = k, nonce = n, aad = aad, ciphertext = ciphertext, tag = tag} = SOME m
          val badTag = Word8Vector.tabulate (Word8Vector.length tag, fn i => if i = 0 then Word8.xorb (Word8Vector.sub (tag, 0), 0w1) else Word8Vector.sub (tag, i))
          val rej = CryptoAead.openBox {alg = a, key = k, nonce = n, aad = aad, ciphertext = ciphertext, tag = badTag} = NONE
        in ok andalso rej end) suites
    in
      check "RFC 8439 ChaCha20-Poly1305 CT+Tag+decrypt" (toHex (#ciphertext r) = expCt andalso toHex (#tag r) = expTag andalso dec = pt);
      check "CryptoAead all 5 TLS 1.3 suites seal/open/tamper" allSuitesOk
    end

  fun testKdfsAndLegacyCiphers () =
    let
      (* RFC 9106 Section 5.3 Argon2id KAT *)
      val a2 = Kdf.argon2 Kdf.defaultLimits {
        variant = Kdf.Argon2id,
        password = Word8Vector.tabulate (32, fn _ => 0wx01),
        salt = Word8Vector.tabulate (16, fn _ => 0wx02),
        secret = Word8Vector.tabulate (8, fn _ => 0wx03),
        associatedData = Word8Vector.tabulate (12, fn _ => 0wx04),
        iterations = 3, memoryKiB = 32, lanes = 4, dkLen = 32
      }
      (* RFC 7914 Section 12 scrypt Test Vector 1: P="", S="", N=16, r=1, p=1, dkLen=64 *)
      val sc1 = Kdf.scrypt Kdf.defaultLimits {
        password = Byte.stringToBytes "", salt = Byte.stringToBytes "", n = 16, r = 1, p = 1, dkLen = 64
      }
      val expSc1 =
        "77d6576238657b203b19ca42c18a0497f16b4844e3074ae8dfdffa3fede21442" ^
        "fcd0069ded0948f8326a753a0fc81f17e8d3e0fb2e0d3628cf35e20c38d18906"

      (* RFC 8448 Section 3 HKDF-Extract early secret check *)
      val earlySecret = HkdfSha256.extract {salt = Word8Vector.fromList [], ikm = Word8Vector.tabulate (32, fn _ => 0w0)}
      (* Pre-expanded CryptoAead.ctx + Aes.gcm_key multi-record roundtrip *)
      val ctxKey = unhex "000102030405060708090a0b0c0d0e0f"
      val ctxNonce = unhex "000102030405060708090a0b"
      val aeadCtx = CryptoAead.prepare (CryptoAead.Aes128Gcm, ctxKey)
      val ctxSealed = CryptoAead.sealCtx (aeadCtx, {nonce = ctxNonce, aad = Byte.stringToBytes "aad", plaintext = Byte.stringToBytes "pre-expanded gcm"})
      val ctxOpened = CryptoAead.openCtx (aeadCtx, {nonce = ctxNonce, aad = Byte.stringToBytes "aad", ciphertext = #ciphertext ctxSealed, tag = #tag ctxSealed})

      (* DES NIST FIPS 46-3 KAT: key=0123456789abcdef, pt=0123456789abcdef -> ct=85e813540f0ab405? Let's verify exact NIST 800-17 *)
      val desK = unhex "133457799bbcdff1"
      val desP = unhex "0123456789abcdef"
      val desC = LegacyCipher.desEncryptBlock (desK, desP)
      val desD = LegacyCipher.desDecryptBlock (desK, desC)

      (* 3DES, RC2-40, RC4, Blowfish roundtrips *)
      val k24 = unhex "0123456789abcdeffedcba98765432100123456789abcdef"
      val iv8 = unhex "1122334455667788"
      val msg = Byte.stringToBytes "Legacy PKCS#12 & ODF interop test payload!"
      val tdesRt = LegacyCipher.tripleDesCbcDecrypt {key24 = k24, iv8 = iv8, data = LegacyCipher.tripleDesCbcEncrypt {key24 = k24, iv8 = iv8, data = msg}}
      val rc2Rt = LegacyCipher.rc2CbcDecrypt {key = unhex "0102030405", effectiveBits = 40, iv8 = iv8,
        data = LegacyCipher.rc2CbcEncrypt {key = unhex "0102030405", effectiveBits = 40, iv8 = iv8, data = msg}}
      val rc4Ct = LegacyCipher.rc4Crypt {key = Byte.stringToBytes "Key", data = Byte.stringToBytes "Plaintext"}
      val bfRt = LegacyCipher.blowfishCfb64Decrypt {key = unhex "0102030405060708090a0b0c0d0e0f10", iv8 = iv8,
        data = LegacyCipher.blowfishCfb64Encrypt {key = unhex "0102030405060708090a0b0c0d0e0f10", iv8 = iv8, data = msg}}
    in
      check "RFC 9106 Argon2id KAT" (toHex a2 = "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659");
      check "RFC 7914 scrypt TV1" (toHex sc1 = expSc1);
      check "RFC 8448 Section 3 early_secret" (toHex earlySecret = "33ad0a1c607ec03b09e6cd9893680ce210adf300aa1f2660e1b22e10f170f92a");
      check "Pre-expanded CryptoAead.ctx roundtrip" (ctxOpened = SOME (Byte.stringToBytes "pre-expanded gcm") andalso CryptoAead.algOf aeadCtx = CryptoAead.Aes128Gcm);
      check "FIPS 46-3 DES KAT" (toHex desC = "85e813540f0ab405" andalso desD = desP);
      check "3DES-EDE-CBC roundtrip" (tdesRt = msg);
      check "RC2-40-CBC roundtrip" (rc2Rt = msg);
      check "RC4 KAT ('Key','Plaintext')" (toHex rc4Ct = "bbf316e8d940af0ad3");
      check "Blowfish-CFB-64 roundtrip" (bfRt = msg)
    end

  fun testUnifiedCryptoErrorAndHash () =
    let
      val emptyV = Word8Vector.fromList []
      fun raisesCryptoErr f = (ignore (f ()); false) handle CryptoError.CryptoError _ => true | _ => false
    in
      check "CryptoError unified across Aes/ChaCha20/CryptoAead/Kdf/LegacyCipher"
        (raisesCryptoErr (fn () => Aes.expandKey emptyV)
         andalso raisesCryptoErr (fn () => ChaCha20.crypt {key = emptyV, nonce12 = emptyV, counter = 0w0, data = emptyV})
         andalso raisesCryptoErr (fn () => CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = emptyV, nonce = emptyV, aad = emptyV, plaintext = emptyV})
         andalso raisesCryptoErr (fn () => Kdf.argon2 Kdf.defaultLimits {variant = Kdf.Argon2id, password = emptyV, salt = emptyV, secret = emptyV, associatedData = emptyV, iterations = 1, memoryKiB = 1, lanes = 1, dkLen = 32})
         andalso raisesCryptoErr (fn () => LegacyCipher.desEncryptBlock (emptyV, emptyV)));
      check "CryptoHash digestSize consistent"
        (CryptoHash.digestSize CryptoHash.Sha256 = 32
         andalso CryptoHash.digestSize CryptoHash.Sha384 = 48
         andalso CryptoHash.digestSize CryptoHash.Sha512 = 64)
    end

  val tests =
    Test.describe "crypto/symmetric"
      [Test.it "aes-fips197-gcm-ccm-kw" testAesFips197AndModes,
       Test.it "chacha20-poly1305-and-aead" testChaCha20Poly1305AndAead,
       Test.it "kdfs-and-legacy-ciphers" testKdfsAndLegacyCiphers,
       Test.it "unified-crypto-error-and-hash" testUnifiedCryptoErrorAndHash]
end

structure CryptoSymmetricTestsMain = Main (struct val name = "crypto/symmetric" val tests = CryptoSymmetricTests.tests end)
val () = CryptoSymmetricTestsMain.main ()
