(* libraries: test/unit unicode color icc exif image *)
(* JPEG Huffman tests: 9-bit fast lookup and 10..16-bit slow fallback decoding,
   Annex K.2 2-pass optimal 16-bit length-limited Huffman coding (including
   no all-ones codeword and compression improvement over Annex K.3), and
   multi-table DHT markers. *)
structure JpegHuffmanTests =
struct
  val check = Expect.that

  fun u8 (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  (* Build a minimal valid 8x8 Grayscale SOF0 JPEG with a custom DC/AC DHT
     exercising 16-bit Huffman codes (slow-path decoder > 9 bits!). *)
  fun testLong16BitHuffmanCodes () =
    let
      (* DC table: 17 symbols total where symbol 0 has a 16-bit code!
         bits = [0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2]
         Wait: check Kraft sum:
         len 2: 1 (00) -> next 01*2=010
         len 3: 1 (010) -> next 0110
         ...
         len 15: 1 (0111...110) -> next 0111...1110
         len 16: 2 (0111...1110 and 0111...1111) -> Kraft < 1!
         In fact: 1/4 + 1/8 + ... + 1/32768 + 2/65536 = 1/2 < 1!
         Let symbol 0 (DC diff = 0) be at len 16, symbol 1 (DC diff = +/-1) at len 15,
         symbol 2..15 at lens 2..14!
         And AC table: len 16 has symbol 0x00 (EOB)!
         Specifically for bits = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1] (sum = 16):
         len 1: code 0
         len 2: code 10
         len 3: code 110
         ...
         len 15: code 111111111111110 (14 ones + 0)
         len 16: code 1111111111111110 (15 ones + 0) -> NOT all-ones! Kraft = 65535/65536! *)
      val dcBits = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
      (* Map len 1..15 to unused symbols 15,14,...,2,1 and len 16 to symbol 0!
         Wait: len 15 = sym 1 (14 ones + 0), len 16 = sym 0 (15 ones + 0). *)
      val dcVals = [15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0]
      (* AC table: len 1..15 = 0x01..0x0F, len 16 = 0x00 (EOB: 15 ones + 0) *)
      val acBits = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
      val acVals = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
                    0x09, 0x0A, 0x11, 0x12, 0x13, 0x14, 0x15, 0x00]

      (* Encode 1 block with DC diff = +1 (sym 1 = 14 ones + 0, then 1 magnitude bit = 1 -> 15 ones + 0 + 1?
         No: 14 ones + 0 + 1 = 11111111 11111101 = 0xFF 0xFD),
         followed by AC EOB (sym 0x00 = 15 ones + 0 = 11111111 11111110 = 0xFF 0xFE)!
         Remember byte stuffing: every 0xFF in entropy data MUST be followed by 0x00!
         Let's verify bit stream:
         DC sym 1 (15 bits): 11111111 1111110
         DC mag +1 (1 bit):                  1  -> bytes: 0xFF, 0xFD (stuffed: 0xFF 0x00 0xFD)
         AC sym 0x00 (16 bits): 11111111 11111110 -> bytes: 0xFF, 0xFE (stuffed: 0xFF 0x00 0xFE)
         With quant[0] = 8: DC = 1 -> dequant = 8 -> IDCT = 8/8 = 1 -> pixel = 128 + 1 = 129! *)
      val q64 = List.tabulate (64, fn _ => 8)
      val dhtDc = [0x00] @ dcBits @ dcVals
      val dhtAc = [0x10] @ acBits @ acVals
      val dhtPayload = dhtDc @ dhtAc
      fun seg (m, pay) =
        let val l = List.length pay + 2
        in [0xFF, m, l div 256, l mod 256] @ pay end
      val bytes = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC4, dhtPayload)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0])
        @ [0xFF, 0x00, 0xFD, 0xFF, 0x00, 0xFE]
        @ [0xFF, 0xD9]
      ))
      val img = Jpeg.decode bytes
      val (p0, _, _, _) = Image.getRgba8 (img, 0, 0)
      val (p7, _, _, _) = Image.getRgba8 (img, 7, 7)
    in
      check ("15/16-bit slow-path Huffman decoded dimensions 8x8",
             Image.width img = 8 andalso Image.height img = 8);
      check ("15/16-bit slow-path Huffman decoded exact pixel 129",
             p0 = 0w129 andalso p7 = 0w129)
    end

  (* Parse every DHT marker in an encoded JPEG and verify:
     1. Every code length is in 1..16.
     2. Kraft sum < 1 (and specifically NO symbol receives the all-1s codeword!). *)
  fun verifyNoAllOnesInDht (bs : Word8Vector.vector) : bool * int =
    let
      val n = Word8Vector.length bs
      val ok = ref true
      val tableCount = ref 0

      fun checkDhtSegment (startOff, endOff) =
        let
          fun loop off =
            if off >= endOff then ()
            else
              let
                val () = tableCount := !tableCount + 1
                val bits = List.tabulate (16, fn i => u8 (bs, off + 1 + i))
                val total = List.foldl op+ 0 bits
                fun walkLens (_, [], _) = ()
                  | walkLens (len, cnt :: rest, code) =
                      let
                        val allOnes = Word.toInt (Word.<< (0w1, Word.fromInt len) - 0w1)
                        fun step (j, c) =
                          if j >= cnt then c
                          else (
                            if c >= allOnes then ok := false else ();
                            step (j + 1, c + 1)
                          )
                        val nextCode = step (0, code)
                      in
                        walkLens (len + 1, rest, nextCode * 2)
                      end
                val () = walkLens (1, bits, 0)
              in
                loop (off + 17 + total)
              end
        in
          loop startOff
        end

      fun scan i =
        if i + 1 >= n then ()
        else if u8 (bs, i) = 0xFF then
          let val m = u8 (bs, i + 1)
          in
            if m = 0xD8 then scan (i + 2)
            else if m = 0xD9 then ()
            else if m = 0x00 orelse m = 0xFF orelse (m >= 0xD0 andalso m <= 0xD7) then scan (i + 2)
            else if i + 3 < n then
              let
                val segLen = u8 (bs, i + 2) * 256 + u8 (bs, i + 3)
                val segEnd = i + 2 + segLen
              in
                if m = 0xC4 then checkDhtSegment (i + 4, segEnd) else ();
                if m = 0xDA then
                  (* Skip entropy bytes until next non-stuffed non-RST marker *)
                  let
                    fun skipScan p =
                      if p + 1 >= n then ()
                      else if u8 (bs, p) = 0xFF then
                        let val b2 = u8 (bs, p + 1)
                        in
                          if b2 = 0x00 orelse (b2 >= 0xD0 andalso b2 <= 0xD7) then skipScan (p + 2)
                          else if b2 = 0xFF then skipScan (p + 1)
                          else scan p
                        end
                      else skipScan (p + 1)
                  in skipScan segEnd end
                else scan segEnd
              end
            else ()
          end
        else scan (i + 1)
      val () = scan 0
    in
      (!ok, !tableCount)
    end

  fun testOptimalHuffmanAndAdjustBits () =
    let
      (* Flat single-color image (degenerate 1-symbol DC/AC tables) *)
      val flat = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn _ => (0.4, 0.6, 0.8, 1.0))

      (* Textured image with wide distribution of AC symbols *)
      val rich = Image.tabulate {
        width = 64, height = 64, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val rx = Real.fromInt x
          val ry = Real.fromInt y
          val r = 0.5 + 0.45 * Math.sin (rx * 0.23 + ry * 0.11)
          val g = 0.5 + 0.45 * Math.cos (rx * 0.17 - ry * 0.29)
          val b = Real.fromInt (((x * 13 + y * 29 + (x * y) mod 17) mod 256)) / 255.0
        in (r, g, b, 1.0) end)

      fun enc (img, opt, prog) =
        Jpeg.encodeWith {
          quality = 85, subsampling = Jpeg.Sub420, progressive = prog,
          optimizeHuffman = opt, restartInterval = 0, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } img

      val flatStd = enc (flat, false, false)
      val flatOpt = enc (flat, true, false)
      val richStd = enc (rich, false, false)
      val richOpt = enc (rich, true, false)
      val richProgOpt = enc (rich, true, true)

      val (ok1, cnt1) = verifyNoAllOnesInDht flatOpt
      val (ok2, cnt2) = verifyNoAllOnesInDht richOpt
      val (ok3, cnt3) = verifyNoAllOnesInDht richProgOpt
    in
      check ("optimal Huffman on flat image decodes identically to standard",
             Image.toCompactBytes (Jpeg.decode flatStd) = Image.toCompactBytes (Jpeg.decode flatOpt));
      check ("optimal Huffman on flat image is smaller than standard",
             Word8Vector.length flatOpt < Word8Vector.length flatStd);
      check ("optimal Huffman on textured image decodes identically to standard",
             Image.toCompactBytes (Jpeg.decode richStd) = Image.toCompactBytes (Jpeg.decode richOpt));
      check ("optimal Huffman on textured image <= standard size",
             Word8Vector.length richOpt <= Word8Vector.length richStd);
      check ("optimal Huffman DHT tables never assign all-ones codeword (flat, " ^ Int.toString cnt1 ^ " tables)",
             ok1 andalso cnt1 = 4);
      check ("optimal Huffman DHT tables never assign all-ones codeword (rich, " ^ Int.toString cnt2 ^ " tables)",
             ok2 andalso cnt2 = 4);
      check ("optimal progressive Huffman DHT tables never assign all-ones codeword (" ^ Int.toString cnt3 ^ " tables)",
             ok3 andalso cnt3 >= 8);
      check ("progressive optimal matches baseline bit-for-bit",
             Image.toCompactBytes (Jpeg.decode richOpt) = Image.toCompactBytes (Jpeg.decode richProgOpt))
    end

  val tests =
    Test.describe "jpeg/huffman"
      [Test.it "long-16-bit-huffman-codes" testLong16BitHuffmanCodes,
       Test.it "optimal-huffman-and-no-all-ones" testOptimalHuffmanAndAdjustBits]
end

structure JpegHuffmanMain =
  Main (struct val name = "jpeg/huffman" val tests = JpegHuffmanTests.tests end)
val () = JpegHuffmanMain.main ()
