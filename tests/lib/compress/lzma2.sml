(* libraries: test/unit *)
(* Unit and security tests for lib/compress Lzma2 (7z Method 21 & XZ LZMA2). *)
structure CompressLzma2Tests =
struct
  val check = Expect.that

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

  fun mkPrng (n : int, seed0 : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed0
      fun next () =
        let val x = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
        in st := x; Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (x, 0w24))) end
    in Word8Vector.tabulate (n, fn _ => next ()) end

  fun expectErr (want, f) =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = want

  fun inflateByChunks (opts, comp, chunkSz) =
    let
      val inf = Lzma2.newInflater opts
      val n = Word8Vector.length comp
      val acc = ref ([] : Word8Vector.vector list)
      fun lp off =
        if off >= n then ()
        else
          let
            val take = Int.min (chunkSz, n - off)
            val {out, consumed, finished} = Lzma2.inflateChunk (inf, Word8VectorSlice.slice (comp, off, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then ()
            else if consumed = 0 then raise Fail "Lzma2 stalled"
            else lp (off + consumed)
          end
      val () = lp 0
      val () = Lzma2.finishInflate inf
    in Word8Vector.concat (List.rev (!acc)) end

  fun testDictProps () =
    let
      val bad41 = expectErr ("LZMA2-HEADER", fn () => Lzma2.decodeDictSizeProp 0w41)
    in
      check ("prop 0 = 4096", Lzma2.decodeDictSizeProp 0w0 = IntInf.fromInt 4096);
      check ("prop 1 = 6144", Lzma2.decodeDictSizeProp 0w1 = IntInf.fromInt 6144);
      check ("prop 16 = 1 MiB", Lzma2.decodeDictSizeProp 0w16 = IntInf.fromInt 1048576);
      check ("prop 40 = 4 GiB - 1", Lzma2.decodeDictSizeProp 0w40 = Option.valOf (IntInf.fromString "4294967295"));
      check ("encodeDictSizeProp 1 MiB", Lzma2.encodeDictSizeProp 1048576 = 0w16);
      check ("prop > 40 rejected", bad41)
    end

  fun testRoundTripMultiBlockAndStreaming () =
    let
      val empty = Byte.stringToBytes ""
      val small = Byte.stringToBytes "Hello LZMA2 world! Hello LZMA2 world!"
      val randomIncomp = mkPrng (8000, 0wx12345678)
      (* > 130 KiB mixing repetitive + incompressible + repetitive to exercise multi-chunk
         0xE0 -> 0x02 -> 0xA0 dictionary-preserving transitions! *)
      val multi = Word8Vector.concat [
        mkRepeat ("LZMA2-chunk-one-repetitive-record-0123456789!\n", 1500),
        mkPrng (4000, 0wxDEADBEEF),
        mkRepeat ("LZMA2-chunk-one-repetitive-record-0123456789!\n", 1500)
      ]
      val opts : Lzma2.encode_options = {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 131072},
        level = Deflate.Fast
      }
      fun checkOne lbl p =
        let
          val {data = c, dictProp} = Lzma2.compress opts p
          val d = Lzma2.decompress dictProp c
          val d7 = inflateByChunks (Lzma2.defaultDecodeOptions dictProp, c, 7)
        in
          check (lbl ^ " whole roundtrip", d = p);
          check (lbl ^ " 7-byte streaming roundtrip", d7 = p)
        end
    in
      checkOne "empty" empty;
      checkOne "small" small;
      checkOne "incompressible-0x01-fallback" randomIncomp;
      checkOne "multi-chunk-130k" multi
    end

  fun testOomAndBombGuards () =
    let
      (* 4 GiB dictionary property 40 rejected BEFORE allocation *)
      val oom4g = expectErr ("LZMA-DICT-LIMIT", fn () =>
        Lzma2.newInflater {dictProp = 0w40, maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 65536})
      (* High-ratio zero-run decompression bomb *)
      val z64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      val {data = cBomb, dictProp} = Lzma2.compress Lzma2.defaultEncodeOptions z64k
      val bombCapped = expectErr ("OUTPUT-LIMIT", fn () =>
        Lzma2.decompressWith {dictProp = dictProp, maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 2097152} cBomb)
      (* 0x02 before initial reset rejected *)
      val badNoReset = expectErr ("LZMA2-STREAM", fn () =>
        Lzma2.decompress 0w0 (Word8Vector.fromList [0wx02, 0wx00, 0wx00, 0wx41, 0wx00]))
    in
      check ("4 GiB dictProp rejected before allocation", oom4g);
      check ("LZMA2 decompression bomb capped", bombCapped);
      check ("0x02 before dict reset rejected", badNoReset)
    end

  val tests =
    Test.describe "compress/lzma2" [
      Test.it "dict-props" testDictProps,
      Test.it "roundtrip-multiblock-and-streaming" testRoundTripMultiBlockAndStreaming,
      Test.it "oom-and-bomb-guards" testOomAndBombGuards
    ]
end

structure CompressLzma2Main = Main (struct val name = "compress/lzma2" val tests = CompressLzma2Tests.tests end)
val () = CompressLzma2Main.main ()
