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

  fun testAesEdgeCasesAndSecurity () =
    let
      fun raisesCode want f =
        (ignore (f ()); false)
        handle CryptoError.CryptoError {code, ...} => code = want | _ => false

      (* FIPS 197 Appendix C.2 AES-192 *)
      val k192 = Aes.expandKey (unhex "000102030405060708090a0b0c0d0e0f1011121314151617")
      val p16  = unhex "00112233445566778899aabbccddeeff"
      val c192 = Aes.encryptBlock (k192, p16)
      val d192 = Aes.decryptBlock (k192, c192)

      (* NIST SP 800-38D AES-128-GCM TC6 (60-byte non-96-bit IV) *)
      val gKey = Aes.expandKey (unhex "feffe9928665731c6d6a8f9467308308")
      val iv60 = unhex "9313225df88406e555909c5aff5269aa6a7a9538534f7da1e4c303d2a318a728c3c0c95156809539fcf0e2429a6b525416aedbf5a0de6a57a637b39b"
      val aad6 = unhex "feedfacedeadbeeffeedfacedeadbeefabaddad2"
      val pt6  = unhex "d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39"
      val g6 = Aes.gcmEncrypt {key = gKey, iv = iv60, aad = aad6, plaintext = pt6}
      val g6Dec = Aes.gcmDecrypt {key = gKey, iv = iv60, aad = aad6, ciphertext = #ciphertext g6, tag = #tag g6}
      (* 8-byte IV empty plaintext & empty AAD *)
      val g8 = Aes.gcmEncrypt {key = gKey, iv = unhex "cafebabefacedbad", aad = Word8Vector.fromList [], plaintext = Word8Vector.fromList []}
      val gZeroIvRej = raisesCode "AES-IV-LEN" (fn () =>
        Aes.gcmEncrypt {key = gKey, iv = Word8Vector.fromList [], aad = Word8Vector.fromList [], plaintext = p16})
      val gShortTagRej = raisesCode "AES-GCM-TAG" (fn () =>
        Aes.gcmDecrypt {key = gKey, iv = iv60, aad = aad6, ciphertext = #ciphertext g6,
                        tag = Word8VectorSlice.vector (Word8VectorSlice.slice (#tag g6, 0, SOME 15))})

      (* AES-128-CCM 7-byte nonce (L=8), 16-byte tag *)
      val ccmK = Aes.expandKey (unhex "404142434445464748494a4b4c4d4e4f")
      val ccmN7 = unhex "10111213141516"
      val ccmA = unhex "000102030405060708090a0b0c0d0e0f"
      val ccmP = unhex "202122232425262728292a2b2c2d2e2f3031323334353637"
      val ccmR = Aes.ccmEncrypt {key = ccmK, nonce = ccmN7, aad = ccmA, plaintext = ccmP, tagLen = 16}
      val ccmD = Aes.ccmDecrypt {key = ccmK, nonce = ccmN7, aad = ccmA, ciphertext = #ciphertext ccmR, tag = #tag ccmR}
      val ccmBadNonce =
        raisesCode "AES-CCM-NONCE" (fn () => Aes.ccmEncrypt {key = ccmK, nonce = unhex "010203040506", aad = ccmA, plaintext = ccmP, tagLen = 16})
        andalso raisesCode "AES-CCM-NONCE" (fn () => Aes.ccmEncrypt {key = ccmK, nonce = unhex "0102030405060708090a0b0c0d0e", aad = ccmA, plaintext = ccmP, tagLen = 16})
      val ccmBadTagLen =
        raisesCode "AES-CCM-TAGLEN" (fn () => Aes.ccmEncrypt {key = ccmK, nonce = ccmN7, aad = ccmA, plaintext = ccmP, tagLen = 5})

      (* AES-128-CTR-BE counter wraparound & CTR-LE negative counter rejection *)
      val ctrIv = unhex "fffffffffffffffffffffffffffffffe"
      val ctrPt = Word8Vector.tabulate (40, Word8.fromInt)
      val ctrCt = Aes.ctrCryptBE {key = gKey, iv16 = ctrIv, data = ctrPt}
      val ctrLeNegRej = raisesCode "AES-IV-LEN" (fn () =>
        Aes.ctrCryptLE {key = gKey, initialCounter = IntInf.fromInt ~1, data = ctrPt})

      (* encryptBlockInto / decryptBlockInto short buffer validation *)
      val shortArr = Word8Array.array (8, 0w0)
      val okArr = Word8Array.array (16, 0w0)
      val blockIntoGuard =
        raisesCode "AES-BLOCK-LEN" (fn () => Aes.encryptBlockInto (gKey, shortArr, okArr))
        andalso raisesCode "AES-BLOCK-LEN" (fn () => Aes.decryptBlockInto (gKey, okArr, shortArr))

      (* RFC 5649 AES-KWP 1B, 7B, 8B, 9B OpenSSL/cryptography vectors + tamper rejection *)
      val kwpK = Aes.expandKey (unhex "5840df6e29b02af1ab493b705bf16ea1")
      val kwp1 = Aes.keyWrapPad {kek = kwpK, plaintext = unhex "42"}
      val kwp7 = Aes.keyWrapPad {kek = kwpK, plaintext = unhex "c37b7e64925843"}
      val kwp8 = Aes.keyWrapPad {kek = kwpK, plaintext = unhex "0102030405060708"}
      val kwp9 = Aes.keyWrapPad {kek = kwpK, plaintext = unhex "010203040506070809"}
      val kwp1Bad = Word8Vector.tabulate (Word8Vector.length kwp1, fn i =>
        if i = 0 then Word8.xorb (Word8Vector.sub (kwp1, 0), 0w1) else Word8Vector.sub (kwp1, i))
      val kwpRej =
        raisesCode "AES-KWP-TAG" (fn () => Aes.keyUnwrapPad {kek = kwpK, ciphertext = kwp1Bad})
        andalso raisesCode "AES-KWP-LEN" (fn () => Aes.keyWrapPad {kek = kwpK, plaintext = Word8Vector.fromList []})

      (* CBC PKCS#7 empty plaintext & W3C padding roundtrip *)
      val iv16 = unhex "000102030405060708090a0b0c0d0e0f"
      val emptyCbc = Aes.cbcEncryptPkcs7 {key = gKey, iv = iv16, data = Word8Vector.fromList []}
      val emptyPt = Aes.cbcDecryptPkcs7 {key = gKey, iv = iv16, data = emptyCbc}
      val w3cCt = Aes.cbcEncryptW3cPad {key = gKey, iv = iv16, padBytes = unhex "aabbccddeeff", data = Byte.stringToBytes "odf-w3c"}
      val w3cPt = Aes.cbcDecryptW3cPad {key = gKey, iv = iv16, data = w3cCt}
    in
      check "FIPS 197 AES-192 ECB enc/dec" (toHex c192 = "dda97ca4864cdfe06eaf70a0ec0d7191" andalso d192 = p16);
      check "SP 800-38D AES-128-GCM TC6 (60B IV) CT+Tag+dec"
        (toHex (#ciphertext g6) = "8ce24998625615b603a033aca13fb894be9112a5c3a211a8ba262a3cca7e2ca701e4a9a4fba43c90ccdcb281d48c7c6fd62875d2aca417034c34aee5"
         andalso toHex (#tag g6) = "619cc5aefffe0bfa462af43c1699d050" andalso g6Dec = pt6);
      check "SP 800-38D AES-128-GCM 8B IV empty pt/aad + zero-IV/short-tag rejection"
        (toHex (#tag g8) = "e94ab9535c72bea9e089c93d48e62fb0" andalso gZeroIvRej andalso gShortTagRej);
      check "RFC 3610 AES-128-CCM 7B nonce + invalid param guards"
        (toHex (#ciphertext ccmR) = "7162015bc051951e5918aeaf3c11f3d4ac363f8d5b6af3d3"
         andalso toHex (#tag ccmR) = "9af11bf464b39ee41fad4cef6557e302"
         andalso ccmD = ccmP andalso ccmBadNonce andalso ccmBadTagLen);
      check "AES-CTR-BE 128-bit wrap + CTR-LE negative guard + blockInto guard"
        (toHex ctrCt = "3fa961fcadb990d8801a9435b3274588d0729ac630766ad9cb0bda8d092ed386981a71142c9a757a"
         andalso ctrLeNegRej andalso blockIntoGuard);
      check "RFC 5649 AES-KWP 1B/7B/8B/9B vectors + unwrap + tamper rejection"
        (toHex kwp1 = "3500bdb75e3d602359c5e87a43e840a8"
         andalso toHex kwp7 = "aad20fa6beb84b0a59b3229531efc74e"
         andalso toHex kwp8 = "ead6101eaa8cb2984b5ecbe08ffaa800"
         andalso toHex kwp9 = "8577fd6dd3ab4b8d583c3bf2107810ec1ecc82cb4cae0453"
         andalso Aes.keyUnwrapPad {kek = kwpK, ciphertext = kwp1} = unhex "42"
         andalso Aes.keyUnwrapPad {kek = kwpK, ciphertext = kwp8} = unhex "0102030405060708"
         andalso Aes.keyUnwrapPad {kek = kwpK, ciphertext = kwp9} = unhex "010203040506070809"
         andalso kwpRej);
      check "AES-CBC PKCS#7 empty + W3C padding roundtrip"
        (Word8Vector.length emptyCbc = 16 andalso Word8Vector.length emptyPt = 0 andalso w3cPt = Byte.stringToBytes "odf-w3c")
    end

  fun testChaCha20CounterPoly1305AndAeadNonces () =
    let
      fun raisesCode want f =
        (ignore (f ()); false)
        handle CryptoError.CryptoError {code, ...} => code = want | _ => false

      val key = Word8Vector.tabulate (32, Word8.fromInt)
      val n12 = Word8Vector.tabulate (12, Word8.fromInt)
      val z64 = Word8Vector.tabulate (64, fn _ => 0w0)
      val z65 = Word8Vector.tabulate (65, fn _ => 0w0)
      val z128 = Word8Vector.tabulate (128, fn _ => 0w0)
      val z129 = Word8Vector.tabulate (129, fn _ => 0w0)

      (* RFC 8439 section 2.4: 32-bit block counter boundary & overflow rejection *)
      val lastBlkOk =
        ChaCha20.crypt {key = key, counter = 0wxFFFFFFFF, nonce12 = n12, data = z64}
        = ChaCha20.block {key = key, counter = 0wxFFFFFFFF, nonce12 = n12}
      val emptyAtMaxOk = Word8Vector.length (ChaCha20.crypt {key = key, counter = 0wxFFFFFFFF, nonce12 = n12, data = Word8Vector.fromList []}) = 0
      val wrapAtMaxRej = raisesCode "CHACHA-CTR" (fn () =>
        ChaCha20.crypt {key = key, counter = 0wxFFFFFFFF, nonce12 = n12, data = z65})
      val twoBlkOk = Word8Vector.length (ChaCha20.crypt {key = key, counter = 0wxFFFFFFFE, nonce12 = n12, data = z128}) = 128
      val wrapAtMaxM1Rej = raisesCode "CHACHA-CTR" (fn () =>
        ChaCha20.crypt {key = key, counter = 0wxFFFFFFFE, nonce12 = n12, data = z129})

      (* Constant-time 5x26-bit Poly1305 carry/reduction boundary vectors *)
      val allFfKey = Word8Vector.tabulate (32, fn _ => 0wxFF)
      val allFfMsg = Word8Vector.tabulate (32, fn _ => 0wxFF)
      val nearPMsg = unhex "fbffffffffffffffffffffffffffffff"
      val tagAllFf = ChaCha20.poly1305 {key32 = allFfKey, data = allFfMsg}
      val tagNearP = ChaCha20.poly1305 {key32 = allFfKey, data = nearPMsg}

      (* CryptoAead nonce-length & tag-length enforcement across all 5 suites *)
      val suites = [CryptoAead.Aes128Gcm, CryptoAead.Aes256Gcm, CryptoAead.ChaCha20Poly1305, CryptoAead.Aes128Ccm, CryptoAead.Aes128Ccm8]
      val badNonces = [Word8Vector.fromList [], Word8Vector.tabulate (8, Word8.fromInt),
                       Word8Vector.tabulate (11, Word8.fromInt), Word8Vector.tabulate (13, Word8.fromInt),
                       Word8Vector.tabulate (16, Word8.fromInt)]
      val allNonceChecked = List.all (fn a =>
        let
          val k = Word8Vector.tabulate (CryptoAead.keyLen a, Word8.fromInt)
          val ctx = CryptoAead.prepare (a, k)
          val pt = Byte.stringToBytes "nonce-check"
          val validRes = CryptoAead.sealCtx (ctx, {nonce = n12, aad = Word8Vector.fromList [], plaintext = pt})
          val wrongTagLen = Word8Vector.tabulate (if CryptoAead.tagLen a = 16 then 8 else 16, fn _ => 0w0)
          val badTagRej = CryptoAead.openCtx (ctx, {nonce = n12, aad = Word8Vector.fromList [], ciphertext = #ciphertext validRes, tag = wrongTagLen}) = NONE
          val noncesRej = List.all (fn bn =>
            raisesCode "AEAD-NONCE-LEN" (fn () => CryptoAead.sealCtx (ctx, {nonce = bn, aad = Word8Vector.fromList [], plaintext = pt}))
            andalso CryptoAead.openCtx (ctx, {nonce = bn, aad = Word8Vector.fromList [], ciphertext = #ciphertext validRes, tag = #tag validRes}) = NONE) badNonces
        in badTagRej andalso noncesRej end) suites
    in
      check "ChaCha20 32-bit counter exact boundary & wraparound rejection"
        (lastBlkOk andalso emptyAtMaxOk andalso wrapAtMaxRej andalso twoBlkOk andalso wrapAtMaxM1Rej);
      check "Poly1305 5x26-bit all-FF & near-2^130-5 boundary KATs"
        (toHex tagAllFf = "5400801f3f00204f3900c07e330060ae"
         andalso toHex tagNearP = "ffffffd7090000d8090000d8090000d8");
      check "CryptoAead rejects non-12-byte nonces and wrong tag lengths on all 5 suites" allNonceChecked
    end

  fun testDrbgKdfHashAndLegacyOracle () =
    let
      (* NIST SP 800-90A HMAC_DRBG(SHA-256) KAT *)
      val drbg = CryptoRandom.newHmacDrbg {
        entropy = unhex "ca851911349384bffe89de1cbdc46e6831e44d34a4fb935ee28afcbb14b76145",
        nonce = unhex "659ba96c601dc67fc96a0d4175971288",
        personalization = Word8Vector.fromList []
      }
      val dOut1 = CryptoRandom.bytes (CryptoRandom.Drbg drbg) 32
      val dOut2 = CryptoRandom.bytes (CryptoRandom.Drbg drbg) 32

      (* CryptoHash.tls13ExpandLabel rejects empty label per RFC 8446 section 7.1 *)
      val emptyLblRej =
        (ignore (CryptoHash.tls13ExpandLabel {hash = CryptoHash.Sha256, secret = dOut1, label = "", context = Word8Vector.fromList [], length = 32}); false)
        handle Size => true | _ => false

      (* Kdf.scrypt N=64, r=2, p=2 OpenSSL/Python parity + non-power-of-two N rejection *)
      val sc2 = Kdf.scrypt Kdf.defaultLimits {password = Byte.stringToBytes "password", salt = Byte.stringToBytes "NaCl", n = 64, r = 2, p = 2, dkLen = 32}
      val scBadN =
        (ignore (Kdf.scrypt Kdf.defaultLimits {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "s", n = 6, r = 1, p = 1, dkLen = 16}); false)
        handle CryptoError.CryptoError {code = "KDF-PARAM", ...} => true | _ => false

      (* LegacyCipher OpenSSL 3.0.13 ciphertext parity + constant-time bad-pad rejection *)
      val k24 = unhex "0123456789abcdeffedcba98765432100123456789abcdef"
      val iv8 = unhex "1122334455667788"
      val msg = Byte.stringToBytes "Legacy PKCS#12 & ODF interop test payload!"
      val tdesCt = LegacyCipher.tripleDesCbcEncrypt {key24 = k24, iv8 = iv8, data = msg}
      val rc2Ct = LegacyCipher.rc2CbcEncrypt {key = unhex "0102030405", effectiveBits = 40, iv8 = iv8, data = msg}
      val bfK = unhex "0102030405060708090a0b0c0d0e0f10"
      val bfCfbCt = LegacyCipher.blowfishCfb64Encrypt {key = bfK, iv8 = iv8, data = msg}
      val bfCbcCt = LegacyCipher.blowfishCbcEncrypt {key = bfK, iv8 = iv8, data = msg}
      val bfCbcRt = LegacyCipher.blowfishCbcDecrypt {key = bfK, iv8 = iv8, data = bfCbcCt}
      val tdesBad1 = Word8Vector.tabulate (Word8Vector.length tdesCt, fn i =>
        if i = Word8Vector.length tdesCt - 1 then Word8.xorb (Word8Vector.sub (tdesCt, i), 0w1) else Word8Vector.sub (tdesCt, i))
      val tdesBad2 = Word8Vector.tabulate (Word8Vector.length tdesCt, fn i =>
        if i = Word8Vector.length tdesCt - 9 then Word8.xorb (Word8Vector.sub (tdesCt, i), 0w1) else Word8Vector.sub (tdesCt, i))
      val tdesPadRej =
        ((ignore (LegacyCipher.tripleDesCbcDecrypt {key24 = k24, iv8 = iv8, data = tdesBad1}); false)
         handle CryptoError.CryptoError {code = "LEGACY-PAD", message} => message = "invalid PKCS#7 padding" | _ => false)
        andalso
        ((ignore (LegacyCipher.tripleDesCbcDecrypt {key24 = k24, iv8 = iv8, data = tdesBad2}); false)
         handle CryptoError.CryptoError {code = "LEGACY-PAD", message} => message = "invalid PKCS#7 padding" | _ => false)
    in
      check "NIST SP 800-90A HMAC_DRBG(SHA-256) KAT"
        (toHex dOut1 = "c717b4b87d9b835d1c67c982e45f1695b594ca3005f782be2609238731be2d73"
         andalso toHex dOut2 = "810d0ed05f0cd4b4b7185f074e7cfbb737e7d17593269c2e9f6d3828f965cebc");
      check "TLS 1.3 HKDF-Expand-Label rejects empty label" emptyLblRej;
      check "scrypt N=64 r=2 p=2 parity & non-pow2 N rejected"
        (toHex sc2 = "0ddf4a15b9e6cd90607d01242c9ab017651582426f25372526ac8423e177a349" andalso scBadN);
      check "LegacyCipher 3DES/RC2-40/Blowfish-CFB/CBC exact OpenSSL parity + CT pad rejection"
        (toHex tdesCt = "936e109b033f461fd1c800da7571730d26cb4d06dd38bae83f6ad5d00d49696f80b7a714b749fd4f1d8cb1b49f06946c"
         andalso toHex rc2Ct = "2a8a4e3580e3160f575f052b29fc0d8a5fcf5e789b2f70e39d76c845b41a4803560f036099b51b24676552bf408218df"
         andalso toHex bfCfbCt = "c65072da25e132ed200a153b48742148d96242e973f0fd2bded5a1102d7cb631487f671fa569de8b3b0c"
         andalso toHex bfCbcCt = "50640ddf5f4a7f493ad6426114cc2ae5f50ced99892e28cef33ff5b3ab2d307129f5fe0eb44733a39c5b1b7f142c03df"
         andalso bfCbcRt = msg andalso tdesPadRej)
    end

  val tests =
    Test.describe "crypto/symmetric"
      [Test.it "aes-fips197-gcm-ccm-kw" testAesFips197AndModes,
       Test.it "aes-edge-cases-and-security" testAesEdgeCasesAndSecurity,
       Test.it "chacha20-poly1305-and-aead" testChaCha20Poly1305AndAead,
       Test.it "chacha20-counter-poly1305-and-aead-nonces" testChaCha20CounterPoly1305AndAeadNonces,
       Test.it "kdfs-and-legacy-ciphers" testKdfsAndLegacyCiphers,
       Test.it "drbg-kdf-hash-and-legacy-oracle" testDrbgKdfHashAndLegacyOracle,
       Test.it "unified-crypto-error-and-hash" testUnifiedCryptoErrorAndHash]
end

structure CryptoSymmetricTestsMain = Main (struct val name = "crypto/symmetric" val tests = CryptoSymmetricTests.tests end)
val () = CryptoSymmetricTestsMain.main ()
