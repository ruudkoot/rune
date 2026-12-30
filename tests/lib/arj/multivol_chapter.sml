(* libraries: test/unit binary encoding io archive *)
(* Multi-volume splitting/reassembly and ARJ 2.50+ chapter archive tests. *)
structure ArjMultiVolChapterTests =
struct
  val check = Expect.that

  val arj310ChapB64 =
    "YOosACILAQIQAAJdc3sda3N7HWsAAAAAAAAAAAAAAAAAAgAAAABjaGFwLmFyagAACMqjBAAAYOo6" ^
    "AC4LAQIQAQBzYHsdazcAAABJAAAAexvQwgAApBEBAQAAAABgex1rYHsdawAAAABzYW1wbGUudHh0" ^
    "AACNDXEUAAAAKEp2sSiGe8AfuuVpVyONLJa4O/j4FOELyCowABNyq4Fu+h7hlRw+hu+EeOZTpUMc" ^
    "nzRT8HbAYOopAB4LAQIAAQVzc3sdawAAAAAAAAAAAAAAAAAAAAABATw8PDAwMT4+PgAAQGum6wAA" ^
    "YOo3AC4LAQIQAQBzYHsda5sAAAB4aQAAJob2WAAApBECAgAAAABgex1rYHsdawAAAABiaWcudHh0" ^
    "AABgJWMRAAAAlVCQoFiP+x2gH+VaEWSpKqH11cDTi0ZtUHjgAAnjjfGtcrtItpPrvHSfcZ17eNon" ^
    "zfSN/zuvL78jnOFnBYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsW" ^
    "LFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWLFixYsWf7GDqKQAeCwEC" ^
    "AAEFc3N7HWsAAAAAAAAAAAAAAAAAAAAAAgI8PDwwMDI+Pj4AANCnZqcAAGDqAAA="

  fun mkPrng (n : int, seed0 : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed0
      fun next () =
        let val x = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
        in st := x; Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (x, 0w24))) end
    in Word8Vector.tabulate (n, fn _ => next ()) end

  fun testMultiVolumeRoundTrip () =
    let
      val randA = mkPrng (28000, 0wx11223344)
      val randB = mkPrng (15000, 0wx55667788)
      val specs = [
        {header = Arj.makeEntryHeader "part_a.bin", data = randA},
        {header = Arj.makeEntryHeader "part_b.bin", data = randB}
      ]
      val vols = Arj.createVolumes Arj.defaultWriteOptions {maxVolumeBytes = IntInf.fromInt 12000, specs = specs}
      val () = check ("split into >= 4 volumes", List.length vols >= 4)
      val srcs = List.map ByteSource.fromBytes vols
      val arch = Arj.openVolumes Arj.defaultReadOptions srcs
      val () = check ("reassembled entryCount=2", Arj.entryCount arch = 2)
      val eA = Arj.entryAt (arch, 0)
      val eB = Arj.entryAt (arch, 1)
      val () = check ("part_a spans multiple fragments", List.length (#fragments eA) >= 2)
      val () = check ("part_a reassembled byte-exact", Arj.readEntry (arch, eA) = randA)
      val () = check ("part_b reassembled byte-exact", Arj.readEntry (arch, eB) = randB)
      val () = Arj.close arch

      (* Missing volume 1 must fail cleanly with CorruptMultiVolume *)
      val () = Expect.raises ("truncated volume set rejected",
        fn Arj.ArjError {kind = Arj.CorruptMultiVolume, ...} => true | _ => false,
        fn () => ignore (Arj.openVolumes Arj.defaultReadOptions [ByteSource.fromBytes (hd vols)]))
    in () end

  fun testChapterArchives () =
    let
      (* Decode genuine arj 3.10.22 2-chapter archive *)
      val realChap = Option.valOf (Base64.decodeWith Base64.standardLenient arj310ChapB64)
      val aReal = Arj.openBytes realChap
      val () = check ("real chap.arj has 2 chapters", Arj.chapterCount aReal = 2)
      val () = check ("real chap.arj chapter 1 has 1 entry", List.length (Arj.entriesInChapter (aReal, 1)) = 1)
      val () = check ("real chap.arj chapter 2 has 1 entry", List.length (Arj.entriesInChapter (aReal, 2)) = 1)
      val () = Arj.close aReal

      (* Build chapter 1 -> append chapter 2 via ArjEditor.commitAsNewChapter -> delete chapter 2 *)
      val c1 = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "a.txt", fileType = ArjFormat.Binary, method = NONE, mtime = NONE, atime = NONE, ctime = NONE,
                   dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [],
                   firstChapter = 1, lastChapter = 1, encryption = NONE, passwordModifier = NONE},
         data = Byte.stringToBytes "v1"},
        {header = {name = "<<<001>>>", fileType = ArjFormat.ChapterLabel, method = SOME ArjFormat.Store, mtime = NONE,
                   atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0w0, comment = "", extendedHeaders = [],
                   firstChapter = 1, lastChapter = 1, encryption = NONE, passwordModifier = NONE},
         data = Word8Vector.fromList []}
      ]
      val ed = ArjEditor.openBytes c1
      val () = ArjEditor.commitAsNewChapter ed
      val () = ArjEditor.addBytes ed (Arj.makeEntryHeader "b.txt", Byte.stringToBytes "added in ch2")
      val c2 = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
      val () = ArjEditor.close ed

      val a2 = Arj.openBytes c2
      val () = check ("chapter 2 archive has 2 chapters", Arj.chapterCount a2 = 2)
      val () = check ("chapter 1 sees a.txt", List.length (Arj.entriesInChapter (a2, 1)) = 1)
      val () = check ("chapter 2 sees a.txt & b.txt", List.length (Arj.entriesInChapter (a2, 2)) = 2)
      val () = Arj.close a2

      val edDel = ArjEditor.openBytes c2
      val () = ArjEditor.deleteChapter edDel 2
      val c1Again = ArjEditor.commitToBytes Arj.defaultWriteOptions edDel
      val () = ArjEditor.close edDel
      val aDel = Arj.openBytes c1Again
      val () = check ("deleteChapter removed ch2-only b.txt", Arj.find (aDel, "b.txt") = NONE)
      val () = check ("deleteChapter kept a.txt", Option.isSome (Arj.find (aDel, "a.txt")))
      val () = Arj.close aDel

      (* Deleting chapter 1 from a 2-chapter archive updates firstChapter of spanning entries to 2 *)
      val edDel1 = ArjEditor.openBytes c2
      val () = ArjEditor.deleteChapter edDel1 1
      val cOnly2 = ArjEditor.commitToBytes Arj.defaultWriteOptions edDel1
      val () = ArjEditor.close edDel1
      val aOnly2 = Arj.openBytes cOnly2
      val aEntry = Option.valOf (Arj.find (aOnly2, "a.txt"))
      val () = check ("deleteChapter 1 shifts spanning entry firstChapter to 2", #firstChapter aEntry = 2)
      val () = Arj.close aOnly2
    in () end

  fun testMixedMethodMultiVolAndCrossChunkText () =
    let
      (* First 18000 bytes compressible (Method 1) + 400 bytes random tail (falls back to Store on final fragment!) *)
      val prefixComp = Word8Vector.tabulate (18000, fn i => Word8.fromInt (65 + (i mod 4)))
      val tailRand = mkPrng (400, 0wx99887766)
      val mixed = Word8Vector.concat [prefixComp, tailRand]
      val vols = Arj.createVolumes Arj.defaultWriteOptions {
        maxVolumeBytes = IntInf.fromInt 10000,
        specs = [{header = Arj.makeEntryHeader "mixed.bin", data = mixed}]
      }
      val arch = Arj.openVolumes Arj.defaultReadOptions (List.map ByteSource.fromBytes vols)
      val e = Arj.entryAt (arch, 0)
      val got = Arj.readEntry (arch, e)
      val () = check ("mixed-method multi-volume entry spans >= 2 fragments", List.length (#fragments e) >= 2)
      val () = check ("mixed-method multi-volume entry decompresses bit-exact", got = mixed)
      val () = Arj.close arch

      (* Encrypted multi-volume roundtrip *)
      val encOpts : Arj.write_options = {
        archiveName = "encmv.arj", comment = "", defaultMethod = ArjFormat.CompressedMost,
        fallbackToStore = true, hostOs = ArjFormat.Unix, encoding = Encoding.Cp437,
        ansiCodepage = false, emitR9Timestamps = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        encryption = SOME (ArjFormat.Gost40, "mvpass"), passwordModifier = SOME 0wx33,
        protectionFactor = NONE, maxStreamBufferBytes = 1048576
      }
      val encVols = Arj.createVolumes encOpts {
        maxVolumeBytes = IntInf.fromInt 10000,
        specs = [{header = Arj.makeEntryHeader "secret.bin", data = mixed}]
      }
      val encArch = Arj.openVolumes Arj.defaultReadOptions (List.map ByteSource.fromBytes encVols)
      val gotEnc = Arj.readEntryWithPassword (encArch, Arj.entryAt (encArch, 0), "mvpass")
      val () = check ("encrypted multi-volume roundtrip bit-exact", gotEnc = mixed)
      val () = Arj.close encArch

      (* Cross-chunk CRLF->LF normalization with \r at byte 8191 and \n at byte 8192 *)
      val chunkHead = CharVector.tabulate (8191, fn _ => #"A")
      val textPayload = chunkHead ^ "\r\nTAIL\r\nEND\r"
      val expectedNorm = chunkHead ^ "\nTAIL\nEND\r"
      val textHdr : Arj.entry_header = {
        name = "boundary.txt", fileType = ArjFormat.Text, method = SOME ArjFormat.Store,
        mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
        comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
        encryption = NONE, passwordModifier = NONE
      }
      val textArj = Arj.createBytes Arj.defaultWriteOptions [{header = textHdr, data = Byte.stringToBytes textPayload}]
      val aTxt = Arj.openBytes textArj
      val gotTxt = Arj.readEntryText (aTxt, Arj.entryAt (aTxt, 0))
      val () = check ("cross-chunk CRLF->LF preserves trailing CR and strips boundary CRLF", gotTxt = expectedNorm)
      val () = Arj.close aTxt
    in () end

  val tests =
    Test.describe "arj/multivol_chapter" [
      Test.it "multi-volume-roundtrip" testMultiVolumeRoundTrip,
      Test.it "chapter-archives" testChapterArchives,
      Test.it "mixed-method-multivol-and-cross-chunk-text" testMixedMethodMultiVolAndCrossChunkText
    ]
end

structure ArjMultiVolChapterMain =
  Main (struct val name = "arj/multivol_chapter" val tests = ArjMultiVolChapterTests.tests end)
val () = ArjMultiVolChapterMain.main ()
