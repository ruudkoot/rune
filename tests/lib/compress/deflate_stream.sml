(* libraries: test/unit checksum *)
(* DeflateStream & Crc32 extensions: 1-byte chunk invariance, >64 KiB sliding
   windows, flushDeflate, exact consumed byte boundary with trailing data,
   Deflate64 (Method 9) 64 KiB window + distance codes 30/31 + len 285 extra,
   output limits, and Crc32.combine / computeSlice / updateArraySlice. *)
structure CompressDeflateStreamTests =
struct
  val check = Expect.that

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

  fun packBits items =
    let
      val bytes = ref ([] : Word8.word list)
      val buf = ref (0w0 : Word32.word)
      val cnt = ref 0
      fun flush () =
        if !cnt >= 8 then
          (bytes := Word8.fromInt (Word32.toInt (Word32.andb (!buf, 0wxFF))) :: !bytes;
           buf := Word32.>> (!buf, 0w8);
           cnt := !cnt - 8;
           flush ())
        else ()
      fun put (v, n) =
        (buf := Word32.orb (!buf, Word32.<< (Word32.fromInt v, Word.fromInt (!cnt)));
         cnt := !cnt + n;
         flush ())
      val () = List.app put items
      val () =
        if !cnt > 0 then
          bytes := Word8.fromInt (Word32.toInt (Word32.andb (!buf, 0wxFF))) :: !bytes
        else ()
    in
      Word8Vector.fromList (List.rev (!bytes))
    end

  fun revBits (code, n) =
    let
      fun go (0, _, acc) = acc
        | go (k, c, acc) = go (k - 1, c div 2, acc * 2 + (c mod 2))
    in
      go (n, code, 0)
    end

  fun streamInflateChunked (opts, chunkSize, data) =
    let
      val inf = DeflateStream.newInflater opts
      val total = Word8Vector.length data
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= total then
          (DeflateStream.finishInflate inf; (Word8Vector.concat (List.rev (!acc)), pos))
        else
          let
            val take = Int.min (chunkSize, total - pos)
            val sl = Word8VectorSlice.slice (data, pos, SOME take)
            val {out, consumed, finished} = DeflateStream.inflateChunk (inf, sl)
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then
              (DeflateStream.finishInflate inf;
               (Word8Vector.concat (List.rev (!acc)), pos + consumed))
            else
              loop (pos + consumed)
          end
    in
      loop 0
    end

  fun streamDeflateChunked (level, chunkSize, data) =
    let
      val def = DeflateStream.newDeflater level
      val total = Word8Vector.length data
      val acc = ref ([] : Word8Vector.vector list)
      fun loop pos =
        if pos >= total then
          let val tail = DeflateStream.finishDeflate def
          in Word8Vector.concat (List.rev (tail :: !acc)) end
        else
          let
            val take = Int.min (chunkSize, total - pos)
            val out = DeflateStream.deflateChunk (def, Word8VectorSlice.slice (data, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            loop (pos + take)
          end
    in
      loop 0
    end

  fun testCrc32Extensions () =
    let
      val full = Byte.stringToBytes "123456789"
      val p1 = Byte.stringToBytes "1234"
      val p2 = Byte.stringToBytes "56789"
      val c1 = Crc32.compute p1
      val c2 = Crc32.compute p2
      val big1 = Byte.stringToBytes (repeatStr (300, "abcdef0123"))
      val big2 = Byte.stringToBytes (repeatStr (250, "XYZ9876"))
      val bigFull = Word8Vector.concat [big1, big2]
      val arr = Word8Array.tabulate (Word8Vector.length full, fn i => Word8Vector.sub (full, i))
      val arrCrc = Crc32.finish (Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (arr, 0, NONE)))
    in
      check ("computeSlice matches compute",
        Crc32.computeSlice (Word8VectorSlice.slice (full, 0, NONE)) = 0wxCBF43926);
      check ("computeSlice sub-range",
        Crc32.computeSlice (Word8VectorSlice.slice (full, 4, SOME 5)) = c2);
      check ("updateArraySlice matches compute", arrCrc = 0wxCBF43926);
      check ("combine 1234 + 56789",
        Crc32.combine (c1, c2, IntInf.fromInt 5) = 0wxCBF43926);
      check ("combine with empty rhs",
        Crc32.combine (c1, Crc32.compute (Byte.stringToBytes ""), IntInf.fromInt 0) = c1);
      check ("combine with empty lhs",
        Crc32.combine (Crc32.compute (Byte.stringToBytes ""), c2, IntInf.fromInt 5) = c2);
      check ("combine large buffers",
        Crc32.combine (Crc32.compute big1, Crc32.compute big2, IntInf.fromInt (Word8Vector.length big2))
        = Crc32.compute bigFull);
      Expect.raises ("combine negative len2 raises Domain", fn Domain => true | _ => false,
        fn () => ignore (Crc32.combine (c1, c2, IntInf.fromInt ~1)))
    end

  fun testChunkInvariance () =
    let
      val sample1 = Byte.stringToBytes ""
      val sample2 = Byte.stringToBytes "The quick brown fox jumps over the lazy dog."
      val sample3 = Byte.stringToBytes (repeatStr (2000, "hello world 0123456789! "))
      val sample4 = Word8Vector.tabulate (80000, fn i => Word8.fromInt ((i * 73 + (i div 257) * 19) mod 256))
      val trailer = Byte.stringToBytes "PK\007\008TRAILING_DESCRIPTOR"
      val levels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]
      val samples = [("empty", sample1), ("fox", sample2), ("repeat-48k", sample3), ("sliding-80k", sample4)]
    in
      List.app (fn (nm, payload) =>
        List.app (fn lvl =>
          let
            val compWhole = Deflate.compress lvl payload
            val compStream = streamDeflateChunked (lvl, 4093, payload)
            val withTrailer = Word8Vector.concat [compWhole, trailer]
            val (out1, c1) = streamInflateChunked (DeflateStream.defaultInflateOptions, 1, withTrailer)
            val (out7, c7) = streamInflateChunked (DeflateStream.defaultInflateOptions, 7, withTrailer)
            val (outBig, cBig) = streamInflateChunked (DeflateStream.defaultInflateOptions, 65536, withTrailer)
            val decStream = Deflate.decompress compStream
          in
            check (nm ^ " 1-byte inflate data", out1 = payload);
            check (nm ^ " 1-byte inflate exact consumed", c1 = Word8Vector.length compWhole);
            check (nm ^ " 7-byte inflate data", out7 = payload);
            check (nm ^ " 7-byte inflate exact consumed", c7 = Word8Vector.length compWhole);
            check (nm ^ " whole inflate data", outBig = payload);
            check (nm ^ " whole inflate exact consumed", cBig = Word8Vector.length compWhole);
            check (nm ^ " streaming deflate decodes via Deflate.decompress", decStream = payload)
          end) levels) samples
    end

  fun testFlushAndStats () =
    let
      val d = DeflateStream.newDeflater Deflate.Default
      val c1 = DeflateStream.deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "first part "))
      val f1 = DeflateStream.flushDeflate d
      val c2 = DeflateStream.deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "second part"))
      val f2 = DeflateStream.finishDeflate d
      val full = Word8Vector.concat [c1, f1, c2, f2]
      val st = DeflateStream.deflaterStats d
    in
      check ("flushDeflate produces valid RFC 1951 stream",
        Deflate.decompress full = Byte.stringToBytes "first part second part");
      check ("deflaterStats totalIn", #totalIn st = IntInf.fromInt 22);
      check ("deflaterStats totalOut", #totalOut st = IntInf.fromInt (Word8Vector.length full));
      check ("deflaterStats finished", #finished st);
      Expect.raises ("deflateChunk after finish raises",
        fn Deflate.CompressError {code = "DEFLATE-FINISHED", ...} => true | _ => false,
        fn () => ignore (DeflateStream.deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "x"))));
      Expect.raises ("finishDeflate twice raises",
        fn Deflate.CompressError {code = "DEFLATE-FINISHED", ...} => true | _ => false,
        fn () => ignore (DeflateStream.finishDeflate d))
    end

  fun testDeflate64 () =
    let
      (* Build a genuine Deflate64 stream:
         1. Stored non-final block of 40000 bytes (pattern: byte i = (i mod 251))
         2. Final fixed Huffman block using:
            - length sym 285 with 16 extra bits = 297 (total len = 3 + 297 = 300 > 258!)
            - distance sym 30 (base 32769, 14 extra bits = 7231 -> dist = 40000 > 32768!)
            - EOB sym 256 *)
      val prefix = Word8Vector.tabulate (40000, fn i => Word8.fromInt (i mod 251))
      val storedHdr = Word8Vector.fromList [
        0wx00,
        Word8.fromInt (40000 mod 256), Word8.fromInt (40000 div 256),
        Word8.fromInt ((65535 - 40000) mod 256), Word8.fromInt ((65535 - 40000) div 256)
      ]
      val len285 = (revBits (192 + 5, 8), 8) (* sym 285 in fixed lit table *)
      val dist30 = (revBits (30, 5), 5)
      val eob = (0, 7)
      val tailBlock = packBits [
        (1, 1), (1, 2),
        len285, (297, 16),
        dist30, (7231, 14),
        eob
      ]
      val stream = Word8Vector.concat [storedHdr, prefix, tailBlock]
      val expectedTail = Word8Vector.tabulate (300, fn i => Word8.fromInt (i mod 251))
      val expected = Word8Vector.concat [prefix, expectedTail]
      val {data = gotWhole, consumed} =
        DeflateStream.decompressDeflate64Slice (SOME (IntInf.fromInt 100000)) (Word8VectorSlice.full stream)
      val (got1, c1) =
        streamInflateChunked ({maxOutput = SOME (IntInf.fromInt 100000), deflate64 = true}, 1, stream)
      (* Dynamic block with HDIST=30 (numDist=31): valid in Deflate64, rejected in strict RFC 1951 *)
      val hdist31 = fromHex "05de810800000000207feb5100"
      val {data = hd64Data, consumed = hd64Consumed} =
        DeflateStream.decompressDeflate64Slice (SOME (IntInf.fromInt 1024)) (Word8VectorSlice.full hdist31)
    in
      check ("Deflate64 whole decode matches (len 300, dist 40000)", gotWhole = expected);
      check ("Deflate64 exact consumed", consumed = Word8Vector.length stream);
      check ("Deflate64 1-byte streaming matches", got1 = expected andalso c1 = Word8Vector.length stream);
      check ("Deflate64 accepts HDIST=30 (numDist=31)",
        Word8Vector.length hd64Data = 0 andalso hd64Consumed = Word8Vector.length hdist31);
      Expect.raises ("strict RFC 1951 rejects Deflate64 dist 30",
        fn Deflate.CompressError {code = "INVALID-DIST", ...} => true | _ => false,
        fn () => ignore (streamInflateChunked (DeflateStream.defaultInflateOptions, 64, stream)))
    end

  fun testLimitsAndErrors () =
    let
      val zeros = Word8Vector.tabulate (131072, fn _ => 0w0)
      val bomb = Deflate.compress Deflate.Default zeros
      val inf = DeflateStream.newInflater {maxOutput = SOME (IntInf.fromInt 4096), deflate64 = false}
      val truncInf = DeflateStream.newInflater DeflateStream.defaultInflateOptions
      val _ = DeflateStream.inflateChunk (truncInf, Word8VectorSlice.slice (bomb, 0, SOME 4))
      (* Incomplete 1-symbol tree with invalid bit 1 and <9 bits left: streaming 1B must fail INVALID-HUFFMAN *)
      val badSingle = fromHex "05c0810800000000207feb0b"
      (* Store mode across >65535 bytes via streaming chunks *)
      val store70k = Word8Vector.tabulate (70000, fn i => Word8.fromInt (i mod 251))
      val storeComp = streamDeflateChunked (Deflate.Store, 7000, store70k)
      (* Verify inflaterStats totalOut is synchronized before emit callback runs *)
      val statsInf = DeflateStream.newInflater DeflateStream.defaultInflateOptions
      val seenOut = ref (IntInf.fromInt 0)
      val statsSyncOk = ref true
      val _ = DeflateStream.inflateInto (statsInf, Word8VectorSlice.full bomb, fn sl =>
        let
          val () = seenOut := IntInf.+ (!seenOut, IntInf.fromInt (Word8VectorSlice.length sl))
          val st = DeflateStream.inflaterStats statsInf
        in
          if #totalOut st <> !seenOut then statsSyncOk := false else ()
        end)
      val () = DeflateStream.finishInflate statsInf
    in
      check ("Store streaming >65535 bytes round-trip", Deflate.decompress storeComp = store70k);
      check ("inflaterStats synchronized inside emit callback",
        !statsSyncOk andalso !seenOut = IntInf.fromInt 131072);
      Expect.raises ("1B streaming invalid bit in 1-symbol tree -> INVALID-HUFFMAN",
        fn Deflate.CompressError {code = "INVALID-HUFFMAN", ...} => true | _ => false,
        fn () => ignore (streamInflateChunked (DeflateStream.defaultInflateOptions, 1, badSingle)));
      Expect.raises ("streaming inflate enforces OUTPUT-LIMIT",
        fn Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false,
        fn () => ignore (DeflateStream.inflateChunk (inf, Word8VectorSlice.full bomb)));
      Expect.raises ("finishInflate rejects truncated stream",
        fn Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false,
        fn () => DeflateStream.finishInflate truncInf);
      Expect.raises ("negative maxOutput rejected",
        fn Deflate.CompressError {code = "INVALID-LIMIT", ...} => true | _ => false,
        fn () => ignore (DeflateStream.newInflater {maxOutput = SOME (IntInf.fromInt ~1), deflate64 = false}))
    end

  val tests =
    Test.describe "compress/deflate_stream"
      [Test.it "crc32-extensions" testCrc32Extensions,
       Test.it "chunk-invariance" testChunkInvariance,
       Test.it "flush-and-stats" testFlushAndStats,
       Test.it "deflate64-method-9" testDeflate64,
       Test.it "limits-and-errors" testLimitsAndErrors]
end

structure CompressDeflateStreamMain =
  Main (struct val name = "compress/deflate_stream" val tests = CompressDeflateStreamTests.tests end)
val () = CompressDeflateStreamMain.main ()
