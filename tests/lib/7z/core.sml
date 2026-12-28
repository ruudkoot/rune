(* libraries: test/unit pretty compress archive *)
(* Unit tests for SevenZip core: empty archives, SFX stubs, .7z.001 multi-volume
   creation & transparent open, limits, validate/verifyAll, Pretty.doc, and
   reproducible deterministic builds. *)
structure SevenZipCoreTests =
struct
  val check = Expect.that

  fun expectErr (want : SevenZip.error_kind, f) =
    (ignore (f ()); false)
    handle SevenZip.SevenZipError {kind, ...} => kind = want

  fun testEmptySfxAndLimits () =
    let
      val emptyB = SevenZip.createBytes SevenZip.defaultWriteOptions []
      val aEmpty = SevenZip.openBytes emptyB
      val decoy = Byte.stringToBytes "ELF-STUB-377a\055\122\188\175\039\028-FAKE-SFX-STUB-PADDING-0123456789"
      val sfxOpts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 (Lzma.defaultProps, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = SevenZip.Solid,
        compressHeaders = true, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 19, prefix = decoy, reproducible = false,
        fixedTime = NONE, sortEntries = false, deterministicCryptoSeed = NONE
      }
      val sfxBytes = SevenZip.createBytes sfxOpts [
        {header = SevenZip.makeEntryHeader "readme.txt", data = Byte.stringToBytes "Hello from SFX 7z!\n"}
      ]
      val aSfx = SevenZip.openBytes sfxBytes
      val strictOpts : SevenZip.read_options = {limits = SevenZip.strictLimits, password = NONE}
      val listing = SevenZip.formatListing aSfx
      val badEmptySig = SevenZipFormat.encodeSignatureHeader {
        nextHeaderOffset = IntInf.fromInt 0,
        nextHeaderSize = IntInf.fromInt 0,
        nextHeaderCrc = 0wxDEADBEEF
      }
      val folderAtOk =
        SevenZip.folderCount aSfx = 1 andalso
        #index (SevenZip.folderAt (aSfx, 0)) = 0 andalso
        ((ignore (SevenZip.folderAt (aSfx, 1)); false) handle Subscript => true)
    in
      check ("empty 7z is 32 bytes, 0 entries", Word8Vector.length emptyB = 32 andalso SevenZip.entryCount aEmpty = 0);
      check ("empty 7z with non-zero nextHeaderCrc rejected",
             expectErr (SevenZip.ChecksumMismatch, fn () => SevenZip.openBytes badEmptySig));
      check ("folderAt O(1) lookup and bounds check", folderAtOk);
      check ("SFX prefix preserved", SevenZip.prefixBytes aSfx = decoy);
      check ("SFX entry decoded", SevenZip.readEntryText (aSfx, SevenZip.entryAt (aSfx, 0)) = "Hello from SFX 7z!\n");
      check ("strict rejects SFX prefix", expectErr (SevenZip.NotA7z, fn () => SevenZip.openBytesWith strictOpts sfxBytes));
      check ("validate clean", #valid (SevenZip.validate aSfx));
      check ("verifyAll clean", null (SevenZip.verifyAll aSfx));
      check ("Pretty listing contains filename", String.isSubstring "readme.txt" listing)
    end

  fun testMultiVolumeSplitAndReproducible () =
    let
      val base = let val p = OS.FileSys.tmpName () val () = OS.FileSys.remove p handle _ => () in p ^ ".7z" end
      val payload = Byte.stringToBytes (String.concat (List.tabulate (120, fn i => "line-" ^ Int.toString i ^ "-0123456789abcdef\n")))
      val specsA = [
        {header = SevenZip.makeEntryHeader "z.txt", data = payload},
        {header = SevenZip.makeEntryHeader "a.txt", data = Byte.stringToBytes "alpha"}
      ]
      val r1 = SevenZip.createBytes SevenZip.reproducibleWriteOptions specsA
      val r2 = SevenZip.createBytes SevenZip.reproducibleWriteOptions (List.rev specsA)
      val vols = SevenZip.createVolumes SevenZip.reproducibleWriteOptions {basePath = base, volumeSize = IntInf.fromInt 120} specsA
      val aMv = SevenZip.openFile (hd vols)
      val okMv =
        List.length vols >= 2 andalso
        SevenZip.entryCount aMv = 2 andalso
        SevenZip.readEntryText (aMv, Option.valOf (SevenZip.find (aMv, "a.txt"))) = "alpha" andalso
        SevenZip.readEntry (aMv, Option.valOf (SevenZip.find (aMv, "z.txt"))) = payload andalso
        null (SevenZip.verifyAll aMv)
      val () = SevenZip.close aMv
      val () = List.app (fn p => OS.FileSys.remove p handle _ => ()) vols
    in
      check ("reproducible bit-for-bit identical regardless of input order", r1 = r2);
      check ("multi-volume .7z.001..N split & auto-discovery", okMv)
    end

  val tests =
    Test.describe "7z/core" [
      Test.it "empty-sfx-and-limits" testEmptySfxAndLimits,
      Test.it "multivolume-and-reproducible" testMultiVolumeSplitAndReproducible
    ]
end

structure SevenZipCoreMain = Main (struct val name = "7z/core" val tests = SevenZipCoreTests.tests end)
val () = SevenZipCoreMain.main ()
