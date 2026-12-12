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

  val tests =
    Test.describe "7z/crypto" [
      Test.it "props-codec" testPropsCodec,
      Test.it "encrypt-decrypt-and-kdf-limit" testEncryptDecryptAndKdfLimit
    ]
end

structure SevenZipCryptoMain = Main (struct val name = "7z/crypto" val tests = SevenZipCryptoTests.tests end)
val () = SevenZipCryptoMain.main ()
