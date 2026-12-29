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
      (* 5-byte zero stream claiming 100 MB with maxOutput=NONE: must NOT OOM and must reject TRUNCATED *)
      val zeros5 = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]
      val preAllocBomb = expectErr ("TRUNCATED", fn () =>
        Ppmd.decompress7zWith {
          params = {order = 4, memSize = 16384},
          expectedSize = IntInf.fromInt 100000000,
          maxOutput = NONE,
          maxMemBytes = SOME 65536
        } zeros5)
      val truncZeroPad = expectErr ("TRUNCATED", fn () =>
        Ppmd.decompress7z ({order = 4, memSize = 16384}, IntInf.fromInt 1024) zeros5)
      val negMemCap = expectErr ("INVALID-LIMIT", fn () =>
        Ppmd.new7zInflater {
          params = {order = 4, memSize = 16384},
          expectedSize = IntInf.fromInt 16,
          maxOutput = SOME (IntInf.fromInt 1024),
          maxMemBytes = SOME ~1
        })
      val props4G = expectErr ("PPMD-HEADER", fn () =>
        Ppmd.decodeProps5 (Word8Vector.fromList [0w6, 0wxFF, 0wxFF, 0wxFF, 0wxFF]))
      val badOrder = expectErr ("PPMD-HEADER", fn () =>
        Ppmd.encodeProps5 {order = 65, memSize = 65536})
    in
      check ("PPMd7 maxMemBytes cap rejects OOM before allocation", oomMem);
      check ("PPMd7 maxOutput cap enforced", outCap);
      check ("PPMd7 100 MB expectedSize on 5B stream fails TRUNCATED without OOM", preAllocBomb);
      check ("PPMd7 truncated 5-byte stream does not zero-pad infinitely", truncZeroPad);
      check ("PPMd7 negative maxMemBytes raises INVALID-LIMIT", negMemCap);
      check ("PPMd7 decodeProps5 rejects 4 GiB memSize (> 2147483647)", props4G);
      check ("PPMd7 encodeProps5 rejects order > 64", badOrder)
    end

  fun testStreamingPpmd () =
    let
      val payload = mkRepeat ("PPMd7 streaming 1-byte chunk test line.\n", 25)
      val n = Word8Vector.length payload
      val p : Ppmd.params = {order = 6, memSize = 65536}
      val def = Ppmd.new7zDeflater p
      val dChunks = ref ([] : Word8Vector.vector list)
      fun feedDef i =
        if i >= n then ()
        else
          let val take = Int.min (13, n - i)
              val c = Ppmd.deflateChunk (def, Word8VectorSlice.slice (payload, i, SOME take))
          in if Word8Vector.length c > 0 then dChunks := c :: !dChunks else (); feedDef (i + take) end
      val () = feedDef 0
      val emittedBeforeFinish = not (null (!dChunks))
      val dTail = Ppmd.finishDeflate def
      val enc = Word8Vector.concat (List.rev (dTail :: !dChunks))
      val stDef = Ppmd.deflaterStats def
      val encOneShot = Ppmd.compress7z p payload
      val emptyDef = Ppmd.new7zDeflater p
      val emptyOut = Ppmd.finishDeflate emptyDef

      val opts = Ppmd.defaultDecodeOptions (p, IntInf.fromInt n)
      val decWhole = Ppmd.decompressWith opts enc
      val inf = Ppmd.new7zInflater opts
      val iChunks = ref ([] : Word8Vector.vector list)
      val m = Word8Vector.length enc
      fun feedInf i =
        if i >= m then ()
        else
          let val _ = Ppmd.inflateInto (inf, Word8VectorSlice.slice (enc, i, SOME 1),
                                        fn sl => iChunks := Word8VectorSlice.vector sl :: !iChunks)
          in feedInf (i + 1) end
      val () = feedInf 0
      val () = Ppmd.finishInflate inf
      val stInf = Ppmd.inflaterStats inf
    in
      check ("PPMd7 streaming deflater/inflater 1B-chunk roundtrip",
        Word8Vector.concat (List.rev (!iChunks)) = payload);
      check ("PPMd.decompressWith matches", decWhole = payload);
      check ("PPMd.inflaterStats counts match",
        #finished stInf andalso #totalOut stInf = IntInf.fromInt n andalso #totalIn stInf = IntInf.fromInt m);
      check ("PPMd.deflaterStats counts match",
        #finished stDef andalso #totalIn stDef = IntInf.fromInt n andalso #totalOut stDef = IntInf.fromInt m);
      check ("PPMd.deflateChunk emits incrementally and matches compress7z",
        emittedBeforeFinish andalso enc = encOneShot);
      check ("PPMd empty streaming deflater emits empty vector",
        Word8Vector.length emptyOut = 0)
    end

  val tests =
    Test.describe "compress/ppmd" [
      Test.it "props-and-roundtrips-incl-glue-restart" testPropsAndRoundTrips,
      Test.it "oom-and-output-guards" testOomAndOutputGuards,
      Test.it "streaming-ppmd-1byte-inflate-into-and-stats" testStreamingPpmd
    ]
end

structure CompressPpmdMain = Main (struct val name = "compress/ppmd" val tests = CompressPpmdTests.tests end)
val () = CompressPpmdMain.main ()
