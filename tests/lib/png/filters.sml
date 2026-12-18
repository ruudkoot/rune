(* libraries: test/unit unicode checksum compress color icc exif image *)
(* PNG M5-M6 scanline filter tests: all 5 filter types across bpp 1..8,
   signed Paeth tie-breaking vectors, adaptive min-SAD filter selection,
   indexed FilterNone behavior, and invalid filter rejection. *)
structure PngFiltersTests =
struct
  val check = Expect.that

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  fun be32w w =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun be32 n = be32w (Word32.fromInt n)

  fun mkChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val tagB = Byte.stringToBytes tag
      val crc = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, tagB), payload))
    in
      Word8Vector.concat [be32 (Word8Vector.length payload), tagB, payload, be32w crc]
    end

  fun mkIhdr (w, h, bd, ct) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, 0w0]
    ])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  fun mkRawPng (w, h, bd, ct, rawScanlines) =
    Word8Vector.concat [
      pngSig,
      mkIhdr (w, h, bd, ct),
      mkChunk ("IDAT", Zlib.compress Deflate.Default rawScanlines),
      mkIend ()
    ]

  (* Extract the first IDAT ZLIB payload and inflate it so we can inspect chosen filter bytes *)
  fun inflateIdatOf (pngBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length pngBytes
      fun u32 off =
        Word8.toInt (Word8Vector.sub (pngBytes, off)) * 16777216
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 1)) * 65536
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 2)) * 256
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 3))
      fun loop (off, acc) =
        if off + 12 > n then Word8Vector.concat (List.rev acc)
        else
          let
            val len = u32 off
            val tag = Byte.unpackStringVec (Word8VectorSlice.slice (pngBytes, off + 4, SOME 4))
            val acc' =
              if tag = "IDAT" then
                Word8VectorSlice.vector (Word8VectorSlice.slice (pngBytes, off + 8, SOME len)) :: acc
              else acc
          in
            loop (off + 12 + len, acc')
          end
    in
      Zlib.decompress (loop (8, []))
    end

  fun testAllFiveFiltersAllBpp () =
    let
      val strategies = [
        ("None", Png.FilterNone, 0w0),
        ("Sub", Png.FilterSub, 0w1),
        ("Up", Png.FilterUp, 0w2),
        ("Average", Png.FilterAverage, 0w3),
        ("Paeth", Png.FilterPaeth, 0w4)
      ]
      val layouts = [
        ("Gray8(bpp=1)", Image.Gray8, Image.SGray, Image.Opaque),
        ("Gray16(bpp=2)", Image.Gray16, Image.SGray, Image.Opaque),
        ("GrayAlpha8(bpp=2)", Image.GrayAlpha8, Image.SGray, Image.Unassociated),
        ("Rgb8(bpp=3)", Image.Rgb8, Image.SRgb, Image.Opaque),
        ("Rgba8(bpp=4)", Image.Rgba8, Image.SRgb, Image.Unassociated),
        ("GrayAlpha16(bpp=4)", Image.GrayAlpha16, Image.SGray, Image.Unassociated),
        ("Rgb16(bpp=6)", Image.Rgb16, Image.SRgb, Image.Opaque),
        ("Rgba16(bpp=8)", Image.Rgba16, Image.SRgb, Image.Unassociated)
      ]
      val w = 9
      val h = 7
    in
      List.app (fn (lname, lay, cs, am) =>
        let
          val bpp = Image.bytesPerPixel lay
          val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
            Word8.fromInt ((i * 53 + (i div 7) * 19 + 131) mod 256))
          val img = Image.fromBytes {
            width = w, height = h, layout = lay,
            colorSpace = cs, alpha = am, bytes = bytes
          }
        in
          List.app (fn (sname, strat, expectedByte) =>
            let
              val opts : Png.encode_options = {
                compression = Deflate.Fast,
                filter = strat,
                interlace = false,
                metadata = Png.defaultMetadata
              }
              val encoded = Png.encodeWith opts img
              val raw = inflateIdatOf encoded
              val rowStride = 1 + w * bpp
              val allMatchFilterByte =
                List.all (fn y => Word8Vector.sub (raw, y * rowStride) = expectedByte)
                         [0, 1, 2, 3, 4, 5, 6]
              val decoded = Png.decode encoded
            in
              check (lname ^ " " ^ sname ^ " filter byte", allMatchFilterByte);
              check (lname ^ " " ^ sname ^ " bit-exact",
                     Image.toCompactBytes decoded = bytes)
            end) strategies
        end) layouts
    end

  (* Exact PNG-3 section 9.4 signed Paeth predictor edge-tie verification:
     Test cases where unsigned/naive implementations fail:
       - a=255, b=255, c=0 => p=510, pa=255, pb=255, pc=510 => tie pa=pb -> must pick a=255
       - a=0, b=0, c=255   => p=~255, pa=255, pb=255, pc=510 => must pick a=0
       - a=100, b=200, c=150 => p=150, pa=50, pb=50, pc=0 => must pick c=150
       - a=10, b=20, c=10 => p=20, pa=10, pb=0, pc=10 => must pick b=20
       - a=20, b=10, c=10 => p=20, pa=0, pb=10, pc=10 => must pick a=20
       - a=50, b=100, c=200 => p=~50, pa=100, pb=150, pc=250 => must pick a=50 *)
  fun testPaethExactEdgeTies () =
    let
      (* 2-row 7-pixel Gray8 image:
         row 0 (None):  [0, 255, 255, 0, 150, 200, 10, 20, 10, 10, 200, 100] -> craft pairs *)
      (* Case 1: c=0, b=255 on row 0; row 1 has a=255, filtered x=5 => recon = (5 + 255) mod 256 = 4 *)
      val r0 = [0w0, 0w0, 0w255, 0w255, 0w0, 0w150, 0w200, 0w10, 0w20, 0w200, 0w100]
      (* Let's explicitly verify each (c, b, a) triple on a 2x2 image for total clarity! *)
      fun checkPaethCase (name, c, b, a, filtByte, expectedRecon) =
        let
          (* Row 0 (Filter None): pixel 0 = c, pixel 1 = b
             Row 1 (Filter Paeth): pixel 0 has left=0, up=c, upLeft=0 => pred=c,
             so filt0 = (a - c) mod 256 produces recon(0,1) = a!
             Then pixel 1 has left=a, up=b, upLeft=c, so filtByte produces expectedRecon! *)
          val filt0 = Word8.fromInt ((a - c) mod 256)
          val raw = Word8Vector.fromList [
            0w0, Word8.fromInt c, Word8.fromInt b,
            0w4, filt0, Word8.fromInt filtByte
          ]
          val img = Png.decode (mkRawPng (2, 2, 8, 0, raw))
          val got = Word8.toInt (#1 (Image.getRgba8 (img, 1, 1)))
        in
          check ("Paeth " ^ name ^ " (got " ^ Int.toString got ^ ", exp " ^ Int.toString expectedRecon ^ ")",
                 got = expectedRecon)
        end
    in
      checkPaethCase ("overflow a=255 b=255 c=0", 0, 255, 255, 5, 4);
      checkPaethCase ("underflow a=0 b=0 c=255", 255, 0, 0, 7, 7);
      checkPaethCase ("pick c a=100 b=200 c=150", 150, 200, 100, 3, 153);
      checkPaethCase ("pick b a=10 b=20 c=10", 10, 20, 10, 1, 21);
      checkPaethCase ("pick a a=20 b=10 c=10", 10, 10, 20, 1, 21);
      checkPaethCase ("negative p a=50 b=100 c=200", 200, 100, 50, 2, 52);
      checkPaethCase ("tie pb=pc a=10 b=30 c=50", 50, 30, 10, 0, 10);
      checkPaethCase ("tie a=b=c=128", 128, 128, 128, 10, 138)
    end

  fun testAdaptiveSelectionAndIndexedNone () =
    let
      (* Vertical constant image: row 0 = [10, 20, ..., 160], rows 1..7 identical to row 0.
         Adaptive must pick Filter Up (2) on rows 1..7 (SAD = 0)! *)
      val w = 16
      val h = 8
      val vertImg = Image.fromBytes {
        width = w, height = h, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (w * h, fn i => Word8.fromInt (((i mod w) * 15 + 10) mod 256))
      }
      val rawVert = inflateIdatOf (Png.encode vertImg)
      val upChosen =
        List.all (fn y => Word8Vector.sub (rawVert, y * (w + 1)) = 0w2) [1, 2, 3, 4, 5, 6, 7]
      val () = check ("adaptive chooses Up on vertical-constant rows", upChosen)

      (* Horizontal constant row (different values each row): row y filled with (y*37+50) mod 256.
         Adaptive should pick Sub (1) on row 0 (and rows with large jump from prev) *)
      val horizImg = Image.fromBytes {
        width = w, height = h, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (w * h, fn i => Word8.fromInt (((i div w) * 73 + 50) mod 256))
      }
      val rawHoriz = inflateIdatOf (Png.encode horizImg)
      val subRow0 = Word8Vector.sub (rawHoriz, 0) = 0w1
      val () = check ("adaptive chooses Sub on constant-value row 0", subRow0)
      val () = check ("adaptive vertical round-trip exact",
                      Image.toCompactBytes (Png.decode (Png.encode vertImg)) = Image.toCompactBytes vertImg)
      val () = check ("adaptive horizontal round-trip exact",
                      Image.toCompactBytes (Png.decode (Png.encode horizImg)) = Image.toCompactBytes horizImg)

      (* Indexed8 with Adaptive must emit FilterNone (0) matching libpng *)
      val pal = Word8Vector.fromList [0w0,0w0,0w0,0w255, 0w255,0w0,0w0,0w255, 0w0,0w255,0w0,0w255, 0w0,0w0,0w255,0w255]
      val idxImg = Image.fromBytes {
        width = 8, height = 4, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (32, fn i => Word8.fromInt ((i mod 4)))
      }
      val rawIdx = inflateIdatOf (Png.encode idxImg)
      val idxAllNone =
        List.all (fn y => Word8Vector.sub (rawIdx, y * 9) = 0w0) [0, 1, 2, 3]
      val () = check ("adaptive emits FilterNone for Indexed8", idxAllNone)
    in
      ()
    end

  fun testInvalidFilterRejected () =
    let
      fun checkBad ft =
        let
          val badPng = mkRawPng (2, 1, 8, 0, Word8Vector.fromList [Word8.fromInt ft, 0w10, 0w20])
          val got =
            (ignore (Png.decode badPng); NONE)
            handle Png.PngError {code, ...} => SOME code
        in
          check ("filter type " ^ Int.toString ft ^ " rejected", got = SOME Png.InvalidFilter)
        end
    in
      List.app checkBad [5, 6, 7, 128, 255]
    end

  fun testPredictorPngRowHelpers () =
    let
      val rowBytes = 12
      val bpp = 3
      val prev = Word8Array.tabulate (rowBytes, fn i => Word8.fromInt ((i * 19 + 3) mod 256))
      val cur = Word8Array.tabulate (rowBytes, fn i => Word8.fromInt ((i * 37 + 11) mod 256))
      val out = Word8Array.array (rowBytes + 1, 0w0)
      val dst = Word8Array.array (rowBytes, 0w0)
      val tr = Word8Array.array (rowBytes, 0w0)
      val bs = Word8Array.array (rowBytes, 0w0)
      val kinds = [
        Predictor.PngNone, Predictor.PngSub, Predictor.PngUp,
        Predictor.PngAverage, Predictor.PngPaeth, Predictor.PngOptimum
      ]
      val allOk =
        List.all (fn hasP =>
          List.all (fn k =>
            let
              val () = Predictor.filterPngRow {
                kind = k, cur = cur, prev = prev, hasPrev = hasP,
                out = out, outOff = 0, rowBytes = rowBytes, bpp = bpp, trial = tr, best = bs
              }
              val () = Predictor.unfilterPngRow {
                src = Word8Array.vector out, srcOff = 0, prev = prev, hasPrev = hasP,
                dst = dst, rowBytes = rowBytes, bpp = bpp
              }
            in
              Word8Array.vector dst = Word8Array.vector cur
            end) kinds) [false, true]
      val badTag = Word8Vector.tabulate (rowBytes + 1, fn i => if i = 0 then 0w9 else 0w0)
      val rejectsBad =
        (Predictor.unfilterPngRow {
          src = badTag, srcOff = 0, prev = prev, hasPrev = true,
          dst = dst, rowBytes = rowBytes, bpp = bpp
        }; false)
        handle Deflate.CompressError _ => true
    in
      check ("Predictor.filterPngRow / unfilterPngRow exact across PngNone..PngOptimum", allOk);
      check ("Predictor.unfilterPngRow rejects invalid filter tag", rejectsBad)
    end

  val tests =
    Test.describe "png/filters"
      [Test.it "all-5-filters-all-bpp" testAllFiveFiltersAllBpp,
       Test.it "signed-paeth-edge-ties" testPaethExactEdgeTies,
       Test.it "adaptive-min-sad-and-indexed-none" testAdaptiveSelectionAndIndexedNone,
       Test.it "invalid-filter-types-rejected" testInvalidFilterRejected,
       Test.it "predictor-png-row-helpers" testPredictorPngRowHelpers]
end

structure PngFiltersTestsMain =
  Main (struct val name = "png/filters" val tests = PngFiltersTests.tests end)
val () = PngFiltersTestsMain.main ()
