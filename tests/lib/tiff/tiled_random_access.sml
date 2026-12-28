(* libraries: test/unit unicode compress color icc exif image jpeg io binary *)
(* Random-access multi-IFD tiled TIFF/BigTIFF reader & writer, COG layout,
   O(tiles in window) I/O verification, arbitrary N-band codecs, GeoTIFF tag
   preservation, sparse tiles, and error/bounds checks. *)
structure TiffTiledRandomAccessTests =
struct
  val check = Expect.that

  fun expectTiffErr (label : string, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle Tiff.TiffError _ => true
             | _ => false
    in
      check (label, ok)
    end

  fun expectTiffErrCode (label : string, code : Tiff.error_code, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle Tiff.TiffError {code = c, ...} => c = code
             | _ => false
    in
      check (label, ok)
    end

  fun makeCountingSource (bytes : Word8Vector.vector) =
    let
      val len = Word8Vector.length bytes
      val readCalls = ref 0
      val bytesRead = ref (IntInf.fromInt 0)
      val rangesRev : (IntInf.int * int) list ref = ref []
      fun readAt (off : IntInf.int, n : int) : Word8Vector.vector =
        let
          val offI = IntInf.toInt off
          val avail = Int.max (0, Int.min (n, len - offI))
        in
          readCalls := !readCalls + 1;
          bytesRead := IntInf.+ (!bytesRead, IntInf.fromInt avail);
          rangesRev := (off, avail) :: !rangesRev;
          Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, offI, SOME avail))
        end
      val src = ByteSource.fromReader {
        size = IntInf.fromInt len,
        readAt = readAt,
        close = fn () => ()
      }
      fun reset () = (readCalls := 0; bytesRead := IntInf.fromInt 0; rangesRev := [])
    in
      {src = src, readCalls = readCalls, bytesRead = bytesRead,
       rangesRev = rangesRev, reset = reset}
    end

  fun defaultTiledOpts (comp, pred, tw, th, photo, planar, ifdsBeforeData, order, bigTiff)
      : TiffStream.tiled_write_options = {
    byteOrder = order,
    bigTiff = bigTiff,
    compression = comp,
    predictor = pred,
    tileWidth = tw,
    tileHeight = th,
    photometric = photo,
    planar = planar,
    ifdsBeforeData = ifdsBeforeData,
    dpi = NONE,
    orientation = NONE,
    exif = NONE,
    icc = NONE,
    extraTags = []
  }

  (* 1. O(tiles in window) I/O on a 2048x2048 tiled Float32 TIFF *)
  fun test2048x2048CountingIo () =
    let
      val w = 2048
      val h = 2048
      val tw = 256
      val th = 256
      val (sink, finish) = ByteSink.toBytes ()
      val opts = defaultTiledOpts (
        Tiff.Deflate, Tiff.PredFloatingPoint, tw, th, 1, false, true,
        Tiff.LittleEndian, false)
      val wr = TiffStream.openTiledWriterToSink {
        sink = sink,
        pages = [{width = w, height = h, samplesPerPixel = 1,
                  bitsPerSample = 32, sampleFormat = 3, options = opts}]
      }
      fun pixVal (x, y) = Real.fromInt x * 0.5 + Real.fromInt y * 100.0
      fun writeAllTiles (ty, tx) =
        if ty >= 8 then ()
        else if tx >= 8 then writeAllTiles (ty + 1, 0)
        else
          let
            val band = Vector.tabulate (tw * th, fn i =>
              let val dx = i mod tw val dy = i div tw
              in pixVal (tx * tw + dx, ty * th + dy) end)
            val rb : Tiff.raw_bands = {
              width = tw, height = th, samplesPerPixel = 1,
              planar = false, bands = Vector.fromList [Tiff.BandF32 band]
            }
          in
            TiffStream.writeTileBands (wr, 0, tx, ty, rb);
            writeAllTiles (ty, tx + 1)
          end
      val () = writeAllTiles (0, 0)
      val () = TiffStream.closeTiledWriter wr
      val tiffBytes = finish ()

      val cs = makeCountingSource tiffBytes
      val r = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (#src cs)
      val openReads = !(#readCalls cs)
      val openBytes = !(#bytesRead cs)
      val () = #reset cs ()

      (* Window straddling 4 tiles: (0,0), (1,0), (0,1), (1,1) *)
      val win = TiffStream.readWindowBands (r, 0, {x = 246, y = 246, width = 20, height = 20})
      val winReads = !(#readCalls cs)
      val winBytes = !(#bytesRead cs)
      val () = #reset cs ()

      (* Single tile read: (5, 6) *)
      val tile = TiffStream.readTileBands (r, 0, 5, 6)
      val tileReads = !(#readCalls cs)
      val () = TiffStream.closeTiledReader r

      val winVec = case Vector.sub (#bands win, 0) of Tiff.BandF32 v => v | _ => Vector.fromList []
      val tileVec = case Vector.sub (#bands tile, 0) of Tiff.BandF32 v => v | _ => Vector.fromList []
      fun winOk () =
        #width win = 20 andalso #height win = 20 andalso Vector.length winVec = 400
        andalso List.all (fn dy =>
          List.all (fn dx =>
            Real.abs (Vector.sub (winVec, dy * 20 + dx) - pixVal (246 + dx, 246 + dy)) < 1.0e~4)
            (List.tabulate (20, fn i => i)))
          (List.tabulate (20, fn i => i))
      fun tileOk () =
        #width tile = tw andalso #height tile = th andalso Vector.length tileVec = tw * th
        andalso Real.abs (Vector.sub (tileVec, 13 * tw + 7) - pixVal (5 * tw + 7, 6 * th + 13)) < 1.0e~4
    in
      check ("2048x2048 openTiledReader reads only header/IFD (< 16 KiB)",
        openReads >= 1 andalso IntInf.< (openBytes, IntInf.fromInt 16384));
      check ("2048x2048 20x20 cross-tile readWindowBands reads ONLY 4 tiles",
        winReads = 4 andalso IntInf.< (winBytes, IntInf.fromInt (tw * th * 4)));
      check ("2048x2048 readWindowBands exact values", winOk ());
      check ("2048x2048 single readTileBands reads ONLY 1 tile", tileReads = 1);
      check ("2048x2048 readTileBands exact values", tileOk ())
    end

  (* 2. Strip IFD windowed random access reads ONLY intersecting strips *)
  fun testStripWindowIo () =
    let
      val w = 64
      val h = 100
      val img = Image.tabulate {
        width = w, height = h, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        (Real.fromInt (x mod 256) / 255.0, Real.fromInt (y mod 256) / 255.0, 0.5, 1.0))
      val opts : Tiff.encode_options = {
        byteOrder = Tiff.BigEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredHorizontal,
        storage = Tiff.Strips 10, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val bytes = Tiff.encodeWith opts img
      val cs = makeCountingSource bytes
      val r = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (#src cs)
      val () = #reset cs ()
      (* y = 25..36 intersects strips 2 (20..29) and 3 (30..39) only *)
      val win = TiffStream.readWindow (r, 0, {x = 12, y = 25, width = 20, height = 12})
      val stripReads = !(#readCalls cs)
      val tg = TiffStream.tileGeometry (r, 0)
      val () = TiffStream.closeTiledReader r
      val expected = Image.crop (img, {x = 12, y = 25, width = 20, height = 12})
    in
      check ("strip IFD tileGeometry is NONE", not (Option.isSome tg));
      check ("strip IFD readWindow reads ONLY 2 intersecting strips", stripReads = 2);
      check ("strip IFD readWindow exact pixels",
        Image.toCompactBytes win = Image.toCompactBytes expected)
    end

  (* 3. Arbitrary N-band (>= 5 bands), chunky & planar, SampleFormat 1/2/3, Pred 1/2/3, LE/BE, BigTIFF *)
  fun testArbitraryNBandsAndFormats () =
    let
      (* 7-band U16 planar BigTIFF BigEndian Deflate + PredHorizontal *)
      val w = 23
      val h = 19
      val tw = 16
      val th = 16
      val spp = 7
      val (sink7, finish7) = ByteSink.toBytes ()
      val opts7 = defaultTiledOpts (
        Tiff.Deflate, Tiff.PredHorizontal, tw, th, 1, true, true, Tiff.BigEndian, true)
      val wr7 = TiffStream.openTiledWriterToSink {
        sink = sink7,
        pages = [{width = w, height = h, samplesPerPixel = spp,
                  bitsPerSample = 16, sampleFormat = 1, options = opts7}]
      }
      fun val7 (b, x, y) = (b * 1000 + y * 50 + x * 7) mod 65535
      fun writeTile7 (tx, ty) =
        let
          val cw = Int.min (tw, w - tx * tw)
          val ch = Int.min (th, h - ty * th)
          val bands = Vector.tabulate (spp, fn b =>
            Tiff.BandU16 (Vector.tabulate (cw * ch, fn i =>
              val7 (b, tx * tw + i mod cw, ty * th + i div cw))))
        in
          TiffStream.writeTileBands (wr7, 0, tx, ty, {
            width = cw, height = ch, samplesPerPixel = spp, planar = true, bands = bands
          })
        end
      val () = (writeTile7 (0, 0); writeTile7 (1, 0); writeTile7 (0, 1); writeTile7 (1, 1))
      val () = TiffStream.closeTiledWriter wr7
      val r7 = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes (finish7 ()))
      val rb7 = TiffStream.readWindowBands (r7, 0, {x = 10, y = 10, width = 13, height = 9})
      val ok7 =
        #samplesPerPixel rb7 = 7 andalso #planar rb7
        andalso Vector.length (#bands rb7) = 7
        andalso List.all (fn b =>
          case Vector.sub (#bands rb7, b) of
            Tiff.BandU16 v =>
              List.all (fn dy =>
                List.all (fn dx => Vector.sub (v, dy * 13 + dx) = val7 (b, 10 + dx, 10 + dy))
                  (List.tabulate (13, fn i => i)))
                (List.tabulate (9, fn i => i))
          | _ => false) (List.tabulate (spp, fn b => b))

      (* readTile / readWindow MUST raise TiffError on samplesPerPixel > 4 *)
      val () = expectTiffErr ("7-band readTile rejects spp > 4", fn () => TiffStream.readTile (r7, 0, 0, 0))
      val () = expectTiffErr ("7-band readWindow rejects spp > 4",
        fn () => TiffStream.readWindow (r7, 0, {x = 0, y = 0, width = 4, height = 4}))
      val () = TiffStream.closeTiledReader r7

      (* Signed S8, S16, S32, U32, F64 across LittleEndian & BigEndian *)
      fun roundTripBand (label, bps, sf, order, pred, comp, planar, mkBand, eqBand) =
        let
          val (sk, fin) = ByteSink.toBytes ()
          val o' = defaultTiledOpts (comp, pred, 8, 8, 1, planar, true, order, false)
          val wr = TiffStream.openTiledWriterToSink {
            sink = sk,
            pages = [{width = 11, height = 9, samplesPerPixel = 2,
                      bitsPerSample = bps, sampleFormat = sf, options = o'}]
          }
          fun writeT (tx, ty) =
            let
              val cw = Int.min (8, 11 - tx * 8)
              val ch = Int.min (8, 9 - ty * 8)
              val b0 = mkBand (0, tx * 8, ty * 8, cw, ch)
              val b1 = mkBand (1, tx * 8, ty * 8, cw, ch)
            in
              TiffStream.writeTileBands (wr, 0, tx, ty, {
                width = cw, height = ch, samplesPerPixel = 2, planar = planar,
                bands = Vector.fromList [b0, b1]
              })
            end
          val () = (writeT (0, 0); writeT (1, 0); writeT (0, 1); writeT (1, 1))
          val () = TiffStream.closeTiledWriter wr
          val rd = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes (fin ()))
          val out = TiffStream.readWindowBands (rd, 0, {x = 2, y = 1, width = 9, height = 8})
          val exp0 = mkBand (0, 2, 1, 9, 8)
          val exp1 = mkBand (1, 2, 1, 9, 8)
          val () = TiffStream.closeTiledReader rd
        in
          check (label,
            eqBand (Vector.sub (#bands out, 0), exp0)
            andalso eqBand (Vector.sub (#bands out, 1), exp1))
        end
    in
      check ("7-band U16 planar BigTIFF BE Deflate+PredHorizontal exact", ok7);
      roundTripBand ("2-band S8 LE LZW PredHorizontal", 8, 2, Tiff.LittleEndian, Tiff.PredHorizontal, Tiff.Lzw, false,
        fn (b, x0, y0, cw, ch) =>
          Tiff.BandS8 (Vector.tabulate (cw * ch, fn i =>
            ((x0 + i mod cw) * 11 - (y0 + i div cw) * 17 + b * 29) mod 250 - 125)),
        fn (Tiff.BandS8 a, Tiff.BandS8 b) => a = b | _ => false);
      roundTripBand ("2-band S16 BE Deflate PredHorizontal", 16, 2, Tiff.BigEndian, Tiff.PredHorizontal, Tiff.Deflate, true,
        fn (b, x0, y0, cw, ch) =>
          Tiff.BandS16 (Vector.tabulate (cw * ch, fn i =>
            (x0 + i mod cw) * 300 - (y0 + i div cw) * 500 + b * 777 - 10000)),
        fn (Tiff.BandS16 a, Tiff.BandS16 b) => a = b | _ => false);
      roundTripBand ("2-band U32 LE Uncompressed", 32, 1, Tiff.LittleEndian, Tiff.PredNone, Tiff.Uncompressed, false,
        fn (b, x0, y0, cw, ch) =>
          Tiff.BandU32 (Vector.tabulate (cw * ch, fn i =>
            Word32.fromInt ((x0 + i mod cw) * 100000 + (y0 + i div cw) * 7000 + b * 12345))),
        fn (Tiff.BandU32 a, Tiff.BandU32 b) => a = b | _ => false);
      roundTripBand ("2-band S32 LE Deflate PredHorizontal", 32, 2, Tiff.LittleEndian, Tiff.PredHorizontal, Tiff.Deflate, false,
        fn (b, x0, y0, cw, ch) =>
          Tiff.BandS32 (Vector.tabulate (cw * ch, fn i =>
            Int32.fromInt ((x0 + i mod cw) * 100000 - (y0 + i div cw) * 200000 + b * 555))),
        fn (Tiff.BandS32 a, Tiff.BandS32 b) => a = b | _ => false);
      roundTripBand ("2-band F64 LE Deflate PredFloatingPoint", 64, 3, Tiff.LittleEndian, Tiff.PredFloatingPoint, Tiff.Deflate, true,
        fn (b, x0, y0, cw, ch) =>
          Tiff.BandF64 (Vector.tabulate (cw * ch, fn i =>
            Real.fromInt (x0 + i mod cw) * 0.125 - Real.fromInt (y0 + i div cw) * 1.5 + Real.fromInt b * 3.25)),
        fn (Tiff.BandF64 a, Tiff.BandF64 b) =>
          Vector.length a = Vector.length b
          andalso Vector.foldli (fn (i, v, acc) => acc andalso Real.abs (v - Vector.sub (b, i)) < 1.0e~12) true a
        | _ => false)
    end

  (* 4. COG IFDs-before-data layout, multi-IFD pyramid, GeoTIFF tags & non-seekable sink check *)
  fun testCogAndGeoTiffTags () =
    let
      (* GeoTIFF tag IDs: 33550, 33922, 34264, 34735, 34736, 34737, 42112, 42113, 50844 *)
      fun makeAsciiTag (tag, s) : Tiff.raw_tag =
        let val bv = Byte.stringToBytes (s ^ "\000")
        in {tag = tag, fieldType = 2, count = Word8Vector.length bv, bytes = bv} end
      fun makeDoubleTag (tag, vals : real list) : Tiff.raw_tag =
        let
          val n = List.length vals
          val arr = Word8Array.array (n * 8, 0w0)
          fun go (_, []) = ()
            | go (i, v :: vs) = (BinaryFloat.setF64LE (arr, i * 8, v); go (i + 1, vs))
        in
          go (0, vals);
          {tag = tag, fieldType = 12, count = n, bytes = Word8Array.vector arr}
        end
      fun makeShortTag (tag, vals : int list) : Tiff.raw_tag =
        let
          val n = List.length vals
          val arr = Word8Array.array (n * 2, 0w0)
          fun go (_, []) = ()
            | go (i, v :: vs) = (Binary.setU16LE (arr, i * 2, v); go (i + 1, vs))
        in
          go (0, vals);
          {tag = tag, fieldType = 3, count = n, bytes = Word8Array.vector arr}
        end

      val geoTags : Tiff.raw_tag list = [
        makeDoubleTag (33550, [10.0, 10.0, 0.0]),
        makeDoubleTag (33922, [0.0, 0.0, 0.0, 500000.0, 4000000.0, 0.0]),
        makeDoubleTag (34264, [10.0, 0.0, 0.0, 500000.0, 0.0, ~10.0, 0.0, 4000000.0,
                               0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0]),
        makeShortTag (34735, [1, 1, 0, 1, 1024, 0, 1, 1]),
        makeDoubleTag (34736, [0.0, 298.257223563]),
        makeAsciiTag (34737, "WGS 84 / UTM zone 31N|"),
        makeAsciiTag (42112, "<GDALMetadata/>"),
        makeAsciiTag (42113, "-9999"),
        makeAsciiTag (50844, "RPCTest")
      ]

      val baseOpts : TiffStream.tiled_write_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredHorizontal,
        tileWidth = 16, tileHeight = 16, photometric = 2, planar = false,
        ifdsBeforeData = true, dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = geoTags
      }
      val ovOpts : TiffStream.tiled_write_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredHorizontal,
        tileWidth = 16, tileHeight = 16, photometric = 2, planar = false,
        ifdsBeforeData = true, dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = []
      }

      (* Non-seekable sink must fail with InvalidIfd when ifdsBeforeData = true *)
      val tmpPath = OS.FileSys.tmpName () ^ ".nonseek.tif"
      val outSt = BinIO.openOut tmpPath
      val nonSeekSink = ByteSink.toOutstream outSt
      val () = expectTiffErrCode ("ifdsBeforeData=true rejects non-seekable sink", Tiff.InvalidIfd, fn () =>
        TiffStream.openTiledWriterToSink {
          sink = nonSeekSink,
          pages = [{width = 32, height = 32, samplesPerPixel = 3, bitsPerSample = 8,
                    sampleFormat = 1, options = baseOpts}]
        })
      val () = (ByteSink.close nonSeekSink handle _ => (); BinIO.closeOut outSt handle _ => ();
                OS.FileSys.remove tmpPath handle _ => ())

      (* Write 2-page COG: page 0 = 32x32 (4 tiles), page 1 = 16x16 (1 inline tile!) *)
      val img0 = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 31.0, Real.fromInt y / 31.0, 0.25, 1.0))
      val img1 = Image.tabulate {
        width = 16, height = 16, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 15.0, Real.fromInt y / 15.0, 0.75, 1.0))

      val (cogSink, cogFinish) = ByteSink.toBytes ()
      val wr = TiffStream.openTiledWriterToSink {
        sink = cogSink,
        pages = [
          {width = 32, height = 32, samplesPerPixel = 3, bitsPerSample = 8, sampleFormat = 1, options = baseOpts},
          {width = 16, height = 16, samplesPerPixel = 3, bitsPerSample = 8, sampleFormat = 1, options = ovOpts}
        ]
      }
      val () = TiffStream.writeTile (wr, 1, 0, 0, img1) (* write overview first! *)
      val () = TiffStream.writeTile (wr, 0, 0, 0, Image.crop (img0, {x = 0, y = 0, width = 16, height = 16}))
      val () = TiffStream.writeTile (wr, 0, 1, 0, Image.crop (img0, {x = 16, y = 0, width = 16, height = 16}))
      val () = TiffStream.writeTile (wr, 0, 0, 1, Image.crop (img0, {x = 0, y = 16, width = 16, height = 16}))
      val () = TiffStream.writeTile (wr, 0, 1, 1, Image.crop (img0, {x = 16, y = 16, width = 16, height = 16}))
      val () = TiffStream.closeTiledWriter wr
      val cogBytes = cogFinish ()

      (* Check IFD0 is at offset 8 right after header *)
      val firstIfdOff = Word32.toInt (Binary.getU32LE (cogBytes, 4))
      val r = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes cogBytes)
      val rawTags0 = TiffStream.tiledPageRawTags (r, 0)
      val hasTag = fn tid => List.exists (fn (t : Tiff.raw_tag) => #tag t = tid) rawTags0
      val dec0 = TiffStream.readWindow (r, 0, {x = 0, y = 0, width = 32, height = 32})
      val dec1 = TiffStream.readTile (r, 1, 0, 0)
      val doc = Tiff.decodeDocument cogBytes
      val () = TiffStream.closeTiledReader r
    in
      check ("COG IFD0 starts at byte 8", firstIfdOff = 8);
      check ("COG tiledPageCount = 2", TiffStream.tiledPageCount r = 2);
      check ("COG tiledPageRawTags preserves all GeoTIFF tags",
        List.all hasTag [33550, 33922, 34264, 34735, 34736, 34737, 42112, 42113, 50844]);
      check ("COG page 0 matches via readWindow", Image.toCompactBytes dec0 = Image.toCompactBytes img0);
      check ("COG page 1 (single inline tile) matches via readTile", Image.toCompactBytes dec1 = Image.toCompactBytes img1);
      check ("COG decodes via Tiff.decodeDocument",
        Vector.length (#pages doc) = 2
        andalso Image.toCompactBytes (#image (Vector.sub (#pages doc, 0))) = Image.toCompactBytes img0
        andalso Image.toCompactBytes (#image (Vector.sub (#pages doc, 1))) = Image.toCompactBytes img1)
    end

  (* 4b. ifdsBeforeData = false + Float32x4 writeTile + readTile *)
  fun testDataBeforeIfdsAndFloatWriteTile () =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val opts = defaultTiledOpts (
        Tiff.Deflate, Tiff.PredFloatingPoint, 8, 8, 2, false, false,
        Tiff.BigEndian, false)
      val wr = TiffStream.openTiledWriterToSink {
        sink = sink,
        pages = [{width = 12, height = 10, samplesPerPixel = 4,
                  bitsPerSample = 32, sampleFormat = 3, options = opts}]
      }
      val img = Image.tabulate {
        width = 12, height = 10, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x * 0.25, Real.fromInt y * 0.5, ~1.25, 0.75))
      fun wrTile (tx, ty) =
        let
          val cw = Int.min (8, 12 - tx * 8)
          val ch = Int.min (8, 10 - ty * 8)
        in
          TiffStream.writeTile (wr, 0, tx, ty, Image.crop (img, {x = tx * 8, y = ty * 8, width = cw, height = ch}))
        end
      val () = (wrTile (0, 0); wrTile (1, 0); wrTile (0, 1); wrTile (1, 1))
      val () = TiffStream.closeTiledWriter wr
      val r = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes (finish ()))
      val dec = TiffStream.readWindow (r, 0, {x = 0, y = 0, width = 12, height = 10})
      val () = TiffStream.closeTiledReader r
    in
      check ("ifdsBeforeData=false Float32x4 writeTile round-trips via readWindow",
        Image.toCompactBytes dec = Image.toCompactBytes img)
    end

  (* 5. Sparse unwritten tiles, file path openTiledWriter/openTiledReader, and OOB/post-close errors *)
  fun testSparseTilesAndErrors () =
    let
      val tmpPath = OS.FileSys.tmpName () ^ ".tiled.tif"
      val opts = defaultTiledOpts (
        Tiff.Deflate, Tiff.PredNone, 16, 16, 1, false, true, Tiff.LittleEndian, false)
      val wr = TiffStream.openTiledWriter {
        path = tmpPath,
        pages = [{width = 32, height = 32, samplesPerPixel = 1,
                  bitsPerSample = 8, sampleFormat = 1, options = opts}]
      }
      val tile10 = Image.fromBytes {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, fn i => Word8.fromInt ((i + 1) mod 255 + 1))
      }
      (* Write ONLY tile (1, 0), leaving (0,0), (0,1), (1,1) sparse *)
      val () = TiffStream.writeTile (wr, 0, 1, 0, tile10)
      val () = TiffStream.closeTiledWriter wr

      (* Post-close write must raise TiffError *)
      val () = expectTiffErr ("post-close writeTile raises TiffError",
        fn () => TiffStream.writeTile (wr, 0, 0, 0, tile10))

      val r = TiffStream.openTiledReader Tiff.defaultLimits tmpPath
      val sparse00 = TiffStream.readTile (r, 0, 0, 0)
      val sparseBands = TiffStream.readTileBands (r, 0, 0, 1)
      val pop10 = TiffStream.readTile (r, 0, 1, 0)
      val spanWin = TiffStream.readWindow (r, 0, {x = 12, y = 4, width = 8, height = 8})

      val sparseZeroOk =
        Word8Vector.all (fn b => b = 0w0) (Image.toCompactBytes sparse00)
        andalso (case Vector.sub (#bands sparseBands, 0) of
                   Tiff.BandU8 v => Word8Vector.all (fn b => b = 0w0) v
                 | _ => false)
      val spanOk =
        List.all (fn dy =>
          List.all (fn dx =>
            let
              val (g, _, _, _) = Image.getRgba8 (spanWin, dx, dy)
            in
              if 12 + dx < 16 then g = 0w0
              else g = #1 (Image.getRgba8 (tile10, (12 + dx) - 16, 4 + dy))
            end) (List.tabulate (8, fn i => i))) (List.tabulate (8, fn i => i))
    in
      check ("sparse tiles decode as zero-filled samples", sparseZeroOk);
      check ("populated tile (1, 0) matches", Image.toCompactBytes pop10 = Image.toCompactBytes tile10);
      check ("window spanning sparse + populated tiles matches", spanOk);
      expectTiffErr ("OOB pageIdx ~1", fn () => TiffStream.tiledPageInfo (r, ~1));
      expectTiffErr ("OOB pageIdx 1", fn () => TiffStream.tiledPageRawTags (r, 1));
      expectTiffErr ("OOB tile (2, 0)", fn () => TiffStream.readTile (r, 0, 2, 0));
      expectTiffErr ("OOB tile (0, ~1)", fn () => TiffStream.readTileBands (r, 0, 0, ~1));
      expectTiffErr ("OOB rect negative x", fn () => TiffStream.readWindow (r, 0, {x = ~1, y = 0, width = 4, height = 4}));
      expectTiffErr ("OOB rect exceeds width", fn () => TiffStream.readWindow (r, 0, {x = 20, y = 0, width = 16, height = 4}));
      expectTiffErr ("OOB rect zero height", fn () => TiffStream.readWindowBands (r, 0, {x = 0, y = 0, width = 4, height = 0}));
      TiffStream.closeTiledReader r;
      expectTiffErr ("post-close readTile raises TiffError", fn () => TiffStream.readTile (r, 0, 1, 0));
      expectTiffErr ("post-close readWindowBands raises TiffError",
        fn () => TiffStream.readWindowBands (r, 0, {x = 0, y = 0, width = 4, height = 4}));
      OS.FileSys.remove tmpPath handle _ => ()
    end

  (* 6. WhiteIsZero (photometric=0) writeTile round-trip and updateMetadata on sparse tiles *)
  fun testWhiteIsZeroWriteTileAndSparseUpdateMetadata () =
    let
      fun roundTripWhite0 (spp : int, bps : int, sf : int, img : Image.t) : bool =
        let
          val (sink, finish) = ByteSink.toBytes ()
          val opts = defaultTiledOpts (
            Tiff.Deflate, Tiff.PredNone, 8, 8, 0, false, true, Tiff.LittleEndian, false)
          val wr = TiffStream.openTiledWriterToSink {
            sink = sink,
            pages = [{width = Image.width img, height = Image.height img,
                      samplesPerPixel = spp, bitsPerSample = bps,
                      sampleFormat = sf, options = opts}]
          }
          val () = TiffStream.writeTile (wr, 0, 0, 0, img)
          val () = TiffStream.closeTiledWriter wr
          val bs = finish ()
          val r = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes bs)
          val decTile = TiffStream.readTile (r, 0, 0, 0)
          val () = TiffStream.closeTiledReader r
          val decFull = Tiff.decode bs
        in
          Image.toCompactBytes decTile = Image.toCompactBytes img
          andalso Image.toCompactBytes decFull = Image.toCompactBytes img
        end

      val g8 = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn i => Word8.fromInt (i * 4))
      }
      val ga8 = Image.fromBytes {
        width = 8, height = 8, layout = Image.GrayAlpha8,
        colorSpace = Image.SGray, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (128, fn i =>
          if i mod 2 = 0 then Word8.fromInt ((i * 3) mod 256)
          else Word8.fromInt ((i * 7 + 11) mod 256))
      }
      val g16 = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray16,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (128, fn i => Word8.fromInt ((i * 19 + 5) mod 256))
      }
      val gf32Opaque = Image.tabulate {
        width = 8, height = 8, layout = Image.Float32x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let val v = Real.fromInt (x + y) / 16.0
        in (v, v, v, 1.0) end)
      val gf32Alpha = Image.tabulate {
        width = 8, height = 8, layout = Image.Float32x4,
        colorSpace = Image.LinearGray, alpha = Image.Unassociated
      } (fn (x, y) =>
        let
          val v = Real.fromInt x / 8.0
          val a = Real.fromInt (y + 1) / 8.0
        in (v, v, v, a) end)

      (* Sparse tiled TIFF passed through Tiff.updateMetadata must NOT fail with TruncatedData *)
      val (spSink, spFinish) = ByteSink.toBytes ()
      val spOpts = defaultTiledOpts (
        Tiff.Deflate, Tiff.PredNone, 16, 16, 1, false, true, Tiff.LittleEndian, false)
      val spWr = TiffStream.openTiledWriterToSink {
        sink = spSink,
        pages = [{width = 32, height = 32, samplesPerPixel = 1,
                  bitsPerSample = 8, sampleFormat = 1, options = spOpts}]
      }
      val tile10 = Image.fromBytes {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, fn i => Word8.fromInt ((i * 5 + 3) mod 256))
      }
      val () = TiffStream.writeTile (spWr, 0, 1, 0, tile10)
      val () = TiffStream.closeTiledWriter spWr
      val spBytes = spFinish ()
      val spUpdated = Tiff.updateMetadata (fn m => {
        dpi = #dpi m, orientation = SOME 3,
        exif = #exif m, icc = #icc m, extraTags = #extraTags m
      }) spBytes
      val spDoc = Tiff.decodeDocument spUpdated
      val spPg = Vector.sub (#pages spDoc, 0)
      val spR = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes spUpdated)
      val spZero = TiffStream.readTile (spR, 0, 0, 0)
      val spPop = TiffStream.readTile (spR, 0, 1, 0)
      val () = TiffStream.closeTiledReader spR
    in
      check ("WhiteIsZero writeTile Gray8 round-trips exact", roundTripWhite0 (1, 8, 1, g8));
      check ("WhiteIsZero writeTile GrayAlpha8 round-trips exact", roundTripWhite0 (2, 8, 1, ga8));
      check ("WhiteIsZero writeTile Gray16 round-trips exact", roundTripWhite0 (1, 16, 1, g16));
      check ("WhiteIsZero writeTile Float32x4 opaque round-trips exact", roundTripWhite0 (1, 32, 3, gf32Opaque));
      check ("WhiteIsZero writeTile Float32x4 gray+alpha round-trips exact", roundTripWhite0 (2, 32, 3, gf32Alpha));
      check ("updateMetadata succeeds on sparse tiled TIFF and preserves sparse + populated tiles",
        #orientation (#info spPg) = SOME 3
        andalso Word8Vector.all (fn b => b = 0w0) (Image.toCompactBytes spZero)
        andalso Image.toCompactBytes spPop = Image.toCompactBytes tile10)
    end

  val tests =
    Test.describe "tiff/tiled_random_access"
      [Test.it "2048x2048-counting-io" test2048x2048CountingIo,
       Test.it "strip-window-io" testStripWindowIo,
       Test.it "arbitrary-n-bands-and-formats" testArbitraryNBandsAndFormats,
       Test.it "cog-and-geotiff-tags" testCogAndGeoTiffTags,
       Test.it "data-before-ifds-and-float-writetile" testDataBeforeIfdsAndFloatWriteTile,
       Test.it "sparse-tiles-and-errors" testSparseTilesAndErrors,
       Test.it "whiteiszero-writetile-and-sparse-update-metadata" testWhiteIsZeroWriteTileAndSparseUpdateMetadata]
end

structure TiffTiledRandomAccessTestsMain =
  Main (struct val name = "tiff/tiled_random_access" val tests = TiffTiledRandomAccessTests.tests end)
val () = TiffTiledRandomAccessTestsMain.main ()
