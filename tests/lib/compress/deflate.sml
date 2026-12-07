(* libraries: test/unit *)
(* Deflate: RFC 1951 stored, fixed, and dynamic Huffman decoding and encoding,
   overlapping LZ77 copies, >9-bit Huffman sub-tables, RLE across lit/len+dist,
   Fibonacci-skewed length-limited trees, multi-block streams, and decompressSlice. *)
structure CompressDeflateTests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ Char.toString c)

  fun fromHex s =
    let
      val n = String.size s div 2
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1))))
    end

  fun repeatStr (n, s) =
    String.concat (List.tabulate (n, fn _ => s))

  (* Minimal LSB-first bit packer for constructing targeted RFC 1951 streams *)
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

  fun testReferenceVectors () =
    let
      val emptyStored = Word8Vector.fromList [0wx01, 0wx00, 0wx00, 0wxFF, 0wxFF]
      val emptyFixed = Word8Vector.fromList [0wx03, 0wx00]
      val multiStored =
        Word8Vector.fromList [
          0wx00, 0wx06, 0wx00, 0wxF9, 0wxFF,
          0wx68, 0wx65, 0wx6C, 0wx6C, 0wx6F, 0wx20,
          0wx01, 0wx05, 0wx00, 0wxFA, 0wxFF,
          0wx77, 0wx6F, 0wx72, 0wx6C, 0wx64
        ]
      val helloFixed = fromHex "cb48cdc9c95728cf2fca490100"
      val rleAFixed = fromHex "4b4c1c05c40200"
      val rleAbcFixed = fromHex "4b4c4a4e1c45c42100"
      val foxFixed = fromHex "0bc94855282ccd4cce56482aca2fcf5348cbaf50c82acd2d2856c82f4b2d5228014ae72456552aa4e4a7eb0100"
    in
      check ("empty stored", Byte.bytesToString (Deflate.decompress emptyStored) = "");
      check ("empty fixed", Byte.bytesToString (Deflate.decompress emptyFixed) = "");
      check ("multi-block stored", Byte.bytesToString (Deflate.decompress multiStored) = "hello world");
      check ("fixed hello world", Byte.bytesToString (Deflate.decompress helloFixed) = "hello world");
      check ("fixed RLE a*300", Byte.bytesToString (Deflate.decompress rleAFixed) = repeatStr (300, "a"));
      check ("fixed RLE abc*100", Byte.bytesToString (Deflate.decompress rleAbcFixed) = repeatStr (100, "abc"));
      check ("fixed quick fox",
        Byte.bytesToString (Deflate.decompress foxFixed) =
        "The quick brown fox jumps over the lazy dog.")
    end

  (* Overlapping copies: distance = 1 (len 258), distance = 2 (len 100), distance = 3 (len 258) *)
  fun testOverlappingCopies () =
    let
      (* Fixed Huffman encoding helper:
         literals 0..143: 8-bit codes 00110000 + lit
         sym 256: 7-bit code 0000000
         sym 285 (len 258, 0 extra): 8-bit code 11000101 (0xC5)
         dist 0 (d=1), 1 (d=2), 2 (d=3): 5-bit codes 0, 1, 2 *)
      fun fixedLit c = (revBits (48 + Char.ord c, 8), 8)
      val eob = (0, 7)
      val len258 = (revBits (192 + 5, 8), 8)
      val streamD1 = packBits [
        (1, 1), (1, 2),
        fixedLit #"Z",
        len258, (revBits (0, 5), 5),
        eob
      ]
      val streamD2 = packBits [
        (1, 1), (1, 2),
        fixedLit #"A", fixedLit #"B",
        (* sym 281: base 131, extra 4 -> not needed; use sym 279: base 99, extra 4, extra=1 -> len 100
           sym 279 is 7-bit code 279-256 = 23 *)
        (revBits (23, 7), 7), (1, 4),
        (revBits (1, 5), 5),
        eob
      ]
      val streamD3 = packBits [
        (1, 1), (1, 2),
        fixedLit #"1", fixedLit #"2", fixedLit #"3",
        len258, (revBits (2, 5), 5),
        eob
      ]
    in
      check ("distance=1 length=258 overlap",
        Byte.bytesToString (Deflate.decompress streamD1) = repeatStr (259, "Z"));
      check ("distance=2 length=100 overlap",
        Byte.bytesToString (Deflate.decompress streamD2) = repeatStr (51, "AB"));
      check ("distance=3 length=258 overlap",
        Byte.bytesToString (Deflate.decompress streamD3) = repeatStr (87, "123"))
    end

  (* Dynamic block with:
     1. RLE code 16 spanning across the lit/len -> dist boundary (RFC 1951 s3.2.7)
     2. Long Huffman codes (length 11 > 9) exercising secondary sub-tables
     3. Empty distance tree (HDIST=0, distLen=[0]) and single-code dist tree (distLen=[1]) *)
  fun testDynamicEdgeCases () =
    let
      (* Case A: RLE 16 spanning lit/len -> dist boundary.
         HLIT = 0 (257 lit codes: 0..256), HDIST = 1 (2 dist codes: 0..1).
         Want litLen[0..64]=0, litLen[65]='A'=1, litLen[66..254]=0,
              litLen[255]=0, litLen[256]=2, distLen[0]=1, distLen[1]=1?
         Even simpler: litLen[0..254]=0, litLen[255]=1, litLen[256]=1, distLen[0]=1, distLen[1]=1!
         That puts litLen[255]=1, then RLE code 16 (rep 3) sets litLen[256]=1, distLen[0]=1, distLen[1]=1!
         Kraft check: lit has 2 symbols of len 1 (255, 256) -> Kraft=1;
                      dist has 2 symbols of len 1 (0, 1) -> Kraft=1!
         Code-length symbols used: 18 (zero run 11..138), 1 (literal len 1), 16 (repeat prev 3..6).
         Put clLen[18]=1, clLen[1]=2, clLen[16]=2 -> Kraft = 1/2 + 1/4 + 1/4 = 1!
         Canonical cl codes:
           sym 18 (len 1): 0
           sym 1  (len 2): 10 -> rev 01
           sym 16 (len 2): 11 -> rev 11
         codeLenOrder indices: 16->0, 17->1, 18->2, ..., 1->17. So HCLEN = 14 (18 codes: indices 0..17).
         Sequence for 259 lengths:
           255 zeros = 138 (18 + 127) + 117 (18 + 106)
           1 (sym 1) -> sets idx 255 = 1
           repeat 3 (sym 16 + 0) -> sets idx 256 = 1, dist 0 = 1, dist 1 = 1!
         Lit canonical codes: sym 255 -> 0, sym 256 -> 1.
         Payload: emit byte 255 twice then EOB: bits 0, 0, 1. *)
      val clHeaderA = [
        (2, 3), (* idx 0: sym 16 -> len 2 *)
        (0, 3), (* idx 1: sym 17 *)
        (1, 3), (* idx 2: sym 18 -> len 1 *)
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (2, 3)  (* idx 17: sym 1 -> len 2 *)
      ]
      val dynSpanRle = packBits (
        [(1, 1), (2, 2), (0, 5), (1, 5), (14, 4)] @
        clHeaderA @
        [(0, 1), (127, 7), (* 138 zeros *)
         (0, 1), (106, 7), (* 117 zeros -> total 255 *)
         (revBits (2, 2), 2), (* len 1 at idx 255 *)
         (revBits (3, 2), 2), (0, 2), (* repeat 3: idx 256, dist 0, dist 1 *)
         (0, 1), (0, 1), (1, 1)] (* 0xFF, 0xFF, EOB *)
      )

      (* Case B: Empty distance tree (HDIST = 0, distLen[0] = 0).
         257 lit codes: lit[65]=1 ('A'), lit[256]=1 (EOB), all other 0; dist[0]=0.
         RLE of 258 entries:
           65 zeros (18 + 54), sym 1, 138 zeros (18 + 127), 52 zeros (18 + 41), sym 1, 1 zero (sym 0).
         cl symbols: 18 (len 1 -> 0), 0 (len 2 -> 10), 1 (len 2 -> 11) since 0 < 1.
         codeLenOrder indices: 18->2, 0->3, 1->17 -> HCLEN = 14. *)
      val clHeaderB = [
        (0, 3), (0, 3), (1, 3), (2, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (2, 3)
      ]
      val dynEmptyDist = packBits (
        [(1, 1), (2, 2), (0, 5), (0, 5), (14, 4)] @
        clHeaderB @
        [(0, 1), (54, 7), (* 65 zeros *)
         (revBits (3, 2), 2), (* 'A' = len 1 *)
         (0, 1), (127, 7), (* 138 zeros *)
         (0, 1), (41, 7), (* 52 zeros -> idx 256 *)
         (revBits (3, 2), 2), (* EOB = len 1 *)
         (revBits (2, 2), 2), (* dist[0] = 0 *)
         (0, 1), (0, 1), (0, 1), (1, 1)] (* "AAA" + EOB *)
      )

      (* Case B2: Single-symbol distance tree (HDIST = 0, distLen[0] = 1).
         litLen[65]='A'=1 (code 0), litLen[256]=2 (code 10), litLen[257]=len3=2 (code 11).
         distLen[0]=1 (code 0, distance=1).
         HLIT = 1 (258 codes: 0..257), HDIST = 0 (1 code: 0). Total = 259.
         cl symbols: 18 (len 1 -> 0), 1 (len 2 -> 10), 2 (len 2 -> 11).
         codeLenOrder indices: 18->2, 2->15, 1->17 -> HCLEN = 14. *)
      val clHeaderB2 = [
        (0, 3), (0, 3), (1, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3), (0, 3),
        (0, 3), (0, 3), (0, 3), (0, 3), (2, 3), (0, 3), (2, 3)
      ]
      val dynSingleDist = packBits (
        [(1, 1), (2, 2), (1, 5), (0, 5), (14, 4)] @
        clHeaderB2 @
        [(0, 1), (54, 7), (* 65 zeros *)
         (revBits (2, 2), 2), (* 'A' = len 1 *)
         (0, 1), (127, 7), (* 138 zeros *)
         (0, 1), (41, 7), (* 52 zeros -> idx 256 *)
         (revBits (3, 2), 2), (* EOB 256 = len 2 *)
         (revBits (3, 2), 2), (* len3 257 = len 2 *)
         (revBits (2, 2), 2), (* dist 0 = len 1 *)
         (* payload: 'A' (0), len3 (11) + dist0 (0), EOB (10) -> "AAAA" *)
         (0, 1), (revBits (3, 2), 2), (0, 1), (revBits (2, 2), 2)]
      )

      (* Case C0: Hand-crafted dynamic block with 11-bit Huffman codes (> 9 bits),
         directly exercising the 9-bit primary table -> secondary sub-table decode path.
         12 lit symbols with lengths 1,2,3,4,5,6,7,8,9,10,11,11 (Kraft sum = 1!):
           sym 65..75 ('A'..'K') get lengths 1..11, sym 256 (EOB) gets length 11.
         Canonical MSB-first codes:
           len 1 (sym 65): 0
           len 2 (sym 66): 10
           ...
           len 10 (sym 74): 1111111110 (1022)
           len 11 (sym 75 'K'): 11111111110 (2046)
           len 11 (sym 256 EOB): 11111111111 (2047)
         cl alphabet uses lengths 1..11 plus 0 and 18 (13 symbols total).
         Give all 13 cl symbols valid complete lengths <= 7:
           sym 18 (len 3), sym 0 (len 3), sym 1..11 (len 4 for 1..10 -> 10*1/16, wait:
           2*1/8 + 10*1/16 + 2*1/16 = 4/16 + 12/16 = 16/16 = 1! Use 14 symbols:
           sym 18=3, sym 0=3, sym 1..11=4, sym 12=4 -> Kraft = 2/8 + 12/16 = 1!)
         Canonical cl codes:
           len 3: sym 0 -> 000 (0), sym 18 -> 001 (1)
           len 4: sym 1..12 -> 0100 (4) .. 1111 (15), so sym k (1..12) has code k + 3!
         HCLEN = 15 (all 19 cl codes in codeLenOrder).
         258 entries (257 lit + 1 dist):
           65 zeros (18 + 54), then lengths 1..11 (syms 1..11 for 'A'..'K'),
           then 180 zeros (138 via 18+127, 42 via 18+31),
           then len 11 (sym 11 for EOB 256), then 0 (sym 0 for dist 0). *)
      (* codeLenOrder = [16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15]
         Indices: 16->0, 17->0, 18->3, 0->3, 8->4, 7->4, 9->4, 6->4, 10->4, 5->4,
                  11->4, 4->4, 12->4, 3->4, 13->0, 2->4, 14->0, 1->4, 15->0. *)
      val clHeaderC0 = List.map (fn l => (l, 3)) [
        0, 0, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 0, 4, 0, 4, 0
      ]
      val dynLongCodes = packBits (
        [(1, 1), (2, 2), (0, 5), (0, 5), (15, 4)] @
        clHeaderC0 @
        [(revBits (1, 3), 3), (54, 7)] @ (* 65 zeros *)
        List.tabulate (11, fn i => (revBits (i + 4, 4), 4)) @ (* lengths 1..11 *)
        [(revBits (1, 3), 3), (127, 7), (* 138 zeros *)
         (revBits (1, 3), 3), (31, 7),  (* 42 zeros -> total 65+11+180 = 256 *)
         (revBits (14, 4), 4),          (* sym 11 -> EOB len 11 *)
         (revBits (0, 3), 3),           (* sym 0 -> dist 0 len 0 *)
         (* Payload: 'K' (11-bit 2046), 'J' (10-bit 1022), 'A' (1-bit 0), 'K' (2046), EOB (2047) *)
         (revBits (2046, 11), 11),
         (revBits (1022, 10), 10),
         (revBits (0, 1), 1),
         (revBits (2046, 11), 11),
         (revBits (2047, 11), 11)]
      )

      (* Case C: Long Huffman codes (> 9 bits, exercising secondary sub-tables)
         and length-limited Package-Merge on Fibonacci-skewed input. *)
      val fibInput =
        let
          (* 20 symbols with Fibonacci weights 1, 1, 2, 3, 5, ..., 6765 -> total 17710 bytes,
             unconstrained Huffman tree depth would be 19 (> 15) and forces codes of length 10..15! *)
          fun fibs (0, _, _, acc) = List.rev acc
            | fibs (k, a, b, acc) = fibs (k - 1, b, a + b, a :: acc)
          val weights = fibs (20, 1, 1, [])
          fun build (_, [], acc) = Word8Vector.concat (List.rev acc)
            | build (sym, w :: ws, acc) =
                (* Interleave pseudo-randomly so LZ77 cannot collapse into 1 match *)
                build (sym + 1, ws, Word8Vector.tabulate (w, fn _ => Word8.fromInt (sym + 33)) :: acc)
          val raw = build (0, weights, [])
          (* Deterministically shuffle raw bytes so frequencies stay exact Fibonacci
             while defeating long LZ77 runs and forcing a deep dynamic Huffman tree *)
          val n = Word8Vector.length raw
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (raw, i))
          fun shuffle (i, s) =
            if i <= 1 then ()
            else
              let
                val s' = (s * 1103515245 + 12345) mod 2147483648
                val j = s' mod i
                val tmp = Word8Array.sub (arr, i - 1)
              in
                Word8Array.update (arr, i - 1, Word8Array.sub (arr, j));
                Word8Array.update (arr, j, tmp);
                shuffle (i - 1, s')
              end
          val () = shuffle (n, 42)
        in
          Word8Array.vector arr
        end
      val fibCompFast = Deflate.compress Deflate.Fast fibInput
      val fibCompDef = Deflate.compress Deflate.Default fibInput
      val fibCompBest = Deflate.compress Deflate.Best fibInput
    in
      check ("dynamic RLE 16 spanning lit/len->dist",
        Deflate.decompress dynSpanRle = Word8Vector.fromList [0wxFF, 0wxFF]);
      check ("dynamic empty distance tree",
        Byte.bytesToString (Deflate.decompress dynEmptyDist) = "AAA");
      check ("dynamic single-symbol distance tree",
        Byte.bytesToString (Deflate.decompress dynSingleDist) = "AAAA");
      check ("dynamic 11-bit secondary sub-table decode",
        Byte.bytesToString (Deflate.decompress dynLongCodes) = "KJAK");
      check ("Fibonacci-skewed Fast round-trip (length-limited <=15)",
        Deflate.decompress fibCompFast = fibInput);
      check ("Fibonacci-skewed Default round-trip (length-limited <=15)",
        Deflate.decompress fibCompDef = fibInput);
      check ("Fibonacci-skewed Best round-trip (length-limited <=15)",
        Deflate.decompress fibCompBest = fibInput);
      check ("Fibonacci-skewed actually compressed (< 45% Default, < 41% Best)",
        Word8Vector.length fibCompDef * 100 < Word8Vector.length fibInput * 45 andalso
        Word8Vector.length fibCompBest * 100 < Word8Vector.length fibInput * 41)
    end

  fun testAllLevelsAndMultiBlock () =
    let
      val levels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]
      val svgUnit =
        "<g id=\"layer\"><path d=\"M10 20 L30 40 C50 60 70 80 90 100 Z\" fill=\"#336699\" stroke=\"#000\"/></g>\n"
      val largeSvg = Byte.stringToBytes (repeatStr (450, svgUnit)) (* ~47 KiB: crosses 32 KiB block boundary *)
      val hugeStore = Word8Vector.tabulate (70000, fn i => Word8.fromInt (i mod 251)) (* > 65535 bytes *)
      val incomp =
        let
          fun gen (0, _, acc) = Word8Vector.fromList (List.rev acc)
            | gen (k, s, acc) =
                let val s' = (s * 1664525 + 1013904223) mod 4294967296
                in gen (k - 1, s', Word8.fromInt ((s' div 65536) mod 256) :: acc) end
        in
          gen (4096, 1234567, [])
        end
      val samples = [
        ("empty", Byte.stringToBytes ""),
        ("one", Byte.stringToBytes "x"),
        ("short", Byte.stringToBytes "hello deflate world"),
        ("rle-5000", Byte.stringToBytes (repeatStr (5000, "a"))),
        ("all-bytes", Word8Vector.tabulate (256, Word8.fromInt)),
        ("large-svg", largeSvg),
        ("incompressible-4k", incomp)
      ]
      val () =
        List.app (fn (nm, v) =>
          List.app (fn lvl =>
            let val c = Deflate.compress lvl v
            in
              check (nm ^ " round-trip", Deflate.decompress c = v)
            end) levels) samples
      val storeHuge = Deflate.compress Deflate.Store hugeStore
      val defSvg = Deflate.compress Deflate.Default largeSvg
      val bestSvg = Deflate.compress Deflate.Best largeSvg
      val defIncomp = Deflate.compress Deflate.Default incomp
    in
      check ("Store >65535 bytes multi-chunk round-trip", Deflate.decompress storeHuge = hugeStore);
      check ("large SVG compresses well (< 10%)",
        Word8Vector.length defSvg * 10 < Word8Vector.length largeSvg);
      check ("Best <= Default + small slack on SVG",
        Word8Vector.length bestSvg <= Word8Vector.length defSvg);
      check ("incompressible falls back to stored (<= N + 10)",
        Word8Vector.length defIncomp <= Word8Vector.length incomp + 10)
    end

  fun testDecompressSlice () =
    let
      val payload = Byte.stringToBytes "slice test payload payload payload"
      val comp = Deflate.compress Deflate.Default payload
      val prefix = Byte.stringToBytes "PREFIX"
      val suffix = Byte.stringToBytes "TRAILING_BYTES_12345"
      val framed = Word8Vector.concat [prefix, comp, suffix]
      val sl = Word8VectorSlice.slice (framed, Word8Vector.length prefix, NONE)
      val {data, consumed} = Deflate.decompressSlice (SOME Deflate.defaultMaxOutput) sl
    in
      check ("decompressSlice data matches", data = payload);
      check ("decompressSlice exact consumed bytes", consumed = Word8Vector.length comp)
    end

  val tests =
    Test.describe "compress/deflate"
      [Test.it "reference-vectors" testReferenceVectors,
       Test.it "overlapping-copies" testOverlappingCopies,
       Test.it "dynamic-edge-cases" testDynamicEdgeCases,
       Test.it "all-levels-and-multiblock" testAllLevelsAndMultiBlock,
       Test.it "decompress-slice" testDecompressSlice]
end

structure CompressDeflateMain =
  Main (struct val name = "compress/deflate" val tests = CompressDeflateTests.tests end)
val () = CompressDeflateMain.main ()
