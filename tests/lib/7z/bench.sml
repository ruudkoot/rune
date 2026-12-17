(* libraries: test/unit compress *)
(* Deterministic -O2 --count benchmark for lib/compress (Lzma2, Bcj, Ppmd) and
   lib/7z (docs/plans/lib/7zip.md, M11). *)
structure SevenZipBench =
struct
  val check = Expect.that

  fun mkData (n : int) : Word8Vector.vector =
    let
      val pat = "7z LZMA2/PPMd/BCJ benchmark record 0123456789 abcdefghijklmnopqrstuvwxyz!\n"
      val pn = String.size pat
    in Word8Vector.tabulate (n, fn i => Word8.fromInt (Char.ord (String.sub (pat, i mod pn)))) end

  fun runBench () =
    let
      val p16k = mkData 16384
      val p4k = mkData 4096
      val {data = c2, dictProp} = Lzma2.compress {props = {lc = 3, lp = 0, pb = 2, dictSize = 65536}, level = Deflate.Fast} p16k
      val d2 = Lzma2.decompress dictProp c2
      val cp = Ppmd.compress7z {order = 6, memSize = 262144} p4k
      val dp = Ppmd.decompress7z ({order = 6, memSize = 262144}, IntInf.fromInt 4096) cp
      val bcjEnc = Bcj.encode (Bcj.X86, 0w0) p4k
      val bcjDec = Bcj.decode (Bcj.X86, 0w0) bcjEnc

      val specs = List.tabulate (40, fn i =>
        {header = SevenZip.makeEntryHeader ("pkg/file_" ^ Int.toString i ^ ".txt"),
         data = mkData (256 + (i mod 5) * 64)})
      val wOpts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.NoFilter,
        solid = SevenZip.SolidLimit {maxFiles = 10, maxBytes = IntInf.fromInt 65536},
        compressHeaders = true, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 12, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      val archB = SevenZip.createBytes wOpts specs
      val a = SevenZip.openBytes archB
      val r = SevenZipStream.newReader a
      fun drain k = case SevenZipStream.nextEntry r of NONE => k | SOME se => (ignore (SevenZipStream.readAll se); drain (k + 1))
      val nRead = drain 0
      val _ = SevenZipStream.finishReader r

      (* Surgical edit touching 1 of 4 solid blocks (3 solid blocks raw-copied!) *)
      val ed = SevenZipEditor.openBytes archB
      val () = SevenZipEditor.replaceBytes ed ("pkg/file_15.txt", Byte.stringToBytes "patched!")
      val () = SevenZipEditor.rename ed {from = "pkg/file_0.txt", to = "pkg/file_0_renamed.txt"}
      val pl = SevenZipEditor.plan ed
      val editedB = SevenZipEditor.commitToBytes wOpts ed
      val a2 = SevenZip.openBytes editedB
    in
      check ("Lzma2 + Ppmd + Bcj bench roundtrips", d2 = p16k andalso dp = p4k andalso bcjDec = p4k);
      check ("40-entry 4-solid-block single-pass stream", nRead = 40);
      check ("surgical update raw-copies 3 untouched solid blocks", #rawCopiedFolders pl = 3 andalso SevenZip.entryCount a2 = 40)
    end

  val tests =
    Test.describe "7z/bench" [
      Test.it "7z-workload" runBench
    ]
end

structure SevenZipBenchMain = Main (struct val name = "7z/bench" val tests = SevenZipBench.tests end)
val () = SevenZipBenchMain.main ()
