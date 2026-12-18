(* libraries: test/unit binary compress *)
(* Zip: deterministic -O2 --count microbenchmark workload (docs/plans/lib/zip.md, M13). *)
structure ZipBench =
struct
  val check = Expect.that

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun runBench () =
    let
      val doc = Byte.stringToBytes (repeatStr (200, "The quick brown fox jumps over the lazy dog 0123456789.\n"))
      val def = DeflateStream.newDeflater Deflate.Default
      val cDef = Word8Vector.concat [
        DeflateStream.deflateChunk (def, Word8VectorSlice.full doc),
        DeflateStream.finishDeflate def
      ]
      val inf = DeflateStream.newInflater DeflateStream.defaultInflateOptions
      val {out = dDef, ...} = DeflateStream.inflateChunk (inf, Word8VectorSlice.full cDef)

      val cBz = Bzip2.compress 1 doc
      val dBz = Bzip2.decompress cBz

      val lzOpts : Lzma.encode_options = {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 32768},
        level = Deflate.Fast,
        writeEndMarker = true
      }
      val cLz = Lzma.compressZip lzOpts doc
      val {data = dLz, ...} = Lzma.decompressZipSlice Lzma.defaultDecodeOptions (Word8VectorSlice.full cLz)

      val cZs = Zstd.compress Deflate.Default doc
      val dZs = Zstd.decompress cZs

      val payload = Byte.stringToBytes (repeatStr (10, "entry-content-line-0123456789\n"))
      val specs = List.tabulate (200, fn i =>
        {header = Zip.makeEntryHeader ("dir" ^ Int.toString (i div 20) ^ "/file_" ^ Int.toString i ^ ".txt"),
         data = payload})
      val z = Zip.createBytes Zip.defaultWriteOptions specs
      val a = Zip.openBytes z
      val eMid = Option.valOf (Zip.find (a, "dir5/file_105.txt"))
      val gotMid = Zip.readEntry (a, eMid)
      val () = Zip.close a

      val ed = ZipEditor.openBytes z
      val () = ZipEditor.replaceBytes ed ("dir5/file_105.txt", Byte.stringToBytes "patched!")
      val z2 = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
      val () = ZipEditor.close ed
      val a2 = Zip.openBytes z2
      val cnt2 = Zip.entryCount a2
      val () = Zip.close a2
    in
      check ("DeflateStream round-trip", dDef = doc);
      check ("Bzip2 round-trip", dBz = doc);
      check ("Lzma round-trip", dLz = doc);
      check ("Zstd round-trip", dZs = doc);
      check ("200-entry ZIP lookup", gotMid = payload);
      check ("ZipEditor surgical update preserves 200 entries", cnt2 = 200)
    end

  val tests =
    Test.describe "zip/bench"
      [Test.it "codecs-zip-and-editor" runBench]
end

structure ZipBenchMain =
  Main (struct val name = "zip/bench" val tests = ZipBench.tests end)
val () = ZipBenchMain.main ()
