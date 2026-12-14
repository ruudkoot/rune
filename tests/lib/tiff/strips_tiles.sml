(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* TIFF strips, tiles (including odd boundary padding & cropping), chunky vs.
   planar (PlanarConfiguration = 1 and 2) across 8-bit, 16-bit, and float32. *)
structure TiffStripsTilesTests =
struct
  val check = Expect.that

  fun makeImg (w, h, lay, cs, am, seed) =
    let
      val bpp = Image.bytesPerPixel lay
      val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
        Word8.fromInt ((i * 37 + seed * 17 + (i div 7) * 11) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = cs, alpha = am, bytes = bytes
      }
    end

  fun testMultiStripOddTail () =
    let
      val img = makeImg (19, 13, Image.Rgb8, Image.SRgb, Image.Opaque, 1)
      val img16 = makeImg (17, 11, Image.Rgba16, Image.SRgb, Image.Unassociated, 2)
      fun checkStrips (label, im, rps, bo, comp, pred) =
        let
          val opts : Tiff.encode_options = {
            byteOrder = bo, bigTiff = false,
            compression = comp, predictor = pred,
            storage = Tiff.Strips rps, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val encoded = Tiff.encodeWith opts im
          val hdr = Vector.sub (Tiff.inspectHeaders encoded, 0)
          val dec = Tiff.decode encoded
        in
          check (label ^ " not tiled", not (#tiled hdr));
          check (label ^ " exact pixels", Image.toCompactBytes dec = Image.toCompactBytes im)
        end
    in
      checkStrips ("rgb8-rps1", img, 1, Tiff.LittleEndian, Tiff.Uncompressed, Tiff.PredNone);
      checkStrips ("rgb8-rps5-lzw-p2", img, 5, Tiff.BigEndian, Tiff.Lzw, Tiff.PredHorizontal);
      checkStrips ("rgb8-rps100-clamped", img, 100, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredNone);
      checkStrips ("rgba16-rps4-deflate-p2-le", img16, 4, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredHorizontal);
      checkStrips ("rgba16-rps4-deflate-p2-be", img16, 4, Tiff.BigEndian, Tiff.Deflate, Tiff.PredHorizontal)
    end

  fun testTilesBoundaryPaddingAndCropping () =
    let
      val img8 = makeImg (23, 19, Image.Rgb8, Image.SRgb, Image.Opaque, 3)
      val img16 = makeImg (17, 13, Image.GrayAlpha16, Image.SGray, Image.Premultiplied, 4)
      val imgF32 = Image.tabulate {
        width = 19, height = 11, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 18.0, Real.fromInt y / 10.0, 0.375, 1.0))

      fun checkTiles (label, im, tw, th, bo, comp, pred) =
        let
          val opts : Tiff.encode_options = {
            byteOrder = bo, bigTiff = false,
            compression = comp, predictor = pred,
            storage = Tiff.Tiles {tileWidth = tw, tileHeight = th}, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val encoded = Tiff.encodeWith opts im
          val hdr = Vector.sub (Tiff.inspectHeaders encoded, 0)
          val dec = Tiff.decode encoded
        in
          check (label ^ " tiled=true", #tiled hdr);
          check (label ^ " exact dims", Image.width dec = Image.width im andalso Image.height dec = Image.height im);
          check (label ^ " exact pixels", Image.toCompactBytes dec = Image.toCompactBytes im);
          check (label ^ " alpha preserved", Image.alphaMode dec = Image.alphaMode im)
        end
    in
      checkTiles ("rgb8-tile16x16-le", img8, 16, 16, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredHorizontal);
      checkTiles ("rgb8-tile16x16-be", img8, 16, 16, Tiff.BigEndian, Tiff.Lzw, Tiff.PredNone);
      checkTiles ("rgb8-tile32x32-single", img8, 32, 32, Tiff.LittleEndian, Tiff.PackBits, Tiff.PredNone);
      checkTiles ("ga16-tile16x16-p2-le", img16, 16, 16, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredHorizontal);
      checkTiles ("f32-tile16x16-p3-le", imgF32, 16, 16, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredFloatingPoint);
      checkTiles ("f32-tile16x16-p3-be", imgF32, 16, 16, Tiff.BigEndian, Tiff.Deflate, Tiff.PredFloatingPoint)
    end

  fun u16le n = [Word8.fromInt (n mod 256), Word8.fromInt ((n div 256) mod 256)]
  fun u32le n = [
    Word8.fromInt (n mod 256),
    Word8.fromInt ((n div 256) mod 256),
    Word8.fromInt ((n div 65536) mod 256),
    Word8.fromInt ((n div 16777216) mod 256)
  ]

  (* Hand-build a PlanarConfiguration = 2 Classic TIFF (both multi-strip and tiled) *)
  fun buildPlanarRgbTiff (w : int, h : int, tiled : bool, tw : int, th : int, rps : int,
                          planes : Word8Vector.vector list) : Word8Vector.vector =
    let
      val nChunks = List.length planes
      val nTags = if tiled then 11 else 10
      val ifdSize = 2 + nTags * 12 + 4
      val oolStart = 8 + ifdSize
      val bpsOff = oolStart (* 6 bytes: 8, 8, 8 *)
      val offsOff = bpsOff + 6 (* nChunks * 4 *)
      val cntsOff = offsOff + nChunks * 4 (* nChunks * 4 *)
      val dataStart = cntsOff + nChunks * 4
      fun calcOffs ([], cur, acc) = (cur, List.rev acc)
        | calcOffs (v :: vs, cur, acc) = calcOffs (vs, cur + Word8Vector.length v, cur :: acc)
      val (_, chunkOffs) = calcOffs (planes, dataStart, [])
      val chunkCnts = List.map Word8Vector.length planes
      fun entry (tag, ft, cnt, valBytes) =
        u16le tag @ u16le ft @ u32le cnt @ valBytes
      fun entryOff (tag, ft, cnt, off) =
        entry (tag, ft, cnt, u32le off)
      fun entryInline16 (tag, v) =
        entry (tag, 3, 1, u16le v @ [0w0, 0w0])
      fun entryInline32 (tag, v) =
        entry (tag, 4, 1, u32le v)
      val entries =
        if tiled then
          entryInline32 (256, w)
          @ entryInline32 (257, h)
          @ entryOff (258, 3, 3, bpsOff)
          @ entryInline16 (259, 1)
          @ entryInline16 (262, 2)
          @ entryInline16 (277, 3)
          @ entryInline16 (284, 2)
          @ entryInline32 (322, tw)
          @ entryInline32 (323, th)
          @ entryOff (324, 4, nChunks, offsOff)
          @ entryOff (325, 4, nChunks, cntsOff)
        else
          entryInline32 (256, w)
          @ entryInline32 (257, h)
          @ entryOff (258, 3, 3, bpsOff)
          @ entryInline16 (259, 1)
          @ entryInline16 (262, 2)
          @ entryOff (273, 4, nChunks, offsOff)
          @ entryInline16 (277, 3)
          @ entryInline32 (278, rps)
          @ entryOff (279, 4, nChunks, cntsOff)
          @ entryInline16 (284, 2)
      val header = [0wx49, 0wx49] @ u16le 42 @ u32le 8 @ u16le nTags
      val ool =
        u16le 8 @ u16le 8 @ u16le 8
        @ List.concat (List.map u32le chunkOffs)
        @ List.concat (List.map u32le chunkCnts)
    in
      Word8Vector.concat (
        Word8Vector.fromList (header @ entries @ u32le 0 @ ool) :: planes)
    end

  fun testPlanarStripsAndTiles () =
    let
      (* 5x3 RGB planar strips with rps = 2 -> 2 strips per plane x 3 planes = 6 strips *)
      val w = 5
      val h = 3
      fun pixR (x, y) = Word8.fromInt (10 + y * 20 + x)
      fun pixG (x, y) = Word8.fromInt (100 + y * 20 + x)
      fun pixB (x, y) = Word8.fromInt (200 + y * 10 + x)
      fun stripPlane f (y0, rows) =
        Word8Vector.tabulate (w * rows, fn i => f (i mod w, y0 + i div w))
      val strips = [
        stripPlane pixR (0, 2), stripPlane pixR (2, 1),
        stripPlane pixG (0, 2), stripPlane pixG (2, 1),
        stripPlane pixB (0, 2), stripPlane pixB (2, 1)
      ]
      val tiffStrips = buildPlanarRgbTiff (w, h, false, 0, 0, 2, strips)
      val hdrS = Vector.sub (Tiff.inspectHeaders tiffStrips, 0)
      val decS = Tiff.decode tiffStrips

      (* 5x3 RGB planar tiles with 4x2 tiles -> 2x2 = 4 tiles per plane x 3 planes = 12 tiles *)
      fun tilePlane f (tx, ty) =
        Word8Vector.tabulate (4 * 2, fn i =>
          let val dx = i mod 4 val dy = i div 4
              val x = tx * 4 + dx val y = ty * 2 + dy
          in if x < w andalso y < h then f (x, y) else 0w0 end)
      val tiles =
        List.concat (List.map (fn f =>
          [tilePlane f (0, 0), tilePlane f (1, 0), tilePlane f (0, 1), tilePlane f (1, 1)])
          [pixR, pixG, pixB])
      val tiffTiles = buildPlanarRgbTiff (w, h, true, 4, 2, 0, tiles)
      val hdrT = Vector.sub (Tiff.inspectHeaders tiffTiles, 0)
      val decT = Tiff.decode tiffTiles

      fun allExact im =
        List.all (fn y =>
          List.all (fn x =>
            Image.getRgba8 (im, x, y) = (pixR (x, y), pixG (x, y), pixB (x, y), 0w255))
            (List.tabulate (w, fn x => x)))
          (List.tabulate (h, fn y => y))
    in
      check ("planar strips header planar=true tiled=false", #planar hdrS andalso not (#tiled hdrS));
      check ("planar strips pixels exact", allExact decS);
      check ("planar tiles header planar=true tiled=true", #planar hdrT andalso #tiled hdrT);
      check ("planar tiles pixels exact", allExact decT)
    end

  val tests =
    Test.describe "tiff/strips_tiles"
      [Test.it "multi-strip-odd-tail" testMultiStripOddTail,
       Test.it "tiles-boundary-padding-and-cropping" testTilesBoundaryPaddingAndCropping,
       Test.it "planar-strips-and-tiles" testPlanarStripsAndTiles]
end

structure TiffStripsTilesTestsMain =
  Main (struct val name = "tiff/strips_tiles" val tests = TiffStripsTilesTests.tests end)
val () = TiffStripsTilesTestsMain.main ()
