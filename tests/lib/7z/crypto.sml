(* libraries: test/unit unicode *)
(* Unit tests for SevenZipCrypto (06 F1 07 01 7zAES property codec, UTF-16LE
   SHA-256 KDF, maxKdfCyclesPower DoS cap, and zero-padded AES-256-CBC). *)
structure SevenZipCryptoTests =
struct
  val check = Expect.that

  fun testPropsCodec () =
    let
      val cases = [
        {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn _ => 0w0)},
        {numCyclesPower = 19, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn i => if i < 8 then Word8.fromInt (i + 1) else 0w0)},
        {numCyclesPower = 12, salt = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4], iv = Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 10))},
        {numCyclesPower = 63, salt = Word8Vector.fromList [0wxAA, 0wxBB], iv = Word8Vector.tabulate (16, fn _ => 0w0)}
      ]
    in
      List.app (fn p =>
        check ("7zAES props roundtrip", SevenZipCrypto.decodeProps (SevenZipCrypto.encodeProps p) = p)) cases
    end

  fun testEncryptDecryptAndKdfLimit () =
    let
      val msg = Byte.stringToBytes "Secret 7zAES-256-CBC payload with zero padding!"
      val pwd = "p@ss-" ^ Utf8.implode [0x00E9, 0x65E5]
      val p10 = SevenZipCrypto.makeRandomProps {cyclesPower = 10, saltLen = 8, ivLen = 16, seed = SOME 0w42}
      val ct10 = SevenZipCrypto.encrypt {password = pwd, props = p10, data = msg}
      val pt10 = SevenZipCrypto.decrypt {
        password = pwd, props = p10, maxCyclesPower = 24,
        unpackSize = IntInf.fromInt (Word8Vector.length msg), data = ct10
      }
      val p63 = SevenZipCrypto.makeRandomProps {cyclesPower = 63, saltLen = 4, ivLen = 8, seed = SOME 0w99}
      val ct63 = SevenZipCrypto.encrypt {password = pwd, props = p63, data = msg}
      val pt63 = SevenZipCrypto.decrypt {
        password = pwd, props = p63, maxCyclesPower = 10,
        unpackSize = IntInf.fromInt (Word8Vector.length msg), data = ct63
      }
      val kdfDosBlocked =
        (ignore (SevenZipCrypto.deriveKey {
           password = "x",
           props = {numCyclesPower = 30, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn _ => 0w0)},
           maxCyclesPower = 24
         }); false)
        handle SevenZipCrypto.CryptoError {code = "KDF-LIMIT", ...} => true
    in
      check ("7zAES encrypt/decrypt (cycles=10, UTF-16LE password)", pt10 = msg andalso ct10 <> msg);
      check ("7zAES fast raw key mode (cycles=63)", pt63 = msg);
      check ("7zAES KDF DoS (cycles=30 > 24) rejected", kdfDosBlocked)
    end

  fun testDefaultAesDistinctSaltsAnd64BitKdfBug11 () =
    let
      val msg = Byte.stringToBytes "Bug #11 7zAES distinct salt/IV and 64-bit KDF roundtrip!"
      val d0 = SevenZip.defaultWriteOptions
      fun mkOpts cycles : SevenZip.write_options = {
        method = #method d0, filter = #filter d0, solid = #solid d0,
        compressHeaders = #compressHeaders d0, password = SOME "same-7z-pw",
        encryptHeaders = false, kdfCyclesPower = cycles,
        prefix = #prefix d0, reproducible = false, fixedTime = #fixedTime d0,
        sortEntries = false, deterministicCryptoSeed = NONE
      }
      val spec = [{header = SevenZip.makeEntryHeader "secret.txt", data = msg}]
      val z1 = SevenZip.createBytes (mkOpts 8) spec
      val z2 = SevenZip.createBytes (mkOpts 8) spec
      val rOpts : SevenZip.read_options = {limits = SevenZip.defaultLimits, password = SOME "same-7z-pw"}
      val a1 = SevenZip.openBytesWith rOpts z1
      val a2 = SevenZip.openBytesWith rOpts z2
      val p1 = SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "secret.txt")))
      val p2 = SevenZip.readEntry (a2, Option.valOf (SevenZip.find (a2, "secret.txt")))
      val () = (SevenZip.close a1; SevenZip.close a2)

      val z63 = SevenZip.createBytes (mkOpts 63) spec
      val a63 = SevenZip.openBytesWith rOpts z63
      val p63 = SevenZip.readEntry (a63, Option.valOf (SevenZip.find (a63, "secret.txt")))
      val () = SevenZip.close a63
    in
      check ("Bug #11: two default-encrypted 7z AES entries have distinct salts/IVs", z1 <> z2);
      check ("Bug #11: both default-encrypted 7z archives decrypt cleanly", p1 = msg andalso p2 = msg);
      check ("Bug #11: kdfCyclesPower=63 (64-bit KDF) archive roundtrip succeeds", p63 = msg)
    end

  fun testCryptoInputValidation () =
    let
      fun expectCryptoCode (want : string, f) =
        (ignore (f ()); false)
        handle SevenZipCrypto.CryptoError {code, ...} => code = want
      val zeroIv = Word8Vector.tabulate (16, fn _ => 0w0)
      val p10 = SevenZipCrypto.makeRandomProps {cyclesPower = 4, saltLen = 0, ivLen = 16, seed = SOME 0w7}
      val ct16 = SevenZipCrypto.encrypt {password = "pw", props = p10, data = Byte.stringToBytes "short"}
    in
      check ("decodeProps rejects trailing bytes when salt/IV flags are 0",
             expectCryptoCode ("CRYPTO-PROPS", fn () =>
               SevenZipCrypto.decodeProps (Word8Vector.fromList [0w19, 0w0])));
      check ("decodeProps rejects trailing bytes after salt/IV",
             expectCryptoCode ("CRYPTO-PROPS", fn () =>
               SevenZipCrypto.decodeProps (Word8Vector.fromList [0wx53, 0w0, 0w1, 0w2])));
      check ("deriveKey rejects negative numCyclesPower",
             expectCryptoCode ("CRYPTO-PROPS", fn () =>
               SevenZipCrypto.deriveKey {
                 password = "pw", props = {numCyclesPower = ~1, salt = Word8Vector.fromList [], iv = zeroIv},
                 maxCyclesPower = 24
               }));
      check ("deriveKey rejects numCyclesPower > 63",
             expectCryptoCode ("CRYPTO-PROPS", fn () =>
               SevenZipCrypto.deriveKey {
                 password = "pw", props = {numCyclesPower = 64, salt = Word8Vector.fromList [], iv = zeroIv},
                 maxCyclesPower = 64
               }));
      check ("decrypt rejects ciphertext shorter than unpackSize",
             expectCryptoCode ("AES-TRUNCATED", fn () =>
               SevenZipCrypto.decrypt {
                 password = "pw", props = p10, maxCyclesPower = 24,
                 unpackSize = IntInf.fromInt 32, data = ct16
               }))
    end

  val tests =
    Test.describe "7z/crypto" [
      Test.it "props-codec" testPropsCodec,
      Test.it "encrypt-decrypt-and-kdf-limit" testEncryptDecryptAndKdfLimit,
      Test.it "default-aes-distinct-salts-and-64bit-kdf-bug11" testDefaultAesDistinctSaltsAnd64BitKdfBug11,
      Test.it "crypto-input-validation" testCryptoInputValidation
    ]
end

structure SevenZipCryptoMain = Main (struct val name = "7z/crypto" val tests = SevenZipCryptoTests.tests end)
val () = SevenZipCryptoMain.main ()
