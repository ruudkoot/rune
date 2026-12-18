(* libraries: test/unit binary encoding *)
(* ArjCrypto: Standard Garble, GOST-40, GOST-256, and GOST-256-Long KATs
   (verified against open-source ARJ 3.10.22), 1-byte chunk invariance,
   archive round-trips, and wrong-password / missing-password errors. *)
structure ArjCryptoTests =
struct
  val check = Expect.that

  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun transformByChunks (st : ArjCrypto.state, v : Word8Vector.vector, chunkSz : int) =
    let
      val n = Word8Vector.length v
      val buf = ByteBuf.new n
      fun loop off =
        if off >= n then ()
        else
          let
            val take = Int.min (chunkSz, n - off)
            val part = ArjCrypto.transformSlice (st, Word8VectorSlice.slice (v, off, SOME take))
          in
            ByteBuf.pushBytes (buf, part);
            loop (off + take)
          end
    in
      loop 0;
      ByteBuf.toVector buf
    end

  fun testGostReferenceKats () =
    let
      val plain = Byte.stringToBytes "Hello ARJ GOST test 0123456789!"
      val p40 = {mode = ArjFormat.Gost40, password = "secret", passwordModifier = 0wxA5, rawMtime = 0wx58210000}
      val p256 = {mode = ArjFormat.Gost256, password = "secret", passwordModifier = 0wxA5, rawMtime = 0wx58210000}
      val p256l = {mode = ArjFormat.Gost256Long, password = "0123456789abcdefghijklmnopqrstuvwxyzABCD",
                   passwordModifier = 0wxA5, rawMtime = 0wx58210000}
      val c40 = ArjCrypto.encryptBytes p40 plain
      val c256 = ArjCrypto.encryptBytes p256 plain
      val c256l = ArjCrypto.encryptBytes p256l plain
    in
      check ("GOST-40 KAT exact", toHex c40 = "c4f95e9011321732da4e4916aaa3789481765790083c6523554756589aff92");
      check ("GOST-256 KAT exact", toHex c256 = "588503db27c8b0c9dc90566370a483f32a76aa283dce8604ede578618de637");
      check ("GOST-256-Long KAT exact", toHex c256l = "41ab7db75f7321cd0e7712abe68ccd3a3dd96c951a564ab165d30bdd6e8689");
      check ("GOST-40 decrypt", ArjCrypto.decryptBytes p40 c40 = plain);
      check ("GOST-256 decrypt", ArjCrypto.decryptBytes p256 c256 = plain);
      check ("GOST-256-Long decrypt", ArjCrypto.decryptBytes p256l c256l = plain);
      (* 1-byte and 3-byte chunk invariance *)
      check ("GOST-40 1-byte encrypt", transformByChunks (ArjCrypto.initEncrypt p40, plain, 1) = c40);
      check ("GOST-40 3-byte decrypt", transformByChunks (ArjCrypto.initDecrypt p40, c40, 3) = plain);
      check ("GOST-256 1-byte decrypt", transformByChunks (ArjCrypto.initDecrypt p256, c256, 1) = plain)
    end

  fun testArchiveEncryptionModes () =
    let
      val payload = Byte.stringToBytes (String.concat (List.tabulate (80, fn _ => "Secret ARJ payload line!\n")))
      fun checkMode (label, mode, pw) =
        let
          val opts : Arj.write_options = {
            archiveName = "enc.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
            fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437,
            ansiCodepage = false, emitR9Timestamps = false, prefix = Word8Vector.fromList [],
            reproducible = false, fixedTime = NONE, sortEntries = false,
            encryption = SOME (mode, pw), passwordModifier = SOME 0wx7B,
            protectionFactor = NONE, maxStreamBufferBytes = 1048576
          }
          val bytes = Arj.createBytes opts [{header = Arj.makeEntryHeader "secret.txt", data = payload}]
          val a = Arj.openBytes bytes
          val e = Arj.entryAt (a, 0)
          val got = Arj.readEntryWithPassword (a, e, pw)
          val () = check (label ^ " decrypt ok", got = payload)
          val () = Expect.raises (label ^ " requires password",
            fn Arj.ArjError {kind = Arj.PasswordRequired, ...} => true | _ => false,
            fn () => ignore (Arj.readEntry (a, e)))
          val () = Expect.raises (label ^ " wrong password rejected",
            fn Arj.ArjError {kind = Arj.WrongPassword, ...} => true | _ => false,
            fn () => ignore (Arj.readEntryWithPassword (a, e, "wrong-pw")))
          val () = Arj.close a
        in () end
    in
      checkMode ("StandardGarble", ArjFormat.StandardGarble, "hunter2");
      checkMode ("Gost40", ArjFormat.Gost40, "gost40-pass");
      checkMode ("Gost256", ArjFormat.Gost256, "gost256-strong-pass");
      checkMode ("Gost256Long", ArjFormat.Gost256Long, "long-password-exceeding-thirty-two-bytes-for-v2-kdf!")
    end

  val tests =
    Test.describe "arj/crypto" [
      Test.it "gost-reference-kats-and-chunk-invariance" testGostReferenceKats,
      Test.it "archive-encryption-modes" testArchiveEncryptionModes
    ]
end

structure ArjCryptoMain =
  Main (struct val name = "arj/crypto" val tests = ArjCryptoTests.tests end)
val () = ArjCryptoMain.main ()
