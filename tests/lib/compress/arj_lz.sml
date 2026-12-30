(* libraries: test/unit *)
(* Unit and security tests for lib/compress ArjLz (ARJ Methods 1-4). *)
structure CompressArjLzTests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

  fun mkRepeat (s : string, n : int) : Word8Vector.vector =
    Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun mkPrng (n : int, seed0 : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed0
      fun next () =
        let
          val x = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
          val () = st := x
        in
          Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (x, 0w24)))
        end
    in
      Word8Vector.tabulate (n, fn _ => next ())
    end

  fun inflateByChunks (opts : ArjLz.decode_options, comp : Word8Vector.vector, chunkSz : int)
      : Word8Vector.vector =
    let
      val inf = ArjLz.newInflater opts
      val n = Word8Vector.length comp
      val acc = ref ([] : Word8Vector.vector list)
      fun loop off =
        if off >= n then ()
        else
          let
            val take = Int.min (chunkSz, n - off)
            val sl = Word8VectorSlice.slice (comp, off, SOME take)
            val {out, consumed, finished} = ArjLz.inflateChunk (inf, sl)
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then ()
            else if consumed = 0 then raise Fail "stalled inflateChunk"
            else loop (off + consumed)
          end
      val () = loop 0
      val () = ArjLz.finishInflate inf
    in
      Word8Vector.concat (List.rev (!acc))
    end

  fun deflateByChunks (m : ArjLz.method, plain : Word8Vector.vector, chunkSz : int)
      : Word8Vector.vector =
    let
      val def = ArjLz.newDeflater m
      val n = Word8Vector.length plain
      val acc = ref ([] : Word8Vector.vector list)
      fun loop off =
        if off >= n then ()
        else
          let
            val take = Int.min (chunkSz, n - off)
            val out = ArjLz.deflateChunk (def, Word8VectorSlice.slice (plain, off, SOME take))
          in
            if Word8Vector.length out > 0 then acc := out :: !acc else ();
            loop (off + take)
          end
      val () = loop 0
      val tail = ArjLz.finishDeflate def
      val () = if Word8Vector.length tail > 0 then acc := tail :: !acc else ()
    in
      Word8Vector.concat (List.rev (!acc))
    end

  fun expectCompressErr (codeWant : string, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = codeWant

  val allMethods = [ArjLz.Method1, ArjLz.Method2, ArjLz.Method3, ArjLz.Method4]

  fun testRoundTrip () =
    let
      val payloads = [
        Byte.stringToBytes "",
        Byte.stringToBytes "A",
        Byte.stringToBytes "AB",
        Byte.stringToBytes "ABC",
        Byte.stringToBytes "hello arj compression world! hello arj compression world!",
        mkRepeat ("a", 4096),
        mkRepeat ("abcd1234", 5000),
        mkPrng (4096, 0wx12345678),
        Word8Vector.concat [mkRepeat ("RuneARJ!", 4500), mkPrng (8192, 0wxCAFEBABE), mkRepeat ("RuneARJ!", 3000)]
      ]
      fun checkOne m p =
        let
          val nInf = IntInf.fromInt (Word8Vector.length p)
          val c = ArjLz.compress m p
          val d = ArjLz.decompress (m, nInf) c
        in
          check ("whole-buffer roundtrip", d = p)
        end
    in
      List.app (fn m => List.app (checkOne m) payloads) allMethods
    end

  fun testChunkInvariance () =
    let
      val p = Word8Vector.concat [
        mkRepeat ("The quick brown fox jumps over the lazy dog.\n", 1200),
        mkPrng (3000, 0wx9E3779B9),
        mkRepeat ("0123456789ABCDEF", 2500)
      ]
      val nInf = IntInf.fromInt (Word8Vector.length p)
      fun checkMethod m =
        let
          val cWhole = ArjLz.compress m p
          val opts = ArjLz.defaultDecodeOptions (m, nInf)
          val d1 = inflateByChunks (opts, cWhole, 1)
          val d7 = inflateByChunks (opts, cWhole, 7)
          val d251 = inflateByChunks (opts, cWhole, 251)
          val cChunked = deflateByChunks (m, p, 37)
          val dFromChunked = ArjLz.decompress (m, nInf) cChunked
        in
          check ("inflate 1-byte chunks", d1 = p);
          check ("inflate 7-byte chunks", d7 = p);
          check ("inflate 251-byte chunks", d251 = p);
          check ("deflate 37-byte chunks", dFromChunked = p)
        end
    in
      List.app checkMethod allMethods
    end

  fun testMultiBlockAndSingleSymbol () =
    let
      val bigRandom = mkPrng (24000, 0wxDEADBEEF)
      val cBig = ArjLz.compress ArjLz.Method1 bigRandom
      val dBig = ArjLz.decompress (ArjLz.Method1, IntInf.fromInt (Word8Vector.length bigRandom)) cBig
      val allSame = mkRepeat ("Z", 70000)
      val cSame1 = ArjLz.compress ArjLz.Method1 allSame
      val dSame1 = ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 70000) cSame1
      val cSame4 = ArjLz.compress ArjLz.Method4 allSame
      val dSame4 = ArjLz.decompress (ArjLz.Method4, IntInf.fromInt 70000) cSame4
    in
      check ("multi-block Method1", dBig = bigRandom);
      check ("70KB zeros Method1 ratio", Word8Vector.length cSame1 < 600);
      check ("70KB zeros Method1 roundtrip", dSame1 = allSame);
      check ("70KB zeros Method4 ratio", Word8Vector.length cSame4 < 1200);
      check ("70KB zeros Method4 roundtrip", dSame4 = allSame)
    end

  fun testErrorAndBombGuards () =
    let
      val bigZero = mkRepeat ("\000", 65536)
      val c1 = ArjLz.compress ArjLz.Method1 bigZero
      val c4 = ArjLz.compress ArjLz.Method4 bigZero
      val cap1 = {
        method = ArjLz.Method1,
        expectedSize = IntInf.fromInt 65536,
        maxOutput = SOME (IntInf.fromInt 1024),
        windowSize = ArjLz.defaultWindowSize,
        strictDistances = true,
        oldMethod4 = false
      }
      val cap4 = {
        method = ArjLz.Method4,
        expectedSize = IntInf.fromInt 65536,
        maxOutput = SOME (IntInf.fromInt 1024),
        windowSize = ArjLz.defaultWindowSize,
        strictDistances = true,
        oldMethod4 = false
      }
      val short1 = Word8VectorSlice.vector (Word8VectorSlice.slice (c1, 0, SOME 4))
      val badWin = {
        method = ArjLz.Method1,
        expectedSize = IntInf.fromInt 10,
        maxOutput = SOME (IntInf.fromInt 100),
        windowSize = 1024,
        strictDistances = true,
        oldMethod4 = false
      }
      val badT = Word8Vector.fromList [0wx00, 0wx01, 0wxA0, 0wx00, 0wx00, 0wx00]
      val badDistM4 = Word8Vector.fromList [0wx80, 0wxFA, 0wx00, 0wx00]
      val def = ArjLz.newDeflater ArjLz.Method1
      val _ = ArjLz.finishDeflate def
      val arjBs0 = fromHex "00000000041000"
      val arjOldM4 = fromHex "20ff000000"
      val oldM4Opts : ArjLz.decode_options = {
        method = ArjLz.Method4,
        expectedSize = IntInf.fromInt 130,
        maxOutput = SOME (IntInf.fromInt 1024),
        windowSize = ArjLz.defaultWindowSize,
        strictDistances = true,
        oldMethod4 = true
      }
      (* Incomplete T-tree in ARJ (cnt=1, len=1 -> Kraft 0.5 < 1.0) rejected *)
      val incompT = Word8Vector.fromList [0wx00, 0wx01, 0wx09, 0wx00, 0wx00, 0wx00]
      val negExpOpts : ArjLz.decode_options = {
        method = ArjLz.Method1, expectedSize = IntInf.fromInt ~1, maxOutput = NONE,
        windowSize = ArjLz.defaultWindowSize, strictDistances = true, oldMethod4 = false
      }
      val negCapOpts : ArjLz.decode_options = {
        method = ArjLz.Method4, expectedSize = IntInf.fromInt 10, maxOutput = SOME (IntInf.fromInt ~1),
        windowSize = ArjLz.defaultWindowSize, strictDistances = true, oldMethod4 = false
      }
    in
      check ("Method1 output limit", expectCompressErr ("OUTPUT-LIMIT", fn () => ArjLz.decompressWith cap1 c1));
      check ("Method4 output limit", expectCompressErr ("OUTPUT-LIMIT", fn () => ArjLz.decompressWith cap4 c4));
      check ("truncated stream", expectCompressErr ("TRUNCATED", fn () => ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 65536) short1));
      check ("invalid window size", expectCompressErr ("INVALID-LIMIT", fn () => ArjLz.newInflater badWin));
      check ("bad T table rejected", expectCompressErr ("ARJ-BAD-TABLE", fn () => ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 10) badT));
      check ("incomplete T table rejected in ARJ", expectCompressErr ("ARJ-BAD-TABLE", fn () => ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 10) incompT));
      check ("Method4 pre-start distance rejected", expectCompressErr ("ARJ-BAD-DISTANCE", fn () => ArjLz.decompress (ArjLz.Method4, IntInf.fromInt 10) badDistM4));
      check ("deflate after finish rejected", expectCompressErr ("ARJ-FINISHED", fn () => ArjLz.deflateChunk (def, Word8VectorSlice.full (Byte.stringToBytes "x"))));
      check ("ARJ blocksize=0 decodes as 65536-token block",
        ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 10) arjBs0 = mkRepeat ("A", 10));
      check ("ARJ oldMethod4=true decodes legacy 7-ones zero-terminated length",
        ArjLz.decompressWith oldM4Opts arjOldM4 = mkRepeat ("A", 130));
      check ("negative expectedSize raises INVALID-LIMIT", expectCompressErr ("INVALID-LIMIT", fn () => ArjLz.newInflater negExpOpts));
      check ("negative maxOutput raises INVALID-LIMIT", expectCompressErr ("INVALID-LIMIT", fn () => ArjLz.newInflater negCapOpts))
    end

  fun testCrossWindowSizes () =
    let
      val p = mkRepeat ("ARJZ-window-test-", 4000)
      val nInf = IntInf.fromInt (Word8Vector.length p)
      val c = ArjLz.compress ArjLz.Method1 p
      val optsExt = {
        method = ArjLz.Method1,
        expectedSize = nInf,
        maxOutput = SOME nInf,
        windowSize = ArjLz.extendedWindowSize,
        strictDistances = true,
        oldMethod4 = false
      }
      val optsArjz = {
        method = ArjLz.Method1,
        expectedSize = nInf,
        maxOutput = SOME nInf,
        windowSize = ArjLz.arjzWindowSize,
        strictDistances = true,
        oldMethod4 = false
      }
    in
      check ("extended 32750 window", ArjLz.decompressWith optsExt c = p);
      check ("arjz 65536 window", ArjLz.decompressWith optsArjz c = p)
    end

  val tests =
    Test.describe "compress/arj_lz" [
      Test.it "roundtrip-methods-1-4" testRoundTrip,
      Test.it "chunk-invariance-1-7-251-37" testChunkInvariance,
      Test.it "multi-block-and-single-symbol" testMultiBlockAndSingleSymbol,
      Test.it "error-and-bomb-guards" testErrorAndBombGuards,
      Test.it "extended-and-arjz-window-sizes" testCrossWindowSizes
    ]
end

structure CompressArjLzMain =
  Main (struct val name = "compress/arj_lz" val tests = CompressArjLzTests.tests end)
val () = CompressArjLzMain.main ()
