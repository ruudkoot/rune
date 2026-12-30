(* libraries: test/unit compress checksum *)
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

  fun testEncryptedBcj2AndTotalLimits () =
    let
      val code = mkCode ()
      val encBcj2Opts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.FilterBcj2, solid = SevenZip.Solid,
        compressHeaders = true, password = SOME "bcj2-pw", encryptHeaders = false,
        kdfCyclesPower = 8, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = SOME 0w4242
      }
      val bcj2Bytes = SevenZip.createBytes encBcj2Opts [{header = SevenZip.makeEntryHeader "prog.bin", data = code}]
      val aBcj2 = SevenZip.openBytesWith {limits = SevenZip.defaultLimits, password = SOME "bcj2-pw"} bcj2Bytes
      val fi0 = SevenZip.folderAt (aBcj2, 0)
      val aesCoderCount =
        List.length (List.filter (fn m => m = SevenZipFormat.Aes256Sha256) (#methods fi0))
      val wrongBcj2 =
        let val aBad = SevenZip.openBytesWith {limits = SevenZip.defaultLimits, password = SOME "wrong"} bcj2Bytes
        in (ignore (SevenZip.readEntry (aBad, SevenZip.entryAt (aBad, 0))); false)
           handle SevenZip.SevenZipError {kind = SevenZip.WrongPassword, ...} => true
        end

      (* Multi-folder maxTotalUncompressed enforced in streamAll, verifyAll, and SevenZipStream *)
      val nonSolidOpts : SevenZip.write_options = {
        method = SevenZip.WriteCopy, filter = SevenZip.NoFilter, solid = SevenZip.NonSolid,
        compressHeaders = false, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      val chunk500 = Word8Vector.tabulate (500, fn i => Word8.fromInt (i mod 251))
      val multiArch = SevenZip.createBytes nonSolidOpts [
        {header = SevenZip.makeEntryHeader "m0.bin", data = chunk500},
        {header = SevenZip.makeEntryHeader "m1.bin", data = chunk500},
        {header = SevenZip.makeEntryHeader "m2.bin", data = chunk500}
      ]
      val d0 = SevenZip.defaultLimits
      val capTot : SevenZip.read_options = {
        limits = {
          maxEntries = #maxEntries d0, maxEntryUncompressed = SOME (IntInf.fromInt 1000),
          maxFolderUncompressed = SOME (IntInf.fromInt 1000),
          maxTotalUncompressed = SOME (IntInf.fromInt 1200),
          maxCompressionRatio = #maxCompressionRatio d0, ratioMinBytes = #ratioMinBytes d0,
          maxHeaderBytes = #maxHeaderBytes d0, maxHeaderChainDepth = #maxHeaderChainDepth d0,
          maxCodersPerFolder = #maxCodersPerFolder d0, maxDictSize = #maxDictSize d0,
          maxPpmdMemBytes = #maxPpmdMemBytes d0, maxKdfCyclesPower = #maxKdfCyclesPower d0,
          maxScanBytes = #maxScanBytes d0, allowPrefixBytes = #allowPrefixBytes d0,
          allowTrailingBytes = #allowTrailingBytes d0, allowDuplicateNames = #allowDuplicateNames d0
        },
        password = NONE
      }
      val aCap = SevenZip.openBytesWith capTot multiArch
      val streamAllBlocked =
        (SevenZip.streamAll (aCap, fn _ => true, fn _ => fn _ => ()); false)
        handle SevenZip.SevenZipError {kind = SevenZip.OutputLimitExceeded, ...} => true
      val verifyIssues = SevenZip.verifyAll aCap
      val verifyBlocked =
        List.exists (fn iss => #kind iss = SevenZip.OutputLimitExceeded) verifyIssues
      val pullBlocked =
        let
          val r = SevenZipStream.readFromBytes capTot multiArch
          fun drain () =
            case SevenZipStream.nextEntry r of
              NONE => false
            | SOME se => (ignore (SevenZipStream.readAll se); drain ())
        in
          (drain () handle SevenZip.SevenZipError {kind = SevenZip.OutputLimitExceeded, ...} => true)
        end

      (* Invalid BCJ filter properties (2 bytes instead of 0 or 4) rejected with CorruptFolder *)
      val badBcjFolder : SevenZipFormat.folder = {
        coders = [{method = SevenZipFormat.BcjX86, numInStreams = 1, numOutStreams = 1,
                   properties = Word8Vector.fromList [0w1, 0w2]}],
        bindPairs = [], packedStreamIndices = [0],
        unpackSizes = [IntInf.fromInt 4], unpackCrc = NONE
      }
      val badBcjHdr = SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
        archiveProperties = [], additionalStreams = NONE,
        mainStreams = SOME {
          packPos = IntInf.fromInt 0, packSizes = [IntInf.fromInt 4], packCrcs = [],
          folders = [badBcjFolder], numUnpackStreamsPerFolder = [1],
          subStreamSizes = [IntInf.fromInt 4], subStreamCrcs = [NONE]
        },
        files = [{name = "x.bin", kind = SevenZipFormat.File, hasStream = true,
                  size = IntInf.fromInt 4, crc32 = NONE, ctime = NONE, atime = NONE, mtime = NONE,
                  winAttrs = NONE, posixMode = NONE, startPos = NONE}],
        unknownFileProperties = []
      })
      val badBcjArch = Word8Vector.concat [
        SevenZipFormat.encodeSignatureHeader {
          nextHeaderOffset = IntInf.fromInt 4,
          nextHeaderSize = IntInf.fromInt (Word8Vector.length badBcjHdr),
          nextHeaderCrc = Crc32.compute badBcjHdr
        },
        Byte.stringToBytes "ABCD",
        badBcjHdr
      ]
      val badBcjRej =
        let val a = SevenZip.openBytes badBcjArch
        in (ignore (SevenZip.readEntry (a, SevenZip.entryAt (a, 0))); false)
           handle SevenZip.SevenZipError {kind = SevenZip.CorruptFolder, ...} => true
        end

      (* Tampered PackInfo packCrcs verified and rejected with ChecksumMismatch *)
      val copyFolder : SevenZipFormat.folder = {
        coders = [{method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 1,
                   properties = Word8Vector.fromList []}],
        bindPairs = [], packedStreamIndices = [0],
        unpackSizes = [IntInf.fromInt 4], unpackCrc = NONE
      }
      val badPackCrcHdr = SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
        archiveProperties = [], additionalStreams = NONE,
        mainStreams = SOME {
          packPos = IntInf.fromInt 0, packSizes = [IntInf.fromInt 4], packCrcs = [SOME 0wxDEADBEEF],
          folders = [copyFolder], numUnpackStreamsPerFolder = [1],
          subStreamSizes = [IntInf.fromInt 4], subStreamCrcs = [NONE]
        },
        files = [{name = "c.bin", kind = SevenZipFormat.File, hasStream = true,
                  size = IntInf.fromInt 4, crc32 = NONE, ctime = NONE, atime = NONE, mtime = NONE,
                  winAttrs = NONE, posixMode = NONE, startPos = NONE}],
        unknownFileProperties = []
      })
      val badPackCrcArch = Word8Vector.concat [
        SevenZipFormat.encodeSignatureHeader {
          nextHeaderOffset = IntInf.fromInt 4,
          nextHeaderSize = IntInf.fromInt (Word8Vector.length badPackCrcHdr),
          nextHeaderCrc = Crc32.compute badPackCrcHdr
        },
        Byte.stringToBytes "ABCD",
        badPackCrcHdr
      ]
      val badPackCrcRej =
        let val a = SevenZip.openBytes badPackCrcArch
        in (ignore (SevenZip.readEntry (a, SevenZip.entryAt (a, 0))); false)
           handle SevenZip.SevenZipError {kind = SevenZip.ChecksumMismatch, ...} => true
        end
    in
      check ("encrypted BCJ2 roundtrip", SevenZip.readEntry (aBcj2, SevenZip.entryAt (aBcj2, 0)) = code);
      check ("encrypted BCJ2 encrypts all 4 streams (4 AES coders)", aesCoderCount = 4);
      check ("encrypted BCJ2 wrong password rejected", wrongBcj2);
      check ("streamAll enforces maxTotalUncompressed across folders", streamAllBlocked);
      check ("verifyAll enforces maxTotalUncompressed across folders", verifyBlocked);
      check ("SevenZipStream enforces maxTotalUncompressed across folders", pullBlocked);
      check ("invalid BCJ properties rejected with CorruptFolder", badBcjRej);
      check ("PackInfo packCrcs mismatch rejected with ChecksumMismatch", badPackCrcRej)
    end

  val tests =
    Test.describe "7z/codecs_and_solid" [
      Test.it "all-methods-and-filters" testAllMethodsAndFilters,
      Test.it "solid-modes-and-encrypted-headers" testSolidModesAndEncryption,
      Test.it "encrypted-bcj2-and-total-limits" testEncryptedBcj2AndTotalLimits
    ]
end

structure SevenZipCodecsAndSolidMain =
  Main (struct val name = "7z/codecs_and_solid" val tests = SevenZipCodecsAndSolidTests.tests end)
val () = SevenZipCodecsAndSolidMain.main ()
