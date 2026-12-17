(* libraries: test/unit *)
(* Unit and security tests for lib/compress Ppmd (PPMd Variant H / PPMd7). *)
structure CompressPpmdTests =
struct
  val check = Expect.that

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun expectErr (want, f) =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = want

  fun testPropsAndRoundTrips () =
    let
      val text = mkRepeat ("The quick brown fox jumps over the lazy dog in PPMd Variant H!\n", 80)
      val small = Byte.stringToBytes "A"
      val empty = Byte.stringToBytes ""
      val bin = Word8Vector.tabulate (2000, fn i => Word8.fromInt ((i * 37 + 13) mod 256))
      fun checkOrder (ord, mem, payload) =
        let
          val p : Ppmd.params = {order = ord, memSize = mem}
          val enc = Ppmd.compress7z p payload
          val dec = Ppmd.decompress7z (p, IntInf.fromInt (Word8Vector.length payload)) enc
        in
          check ("PPMd7 order " ^ Int.toString ord ^ " roundtrip", dec = payload)
        end
    in
      check ("5-byte props roundtrip", Ppmd.decodeProps5 (Ppmd.encodeProps5 Ppmd.defaultParams) = Ppmd.defaultParams);
      checkOrder (2, 65536, text);
      checkOrder (6, 262144, text);
      checkOrder (16, 262144, text);
      (* Small arena to exercise GlueFreeBlocks + RestartModelRare! *)
      checkOrder (6, 8192, text);
      checkOrder (6, 65536, small);
      checkOrder (6, 65536, empty);
      checkOrder (6, 262144, bin)
    end

  fun testOomAndOutputGuards () =
    let
      val oomMem = expectErr ("PPMD-MEM-LIMIT", fn () =>
        Ppmd.new7zInflater {
          params = {order = 6, memSize = 100000000},
          expectedSize = IntInf.fromInt 16,
          maxOutput = SOME (IntInf.fromInt 1024),
          maxMemBytes = SOME 65536
        })
      val z = Word8Vector.tabulate (8192, fn _ => 0w0)
      val c = Ppmd.compress7z {order = 6, memSize = 65536} z
      val outCap = expectErr ("OUTPUT-LIMIT", fn () =>
        Ppmd.decompress7zWith {
          params = {order = 6, memSize = 65536},
          expectedSize = IntInf.fromInt 8192,
          maxOutput = SOME (IntInf.fromInt 512),
          maxMemBytes = SOME 1048576
        } c)
    in
      check ("PPMd7 maxMemBytes cap rejects OOM before allocation", oomMem);
      check ("PPMd7 maxOutput cap enforced", outCap)
    end

  val tests =
    Test.describe "compress/ppmd" [
      Test.it "props-and-roundtrips-incl-glue-restart" testPropsAndRoundTrips,
      Test.it "oom-and-output-guards" testOomAndOutputGuards
    ]
end

structure CompressPpmdMain = Main (struct val name = "compress/ppmd" val tests = CompressPpmdTests.tests end)
val () = CompressPpmdMain.main ()
