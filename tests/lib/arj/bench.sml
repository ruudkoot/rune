(* libraries: test/unit binary compress *)
(* Deterministic -O2 --count benchmark for lib/compress ArjLz and lib/arj
   (docs/plans/lib/arj.md, M12). *)
structure ArjBench =
struct
  val check = Expect.that

  fun mkText (n : int) : Word8Vector.vector =
    Byte.stringToBytes (String.concat (List.tabulate (n, fn i =>
      "row=" ^ Int.toString i ^ " key=alpha_beta_gamma val=0123456789abcdef\n")))

  fun runBench () =
    let
      val text = mkText 200
      val nInf = IntInf.fromInt (Word8Vector.length text)
      val c1 = ArjLz.compress ArjLz.Method1 text
      val d1 = ArjLz.decompress (ArjLz.Method1, nInf) c1
      val c4 = ArjLz.compress ArjLz.Method4 text
      val d4 = ArjLz.decompress (ArjLz.Method4, nInf) c4

      val specs = List.tabulate (100, fn i =>
        {header = Arj.makeEntryHeader ("dir/file_" ^ Int.toString i ^ ".txt"),
         data = Byte.stringToBytes ("payload-" ^ Int.toString i ^ "-" ^ String.implode (List.tabulate (64, fn k => Char.chr (65 + (k mod 26)))))})
      val archBytes = Arj.createBytes Arj.defaultWriteOptions specs
      val a = Arj.openBytes archBytes
      val e50 = Option.valOf (Arj.find (a, "dir/file_50.txt"))
      val got50 = Arj.readEntry (a, e50)
      val () = Arj.close a

      val ed = ArjEditor.openBytes archBytes
      val () = ArjEditor.replaceBytes ed ("dir/file_50.txt", Byte.stringToBytes "surgically updated!")
      val updatedBytes = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
      val () = ArjEditor.close ed

      val prot = ArjProtect.attachBytes {archiveBytes = updatedBytes, factor = 1}
      val arr = Word8Array.tabulate (Word8Vector.length prot, fn i => Word8Vector.sub (prot, i))
      val () = Word8Array.update (arr, 100, Word8.xorb (Word8Array.sub (arr, 100), 0wxFF))
      val () = Word8Array.update (arr, 2148, Word8.xorb (Word8Array.sub (arr, 2148), 0wxAA))
      val (_, rep) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = Word8Array.vector arr, externalXrj = NONE}
    in
      check ("ArjLz Method1 roundtrip", d1 = text);
      check ("ArjLz Method4 roundtrip", d4 = text);
      check ("100-entry ARJ extract", Word8Vector.length got50 > 0);
      check ("ARJ-PROTECT 2-sector repair", #repaired rep andalso #sectorsRecovered rep = 2)
    end

  val tests =
    Test.describe "arj/bench" [
      Test.it "arj-workload" runBench
    ]
end

structure ArjBenchMain =
  Main (struct val name = "arj/bench" val tests = ArjBench.tests end)
val () = ArjBenchMain.main ()
