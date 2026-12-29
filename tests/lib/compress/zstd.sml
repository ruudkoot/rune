(* libraries: test/unit *)
(* Zstd: RFC 8878 reference vectors from zstd 1.5.5, skippable frames,
   concatenated multi-frame streams, Raw/RLE/Compressed blocks, Huffman
   literals, Predefined/RLE/FSE/Repeat sequences, repeat offsets, XXH64
   content checksums, streaming inflate/deflate, exact consumed byte boundary,
   and window/output bomb limits. *)
structure CompressZstdTests =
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

  fun repeatStr (n, s) = String.concat (List.tabulate (n, fn _ => s))

  fun flipByte (v, idx) =
    Word8Vector.tabulate (Word8Vector.length v, fn i =>
      if i = idx then Word8.xorb (Word8Vector.sub (v, i), 0wx01) else Word8Vector.sub (v, i))

  fun testReferenceVectors () =
    let
      val vEmpty = fromHex "28b52ffd240001000099e9d851"
      val vHello = fromHex "28b52ffd045889000068656c6c6f207a73746420776f726c6421a51c0cb6"
      val vRle = fromHex "28b52ffd04584d0000105a5a010083d3032cf671cf7e"
      val vRep1 = fromHex "28b52ffd0448b50100d40254686520717569636b2062726f776e20666f78206a756d7073206f76657220746865206c617a7920646f672e200100e512f455199c2788f4"
      val vRep19 = fromHex "28b52ffd0468b50100d40254686520717569636b2062726f776e20666f78206a756d7073206f76657220746865206c617a7920646f672e200100e512f455199c2788f4"
      val vNoCheck = fromHex "28b52ffd0058fd0000c86e6f20636865636b73756d206672616d65207061796c6f616401000d2963"
      (* Real zstd -19 stream with FSE-compressed Huffman weights (huf_hdr=14) *)
      val vFseHuff = fromHex "28b52ffd04683d020042440b0ef03903059d4ea7f3241d20742c034f63efe62a7d2c8d83b3f8b3b54e9ecac3d03cfa6a2f53e7e2e8ddbb37041ea810105fdff095cd10ceefffffff06897a2903442d53cfe9f458"
      val expFseHuff = Word8Vector.tabulate (3000, fn i =>
        if i mod 10 = 0 then Word8.fromInt (((i div 10) mod 10) * 25)
        else Word8.fromInt (65 + (i mod 3)))
      (* Skippable frame magic 0x184D2A53 + 4-byte len 4 + "SKIP" *)
      val skipFrame = Word8Vector.fromList [
        0wx53, 0wx2A, 0wx4D, 0wx18, 0w4, 0w0, 0w0, 0w0,
        0wx53, 0wx4B, 0wx49, 0wx50
      ]
      val expFox = Byte.stringToBytes (repeatStr (60, "The quick brown fox jumps over the lazy dog. "))
      val expNoCheck = Byte.stringToBytes "no checksum frame payload payload payload"
      val hdrEmpty = Zstd.inspectHeader vEmpty
      (* Verify 1-byte streaming on FSE-compressed Huffman weights vector *)
      val fseInf = Zstd.newInflater Zstd.defaultDecodeOptions
      val fseAcc = ref ([] : Word8Vector.vector list)
      val () = Word8Vector.appi (fn (i, _) =>
        let val {out, ...} = Zstd.inflateChunk (fseInf, Word8VectorSlice.slice (vFseHuff, i, SOME 1))
        in if Word8Vector.length out > 0 then fseAcc := out :: !fseAcc else () end) vFseHuff
      val () = Zstd.finishInflate fseInf
    in
      check ("isZstd true on Zstd frame", Zstd.isZstd vHello);
      check ("isZstd true on skippable frame", Zstd.isZstd skipFrame);
      check ("isZstd false on garbage", not (Zstd.isZstd (Byte.stringToBytes "NOPE")));
      check ("inspectHeader empty singleSegment + checksum + contentSize=0",
        hdrEmpty = SOME {windowSize = IntInf.fromInt 0, contentSize = SOME (IntInf.fromInt 0),
                         dictId = NONE, hasChecksum = true, singleSegment = true});
      check ("zstd empty vector", Zstd.decompress vEmpty = Byte.stringToBytes "");
      check ("zstd hello vector", Zstd.decompress vHello = Byte.stringToBytes "hello zstd world!");
      check ("zstd RLE 5000 vector", Zstd.decompress vRle = Byte.stringToBytes (repeatStr (5000, "Z")));
      check ("zstd -1 repeat vector", Zstd.decompress vRep1 = expFox);
      check ("zstd -19 repeat vector", Zstd.decompress vRep19 = expFox);
      check ("zstd --no-check vector", Zstd.decompress vNoCheck = expNoCheck);
      check ("zstd -19 FSE-compressed Huffman weights one-shot", Zstd.decompress vFseHuff = expFseHuff);
      check ("zstd -19 FSE-compressed Huffman weights 1B streaming",
        Word8Vector.concat (List.rev (!fseAcc)) = expFseHuff);
      check ("skippable + multi-frame concatenation",
        Zstd.decompress (Word8Vector.concat [skipFrame, vHello, skipFrame, vEmpty, vHello])
        = Byte.stringToBytes "hello zstd world!hello zstd world!")
    end

  fun testRoundTripAndStreaming () =
    let
      val prng =
        let
          fun go (0, _, acc) = Word8Vector.fromList (List.rev acc)
            | go (k, s, acc) =
                let val s' = (s * 1664525 + 1013904223) mod 4294967296
                in go (k - 1, s', Word8.fromInt ((s' div 65536) mod 256) :: acc) end
        in go (4096, 314159, []) end
      val multiBlock = Byte.stringToBytes (repeatStr (3500, "<entry id=\"42\" name=\"hello_world.txt\"/>\n"))
      val samples = [
        ("empty", Byte.stringToBytes ""),
        ("one", Byte.stringToBytes "A"),
        ("short", Byte.stringToBytes "hello zstd!"),
        ("rle-4k", Byte.stringToBytes (repeatStr (4096, "Q"))),
        ("fox-200", Byte.stringToBytes (repeatStr (200, "The quick brown fox jumps over the lazy dog. "))),
        ("prng-4k", prng),
        ("multi-block-140k", multiBlock)
      ]
      val levels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]
      val trailer = Byte.stringToBytes "PK\007\008DESCRIPTOR"
      val singleOpts : Zstd.decode_options = {
        maxOutput = SOME (IntInf.fromInt 1048576),
        maxWindowBytes = SOME Zstd.defaultMaxWindowBytes,
        multiFrame = false
      }
      val () =
        List.app (fn (nm, payload) =>
          List.app (fn lvl =>
            let
              val comp = Zstd.compress lvl payload
              val dec = Zstd.decompress comp
              val {data = slData, consumed} =
                Zstd.decompressSlice singleOpts
                  (Word8VectorSlice.full (Word8Vector.concat [comp, trailer]))
            in
              check (nm ^ " round-trip", dec = payload);
              check (nm ^ " decompressSlice data", slData = payload);
              check (nm ^ " decompressSlice exact consumed", consumed = Word8Vector.length comp)
            end) levels) samples

      (* Streaming deflater -> streaming inflater with 17-byte chunks and trailer *)
      val sPayload = Byte.stringToBytes (repeatStr (600, "zstd streaming block test! "))
      val def = Zstd.newDeflater Zstd.defaultEncodeOptions
      val c1 = Zstd.deflateChunk (def, Word8VectorSlice.slice (sPayload, 0, SOME 7000))
      val c2 = Zstd.deflateChunk (def, Word8VectorSlice.slice (sPayload, 7000, NONE))
      val c3 = Zstd.finishDeflate def
      val compStream = Word8Vector.concat [c1, c2, c3]
      val framed = Word8Vector.concat [compStream, trailer]
      val inf = Zstd.newInflater singleOpts
      val acc = ref ([] : Word8Vector.vector list)
      fun feed pos =
        if pos >= Word8Vector.length framed then pos
        else
          let
            val take = Int.min (17, Word8Vector.length framed - pos)
            val {out, consumed, finished} =
              Zstd.inflateChunk (inf, Word8VectorSlice.slice (framed, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then pos + consumed else feed (pos + consumed)
          end
      val endPos = feed 0
      val () = Zstd.finishInflate inf
      (* Leading skippable frame split across chunk boundary with multiFrame = false *)
      val skipLead = Word8Vector.fromList [
        0wx53, 0wx2A, 0wx4D, 0wx18, 0w4, 0w0, 0w0, 0w0,
        0wx53, 0wx4B, 0wx49, 0wx50
      ]
      val smallPayload = Byte.stringToBytes "after skippable frame!"
      val smallComp = Zstd.compress Deflate.Default smallPayload
      val skipInf = Zstd.newInflater singleOpts
      val rSkip = Zstd.inflateChunk (skipInf, Word8VectorSlice.full skipLead)
      val rReal = Zstd.inflateChunk (skipInf, Word8VectorSlice.full (Word8Vector.concat [smallComp, trailer]))
      val () = Zstd.finishInflate skipInf
      (* 1-byte multi-frame streaming across two Zstd frames *)
      val mf1 = Zstd.compress Deflate.Fast (Byte.stringToBytes "frame-one ")
      val mf2 = Zstd.compress Deflate.Best (Byte.stringToBytes "frame-two!")
      val mfAll = Word8Vector.concat [mf1, mf2]
      val mfInf = Zstd.newInflater Zstd.defaultDecodeOptions
      val mfAcc = ref ([] : Word8Vector.vector list)
      val () = Word8Vector.appi (fn (i, _) =>
        let val {out, ...} = Zstd.inflateChunk (mfInf, Word8VectorSlice.slice (mfAll, i, SOME 1))
        in if Word8Vector.length out > 0 then mfAcc := out :: !mfAcc else () end) mfAll
      val () = Zstd.finishInflate mfInf
    in
      check ("streaming deflate -> inflate matches",
        Word8Vector.concat (List.rev (!acc)) = sPayload);
      check ("streaming inflate exact consumed with trailer",
        endPos = Word8Vector.length compStream);
      check ("leading skippable frame does not prematurely finish multiFrame=false",
        not (#finished rSkip) andalso #finished rReal andalso
        #out rReal = smallPayload andalso #consumed rReal = Word8Vector.length smallComp);
      check ("1-byte streaming multi-frame decode",
        Word8Vector.concat (List.rev (!mfAcc)) = Byte.stringToBytes "frame-one frame-two!")
    end

  fun testSecurityAndBombs () =
    let
      val zeros = Word8Vector.tabulate (262144, fn _ => 0w0)
      val bomb = Zstd.compress Deflate.Default zeros
      val valid = Zstd.compress Deflate.Default (Byte.stringToBytes "verify xxh64 checksum")
      val badChk = flipByte (valid, Word8Vector.length valid - 1)
      (* Reserved bit set in FHD (bit 3 = 0x08) *)
      val badReserved = Word8Vector.fromList [0wx28, 0wxB5, 0wx2F, 0wxFD, 0wx08, 0wx00]
      (* Crafted huge Window_Descriptor: exponent=21 (windowLog=31 => 2 GiB) *)
      val hugeWin = Word8Vector.fromList [
        0wx28, 0wxB5, 0wx2F, 0wxFD, 0wx00, Word8.fromInt (21 * 8), 0w1, 0w0, 0w0
      ]
      (* Frame requiring external dictionary id = 42 *)
      val needDict = Word8Vector.fromList [
        0wx28, 0wxB5, 0wx2F, 0wxFD, 0wx01, 0wx00, 0w42, 0w1, 0w0, 0w0
      ]
      val capOut : Zstd.decode_options = {
        maxOutput = SOME (IntInf.fromInt 4096),
        maxWindowBytes = SOME (IntInf.fromInt 1048576),
        multiFrame = true
      }
      val capWin : Zstd.decode_options = {
        maxOutput = SOME (IntInf.fromInt 1048576),
        maxWindowBytes = SOME (IntInf.fromInt 1048576),
        multiFrame = true
      }
      (* 6-byte header claiming 128 MiB window: must fail TRUNCATED without allocating 128 MiB *)
      val lazyWin128M = fromHex "28b52ffd0088"
      val cap128M : Zstd.decode_options = {
        maxOutput = SOME (IntInf.fromInt 1024),
        maxWindowBytes = SOME Zstd.defaultMaxWindowBytes,
        multiFrame = true
      }
      (* Zero-sequence Compressed_Block: valid vs trailing garbage byte inside block *)
      val zeroSeqOk = fromHex "28b52ffd000025000010414200"
      val zeroSeqTrail = fromHex "28b52ffd00002d000010414200ff"
      (* Error latching on streaming Zstd inflater *)
      val latchInf = Zstd.newInflater Zstd.defaultDecodeOptions
      val l1 = (ignore (Zstd.inflateChunk (latchInf, Word8VectorSlice.full badReserved)); false)
        handle Deflate.CompressError {code = "ZSTD-HEADER", ...} => true | _ => false
      val l2 = (ignore (Zstd.inflateChunk (latchInf, Word8VectorSlice.full valid)); false)
        handle Deflate.CompressError _ => true | _ => false
      val l3 = (Zstd.finishInflate latchInf; false)
        handle Deflate.CompressError _ => true | _ => false
    in
      check ("256 KiB Zstd zero bomb compresses tightly (< 100 bytes)", Word8Vector.length bomb < 100);
      check ("valid zero-sequence Compressed_Block decodes to AB",
        Zstd.decompress zeroSeqOk = Byte.stringToBytes "AB");
      check ("streaming Zstd inflater latches error", l1 andalso l2 andalso l3);
      Expect.raises ("Zstd bomb hits OUTPUT-LIMIT",
        fn Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false,
        fn () => ignore (Zstd.decompressWith capOut bomb));
      Expect.raises ("crafted 2 GiB window hits ZSTD-WINDOW-LIMIT before allocation",
        fn Deflate.CompressError {code = "ZSTD-WINDOW-LIMIT", ...} => true | _ => false,
        fn () => ignore (Zstd.decompressWith capWin hugeWin));
      Expect.raises ("6-byte 128 MiB window header fails TRUNCATED lazily (no 128 MiB alloc)",
        fn Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false,
        fn () => ignore (Zstd.decompressWith cap128M lazyWin128M));
      Expect.raises ("zero-sequence Compressed_Block with trailing byte rejected",
        fn Deflate.CompressError {code = "ZSTD-BLOCK", ...} => true | _ => false,
        fn () => ignore (Zstd.decompress zeroSeqTrail));
      Expect.raises ("corrupt XXH64 checksum rejected",
        fn Deflate.CompressError {code = "ZSTD-CHECKSUM", ...} => true | _ => false,
        fn () => ignore (Zstd.decompress badChk));
      Expect.raises ("reserved FHD bit rejected",
        fn Deflate.CompressError {code = "ZSTD-HEADER", ...} => true | _ => false,
        fn () => ignore (Zstd.decompress badReserved));
      Expect.raises ("external dictionary rejected with ZSTD-DICT",
        fn Deflate.CompressError {code = "ZSTD-DICT", ...} => true | _ => false,
        fn () => ignore (Zstd.decompress needDict))
    end

  val tests =
    Test.describe "compress/zstd"
      [Test.it "reference-vectors" testReferenceVectors,
       Test.it "round-trip-and-streaming" testRoundTripAndStreaming,
       Test.it "security-and-bombs" testSecurityAndBombs]
end

structure CompressZstdMain =
  Main (struct val name = "compress/zstd" val tests = CompressZstdTests.tests end)
val () = CompressZstdMain.main ()
