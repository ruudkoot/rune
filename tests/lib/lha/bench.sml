(* libraries: test/unit compress encoding *)
(* Deterministic -O2 --count benchmark for lib/compress (Lzh) and lib/lha
   (docs/plans/lib/lha.md, M10). *)
structure LhaBench =
struct
  val check = Expect.that

  fun mkData (n : int) : Word8Vector.vector =
    let
      val pattern = "LHA/LHarc/LArc benchmark record 0123456789 abcdefghijklmnopqrstuvwxyz!\n"
      val pn = String.size pattern
    in
      Word8Vector.tabulate (n, fn i => Word8.fromInt (Char.ord (String.sub (pattern, i mod pn))))
    end

  fun runBench () =
    let
      val payload32k = mkData 32768
      val payload4k = mkData 4096
      val c5 = Lzh.compress Lzh.Lh5 payload32k
      val d5 = Lzh.decompress (Lzh.Lh5, IntInf.fromInt 32768) c5
      val c7 = Lzh.compress Lzh.Lh7 payload32k
      val d7 = Lzh.decompress (Lzh.Lh7, IntInf.fromInt 32768) c7
      val c1 = Lzh.compress Lzh.Lh1 payload4k
      val d1 = Lzh.decompress (Lzh.Lh1, IntInf.fromInt 4096) c1
      val cZ5 = Lzh.compress Lzh.Lz5 payload4k
      val dZ5 = Lzh.decompress (Lzh.Lz5, IntInf.fromInt 4096) cZ5

      val specs100 = List.tabulate (100, fn i =>
        {header = Lha.makeEntryHeader ("pkg/file_" ^ Int.toString i ^ ".txt"),
         data = mkData (512 + (i mod 7) * 128)})
      val archBytes = Lha.createBytes Lha.defaultWriteOptions specs100
      val a = Lha.openBytes archBytes
      val got50 = Lha.readEntry (a, Lha.entryAt (a, 50))

      val r = LhaStream.readFromBytes Lha.defaultReadOptions archBytes
      fun drain cnt =
        case LhaStream.nextEntry r of
          NONE => cnt
        | SOME se => (ignore (LhaStream.readAll se); drain (cnt + 1))
      val scanned = drain 0
      val _ = LhaStream.finishReader r

      val ed = LhaEditor.openBytes archBytes
      val () = LhaEditor.replaceBytes ed ("pkg/file_50.txt", Byte.stringToBytes "patched!")
      val () = LhaEditor.convertHeaderLevel ed LhaFormat.Level1
      val edited = LhaEditor.commitToBytes Lha.defaultWriteOptions ed
      val a2 = Lha.openBytes edited
    in
      check ("Lzh -lh5-/-lh7-/-lh1-/-lz5- bench roundtrips",
             d5 = payload32k andalso d7 = payload32k andalso d1 = payload4k andalso dZ5 = payload4k);
      check ("100-entry Level-2 open + extract + stream", Word8Vector.length got50 > 0 andalso scanned = 100);
      check ("100-entry surgical update + L2->L1 convert", Lha.entryCount a2 = 100)
    end

  val tests =
    Test.describe "lha/bench" [
      Test.it "lha-workload" runBench
    ]
end

structure LhaBenchMain = Main (struct val name = "lha/bench" val tests = LhaBench.tests end)
val () = LhaBenchMain.main ()
