(* libraries: test/unit *)
(* Bzip2: libbz2 1.0.8 reference vectors, O(N) SA-IS BWT on periodic and random
   data, RLE1 boundaries (4, 255, 256, 300), multi-block >100 KiB, multi-stream
   concatenation, streaming inflate/deflate, exact consumed byte count, and
   bzip2 decompression bomb OUTPUT-LIMIT rejection. *)
structure CompressBzip2Tests =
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
      val vEmpty = fromHex "425a683917724538509000000000"
      val vHello = fromHex "425a6831314159265359173b37d10000039980600010001664d0902000228c069368400000af6d624e7df84e03a2ee48a70a1202e766fa20"
      val vRle = fromHex "425a6831314159265359184983c2000002d100c000002038000008200030c002a44f49b72510974425f4b3986fc5dc914e1424061260f080"
      val vBanana = fromHex "425a6835314159265359d79c4efc00014511004000340120005066802950f538a4652322e116523291d458a47c5dc914e142435e713bf0"
      val expRle = Byte.stringToBytes ("aaaa" ^ repeatStr (255, "b") ^ repeatStr (300, "c") ^ repeatStr (200, "ab"))
      val expBanana = Byte.stringToBytes (repeatStr (50, "banana bandana banana "))
    in
      check ("isBzip2 true on valid", Bzip2.isBzip2 vHello);
      check ("isBzip2 false on BZh0", not (Bzip2.isBzip2 (Byte.stringToBytes "BZh0")));
      check ("isBzip2 false on short", not (Bzip2.isBzip2 (Byte.stringToBytes "BZh")));
      check ("libbz2 empty vector", Bzip2.decompress vEmpty = Byte.stringToBytes "");
      check ("libbz2 hello vector", Bzip2.decompress vHello = Byte.stringToBytes "hello bzip2 world!");
      check ("libbz2 RLE runs vector", Bzip2.decompress vRle = expRle);
      check ("libbz2 banana vector", Bzip2.decompress vBanana = expBanana);
      check ("concatenated multi-stream decode",
        Bzip2.decompress (Word8Vector.concat [vHello, vEmpty, vHello])
        = Byte.stringToBytes "hello bzip2 world!hello bzip2 world!")
    end

  fun testRoundTripAndPeriodicBwt () =
    let
      val prng =
        let
          fun go (0, _, acc) = Word8Vector.fromList (List.rev acc)
            | go (k, s, acc) =
                let val s' = (s * 1664525 + 1013904223) mod 4294967296
                in go (k - 1, s', Word8.fromInt ((s' div 65536) mod 256) :: acc) end
        in go (8192, 98765, []) end
      val multiBlock = Word8Vector.tabulate (125000, fn i => Word8.fromInt ((i * 37 + i div 13) mod 256))
      val samples = [
        ("empty", Byte.stringToBytes ""),
        ("single", Byte.stringToBytes "X"),
        ("two-same", Byte.stringToBytes "XX"),
        ("three-same", Byte.stringToBytes "XXX"),
        ("four-same", Byte.stringToBytes "XXXX"),
        ("five-same", Byte.stringToBytes "XXXXX"),
        ("run-255", Byte.stringToBytes (repeatStr (255, "A"))),
        ("run-256", Byte.stringToBytes (repeatStr (256, "A"))),
        ("run-260", Byte.stringToBytes (repeatStr (260, "A"))),
        ("periodic-ab", Byte.stringToBytes (repeatStr (2000, "ab"))),
        ("periodic-abc", Byte.stringToBytes (repeatStr (1500, "abc"))),
        ("periodic-aab", Byte.stringToBytes (repeatStr (1500, "aab"))),
        ("all-256", Word8Vector.tabulate (256, Word8.fromInt)),
        ("prng-8k", prng),
        ("multi-block-125k", multiBlock)
      ]
    in
      List.app (fn (nm, payload) =>
        let
          val comp = Bzip2.compress 1 payload
          val dec = Bzip2.decompress comp
          val trailer = Byte.stringToBytes "PK\007\008TAIL"
          val {data = decSl, consumed} =
            Bzip2.decompressSlice (SOME (IntInf.fromInt 500000))
              (Word8VectorSlice.full (Word8Vector.concat [comp, trailer]))
        in
          check (nm ^ " round-trip", dec = payload);
          check (nm ^ " decompressSlice data", decSl = payload);
          check (nm ^ " decompressSlice exact consumed", consumed = Word8Vector.length comp)
        end) samples
    end

  fun testStreaming () =
    let
      val payload = Byte.stringToBytes (repeatStr (1000, "streaming bzip2 payload! "))
      val def = Bzip2.newDeflater 1
      val p1 = Bzip2.deflateChunk (def, Word8VectorSlice.slice (payload, 0, SOME 5000))
      val p2 = Bzip2.deflateChunk (def, Word8VectorSlice.slice (payload, 5000, NONE))
      val p3 = Bzip2.finishDeflate def
      val comp = Word8Vector.concat [p1, p2, p3]
      val trailer = Byte.stringToBytes "TRAILING"
      val framed = Word8Vector.concat [comp, trailer]
      val inf = Bzip2.newInflater {maxOutput = SOME (IntInf.fromInt 100000), multiStream = false}
      val acc = ref ([] : Word8Vector.vector list)
      fun feed pos =
        if pos >= Word8Vector.length framed then pos
        else
          let
            val take = Int.min (13, Word8Vector.length framed - pos)
            val {out, consumed, finished} =
              Bzip2.inflateChunk (inf, Word8VectorSlice.slice (framed, pos, SOME take))
            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
          in
            if finished then pos + consumed else feed (pos + consumed)
          end
      val endPos = feed 0
      val () = Bzip2.finishInflate inf
    in
      check ("streaming deflate -> inflate matches",
        Word8Vector.concat (List.rev (!acc)) = payload);
      check ("streaming inflate exact consumed with trailer",
        endPos = Word8Vector.length comp)
    end

  fun testSecurityAndErrors () =
    let
      val zeros = Word8Vector.tabulate (524288, fn _ => 0w0)
      val bomb = Bzip2.compress 1 zeros
      val valid = Bzip2.compress 1 (Byte.stringToBytes "verify crc and header checks")
      val n = Word8Vector.length valid
      val badCombinedCrc = flipByte (valid, n - 2)
      val badHeader = flipByte (valid, 0)
      val trunc = Word8VectorSlice.vector (Word8VectorSlice.slice (valid, 0, SOME (n - 4)))
    in
      check ("512 KiB zero bomb compresses tightly (< 1 KiB)", Word8Vector.length bomb < 1024);
      Expect.raises ("bzip2 bomb rejected by OUTPUT-LIMIT",
        fn Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false,
        fn () => ignore (Bzip2.decompressWithLimit (SOME (IntInf.fromInt 4096)) bomb));
      Expect.raises ("bad blockSize 0 rejected",
        fn Deflate.CompressError {code = "BZIP2-PARAM", ...} => true | _ => false,
        fn () => ignore (Bzip2.compress 0 (Byte.stringToBytes "x")));
      Expect.raises ("bad blockSize 10 rejected",
        fn Deflate.CompressError {code = "BZIP2-PARAM", ...} => true | _ => false,
        fn () => ignore (Bzip2.compress 10 (Byte.stringToBytes "x")));
      Expect.raises ("bad magic rejected",
        fn Deflate.CompressError {code = "BZIP2-HEADER", ...} => true | _ => false,
        fn () => ignore (Bzip2.decompress badHeader));
      Expect.raises ("corrupt combined CRC rejected",
        fn Deflate.CompressError {code = "BZIP2-CRC", ...} => true | _ => false,
        fn () => ignore (Bzip2.decompress badCombinedCrc));
      Expect.raises ("truncated stream rejected",
        fn Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false,
        fn () => ignore (Bzip2.decompress trunc))
    end

  val tests =
    Test.describe "compress/bzip2"
      [Test.it "reference-vectors" testReferenceVectors,
       Test.it "round-trip-and-periodic-bwt" testRoundTripAndPeriodicBwt,
       Test.it "streaming" testStreaming,
       Test.it "security-and-errors" testSecurityAndErrors]
end

structure CompressBzip2Main =
  Main (struct val name = "compress/bzip2" val tests = CompressBzip2Tests.tests end)
val () = CompressBzip2Main.main ()
