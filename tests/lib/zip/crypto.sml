(* libraries: test/unit binary random encoding checksum compress calendar *)
(* ZipCrypto: RFC 6070 PBKDF2-HMAC-SHA1 KATs, Traditional PKWARE ZipCrypto
   (CRC & bit-3 dosTime check bytes), WinZip AE-1/AE-2 AES-128/192/256 CTR +
   constant-time HMAC-SHA1-80 verification, wrong-password and tamper tests,
   and full encrypted ZIP round-trips across Store/Deflate/Bzip2/Lzma/Zstd. *)
structure ZipCryptoTests =
struct
  val check = Expect.that

  fun testPbkdf2Rfc6070 () =
    let
      val salt = Byte.stringToBytes "salt"
      val dk1 = ZipCrypto.pbkdf2HmacSha1 {password = "password", salt = salt, iterations = 1, dkLen = 20}
      val dk2 = ZipCrypto.pbkdf2HmacSha1 {password = "password", salt = salt, iterations = 2, dkLen = 20}
      val dk4096 = ZipCrypto.pbkdf2HmacSha1 {password = "password", salt = salt, iterations = 4096, dkLen = 20}
      val dk25 = ZipCrypto.pbkdf2HmacSha1 {
        password = "passwordPASSWORDpassword",
        salt = Byte.stringToBytes "saltSALTsaltSALTsaltSALTsaltSALTsalt",
        iterations = 4096, dkLen = 25
      }
    in
      check ("RFC 6070 c=1", Hex.encode dk1 = "0c60c80f961f0e71f3a9b524af6012062fe037a6");
      check ("RFC 6070 c=2", Hex.encode dk2 = "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957");
      check ("RFC 6070 c=4096", Hex.encode dk4096 = "4b007901b765489abead49d926f721d065a429c1");
      check ("RFC 6070 multi-block 25 bytes", Hex.encode dk25 = "3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038")
    end

  fun testTraditionalAndAesCiphers () =
    let
      val plain = Byte.stringToBytes "Confidential payload for Traditional & WinZip AES-128/192/256!"
      val crc = Crc32.compute plain
      val chk = Word8.fromInt (Word32.toInt (Word32.>> (crc, 0w24)))
      val rng = Random.fromSeed 0w424242
      val {cipher = tEnc, header12, rng} =
        ZipCrypto.newTraditionalEncryptor {password = "secret123", checkByte = chk, rng = rng}
      val tCt = ZipCrypto.processChunk (tEnc, Word8VectorSlice.full plain)
      val tDec = ZipCrypto.newTraditionalDecryptor {password = "secret123", header12 = header12, checkByte = chk}
      val tPt = ZipCrypto.processChunk (tDec, Word8VectorSlice.full tCt)
      val () = check ("Traditional ZipCrypto round-trip", tPt = plain)
      val () = Expect.raises ("Traditional ZipCrypto rejects wrong password",
        fn ZipCrypto.CryptoError {code = "BAD-PASSWORD", ...} => true | _ => false,
        fn () => ignore (ZipCrypto.newTraditionalDecryptor {password = "wrong", header12 = header12, checkByte = chk}))

      val strengths = [ZipFormat.Aes128, ZipFormat.Aes192, ZipFormat.Aes256]
      fun testOne (st, g) =
        let
          val {cipher = enc, salt, pwdVerify, rng = g'} =
            ZipCrypto.newAesEncryptor {password = "hunter2", strength = st, rng = g}
          val ct1 = ZipCrypto.processChunk (enc, Word8VectorSlice.slice (plain, 0, SOME 17))
          val ct2 = ZipCrypto.processChunk (enc, Word8VectorSlice.slice (plain, 17, NONE))
          val ct = Word8Vector.concat [ct1, ct2]
          val tag = ZipCrypto.finishAuthTag enc
          val dec = ZipCrypto.newAesDecryptor {password = "hunter2", strength = st, salt = salt, pwdVerify = pwdVerify}
          val pt1 = ZipCrypto.processChunk (dec, Word8VectorSlice.slice (ct, 0, SOME 11))
          val pt2 = ZipCrypto.processChunk (dec, Word8VectorSlice.slice (ct, 11, NONE))
          val () = ZipCrypto.verifyAuthTag (dec, tag)
          val tampered = Word8Vector.tabulate (Word8Vector.length ct, fn i =>
            if i = 5 then Word8.xorb (Word8Vector.sub (ct, i), 0wx01) else Word8Vector.sub (ct, i))
          val decBad = ZipCrypto.newAesDecryptor {password = "hunter2", strength = st, salt = salt, pwdVerify = pwdVerify}
          val _ = ZipCrypto.processChunk (decBad, Word8VectorSlice.full tampered)
        in
          check ("WinZip AES chunked round-trip", Word8Vector.concat [pt1, pt2] = plain);
          check ("WinZip AES tag is 10 bytes", Word8Vector.length tag = 10);
          Expect.raises ("WinZip AES rejects wrong password",
            fn ZipCrypto.CryptoError {code = "BAD-PASSWORD", ...} => true | _ => false,
            fn () => ignore (ZipCrypto.newAesDecryptor {password = "wrong-pw", strength = st, salt = salt, pwdVerify = pwdVerify}));
          Expect.raises ("WinZip AES rejects tampered ciphertext (BAD-MAC)",
            fn ZipCrypto.CryptoError {code = "BAD-MAC", ...} => true | _ => false,
            fn () => ZipCrypto.verifyAuthTag (decBad, tag));
          g'
        end
    in
      ignore (List.foldl testOne rng strengths)
    end

  fun testEncryptedZipArchives () =
    let
      val payload = Byte.stringToBytes "Secret archive entry content repeated repeated repeated!"
      val specs = [
        let val h = Zip.makeEntryHeader "trad.txt"
        in {header = {name = #name h, kind = #kind h, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                      comment = "", extra = [], encryption = SOME (ZipFormat.TraditionalZipCrypto, "pw-trad")},
            data = payload} end,
        let val h = Zip.makeEntryHeader "ae1_128.txt"
        in {header = {name = #name h, kind = #kind h, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                      comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe1 ZipFormat.Aes128, "pw-ae1")},
            data = payload} end,
        let val h = Zip.makeEntryHeader "ae2_256_zstd.txt"
        in {header = {name = #name h, kind = #kind h, method = SOME ZipFormat.Zstd, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                      comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe2 ZipFormat.Aes256, "pw-ae2")},
            data = payload} end,
        let val h = Zip.makeEntryHeader "ae2_192_lzma.txt"
        in {header = {name = #name h, kind = #kind h, method = SOME ZipFormat.Lzma, deflateLevel = NONE,
                      mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                      comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe2 ZipFormat.Aes192, "pw-lz")},
            data = payload} end
      ]
      val z = Zip.createBytes Zip.defaultWriteOptions specs
      val a = Zip.openBytes z
      fun getE nm = Option.valOf (Zip.find (a, nm))
    in
      check ("Traditional encrypted ZIP round-trip",
        Zip.readEntryWithPassword (a, getE "trad.txt", "pw-trad") = payload);
      check ("WinZip AE-1 AES-128 + Deflate round-trip",
        Zip.readEntryWithPassword (a, getE "ae1_128.txt", "pw-ae1") = payload);
      check ("WinZip AE-2 AES-256 + Zstd round-trip",
        Zip.readEntryWithPassword (a, getE "ae2_256_zstd.txt", "pw-ae2") = payload);
      check ("WinZip AE-2 AES-192 + LZMA round-trip",
        Zip.readEntryWithPassword (a, getE "ae2_192_lzma.txt", "pw-lz") = payload);
      Expect.raises ("missing password raises PasswordRequired",
        fn Zip.ZipError {kind = Zip.PasswordRequired, ...} => true | _ => false,
        fn () => ignore (Zip.readEntry (a, getE "ae2_256_zstd.txt")));
      Expect.raises ("wrong password raises WrongPassword",
        fn Zip.ZipError {kind = Zip.WrongPassword, ...} => true | _ => false,
        fn () => ignore (Zip.readEntryWithPassword (a, getE "ae2_256_zstd.txt", "nope")));
      Expect.raises ("ISO/IEC 21320-1 rejects encrypted archive",
        fn Zip.ZipError {kind = Zip.Iso21320Violation, ...} => true | _ => false,
        fn () => ignore (Zip.openBytesWith {limits = Zip.iso21320Limits, legacyEncoding = Encoding.Cp437,
                                            utf8Mode = Encoding.Strict, codecs = []} z));
      Zip.close a
    end

  fun testDefaultAesDistinctSaltsBug1 () =
    let
      val h = Zip.makeEntryHeader "secret.txt"
      val hdr : Zip.entry_header = {
        name = #name h, kind = #kind h, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
        mtime = #mtime h, dosTime = #dosTime h, unixMode = #unixMode h, externalAttrs = #externalAttrs h,
        comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe2 ZipFormat.Aes256, "same-pw")
      }
      val payload = Byte.stringToBytes "Deterministic Bug #1 salt regression payload!"
      val z1 = Zip.createBytes Zip.defaultWriteOptions [{header = hdr, data = payload}]
      val z2 = Zip.createBytes Zip.defaultWriteOptions [{header = hdr, data = payload}]
      val a1 = Zip.openBytes z1
      val a2 = Zip.openBytes z2
      val p1 = Zip.readEntryWithPassword (a1, Option.valOf (Zip.find (a1, "secret.txt")), "same-pw")
      val p2 = Zip.readEntryWithPassword (a2, Option.valOf (Zip.find (a2, "secret.txt")), "same-pw")
      val () = (Zip.close a1; Zip.close a2)
    in
      check ("Bug #1: rngSeed = NONE produces distinct AES salts/ciphertexts", z1 <> z2);
      check ("Bug #1: both distinct AES ZIPs decrypt cleanly", p1 = payload andalso p2 = payload)
    end

  fun testTradCryptoDataDescAndAesPreverify () =
    let
      val payload = Byte.stringToBytes "Traditional ZipCrypto + Data Descriptor + WinZip AES Encrypt-then-MAC!"
      val hTrad = Zip.makeEntryHeader "trad_dd.txt"
      val hdrTrad : Zip.entry_header = {
        name = #name hTrad, kind = #kind hTrad, method = SOME ZipFormat.Deflate, deflateLevel = NONE,
        mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
        comment = "", extra = [], encryption = SOME (ZipFormat.TraditionalZipCrypto, "dd-secret")
      }
      val ddOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Deflate, deflateLevel = Deflate.Default,
        bzip2BlockSize = 1, lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "", prefix = Word8Vector.fromList [], forceZip64 = false,
        useDataDescriptor = true, emitExtendedTimestamp = false, reproducible = false,
        fixedTime = NONE, sortEntries = false, rngSeed = SOME 0w99, codecs = []
      }
      val zDd = Zip.createBytes ddOpts [{header = hdrTrad, data = payload}]
      val aDd = Zip.openBytes zDd
      val gotDd = Zip.readEntryWithPassword (aDd, Zip.entryAt (aDd, 0), "dd-secret")

      (* Pull-stream reading of Traditional ZipCrypto + DD *)
      val r = ZipStream.readFromBytes Zip.defaultReadOptions zDd
      val se = Option.valOf (ZipStream.nextEntry r)
      val () = ZipStream.setPassword (se, "dd-secret")
      val gotStream = ZipStream.readAll se
      val sum = ZipStream.finishReader r

      (* copyRawEntryWith must refuse changing dosTime high byte on bit-3 Traditional ZipCrypto *)
      val (wCopy, _) = ZipStream.writeToBytes Zip.defaultWriteOptions
      val () = Expect.raises ("copyRawEntryWith blocks bit-3 ZipCrypto mtime corruption",
        fn Zip.ZipError {kind = Zip.UnsupportedEncryption, ...} => true | _ => false,
        fn () => ZipStream.copyRawEntryWith wCopy (aDd, Zip.entryAt (aDd, 0), {
          name = NONE, comment = NONE,
          mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700010000, 0)),
          unixMode = NONE, extra = NONE
        }))
      val () = Zip.close aDd

      (* WinZip AE-2 Encrypt-then-MAC must reject tampered ciphertext BEFORE emitting ANY plaintext *)
      val hAes = Zip.makeEntryHeader "ae2.bin"
      val hdrAes : Zip.entry_header = {
        name = #name hAes, kind = #kind hAes, method = SOME ZipFormat.Store, deflateLevel = NONE,
        mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
        comment = "", extra = [], encryption = SOME (ZipFormat.WinZipAe2 ZipFormat.Aes256, "mac-pw")
      }
      val zAes = Zip.createBytes Zip.defaultWriteOptions [{header = hdrAes, data = payload}]
      (* LFH = 30 + 7 name + 11 aes extra = 48; salt(16) + pv(2) = 18 -> ciphertext starts at byte 66 *)
      val tampered = Word8Vector.tabulate (Word8Vector.length zAes, fn i =>
        if i = 70 then Word8.xorb (Word8Vector.sub (zAes, i), 0wxFF) else Word8Vector.sub (zAes, i))
      val aTamper = Zip.openBytes tampered
      val emittedAny = ref false
      val () = Expect.raises ("tampered WinZip AE-2 raises AuthenticationFailed",
        fn Zip.ZipError {kind = Zip.AuthenticationFailed, ...} => true | _ => false,
        fn () => Zip.streamEntryWithPassword (aTamper, Zip.entryAt (aTamper, 0), "mac-pw",
                   fn sl => if Word8VectorSlice.length sl > 0 then emittedAny := true else ()))
      val () = Zip.close aTamper
    in
      check ("Traditional ZipCrypto + useDataDescriptor random-access decrypt", gotDd = payload);
      check ("Traditional ZipCrypto + useDataDescriptor pull-stream decrypt",
        gotStream = payload andalso #centralDirectoryVerified sum);
      check ("Encrypt-then-MAC emitted ZERO bytes on tampered WinZip AES ciphertext", not (!emittedAny))
    end

  val tests =
    Test.describe "zip/crypto"
      [Test.it "pbkdf2-rfc6070" testPbkdf2Rfc6070,
       Test.it "traditional-and-aes-ciphers" testTraditionalAndAesCiphers,
       Test.it "encrypted-zip-archives" testEncryptedZipArchives,
       Test.it "default-aes-distinct-salts-bug1" testDefaultAesDistinctSaltsBug1,
       Test.it "trad-crypto-dd-and-aes-preverify" testTradCryptoDataDescAndAesPreverify]
end

structure ZipCryptoMain =
  Main (struct val name = "zip/crypto" val tests = ZipCryptoTests.tests end)
val () = ZipCryptoMain.main ()
