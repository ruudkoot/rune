(* libraries: test/unit test/property random *)
(* Predictor: TIFF Horizontal (2) across 1/2/4/8/16/32-bit samples, TIFF
   Floating-Point (3, Adobe Tech Note 3) across 16/32/64-bit incl. LibTIFF
   4.5.1 reference vector, PNG filters (10..15) incl. Paeth & Optimum SAD,
   error checks, QuickCheck round-trip laws, and LibTIFF differential checks. *)
structure CompressPredictorTests =
struct
  val check = Expect.that

  fun expectCode (label, expectedCode, f) =
    Expect.raises (label, fn Deflate.CompressError {code, ...} => code = expectedCode | _ => false, f)

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex char: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1))))
    end

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261211, tests = testsN, maxSize = 64,
        maxDiscards = 100, maxShrinks = 40, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun testPdfCodesAndNone () =
    let
      val pairs = [
        (1, Predictor.PredNone),
        (2, Predictor.TiffHorizontal),
        (3, Predictor.TiffFloat),
        (10, Predictor.PngNone),
        (11, Predictor.PngSub),
        (12, Predictor.PngUp),
        (13, Predictor.PngAverage),
        (14, Predictor.PngPaeth),
        (15, Predictor.PngOptimum)
      ]
      val sample = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40, 0w50, 0w60]
      val pNone : Predictor.params = {kind = Predictor.PredNone, columns = 2, colors = 3, bitsPerComponent = 8}
    in
      List.app (fn (code, k) =>
        (check ("fromPdfCode " ^ Int.toString code, Predictor.fromPdfCode code = SOME k);
         check ("toPdfCode " ^ Int.toString code, Predictor.toPdfCode k = code))) pairs;
      List.app (fn bad =>
        check ("unknown code " ^ Int.toString bad ^ " is NONE", Predictor.fromPdfCode bad = NONE))
        [~1, 0, 4, 5, 9, 16, 99];
      check ("PredNone apply identity", Predictor.apply pNone sample = sample);
      check ("PredNone unapply identity", Predictor.unapply pNone sample = sample)
    end

  fun testTiffHorizontalAllDepths () =
    let
      (* 8-bit RGB, 3 columns x 2 rows, testing wrap-around mod 256 *)
      val p8 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 3, colors = 3, bitsPerComponent = 8}
      val raw8 = Word8Vector.fromList [
        0w10, 0w20, 0w30,  0w15, 0w10, 0w30,  0w5, 0w250, 0w35,
        0w0,  0w255, 0w128, 0w255, 0w0, 0w127, 0w1, 0w2, 0w3
      ]
      val exp8 = Word8Vector.fromList [
        0w10, 0w20, 0w30,  0w5, 0w246, 0w0,   0w246, 0w240, 0w5,
        0w0,  0w255, 0w128, 0w255, 0w1, 0w255, 0w2, 0w2, 0w132
      ]
      (* 16-bit big-endian 2-channel, 3 columns x 1 row with underflow wrap mod 65536 *)
      val p16 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 3, colors = 2, bitsPerComponent = 16}
      (* Samples: [0x0100, 0x0002], [0x0105, 0x0001], [0x0005, 0xFFFF]
         Diffs:   [0x0100, 0x0002], [0x0005, 0xFFFF], [0xFF00, 0xFFFE] *)
      val raw16 = fromHex "01000002010500010005ffff"
      val exp16 = fromHex "010000020005ffffff00fffe"
      (* 32-bit big-endian 1-channel, 3 columns x 1 row with wrap mod 2^32 *)
      val p32 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 3, colors = 1, bitsPerComponent = 32}
      (* Samples: 0x00000005, 0x00000002, 0xFFFFFFFF -> Diffs: 0x00000005, 0xFFFFFFFD, 0xFFFFFFFD *)
      val raw32 = fromHex "0000000500000002ffffffff"
      val exp32 = fromHex "00000005fffffffdfffffffd"
      (* 4-bit big-endian 1-channel, 3 columns (odd -> 2 bytes, trailing nibble 0):
         samples [5, 8, 3] -> bytes 58 30; diffs [5, 3, 11] -> bytes 53 b0 *)
      val p4 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 3, colors = 1, bitsPerComponent = 4}
      val raw4 = fromHex "5830"
      val exp4 = fromHex "53b0"
      (* 2-bit big-endian 2-channel, 3 columns (6 samples -> 2 bytes, trailing 4 bits 0):
         samples [1, 2,  3, 1,  0, 3] -> bytes 01_10_11_01 (0x6D), 00_11_0000 (0x30)
         diffs:  [1, 2,  2, 3,  1, 2] -> bytes 01_10_10_11 (0x6B), 01_10_0000 (0x60) *)
      val p2 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 3, colors = 2, bitsPerComponent = 2}
      val raw2 = fromHex "6d30"
      val exp2 = fromHex "6b60"
      (* 1-bit 1-channel, 5 columns (1 byte, trailing 3 bits 0):
         bits [1, 1, 0, 1, 0] -> 0xD0; XOR diffs [1, 0, 1, 1, 1] -> 0xB8 *)
      val p1 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 5, colors = 1, bitsPerComponent = 1}
      val raw1 = fromHex "d0"
      val exp1 = fromHex "b8"
    in
      check ("TiffHorizontal 8-bit apply", Predictor.apply p8 raw8 = exp8);
      check ("TiffHorizontal 8-bit unapply", Predictor.unapply p8 exp8 = raw8);
      check ("TiffHorizontal 16-bit apply", Predictor.apply p16 raw16 = exp16);
      check ("TiffHorizontal 16-bit unapply", Predictor.unapply p16 exp16 = raw16);
      check ("TiffHorizontal 32-bit apply", Predictor.apply p32 raw32 = exp32);
      check ("TiffHorizontal 32-bit unapply", Predictor.unapply p32 exp32 = raw32);
      check ("TiffHorizontal 4-bit apply", Predictor.apply p4 raw4 = exp4);
      check ("TiffHorizontal 4-bit unapply", Predictor.unapply p4 exp4 = raw4);
      check ("TiffHorizontal 2-bit apply", Predictor.apply p2 raw2 = exp2);
      check ("TiffHorizontal 2-bit unapply", Predictor.unapply p2 exp2 = raw2);
      check ("TiffHorizontal 1-bit apply", Predictor.apply p1 raw1 = exp1);
      check ("TiffHorizontal 1-bit unapply", Predictor.unapply p1 exp1 = raw1)
    end

  fun testTiffFloat () =
    let
      (* Exact LibTIFF 4.5.1 Predictor=3 vector:
         columns=2, colors=3, bitsPerComponent=32, big-endian float32 [1.0, 2.0, 3.0, 4.0, 8.0, 16.0] *)
      val p32 : Predictor.params = {kind = Predictor.TiffFloat, columns = 2, colors = 3, bitsPerComponent = 32}
      val raw32 = fromHex "3f8000004000000040400000408000004100000041800000"
      val libtiffVec = fromHex "3f404001010140bfff000040800080000000000000000000"

      (* 16-bit float (IEEE 754 binary16), 3 columns x 2 colors x 2 rows *)
      val p16 : Predictor.params = {kind = Predictor.TiffFloat, columns = 3, colors = 2, bitsPerComponent = 16}
      val raw16 = fromHex "3c00400042004400450046003c003e004000410042004300"

      (* 64-bit float (IEEE 754 binary64), 2 columns x 2 colors x 2 rows *)
      val p64 : Predictor.params = {kind = Predictor.TiffFloat, columns = 2, colors = 2, bitsPerComponent = 64}
      val raw64 = Word8Vector.tabulate (64, fn i => Word8.fromInt ((i * 37 + 11) mod 256))
    in
      check ("TiffFloat 32-bit exact LibTIFF Predictor=3 vector apply",
        Predictor.apply p32 raw32 = libtiffVec);
      check ("TiffFloat 32-bit exact LibTIFF Predictor=3 vector unapply",
        Predictor.unapply p32 libtiffVec = raw32);
      check ("TiffFloat 16-bit round-trip",
        Predictor.unapply p16 (Predictor.apply p16 raw16) = raw16);
      check ("TiffFloat 64-bit round-trip",
        Predictor.unapply p64 (Predictor.apply p64 raw64) = raw64)
    end

  fun testPngPredictors () =
    let
      (* 4 columns x 1 color x 8-bit, 3 rows *)
      val raw = Word8Vector.fromList [
        0w10, 0w20, 0w30, 0w40,
        0w10, 0w20, 0w30, 0w40,
        0w15, 0w25, 0w35, 0w45
      ]
      fun mkP k : Predictor.params = {kind = k, columns = 4, colors = 1, bitsPerComponent = 8}
      val fNone = Predictor.apply (mkP Predictor.PngNone) raw
      val fSub = Predictor.apply (mkP Predictor.PngSub) raw
      val fUp = Predictor.apply (mkP Predictor.PngUp) raw
      val fAvg = Predictor.apply (mkP Predictor.PngAverage) raw
      val fPaeth = Predictor.apply (mkP Predictor.PngPaeth) raw
      val fOpt = Predictor.apply (mkP Predictor.PngOptimum) raw

      (* Expected exact bytes for Sub, Up, Average, Paeth on raw *)
      val expSub = Word8Vector.fromList [
        0w1, 0w10, 0w10, 0w10, 0w10,
        0w1, 0w10, 0w10, 0w10, 0w10,
        0w1, 0w15, 0w10, 0w10, 0w10
      ]
      val expUp = Word8Vector.fromList [
        0w2, 0w10, 0w20, 0w30, 0w40,
        0w2, 0w0,  0w0,  0w0,  0w0,
        0w2, 0w5,  0w5,  0w5,  0w5
      ]
      (* Row 0 Avg: a=[0,10,20,30], b=[0,0,0,0] -> pred=[0,5,10,15] -> [10,15,20,25]
         Row 1 Avg: a=[0,10,20,30], b=[10,20,30,40] -> pred=[5,15,25,35] -> [5,5,5,5]
         Row 2 Avg: a=[0,15,25,35], b=[10,20,30,40] -> pred=[5,17,27,37] -> [10,8,8,8] *)
      val expAvg = Word8Vector.fromList [
        0w3, 0w10, 0w15, 0w20, 0w25,
        0w3, 0w5,  0w5,  0w5,  0w5,
        0w3, 0w10, 0w8,  0w8,  0w8
      ]
      (* Row 0 Paeth: [10,10,10,10] (since b=c=0, pa=0 <= pb,pc -> pred=a)
         Row 1 Paeth: x=0 a=0,b=10,c=0 -> p=10 -> b=10 -> 0; x=1 a=10,b=20,c=10 -> p=20 -> b=20 -> 0; ... -> [0,0,0,0]
         Row 2 Paeth: x=0 a=0,b=10,c=0 -> b=10 -> 5; x=1 a=15,b=20,c=10 -> p=25, pa=10,pb=5,pc=15 -> b=20 -> 5; ... -> [5,5,5,5] *)
      val expPaeth = Word8Vector.fromList [
        0w4, 0w10, 0w10, 0w10, 0w10,
        0w4, 0w0,  0w0,  0w0,  0w0,
        0w4, 0w5,  0w5,  0w5,  0w5
      ]
      (* Mixed-tag stream (like PDF XRef): row 0 Sub, row 1 Up, row 2 Paeth *)
      val mixed = Word8Vector.fromList [
        0w1, 0w10, 0w10, 0w10, 0w10,
        0w2, 0w0,  0w0,  0w0,  0w0,
        0w4, 0w5,  0w5,  0w5,  0w5
      ]
      (* Optimum must pick Up (tag 2) on row 1 (SAD=0, ties with Paeth tag 4 -> lower tag wins!) *)
      val optTagRow0 = Word8.toInt (Word8Vector.sub (fOpt, 0))
      val optTagRow1 = Word8.toInt (Word8Vector.sub (fOpt, 5))
      val optTagRow2 = Word8.toInt (Word8Vector.sub (fOpt, 10))
      (* Multi-byte bpp (3 colors x 16-bit = 6 bpp) and sub-byte (1-bit, bpp=1) *)
      val pRgb16 : Predictor.params = {kind = Predictor.PngOptimum, columns = 5, colors = 3, bitsPerComponent = 16}
      val rawRgb16 = Word8Vector.tabulate (5 * 6 * 4, fn i => Word8.fromInt ((i * 29 + 7) mod 256))
      val p1Bit : Predictor.params = {kind = Predictor.PngPaeth, columns = 13, colors = 1, bitsPerComponent = 1}
      val raw1Bit = Word8Vector.fromList [0wxA5, 0wx80, 0wx5A, 0wx40, 0wxFF, 0wxC0]
    in
      check ("PngNone length = rows*(1+rawRowBytes)", Word8Vector.length fNone = 15);
      check ("PngSub exact bytes", fSub = expSub);
      check ("PngUp exact bytes", fUp = expUp);
      check ("PngAverage exact bytes", fAvg = expAvg);
      check ("PngPaeth exact bytes", fPaeth = expPaeth);
      check ("PngOptimum picks tag 1 on row 0 (SAD 40 < None 100)", optTagRow0 = 1);
      check ("PngOptimum picks tag 2 on row 1 (SAD 0)", optTagRow1 = 2);
      check ("PngOptimum picks tag 2 on row 2 (SAD 20)", optTagRow2 = 2);
      List.app (fn (nm, f) =>
        check (nm ^ " unapply round-trip", Predictor.unapply (mkP Predictor.PngOptimum) f = raw))
        [("PngNone", fNone), ("PngSub", fSub), ("PngUp", fUp),
         ("PngAverage", fAvg), ("PngPaeth", fPaeth), ("PngOptimum", fOpt)];
      (* Any PNG kind 10..15 decodes mixed-tag streams identically per ISO 32000-2 *)
      List.app (fn k =>
        check ("mixed-tag unapply via any PNG kind", Predictor.unapply (mkP k) mixed = raw))
        [Predictor.PngNone, Predictor.PngSub, Predictor.PngUp,
         Predictor.PngAverage, Predictor.PngPaeth, Predictor.PngOptimum];
      check ("PNG 16-bit RGB Optimum round-trip",
        Predictor.unapply pRgb16 (Predictor.apply pRgb16 rawRgb16) = rawRgb16);
      check ("PNG 1-bit Paeth round-trip",
        Predictor.unapply p1Bit (Predictor.apply p1Bit raw1Bit) = raw1Bit);
      (* Direct filterPngRow/unfilterPngRow with bpp=0 safely clamped to 1 (no Subscript) *)
      let
        val cur = Word8Array.tabulate (8, fn i => Word8.fromInt (i * 23 + 5))
        val prev = Word8Array.tabulate (8, fn i => Word8.fromInt (i * 11 + 3))
        val out = Word8Array.array (9, 0w0)
        val dst = Word8Array.array (8, 0w0)
        val tr = Word8Array.array (8, 0w0)
        val bs = Word8Array.array (8, 0w0)
        val allBpp0Ok =
          List.all (fn k =>
            (Predictor.filterPngRow {
               kind = k, cur = cur, prev = prev, hasPrev = true,
               out = out, outOff = 0, rowBytes = 8, bpp = 0, trial = tr, best = bs
             };
             Predictor.unfilterPngRow {
               src = Word8Array.vector out, srcOff = 0, prev = prev, hasPrev = true,
               dst = dst, rowBytes = 8, bpp = 0
             };
             Word8Array.vector dst = Word8Array.vector cur))
            [Predictor.PngNone, Predictor.PngSub, Predictor.PngUp,
             Predictor.PngAverage, Predictor.PngPaeth, Predictor.PngOptimum]
      in
        check ("filterPngRow/unfilterPngRow clamp bpp <= 0 safely across all PNG kinds", allBpp0Ok)
      end
    end

  fun testErrors () =
    let
      val v = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5]
    in
      expectCode ("columns = 0", "PREDICTOR-PARAM",
        fn () => Predictor.apply {kind = Predictor.TiffHorizontal, columns = 0, colors = 1, bitsPerComponent = 8} v);
      expectCode ("colors = 0", "PREDICTOR-PARAM",
        fn () => Predictor.apply {kind = Predictor.TiffHorizontal, columns = 2, colors = 0, bitsPerComponent = 8} v);
      expectCode ("TiffHorizontal bad bpc 64", "PREDICTOR-PARAM",
        fn () => Predictor.apply {kind = Predictor.TiffHorizontal, columns = 2, colors = 1, bitsPerComponent = 64} v);
      expectCode ("TiffFloat bad bpc 8", "PREDICTOR-PARAM",
        fn () => Predictor.apply {kind = Predictor.TiffFloat, columns = 2, colors = 1, bitsPerComponent = 8} v);
      expectCode ("PNG bad bpc 12", "PREDICTOR-PARAM",
        fn () => Predictor.apply {kind = Predictor.PngSub, columns = 2, colors = 1, bitsPerComponent = 12} v);
      expectCode ("TiffHorizontal bad row length", "PREDICTOR-SIZE",
        fn () => Predictor.apply {kind = Predictor.TiffHorizontal, columns = 3, colors = 1, bitsPerComponent = 8} v);
      expectCode ("TiffFloat bad row length", "PREDICTOR-SIZE",
        fn () => Predictor.apply {kind = Predictor.TiffFloat, columns = 2, colors = 1, bitsPerComponent = 32} v);
      expectCode ("PNG apply bad row length", "PREDICTOR-SIZE",
        fn () => Predictor.apply {kind = Predictor.PngUp, columns = 3, colors = 1, bitsPerComponent = 8} v);
      expectCode ("PNG unapply bad row length", "PREDICTOR-SIZE",
        fn () => Predictor.unapply {kind = Predictor.PngUp, columns = 3, colors = 1, bitsPerComponent = 8} v);
      expectCode ("PNG unapply invalid filter tag 5", "PREDICTOR-FILTER",
        fn () => Predictor.unapply {kind = Predictor.PngOptimum, columns = 4, colors = 1, bitsPerComponent = 8}
          (Word8Vector.fromList [0w5, 0w1, 0w2, 0w3, 0w4]))
    end

  fun testProperties () =
    let
      (* Property 1: TiffHorizontal across all valid bpcs {1, 2, 4, 8, 16, 32} *)
      val genHoriz =
        Gen.bind (Gen.elements (Vector.fromList [1, 2, 4, 8, 16, 32])) (fn bpc =>
          Gen.bind (Gen.intRange (1, 16)) (fn cols =>
            Gen.bind (Gen.intRange (1, 4)) (fn colors =>
              Gen.bind (Gen.intRange (0, 6)) (fn rows =>
                let
                  val wc = cols * colors
                  val rowBytes = (wc * bpc + 7) div 8
                  val remBits = (wc * bpc) mod 8
                  val mask =
                    if remBits = 0 then 0wxFF
                    else Word8.fromInt (256 - (let fun p (0, a) = a | p (k, a) = p (k - 1, a * 2) in p (8 - remBits, 1) end))
                in
                  Gen.map (fn bs =>
                    let
                      val raw = Word8Vector.fromList bs
                      val clean =
                        if remBits = 0 then raw
                        else Word8Vector.tabulate (rows * rowBytes, fn i =>
                          if (i + 1) mod rowBytes = 0 then Word8.andb (Word8Vector.sub (raw, i), mask)
                          else Word8Vector.sub (raw, i))
                    in
                      ({kind = Predictor.TiffHorizontal, columns = cols, colors = colors, bitsPerComponent = bpc}, clean)
                    end)
                    (Gen.listOf (Gen.return (rows * rowBytes)) (Gen.map Word8.fromInt (Gen.intRange (0, 255))))
                end))))
      val arbHoriz : (Predictor.params * Word8Vector.vector) Arb.arb = {
        gen = genHoriz,
        show = fn (p, v) => "horiz(bpc=" ^ Int.toString (#bitsPerComponent p) ^ ",len=" ^ Int.toString (Word8Vector.length v) ^ ")",
        co = fn (p, v) => Co.string (Int.toString (#bitsPerComponent p) ^ ":" ^ Byte.bytesToString v),
        eq = NONE
      }

      (* Property 2: TiffFloat across {16, 32, 64} *)
      val genFloat =
        Gen.bind (Gen.elements (Vector.fromList [16, 32, 64])) (fn bpc =>
          Gen.bind (Gen.intRange (1, 10)) (fn cols =>
            Gen.bind (Gen.intRange (1, 4)) (fn colors =>
              Gen.bind (Gen.intRange (0, 5)) (fn rows =>
                let val rowBytes = cols * colors * (bpc div 8)
                in
                  Gen.map (fn bs =>
                    ({kind = Predictor.TiffFloat, columns = cols, colors = colors, bitsPerComponent = bpc},
                     Word8Vector.fromList bs))
                    (Gen.listOf (Gen.return (rows * rowBytes)) (Gen.map Word8.fromInt (Gen.intRange (0, 255))))
                end))))
      val arbFloat : (Predictor.params * Word8Vector.vector) Arb.arb = {
        gen = genFloat,
        show = fn (p, v) => "float(bpc=" ^ Int.toString (#bitsPerComponent p) ^ ",len=" ^ Int.toString (Word8Vector.length v) ^ ")",
        co = fn (p, v) => Co.string (Int.toString (#bitsPerComponent p) ^ ":" ^ Byte.bytesToString v),
        eq = NONE
      }

      (* Property 3: All PNG kinds 10..15 *)
      val genPng =
        Gen.bind (Gen.elements (Vector.fromList [Predictor.PngNone, Predictor.PngSub, Predictor.PngUp,
                                Predictor.PngAverage, Predictor.PngPaeth, Predictor.PngOptimum])) (fn k =>
          Gen.bind (Gen.elements (Vector.fromList [1, 2, 4, 8, 16])) (fn bpc =>
            Gen.bind (Gen.intRange (1, 16)) (fn cols =>
              Gen.bind (Gen.intRange (1, 4)) (fn colors =>
                Gen.bind (Gen.intRange (0, 6)) (fn rows =>
                  let val rowBytes = (cols * colors * bpc + 7) div 8
                  in
                    Gen.map (fn bs =>
                      ({kind = k, columns = cols, colors = colors, bitsPerComponent = bpc},
                       Word8Vector.fromList bs))
                      (Gen.listOf (Gen.return (rows * rowBytes)) (Gen.map Word8.fromInt (Gen.intRange (0, 255))))
                  end)))))
      val arbPng : (Predictor.params * Word8Vector.vector) Arb.arb = {
        gen = genPng,
        show = fn (p, v) => "png(code=" ^ Int.toString (Predictor.toPdfCode (#kind p)) ^ ",len=" ^ Int.toString (Word8Vector.length v) ^ ")",
        co = fn (p, v) => Co.string (Int.toString (Predictor.toPdfCode (#kind p)) ^ ":" ^ Byte.bytesToString v),
        eq = NONE
      }
    in
      runProp ("predictor-tiff-horizontal-roundtrip", 100,
        Prop.forAll arbHoriz (fn (p, v) =>
          Prop.holds (Predictor.unapply p (Predictor.apply p v) = v)));
      runProp ("predictor-tiff-float-roundtrip", 80,
        Prop.forAll arbFloat (fn (p, v) =>
          Prop.holds (Predictor.unapply p (Predictor.apply p v) = v)));
      runProp ("predictor-png-all-kinds-roundtrip", 100,
        Prop.forAll arbPng (fn (p, v) =>
          Prop.holds (Predictor.unapply p (Predictor.apply p v) = v)))
    end

  fun writeBytes (path, v) =
    let val outs = BinIO.openOut path
    in BinIO.output (outs, v); BinIO.closeOut outs end

  fun readBytes path =
    let val ins = BinIO.openIn path
        val v = BinIO.inputAll ins
    in BinIO.closeIn ins; v end

  fun writeText (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun testDifferentialLibTiff () =
    let
      val hasPy = OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])
    in
      if not hasPy then check ("python3 absent (skipped)", true)
      else
        let
          val dir = "/tmp/rune-predictor-libtiff"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          (* 1. Horizontal 8-bit RGB 7x4 *)
          val rgb8 = Word8Vector.tabulate (7 * 3 * 4, fn i => Word8.fromInt ((i * 53 + 17) mod 256))
          val pH8 : Predictor.params = {kind = Predictor.TiffHorizontal, columns = 7, colors = 3, bitsPerComponent = 8}
          val () = writeBytes (dir ^ "/rgb8.raw", rgb8)
          val () = writeBytes (dir ^ "/rgb8.rune.pred", Predictor.apply pH8 rgb8)

          (* 2. Float 32-bit RGB 5x3 (big-endian for Predictor, Python converts to native for LibTIFF) *)
          val pyScript =
            "import ctypes, os, struct, sys, zlib\n" ^
            "try:\n" ^
            "    lib = ctypes.CDLL('libtiff.so.6')\n" ^
            "except OSError:\n" ^
            "    print('SKIP')\n" ^
            "    sys.exit(0)\n" ^
            "d = sys.argv[1]\n" ^
            "lib.TIFFOpen.restype = ctypes.c_void_p\n" ^
            "lib.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n" ^
            "lib.TIFFClose.argtypes = [ctypes.c_void_p]\n" ^
            "lib.TIFFWriteScanline.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint16]\n" ^
            "lib.TIFFReadRawStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n" ^
            "lib.TIFFReadRawStrip.restype = ctypes.c_ssize_t\n" ^
            "def run_tiff(name, cols, rows, bps, spp, sfmt, pred, row_list):\n" ^
            "    tif = os.path.join(d, name + '.tif').encode()\n" ^
            "    t = lib.TIFFOpen(tif, b'w')\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(256), ctypes.c_uint32(cols))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(257), ctypes.c_uint32(rows))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(258), ctypes.c_uint16(bps))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(277), ctypes.c_uint16(spp))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(262), ctypes.c_uint16(2 if spp == 3 else 1))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(339), ctypes.c_uint16(sfmt))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(259), ctypes.c_uint16(8))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(317), ctypes.c_uint16(pred))\n" ^
            "    lib.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(278), ctypes.c_uint32(rows))\n" ^
            "    for r, rb in enumerate(row_list):\n" ^
            "        lib.TIFFWriteScanline(t, ctypes.create_string_buffer(rb, len(rb)), r, 0)\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    t = lib.TIFFOpen(tif, b'r')\n" ^
            "    out = ctypes.create_string_buffer(65536)\n" ^
            "    n = lib.TIFFReadRawStrip(t, 0, out, len(out))\n" ^
            "    lib.TIFFClose(t)\n" ^
            "    return zlib.decompress(out.raw[:n])\n" ^
            "# 1. Horizontal 8-bit RGB 7x4\n" ^
            "rgb8 = open(os.path.join(d, 'rgb8.raw'), 'rb').read()\n" ^
            "lt_h8 = run_tiff('h8', 7, 4, 8, 3, 1, 2, [rgb8[r*21:(r+1)*21] for r in range(4)])\n" ^
            "rune_h8 = open(os.path.join(d, 'rgb8.rune.pred'), 'rb').read()\n" ^
            "assert lt_h8 == rune_h8, 'Horizontal 8-bit mismatch'\n" ^
            "# 2. Float 32-bit RGB 5x3\n" ^
            "f32_vals = [float(i) * 0.375 - 5.25 for i in range(5 * 3 * 3)]\n" ^
            "f32_be = struct.pack(f'>{len(f32_vals)}f', *f32_vals)\n" ^
            "f32_nat = struct.pack(f'={len(f32_vals)}f', *f32_vals)\n" ^
            "lt_f32 = run_tiff('f32', 5, 3, 32, 3, 3, 3, [f32_nat[r*60:(r+1)*60] for r in range(3)])\n" ^
            "open(os.path.join(d, 'f32.be'), 'wb').write(f32_be)\n" ^
            "open(os.path.join(d, 'f32.lt'), 'wb').write(lt_f32)\n" ^
            "# 3. Float 64-bit Gray 4x3\n" ^
            "f64_vals = [float(i) * 1.125 + 0.0625 for i in range(4 * 1 * 3)]\n" ^
            "f64_be = struct.pack(f'>{len(f64_vals)}d', *f64_vals)\n" ^
            "f64_nat = struct.pack(f'={len(f64_vals)}d', *f64_vals)\n" ^
            "lt_f64 = run_tiff('f64', 4, 3, 64, 1, 3, 3, [f64_nat[r*32:(r+1)*32] for r in range(3)])\n" ^
            "open(os.path.join(d, 'f64.be'), 'wb').write(f64_be)\n" ^
            "open(os.path.join(d, 'f64.lt'), 'wb').write(lt_f64)\n" ^
            "print('OK')\n"
          val () = writeText (dir ^ "/diff.py", pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ dir ^ "/diff.py " ^ dir ^ " > " ^ dir ^ "/out.txt 2>&1")
          val out = let val ins = TextIO.openIn (dir ^ "/out.txt") val s = TextIO.inputAll ins in TextIO.closeIn ins; s end
          val skipped = String.isPrefix "SKIP" out
          val ok =
            if skipped then true
            else if not (OS.Process.isSuccess st) then (print ("PREDICTOR LIBTIFF FAIL: " ^ out ^ "\n"); false)
            else
              let
                val pF32 : Predictor.params = {kind = Predictor.TiffFloat, columns = 5, colors = 3, bitsPerComponent = 32}
                val f32Be = readBytes (dir ^ "/f32.be")
                val f32Lt = readBytes (dir ^ "/f32.lt")
                val pF64 : Predictor.params = {kind = Predictor.TiffFloat, columns = 4, colors = 1, bitsPerComponent = 64}
                val f64Be = readBytes (dir ^ "/f64.be")
                val f64Lt = readBytes (dir ^ "/f64.lt")
              in
                Predictor.apply pF32 f32Be = f32Lt andalso
                Predictor.unapply pF32 f32Lt = f32Be andalso
                Predictor.apply pF64 f64Be = f64Lt andalso
                Predictor.unapply pF64 f64Lt = f64Be
              end
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("exact LibTIFF Predictor 2 (8-bit RGB) and Predictor 3 (32-bit RGB & 64-bit Gray) parity", ok)
        end
    end

  val tests =
    Test.describe "compress/predictor"
      [Test.it "pdf-codes-and-none" testPdfCodesAndNone,
       Test.it "tiff-horizontal-all-depths" testTiffHorizontalAllDepths,
       Test.it "tiff-float" testTiffFloat,
       Test.it "png-predictors" testPngPredictors,
       Test.it "errors" testErrors,
       Test.it "properties" testProperties,
       Test.it "differential-libtiff" testDifferentialLibTiff]
end

structure CompressPredictorMain =
  Main (struct val name = "compress/predictor" val tests = CompressPredictorTests.tests end)
val () = CompressPredictorMain.main ()
