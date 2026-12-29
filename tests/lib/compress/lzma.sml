(* libraries: test/unit *)
(* Lzma: liblzma / Python zipfile.ZIP_LZMA reference vectors, raw/alone/ZIP14
   round-trips (both EOPM and known-size termination), 1-byte streaming, exact
   consumed byte count, and crafted dictSize / zero-run bomb limits. *)
structure CompressLzmaTests =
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

  fun testPropsAndReferenceVectors () =
    let
      val aloneEmpty = fromHex "5d00008000ffffffffffffffff0083fffbffffc0000000"
      val zipEmpty = fromHex "090405005d000080000083fffbffffc0000000"
      val aloneHello = fromHex "5d00008000ffffffffffffffff00341949ee8de9148a6aa5d6b6a5f3275828f284779dffff45440000"
      val zipHello = fromHex "090405005d0000800000341949ee8de9148a6aa5d6b6a5f3275828f284779dffff45440000"
      val aloneRepeat = fromHex "5d00008000ffffffffffffffff00309888983bf8bbf1558a0da7d659192c7e81d518203b7ffffce49000"
      val zipRepeat = fromHex "090405005d0000800000309888983bf8bbf1558a0da7d659192c7e81d518203b7ffffce49000"
      val expRepeat = Byte.stringToBytes (repeatStr (200, "abcd1234"))
      val trailer = Byte.stringToBytes "PK\007\008DESC"
      val {data = zRepData, consumed = zRepCons} =
        Lzma.decompressZipSlice Lzma.defaultDecodeOptions
          (Word8VectorSlice.full (Word8Vector.concat [zipRepeat, trailer]))
    in
      check ("all 225 props bytes round-trip",
        List.all (fn d =>
          let val p = Lzma.decodePropsByte (Word8.fromInt d)
          in Lzma.encodePropsByte p = Word8.fromInt d end)
          (List.tabulate (225, fn i => i)));
      Expect.raises ("props byte 225 rejected",
        fn Deflate.CompressError {code = "LZMA-HEADER", ...} => true | _ => false,
        fn () => ignore (Lzma.decodePropsByte 0w225));
      check ("liblzma alone empty", Lzma.decompressAlone aloneEmpty = Byte.stringToBytes "");
      check ("zip14 empty",
        #data (Lzma.decompressZipSlice Lzma.defaultDecodeOptions (Word8VectorSlice.full zipEmpty))
        = Byte.stringToBytes "");
      check ("liblzma alone hello", Lzma.decompressAlone aloneHello = Byte.stringToBytes "hello lzma world!");
      check ("zip14 hello",
        #data (Lzma.decompressZipSlice Lzma.defaultDecodeOptions (Word8VectorSlice.full zipHello))
        = Byte.stringToBytes "hello lzma world!");
      check ("liblzma alone repeat", Lzma.decompressAlone aloneRepeat = expRepeat);
      check ("zip14 repeat data", zRepData = expRepeat);
      check ("zip14 repeat exact consumed with trailer", zRepCons = Word8Vector.length zipRepeat)
    end

  fun testRoundTripAllModes () =
    let
      val prng =
        let
          fun go (0, _, acc) = Word8Vector.fromList (List.rev acc)
            | go (k, s, acc) =
                let val s' = (s * 1664525 + 1013904223) mod 4294967296
                in go (k - 1, s', Word8.fromInt ((s' div 65536) mod 256) :: acc) end
        in go (4096, 202612, []) end
      val samples = [
        ("empty", Byte.stringToBytes ""),
        ("one", Byte.stringToBytes "Z"),
        ("fox", Byte.stringToBytes "The quick brown fox jumps over the lazy dog."),
        ("runs", Byte.stringToBytes (repeatStr (500, "AAAAAA") ^ repeatStr (200, "BCBC"))),
        ("svg-like", Byte.stringToBytes (repeatStr (120, "<path d=\"M0 0 L10 20 L30 40 Z\"/>\n"))),
        ("prng-4k", prng)
      ]
      val optsEos : Lzma.encode_options = {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 65536},
        level = Deflate.Default,
        writeEndMarker = true
      }
      val optsNoEos : Lzma.encode_options = {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 65536},
        level = Deflate.Default,
        writeEndMarker = false
      }
      val trailer = Byte.stringToBytes "TRAILING_1234"
    in
      List.app (fn (nm, payload) =>
        let
          val alone = Lzma.compressAlone optsEos payload
          val zipEos = Lzma.compressZip optsEos payload
          val zipNoEos = Lzma.compressZip optsNoEos payload
          val rawEos = Lzma.compressRaw optsEos payload
          val {data = dZipEos, consumed = cZipEos} =
            Lzma.decompressZipSlice Lzma.defaultDecodeOptions
              (Word8VectorSlice.full (Word8Vector.concat [zipEos, trailer]))
          val decOptsKnown : Lzma.decode_options = {
            maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
            maxDictSize = SOME Lzma.defaultMaxDictSize,
            uncompressedSize = SOME (IntInf.fromInt (Word8Vector.length payload))
          }
          val {data = dZipNoEos, consumed = cZipNoEos} =
            Lzma.decompressZipSlice decOptsKnown
              (Word8VectorSlice.full (Word8Vector.concat [zipNoEos, trailer]))
          val {data = dRaw, consumed = cRaw} =
            Lzma.decompressRawSlice (#props optsEos, Lzma.defaultDecodeOptions)
              (Word8VectorSlice.full (Word8Vector.concat [rawEos, trailer]))
        in
          check (nm ^ " alone round-trip", Lzma.decompressAlone alone = payload);
          check (nm ^ " zip14 EOPM round-trip", dZipEos = payload);
          check (nm ^ " zip14 EOPM exact consumed", cZipEos = Word8Vector.length zipEos);
          check (nm ^ " zip14 known-size (bit1=0) round-trip + exact consumed",
            dZipNoEos = payload andalso cZipNoEos = Word8Vector.length zipNoEos);
          check (nm ^ " raw EOPM round-trip + exact consumed",
            dRaw = payload andalso cRaw = Word8Vector.length rawEos)
        end) samples
    end

  fun testStreaming () =
    let
      val payload = Byte.stringToBytes (repeatStr (300, "streaming lzma method 14 "))
      val def = Lzma.newZipDeflater Lzma.defaultEncodeOptions
      val _ = Lzma.deflateChunk (def, Word8VectorSlice.slice (payload, 0, SOME 1000))
      val _ = Lzma.deflateChunk (def, Word8VectorSlice.slice (payload, 1000, NONE))
      val comp = Lzma.finishDeflate def
      val trailer = Byte.stringToBytes "NEXT_ENTRY"
      val framed = Word8Vector.concat [comp, trailer]
      val inf = Lzma.newZipInflater Lzma.defaultDecodeOptions
      val acc = ref ([] : Word8Vector.vector list)
      fun feed pos =
        if pos >= Word8Vector.length framed then pos
        else
          let
            val take = Int.min (11, Word8Vector.length framed - pos)
            val {out, consumed, finished} =
              Lzma.inflateChunk (inf, Word8VectorSlice.slice (framed, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then pos + consumed else feed (pos + consumed)
          end
      val endPos = feed 0
      val () = Lzma.finishInflate inf

      (* 1-byte streaming for Zip, Alone, and Raw with trailing bytes *)
      val small = Byte.stringToBytes (repeatStr (40, "1-byte-stream-lzma!"))
      val optsSmall : Lzma.encode_options = {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 16384},
        level = Deflate.Fast,
        writeEndMarker = true
      }
      fun stream1B (mkInf, comp) =
        let
          val inf1 = mkInf ()
          val framed1 = Word8Vector.concat [comp, trailer]
          val outAcc = ref ([] : Word8Vector.vector list)
          fun go p =
            if p >= Word8Vector.length framed1 then p
            else
              let
                val {out, consumed, finished} =
                  Lzma.inflateChunk (inf1, Word8VectorSlice.slice (framed1, p, SOME 1))
                val () = if Word8Vector.length out > 0 then outAcc := out :: !outAcc else ()
              in
                if finished then p + consumed else go (p + consumed)
              end
          val ep = go 0
          val () = Lzma.finishInflate inf1
        in (Word8Vector.concat (List.rev (!outAcc)), ep, Lzma.inflaterStats inf1) end

      val cZip1 = Lzma.compressZip optsSmall small
      val cAlone1 = Lzma.compressAlone optsSmall small
      val cRaw1 = Lzma.compressRaw optsSmall small
      val (dZ1, pZ1, stZ1) = stream1B (fn () => Lzma.newZipInflater Lzma.defaultDecodeOptions, cZip1)
      val (dA1, pA1, stA1) = stream1B (fn () => Lzma.newAloneInflater Lzma.defaultDecodeOptions, cAlone1)
      val (dR1, pR1, stR1) = stream1B (fn () => Lzma.newRawInflater (#props optsSmall, Lzma.defaultDecodeOptions), cRaw1)
    in
      check ("streaming zip14 payload matches", Word8Vector.concat (List.rev (!acc)) = payload);
      check ("streaming zip14 exact consumed", endPos = Word8Vector.length comp);
      check ("1B streaming zip14 matches + exact consumed",
        dZ1 = small andalso pZ1 = Word8Vector.length cZip1 andalso #totalIn stZ1 = IntInf.fromInt (Word8Vector.length cZip1));
      check ("1B streaming alone matches + exact consumed",
        dA1 = small andalso pA1 = Word8Vector.length cAlone1 andalso #totalIn stA1 = IntInf.fromInt (Word8Vector.length cAlone1));
      check ("1B streaming raw matches + exact consumed",
        dR1 = small andalso pR1 = Word8Vector.length cRaw1 andalso #totalIn stR1 = IntInf.fromInt (Word8Vector.length cRaw1))
    end

  fun testSecurityAndBombs () =
    let
      val zeros = Word8Vector.tabulate (131072, fn _ => 0w0)
      val bomb = Lzma.compressZip Lzma.defaultEncodeOptions zeros
      (* Crafted 2 GiB dictSize header in ZIP Method 14 *)
      val hugeDictZip = Word8Vector.fromList [
        0w19, 0w0, 0w5, 0w0, 0wx5D,
        0wx00, 0wx00, 0wx00, 0wx80,
        0w0, 0w0, 0w0, 0w0, 0w0
      ]
      (* Non-zero lead range coder byte *)
      val badLead = Word8Vector.fromList [
        0w19, 0w0, 0w5, 0w0, 0wx5D,
        0wx00, 0wx10, 0wx00, 0wx00,
        0wx01, 0w0, 0w0, 0w0, 0w0
      ]
      (* Bad propSize = 6 *)
      val badPropSize = Word8Vector.fromList [
        0w19, 0w0, 0w6, 0w0, 0wx5D,
        0wx00, 0wx10, 0wx00, 0wx00,
        0w0, 0w0, 0w0, 0w0, 0w0
      ]
      val capOut : Lzma.decode_options = {
        maxOutput = SOME (IntInf.fromInt 4096),
        maxDictSize = SOME 2097152,
        uncompressedSize = NONE
      }
      val capDict : Lzma.decode_options = {
        maxOutput = SOME (IntInf.fromInt 1048576),
        maxDictSize = SOME 1048576,
        uncompressedSize = NONE
      }
      (* Known-size 0-byte .lzma edge cases *)
      val aloneSize0Hdr = fromHex "5d000001000000000000000000"
      val aloneSize0Valid = Word8Vector.concat [aloneSize0Hdr, Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]]
      val aloneSize0BadLead = Word8Vector.concat [aloneSize0Hdr, Word8Vector.fromList [0w1, 0w0, 0w0, 0w0, 0w0]]
      (* Known-size .lzma without EOPM with flipped last byte *)
      val knownNoEos = Lzma.compressAlone {
        props = {lc = 3, lp = 0, pb = 2, dictSize = 16384},
        level = Deflate.Fast,
        writeEndMarker = false
      } (Byte.stringToBytes "hello known-size lzma")
      val nK = Word8Vector.length knownNoEos
      val flippedKnown = Word8Vector.tabulate (nK, fn i =>
        if i = nK - 1 then Word8.xorb (Word8Vector.sub (knownNoEos, i), 0wx01)
        else Word8Vector.sub (knownNoEos, i))
      (* 4 GiB dictSize in 5-byte props must NOT be silently clamped to 256 MiB *)
      val props4G = Lzma.decodeProps5 (fromHex "5dffffffff")
    in
      check ("128 KiB LZMA zero bomb compresses tightly (< 1 KiB)", Word8Vector.length bomb < 1024);
      Expect.raises ("LZMA zero bomb hits OUTPUT-LIMIT",
        fn Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressZipSlice capOut (Word8VectorSlice.full bomb)));
      Expect.raises ("crafted 2 GiB dictSize hits LZMA-DICT-LIMIT before allocation",
        fn Deflate.CompressError {code = "LZMA-DICT-LIMIT", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressZipSlice capDict (Word8VectorSlice.full hugeDictZip)));
      Expect.raises ("non-zero range coder lead byte rejected",
        fn Deflate.CompressError {code = "LZMA-STREAM", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressZipSlice Lzma.defaultDecodeOptions (Word8VectorSlice.full badLead)));
      Expect.raises ("bad ZIP LZMA propSize rejected",
        fn Deflate.CompressError {code = "LZMA-HEADER", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressZipSlice Lzma.defaultDecodeOptions (Word8VectorSlice.full badPropSize)));
      check ("known-size 0-byte .lzma with 5-byte RC header decodes empty",
        Lzma.decompressAlone aloneSize0Valid = Byte.stringToBytes "");
      Expect.raises ("known-size 0-byte .lzma with truncated body rejected",
        fn Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressAlone aloneSize0Hdr));
      Expect.raises ("known-size 0-byte .lzma with bad lead byte rejected",
        fn Deflate.CompressError {code = "LZMA-STREAM", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressAlone aloneSize0BadLead));
      Expect.raises ("known-size .lzma with flipped tail byte rejected",
        fn Deflate.CompressError _ => true | _ => false,
        fn () => ignore (Lzma.decompressAlone flippedKnown));
      check ("decodeProps5 preserves >256 MiB dictSize", #dictSize props4G > 268435456);
      Expect.raises ("decompressRawSlice rejects 4 GiB props under maxDictSize=NONE",
        fn Deflate.CompressError {code = "LZMA-DICT-LIMIT", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressRawSlice (props4G, {maxOutput = NONE, maxDictSize = NONE, uncompressedSize = NONE})
          (Word8VectorSlice.full (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]))));
      Expect.raises ("decompressRawSlice rejects negative dictSize",
        fn Deflate.CompressError {code = "LZMA-PARAM", ...} => true | _ => false,
        fn () => ignore (Lzma.decompressRawSlice ({lc = 3, lp = 0, pb = 2, dictSize = ~1}, Lzma.defaultDecodeOptions)
          (Word8VectorSlice.full (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]))))
    end

  val tests =
    Test.describe "compress/lzma"
      [Test.it "props-and-reference-vectors" testPropsAndReferenceVectors,
       Test.it "round-trip-all-modes" testRoundTripAllModes,
       Test.it "streaming" testStreaming,
       Test.it "security-and-bombs" testSecurityAndBombs]
end

structure CompressLzmaMain =
  Main (struct val name = "compress/lzma" val tests = CompressLzmaTests.tests end)
val () = CompressLzmaMain.main ()
