(* libraries: test/unit *)
(* Security & malformed-input rejection: zip bombs (OUTPUT-LIMIT), corrupt
   NLEN, oversubscribed/incomplete Huffman trees, invalid length/distance
   symbols, out-of-window distances, ZLIB-FDICT, and GZIP checksum/header checks. *)
structure CompressSecurityTests =
struct
  val check = Expect.that

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Deflate.CompressError {code, ...} => code = expectedCode | _ => false, f)

  fun expectCodeMsg (label, expectedCode, needle, f) =
    Expect.raises (label,
      fn Deflate.CompressError {code, message, ...} =>
           code = expectedCode andalso String.isSubstring needle message
       | _ => false, f)

  fun expectAnyErr (label, f) =
    Expect.raises (label, fn Deflate.CompressError _ => true | _ => false, f)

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

  fun flipByte (v, idx) =
    Word8Vector.tabulate (Word8Vector.length v, fn i =>
      if i = idx then Word8.xorb (Word8Vector.sub (v, i), 0wx01)
      else Word8Vector.sub (v, i))

  fun testOutputLimitsAndZipBombs () =
    let
      val zeros1M = Word8Vector.tabulate (1048576, fn _ => 0w0)
      val bombDeflate = Deflate.compress Deflate.Default zeros1M
      val bombZlib = Zlib.compress Deflate.Default zeros1M
      val bombGzip = Gzip.compress Deflate.Default zeros1M
      val tinyNonEmpty = Deflate.compress Deflate.Default (Byte.stringToBytes "A")
      val tinyEmpty = Deflate.compress Deflate.Default (Byte.stringToBytes "")
      val stored100 = Deflate.compress Deflate.Store (Word8Vector.tabulate (100, fn _ => 0w65))
      val m1 = Gzip.compress Deflate.Default (Word8Vector.tabulate (60, fn _ => 0w65))
      val m2 = Gzip.compress Deflate.Default (Word8Vector.tabulate (60, fn _ => 0w66))
      val multiBomb = Word8Vector.concat [m1, m2]
    in
      check ("1 MiB bomb compresses tightly (< 4 KiB)", Word8Vector.length bombDeflate < 4096);
      expectCode ("Deflate 1 MiB bomb capped at 1024", "OUTPUT-LIMIT",
        fn () => Deflate.decompressWithLimit (SOME 1024) bombDeflate);
      expectCode ("Zlib 1 MiB bomb capped at 1024", "OUTPUT-LIMIT",
        fn () => Zlib.decompressWithLimit (SOME 1024) bombZlib);
      expectCode ("Gzip 1 MiB bomb capped at 1024", "OUTPUT-LIMIT",
        fn () => Gzip.decompressWithLimit (SOME 1024) bombGzip);
      expectCode ("Stored block exceeds maxOutput", "OUTPUT-LIMIT",
        fn () => Deflate.decompressWithLimit (SOME 50) stored100);
      expectCode ("Multi-member GZIP combined cap", "OUTPUT-LIMIT",
        fn () => Gzip.decompressWithLimit (SOME 100) multiBomb);
      check ("SOME 0 allows empty payload",
        Deflate.decompressWithLimit (SOME 0) tinyEmpty = Byte.stringToBytes "");
      expectCode ("SOME 0 rejects 1-byte payload", "OUTPUT-LIMIT",
        fn () => Deflate.decompressWithLimit (SOME 0) tinyNonEmpty);
      expectCode ("negative limit Deflate", "INVALID-LIMIT",
        fn () => Deflate.decompressWithLimit (SOME ~1) tinyEmpty);
      expectCode ("negative limit Zlib", "INVALID-LIMIT",
        fn () => Zlib.decompressWithLimit (SOME ~1) bombZlib);
      expectCode ("negative limit Gzip", "INVALID-LIMIT",
        fn () => Gzip.decompressWithLimit (SOME ~1) bombGzip)
    end

  fun testMalformedDeflate () =
    let
      (* Oversubscribed code-length tree: 3 symbols of length 1 (Kraft = 3/2 > 1) *)
      val oversubCl = packBits [
        (1, 1), (2, 2), (0, 5), (0, 5), (0, 4),
        (1, 3), (1, 3), (1, 3), (0, 3)
      ]
      (* Incomplete code-length tree: 1 symbol of length 1 (Kraft = 1/2 < 1) *)
      val incompCl = packBits [
        (1, 1), (2, 2), (0, 5), (0, 5), (0, 4),
        (1, 3), (0, 3), (0, 3), (0, 3)
      ]
      (* Oversubscribed lit/len tree: 3 lit symbols of length 1!
         cl tree: sym 18 len 1 (0), sym 0 len 2 (10), sym 1 len 2 (11).
         Emit 254 zeros (138 + 116), then three 1s (idx 254, 255, 256), then 0 (dist 0). *)
      val cl3 = [
        (0, 3), (0, 3), (1, 3), (2, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (2, 3)
      ]
      val oversubLit = packBits (
        [(1, 1), (2, 2), (0, 5), (0, 5), (14, 4)] @
        cl3 @
        [(0, 1), (127, 7), (0, 1), (105, 7),
         (revBits (3, 2), 2), (revBits (3, 2), 2), (revBits (3, 2), 2),
         (revBits (2, 2), 2)]
      )
      (* Incomplete lit/len tree: 2 symbols of length 2 (Kraft = 2/4 < 1, maxLen = 2 != 1).
         cl tree: sym 18 len 1 (0), sym 0 len 2 (10), sym 2 len 2 (11).
         codeLenOrder idx for sym 2 is 15! *)
      val clIncompLit = [
        (0, 3), (0, 3), (1, 3), (2, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (2, 3)
      ]
      val incompLit = packBits (
        [(1, 1), (2, 2), (0, 5), (0, 5), (12, 4)] @
        clIncompLit @
        [(0, 1), (127, 7), (0, 1), (106, 7), (* 255 zeros *)
         (revBits (3, 2), 2), (revBits (3, 2), 2), (* idx 255=2, 256=2 *)
         (revBits (2, 2), 2)] (* dist 0 = 0 *)
      )
      (* Missing EOB (litLen[256] = 0): idx 0=1, idx 1=1, rest 0 *)
      val missingEob = packBits (
        [(1, 1), (2, 2), (0, 5), (0, 5), (14, 4)] @
        cl3 @
        [(revBits (3, 2), 2), (revBits (3, 2), 2),
         (0, 1), (127, 7), (0, 1), (107, 7)] (* 138 + 118 = 256 zeros -> total 258 *)
      )
      (* RLE code 16 at index 0: cl has sym 0 len 1 (code 0), sym 16 len 1 (code 1) *)
      val rle16AtStart = packBits [
        (1, 1), (2, 2), (0, 5), (0, 5), (0, 4),
        (1, 3), (0, 3), (0, 3), (1, 3),
        (1, 1), (0, 2)
      ]
      (* HLIT > 29 (hlit = 30 -> numLit = 287) *)
      val badHlit = packBits [(1, 1), (2, 2), (30, 5), (0, 5), (0, 4), (0, 12)]
      (* Fixed block with invalid distance symbol 30 and 31:
         emit 'A', then len=3 (sym 257 -> 7-bit code 1), then dist sym 30 / 31 (5-bit code 30 / 31) *)
      val fixedBadDist30 = packBits [
        (1, 1), (1, 2),
        (revBits (48 + 65, 8), 8),
        (revBits (1, 7), 7),
        (revBits (30, 5), 5),
        (0, 7)
      ]
      val fixedBadDist31 = packBits [
        (1, 1), (1, 2),
        (revBits (48 + 65, 8), 8),
        (revBits (1, 7), 7),
        (revBits (31, 5), 5),
        (0, 7)
      ]
      (* Fixed block with invalid length symbol 286 (8-bit code 192 + 6 = 198) *)
      val fixedBadLen286 = packBits [
        (1, 1), (1, 2),
        (revBits (198, 8), 8),
        (0, 7)
      ]
      (* Distance past start of output: emit 'A' (outLen=1), then len=3 dist=2 (sym 1) *)
      val distPastStart = packBits [
        (1, 1), (1, 2),
        (revBits (48 + 65, 8), 8),
        (revBits (1, 7), 7),
        (revBits (1, 5), 5),
        (0, 7)
      ]
      (* RFC 1951 rejects HDIST=30 (numDist=31) even when distance tree is unused *)
      val badHdist31 = fromHex "05de810800000000207feb5100"
      (* Incomplete 1-symbol lit tree with unassigned bit 1 and <9 bits left -> INVALID-HUFFMAN, not TRUNCATED *)
      val badSingleSym = fromHex "05c0810800000000207feb0b"
    in
      expectCode ("empty deflate", "TRUNCATED", fn () => Deflate.decompress (Byte.stringToBytes ""));
      expectCode ("reserved btype 11", "INVALID-BTYPE",
        fn () => Deflate.decompress (Word8Vector.fromList [0wx07]));
      expectCode ("stored bad NLEN", "BAD-NLEN",
        fn () => Deflate.decompress (Word8Vector.fromList [0wx01, 0wx05, 0wx00, 0wx00, 0wx00]));
      expectCode ("stored truncated payload", "TRUNCATED",
        fn () => Deflate.decompress (Word8Vector.fromList [0wx01, 0wx05, 0wx00, 0wxFA, 0wxFF, 0wx41, 0wx42]));
      expectCode ("truncated fixed block", "TRUNCATED",
        fn () => Deflate.decompress (Word8Vector.fromList [0wx03]));
      expectCodeMsg ("oversubscribed code-length tree", "INVALID-HUFFMAN", "oversubscribed",
        fn () => Deflate.decompress oversubCl);
      expectCodeMsg ("incomplete code-length tree", "INVALID-HUFFMAN", "incomplete",
        fn () => Deflate.decompress incompCl);
      expectCodeMsg ("oversubscribed lit/len tree", "INVALID-HUFFMAN", "oversubscribed",
        fn () => Deflate.decompress oversubLit);
      expectCodeMsg ("incomplete lit/len tree", "INVALID-HUFFMAN", "incomplete",
        fn () => Deflate.decompress incompLit);
      expectCodeMsg ("dynamic missing EOB 256", "INVALID-HUFFMAN", "end-of-block",
        fn () => Deflate.decompress missingEob);
      expectCodeMsg ("RLE 16 at index 0", "INVALID-HUFFMAN", "repeat code 16",
        fn () => Deflate.decompress rle16AtStart);
      expectCode ("HLIT > 286", "INVALID-HUFFMAN",
        fn () => Deflate.decompress badHlit);
      expectCode ("HDIST > 30 rejected in RFC 1951", "INVALID-HUFFMAN",
        fn () => Deflate.decompress badHdist31);
      expectCode ("invalid bit in 1-symbol tree with <9 bits left -> INVALID-HUFFMAN", "INVALID-HUFFMAN",
        fn () => Deflate.decompress badSingleSym);
      expectCode ("invalid dist symbol 30", "INVALID-DIST",
        fn () => Deflate.decompress fixedBadDist30);
      expectCode ("invalid dist symbol 31", "INVALID-DIST",
        fn () => Deflate.decompress fixedBadDist31);
      expectCode ("invalid length symbol 286", "INVALID-LEN",
        fn () => Deflate.decompress fixedBadLen286);
      expectCode ("distance past start of output", "INVALID-DIST",
        fn () => Deflate.decompress distPastStart)
    end

  fun testMalformedZlib () =
    let
      val valid = Zlib.compress Deflate.Default (Byte.stringToBytes "check zlib errors")
      val n = Word8Vector.length valid
      val badAdler = flipByte (valid, n - 1)
      val truncAdler = Word8VectorSlice.vector (Word8VectorSlice.slice (valid, 0, SOME (n - 2)))
      val fdictStream = Word8Vector.fromList [0wx78, 0wxBB, 0w0, 0w0, 0w0, 0w1, 0wx03, 0wx00, 0w0, 0w0, 0w0, 0w1]
    in
      expectCode ("empty zlib", "TRUNCATED", fn () => Zlib.decompress (Byte.stringToBytes ""));
      expectCode ("1-byte zlib", "TRUNCATED", fn () => Zlib.decompress (Word8Vector.fromList [0wx78]));
      expectCode ("bad CM", "ZLIB-HEADER",
        fn () => Zlib.decompress (Word8Vector.fromList [0wx79, 0wx9C, 0wx03, 0wx00, 0w0, 0w0, 0w0, 0w1]));
      expectCode ("CINFO > 7", "ZLIB-HEADER",
        fn () => Zlib.decompress (Word8Vector.fromList [0wx88, 0wx00, 0wx03, 0wx00, 0w0, 0w0, 0w0, 0w1]));
      expectCode ("bad FCHECK", "ZLIB-HEADER",
        fn () => Zlib.decompress (Word8Vector.fromList [0wx78, 0wx9D, 0wx03, 0wx00, 0w0, 0w0, 0w0, 0w1]));
      expectCode ("FDICT=1 raises ZLIB-FDICT", "ZLIB-FDICT",
        fn () => Zlib.decompress fdictStream);
      expectCode ("truncated Adler-32 trailer", "TRUNCATED",
        fn () => Zlib.decompress truncAdler);
      expectCode ("corrupt Adler-32 checksum", "ZLIB-CHECKSUM",
        fn () => Zlib.decompress badAdler);
      expectCode ("negative limit validated before TRUNCATED on empty Zlib", "INVALID-LIMIT",
        fn () => Zlib.decompressWith (SOME (IntInf.fromInt ~1)) (Word8Vector.fromList []))
    end

  fun testMalformedGzip () =
    let
      val valid = Gzip.compress Deflate.Default (Byte.stringToBytes "check gzip errors")
      val n = Word8Vector.length valid
      val badCrc = flipByte (valid, n - 8)
      val badIsize = flipByte (valid, n - 1)
      val truncTrl = Word8VectorSlice.vector (Word8VectorSlice.slice (valid, 0, SOME (n - 3)))
      val trailingJunk = Word8Vector.concat [valid, Byte.stringToBytes "GARBAGE_BYTES"]
      val badMagic = flipByte (valid, 1)
      val badCm = flipByte (valid, 2)
      val reservedFlg = Word8Vector.tabulate (n, fn i => if i = 3 then 0wx20 else Word8Vector.sub (valid, i))
      (* Bad FHCRC *)
      val badFhcrc =
        Word8Vector.concat [
          Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx02, 0w0, 0w0, 0w0, 0w0, 0w0, 0wxFF, 0wxDE, 0wxAD],
          Deflate.compress Deflate.Default (Byte.stringToBytes ""),
          Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0]
        ]
      val nulNameHdr : Gzip.header = {
        mtime = 0w0, os = 0w255, filename = SOME "bad\000name", comment = NONE, extra = NONE
      }
      val nulCommentHdr : Gzip.header = {
        mtime = 0w0, os = 0w255, filename = NONE, comment = SOME "bad\000comment", extra = NONE
      }
      val hugeExtraHdr : Gzip.header = {
        mtime = 0w0, os = 0w255, filename = NONE, comment = NONE,
        extra = SOME (Word8Vector.tabulate (65536, fn _ => 0w0))
      }
    in
      expectCode ("empty gzip", "TRUNCATED", fn () => Gzip.decompress (Byte.stringToBytes ""));
      expectCode ("bad gzip magic", "GZIP-MAGIC", fn () => Gzip.decompress badMagic);
      expectCode ("bad gzip CM", "GZIP-HEADER", fn () => Gzip.decompress badCm);
      expectCode ("reserved gzip FLG bits", "GZIP-HEADER", fn () => Gzip.decompress reservedFlg);
      expectCode ("bad gzip FHCRC", "GZIP-FHCRC", fn () => Gzip.decompress badFhcrc);
      expectCode ("corrupt gzip CRC-32", "GZIP-CRC", fn () => Gzip.decompress badCrc);
      expectCode ("corrupt gzip ISIZE", "GZIP-ISIZE", fn () => Gzip.decompress badIsize);
      expectCode ("truncated gzip trailer", "TRUNCATED", fn () => Gzip.decompress truncTrl);
      expectAnyErr ("trailing garbage after gzip member", fn () => Gzip.decompress trailingJunk);
      expectCode ("unterminated FNAME", "TRUNCATED",
        fn () => Gzip.decompress (Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx08, 0w0, 0w0, 0w0, 0w0, 0w0, 0wxFF, 0w65, 0w66]));
      expectCode ("truncated FEXTRA", "TRUNCATED",
        fn () => Gzip.decompress (Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx04, 0w0, 0w0, 0w0, 0w0, 0w0, 0wxFF, 0w10, 0w0, 0w1]));
      expectCode ("compressWithHeader rejects NUL filename", "GZIP-HEADER",
        fn () => Gzip.compressWithHeader (Deflate.Default, nulNameHdr) (Byte.stringToBytes "x"));
      expectCode ("compressWithHeader rejects NUL comment", "GZIP-HEADER",
        fn () => Gzip.compressWithHeader (Deflate.Default, nulCommentHdr) (Byte.stringToBytes "x"));
      expectCode ("compressWithHeader rejects >65535 extra", "GZIP-HEADER",
        fn () => Gzip.compressWithHeader (Deflate.Default, hugeExtraHdr) (Byte.stringToBytes "x"))
    end

  fun testPreAllocBombsAndGuards () =
    let
      val bigPred : Predictor.params = {
        kind = Predictor.PngUp, columns = 100000000, colors = 4, bitsPerComponent = 8
      }
      val tiffBig : Predictor.params = {
        kind = Predictor.TiffHorizontal, columns = 100000000, colors = 4, bitsPerComponent = 8
      }
      val ccittBomb : Ccitt.params = {
        mode = Ccitt.Group4, columns = 1000000, rows = SOME 1000000,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = false, lsbFirst = false, maxOutput = SOME 1024
      }
      val ccittEmptyRows : Ccitt.params = {
        mode = Ccitt.Group4, columns = 1000000, rows = SOME 0,
        blackIs1 = false, endOfLine = false, encodedByteAlign = false,
        endOfBlock = false, lsbFirst = false, maxOutput = SOME 1024
      }
      val emptyVec = Word8Vector.fromList []
    in
      (* B3: Predictor.unapply pre-allocation bomb *)
      check ("Predictor empty input short-circuits huge columns",
        Predictor.unapply bigPred emptyVec = emptyVec
        andalso Predictor.unapply tiffBig emptyVec = emptyVec);
      expectCode ("Predictor rejects undersized non-empty input before huge alloc", "PREDICTOR-SIZE",
        fn () => Predictor.unapply bigPred (Byte.stringToBytes "abcd"));

      (* B4: Ccitt.decode / decompressWith pre-allocation bomb *)
      expectCode ("Ccitt.decode rejects huge rows*columns before array alloc", "OUTPUT-LIMIT",
        fn () => Ccitt.decode ccittBomb (Word8Vector.fromList [0w0]));
      expectCode ("Ccitt.decompressWith enforces IntInf limit", "OUTPUT-LIMIT",
        fn () => Ccitt.decompressWith (SOME (IntInf.fromInt 1024)) ccittBomb (Word8Vector.fromList [0w0]));
      check ("Ccitt rows = SOME 0 short-circuits cleanly",
        Ccitt.decode ccittEmptyRows emptyVec = emptyVec);
      expectCode ("Ccitt.decode rejects 120M-col 1-row scanline bomb", "OUTPUT-LIMIT",
        fn () => Ccitt.decode (Ccitt.defaultGroup4 {columns = 120000000, rows = SOME 1}) (Word8Vector.fromList [0w0]));
      expectCode ("Ccitt.encode rejects >1MiB scanline width", "OUTPUT-LIMIT",
        fn () => Ccitt.encode (Ccitt.defaultGroup4 {columns = 120000000, rows = SOME 0}) emptyVec);

      (* B5: Bcj.decodeBcj2 pre-allocation bomb *)
      expectCode ("Bcj.decodeBcj2 rejects huge outSize > input sum before array alloc", "TRUNCATED",
        fn () => Bcj.decodeBcj2 {
          streams = {main = emptyVec, call = emptyVec, jump = emptyVec, range = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]},
          outSize = IntInf.fromInt 100000000,
          maxOutput = NONE
        })
    end

  val tests =
    Test.describe "compress/security"
      [Test.it "output-limits-and-zip-bombs" testOutputLimitsAndZipBombs,
       Test.it "malformed-deflate" testMalformedDeflate,
       Test.it "malformed-zlib" testMalformedZlib,
       Test.it "malformed-gzip" testMalformedGzip,
       Test.it "prealloc-bombs-and-guards" testPreAllocBombsAndGuards]
end

structure CompressSecurityMain =
  Main (struct val name = "compress/security" val tests = CompressSecurityTests.tests end)
val () = CompressSecurityMain.main ()
