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

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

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
      (* liblzma reference streams *)
      val refStd = fromHex "e000cf00225d00241949986f100f063eb5136e9a6221f5d979712e58d93c61cfad77afaa0c2940000000"
      val ref04 = fromHex "e000130006240020ee8df0000000"
      val refE0 = fromHex "e0001300065d0020edfe000000"
      val rawBody = Word8VectorSlice.vector (Word8VectorSlice.slice (refE0, 6, NONE))
      val uHdr = Word8VectorSlice.vector (Word8VectorSlice.slice (refE0, 1, SOME 4))
      (* lc+lp > 4 rejected in decoder (prop=5 -> lc=5,lp=0; prop=13 -> lc=4,lp=1) *)
      val badLcLp5 = Word8Vector.concat [fromHex "e00013000605", rawBody, fromHex "00"]
      val badLcLp41 = Word8Vector.concat [fromHex "e0001300060d", rawBody, fromHex "00"]
      (* 0x01 uncompressed dict reset MUST require new props (0xC0/0xE0), rejecting 0x80 and 0xA0 *)
      val chunk01 = fromHex "01000300000000"
      val chunk02 = fromHex "02000300000000"
      val chunk80 = Word8Vector.concat [fromHex "80", uHdr, rawBody]
      val chunkA0 = Word8Vector.concat [fromHex "a0", uHdr, rawBody]
      val chunkC0 = Word8Vector.concat [fromHex "c0", uHdr, fromHex "5d", rawBody]
      val e0_01_80 = Word8Vector.concat [refE0, chunk01, chunk80, fromHex "00"]
      val e0_01_a0 = Word8Vector.concat [refE0, chunk01, chunkA0, fromHex "00"]
      val e0_01_c0 = Word8Vector.concat [refE0, chunk01, chunkC0, fromHex "00"]
      val e0_02_a0 = Word8Vector.concat [refE0, chunk02, chunkA0, fromHex "00"]
      val expected44 = Word8Vector.concat [mkRepeat ("A", 20), Word8Vector.fromList [0w0, 0w0, 0w0, 0w0], mkRepeat ("A", 20)]
      (* EOPM inside LZMA2 chunk rejected *)
      val eopmRaw = Lzma.compressRaw {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 4096},
        level = Deflate.Fast,
        writeEndMarker = true
      } (Byte.stringToBytes "A")
      val eopmLenM1 = Word8Vector.length eopmRaw - 1
      val badEopmChunk = Word8Vector.concat [
        Word8Vector.fromList [0wxE0, 0w0, 0w1, Word8.fromInt (eopmLenM1 div 256), Word8.fromInt (eopmLenM1 mod 256), 0wx5D],
        eopmRaw,
        fromHex "00"
      ]
      (* Header-declared uncompSize > maxOutput rejected before buffering packSize *)
      val hdrBombOnly = fromHex "e0ffff00ff5d"
    in
      check ("4 GiB dictProp rejected before allocation", oom4g);
      check ("LZMA2 decompression bomb capped", bombCapped);
      check ("0x02 before dict reset rejected", badNoReset);
      check ("liblzma LZMA2 lc=3,lp=0,pb=2 vector",
        Lzma2.decompress 0w0 refStd = mkRepeat ("Hello LZMA2 from liblzma! ", 8));
      check ("liblzma LZMA2 lc=0,lp=4,pb=0 vector",
        Lzma2.decompress 0w0 ref04 = mkRepeat ("A", 20));
      check ("LZMA2 decoder rejects lc=5,lp=0 (lc+lp>4)",
        expectErr ("LZMA2-STREAM", fn () => Lzma2.decompress 0w0 badLcLp5));
      check ("LZMA2 decoder rejects lc=4,lp=1 (lc+lp>4)",
        expectErr ("LZMA2-STREAM", fn () => Lzma2.decompress 0w0 badLcLp41));
      check ("LZMA2 encoder rejects lc+lp>4",
        expectErr ("LZMA-PARAM", fn () => Lzma2.newDeflater {props = {lc = 3, lp = 2, pb = 0, dictSize = 4096}, level = Deflate.Fast}));
      check ("LZMA2 rejects E0 + 01 + 80 (01 resets needProps)",
        expectErr ("LZMA2-STREAM", fn () => Lzma2.decompress 0w0 e0_01_80));
      check ("LZMA2 rejects E0 + 01 + A0 (01 resets needProps)",
        expectErr ("LZMA2-STREAM", fn () => Lzma2.decompress 0w0 e0_01_a0));
      check ("LZMA2 accepts E0 + 01 + C0",
        Lzma2.decompress 0w0 e0_01_c0 = expected44);
      check ("LZMA2 accepts E0 + 02 + A0",
        Lzma2.decompress 0w0 e0_02_a0 = expected44);
      check ("LZMA2 rejects EOPM marker inside chunk",
        expectErr ("LZMA-STREAM", fn () => Lzma2.decompress 0w0 badEopmChunk));
      check ("LZMA2 rejects invalid control byte 0x03",
        expectErr ("LZMA2-STREAM", fn () => Lzma2.decompress 0w0 (fromHex "0300")));
      check ("LZMA2 rejects oversized header uncompSize before buffering packSize",
        expectErr ("OUTPUT-LIMIT", fn () =>
          Lzma2.decompressWith {dictProp = 0w0, maxOutput = SOME (IntInf.fromInt 100), maxDictSize = SOME 65536} hdrBombOnly))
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
