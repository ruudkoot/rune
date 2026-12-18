(* libraries: test/unit compress *)
(* Unit tests for all 7z codecs (Copy, LZMA2, LZMA1, PPMd7, BZip2, Deflate,
   Zstd), filter pipelines (BCJ, BCJ2, ARM64, Delta, Swap4), solid modes,
   encrypted payloads & encrypted headers, and single-pass solid streaming. *)
structure SevenZipCodecsAndSolidTests =
struct
  val check = Expect.that

  fun mkText () = Byte.stringToBytes (String.concat (List.tabulate (50, fn i => "7z codec line " ^ Int.toString i ^ " abcdef!\n")))
  fun mkCode () = Word8Vector.concat (List.tabulate (12, fn _ =>
    Word8Vector.fromList (List.map Word8.fromInt [
      0xE8, 0x10, 0x00, 0x00, 0x00, 0x90, 0xE9, 0x20, 0x00, 0x00, 0x00, 0x0F, 0x84, 0x08, 0x00, 0x00, 0x00, 0xC3,
      0x04, 0x00, 0x00, 0x94, 0x01, 0x00, 0x00, 0x90
    ])))

  fun testAllMethodsAndFilters () =
    let
      val text = mkText ()
      val code = mkCode ()
      val combos = [
        ("Copy", SevenZip.WriteCopy, SevenZip.NoFilter, text),
        ("LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, text),
        ("LZMA1", SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.NoFilter, text),
        ("PPMd7", SevenZip.WritePpmd {order = 6, memSize = 262144}, SevenZip.NoFilter, text),
        ("BZip2", SevenZip.WriteBzip2 1, SevenZip.NoFilter, text),
        ("Deflate", SevenZip.WriteDeflate Deflate.Default, SevenZip.NoFilter, text),
        ("Zstd", SevenZip.WriteZstd Zstd.defaultEncodeOptions, SevenZip.NoFilter, text),
        ("BCJ+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.X86, code),
        ("ARM64+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.Arm64, code),
        ("Delta4+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle (Bcj.Delta 4), text),
        ("Swap4+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterSingle Bcj.Swap4, code),
        ("BCJ2+LZMA2", SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast), SevenZip.FilterBcj2, code)
      ]
      fun checkCombo (lbl, m, f, payload) =
        let
          val opts : SevenZip.write_options = {
            method = m, filter = f, solid = SevenZip.Solid,
            compressHeaders = true, password = NONE, encryptHeaders = false,
            kdfCyclesPower = 12, prefix = Word8Vector.fromList [],
            reproducible = false, fixedTime = NONE, sortEntries = false,
            deterministicCryptoSeed = NONE
          }
          val bytes = SevenZip.createBytes opts [{header = SevenZip.makeEntryHeader "item.bin", data = payload}]
          val a = SevenZip.openBytes bytes
        in
          check (lbl ^ " roundtrip", SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) = payload);
          check (lbl ^ " verifyAll clean", null (SevenZip.verifyAll a))
        end
    in
      List.app checkCombo combos
    end

  fun testSolidModesAndEncryption () =
    let
      val specs = List.tabulate (10, fn i =>
        {header = SevenZip.makeEntryHeader ("f" ^ Int.toString i ^ (if i mod 2 = 0 then ".txt" else ".bin")),
         data = Byte.stringToBytes ("payload-" ^ Int.toString i ^ "-" ^ String.concat (List.tabulate (10, fn _ => "0123456789")))})
      fun mkOpts (solidM, pwdOpt, encHdr) : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = solidM,
        compressHeaders = true, password = pwdOpt, encryptHeaders = encHdr,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = SOME 0w12345
      }
      val solidB = SevenZip.createBytes (mkOpts (SevenZip.Solid, NONE, false)) specs
      val nonSolidB = SevenZip.createBytes (mkOpts (SevenZip.NonSolid, NONE, false)) specs
      val extB = SevenZip.createBytes (mkOpts (SevenZip.SolidByExtension, NONE, false)) specs
      val encB = SevenZip.createBytes (mkOpts (SevenZip.Solid, SOME "secret7z", true)) specs

      val aSolid = SevenZip.openBytes solidB
      val aNonSolid = SevenZip.openBytes nonSolidB
      val aExt = SevenZip.openBytes extB

      val noPwdReq =
        (ignore (SevenZip.openBytes encB); false)
        handle SevenZip.SevenZipError {kind = SevenZip.PasswordRequired, ...} => true
      val wrongPwd =
        (ignore (SevenZip.openBytesWith {limits = SevenZip.defaultLimits, password = SOME "wrong"} encB); false)
        handle SevenZip.SevenZipError {kind = SevenZip.WrongPassword, ...} => true
      val aEnc = SevenZip.openBytesWith {limits = SevenZip.defaultLimits, password = SOME "secret7z"} encB
      val r = SevenZipStream.newReader aSolid
      fun drain n = case SevenZipStream.nextEntry r of NONE => n | SOME se => (ignore (SevenZipStream.readAll se); drain (n + 1))
      val gotN = drain 0
      val sum = SevenZipStream.finishReader r
    in
      check ("Solid packs into 1 folder", SevenZip.folderCount aSolid = 1);
      check ("NonSolid packs into 10 folders", SevenZip.folderCount aNonSolid = 10);
      check ("SolidByExtension packs into 2 folders (.txt & .bin)", SevenZip.folderCount aExt = 2);
      check ("Single-pass pull reader decoded solid folder exactly ONCE", gotN = 10 andalso #foldersDecoded sum = 1);
      check ("Encrypted header rejects missing password", noPwdReq);
      check ("Encrypted header rejects wrong password", wrongPwd);
      check ("Encrypted header opens and verifies with right password",
             SevenZip.headerEncrypted aEnc andalso SevenZip.entryCount aEnc = 10 andalso null (SevenZip.verifyAll aEnc))
    end

  val tests =
    Test.describe "7z/codecs_and_solid" [
      Test.it "all-methods-and-filters" testAllMethodsAndFilters,
      Test.it "solid-modes-and-encrypted-headers" testSolidModesAndEncryption
    ]
end

structure SevenZipCodecsAndSolidMain =
  Main (struct val name = "7z/codecs_and_solid" val tests = SevenZipCodecsAndSolidTests.tests end)
val () = SevenZipCodecsAndSolidMain.main ()
