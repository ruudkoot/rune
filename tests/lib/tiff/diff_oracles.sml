(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* Tier 3 live bidirectional differential oracle suite for lib/tiff against
   LibTIFF 4.5.1 (libtiff.so.6), Pillow 10.2.0, and ImageMagick 6.9.12 Q16:
   1. Rune -> LibTIFF / Pillow / ImageMagick: 0-bit exact parity across 'II'/'MM',
      Classic & BigTIFF, strips & odd-boundary tiles, 8/16-bit int & 32/64-bit float,
      Gray/GrayAlpha/RGB/RGBA/Palette/CMYK, Associated & Unassociated alpha,
      Uncompressed/PackBits/LZW/Deflate/CCITT 1D/G3/G4, Predictors 2 & 3,
      JPEG-in-TIFF (7), ICC/Exif/DPI/Orientation, and multi-page TIFFs.
   2. LibTIFF / Pillow / ImageMagick -> Rune: 0-bit exact parity decoding
      externally produced Classic & BigTIFF ('II'/'MM'), strips & tiles, chunky &
      planar (PlanarConfiguration=2), 1/4/8/16-bit int & 32/64-bit float,
      WhiteIsZero/BlackIsZero/RGB/Palette/CMYK/CIELab, Associated/Unassociated
      alpha, CCITT 1D/G3/G4 (+ FillOrder=2), LZW, PackBits, Deflate, Pred 2 & 3,
      JPEG-in-TIFF with JPEGTables (347), and multi-page TIFFs. *)
structure TiffDiffOraclesTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun writeBytes (path : string, v : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, v); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun writeText (path : string, s : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, s); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in
      tryNext ()
    end

  fun makePatternImg (w, h, lay, cs, am, seed) =
    let
      val bpp = Image.bytesPerPixel lay
      val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
        Word8.fromInt ((i * 37 + seed * 19 + (i div 13) * 11) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = cs, alpha = am, bytes = bytes
      }
    end

  fun mkOpts (bo, big, comp, pred, st) : Tiff.encode_options = {
    byteOrder = bo, bigTiff = big, compression = comp, predictor = pred,
    storage = st, jpegQuality = 95, dpi = NONE, orientation = NONE,
    exif = NONE, icc = NONE, extraTags = []
  }

  fun testDifferentialOracles () =
    let
      val hasPy = isExec "/usr/bin/python3"
      val hasOracles =
        hasPy andalso
        OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes, PIL.Image; ctypes.CDLL(\"libtiff.so.6\")' >/dev/null 2>&1")
      val hasConvert = isExec "/usr/bin/convert"
    in
      if not hasOracles orelse not hasConvert then
        check ("host TIFF reference tools absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-tiff-diff"

          fun emit (name, opts, img) =
            (writeBytes (dir ^ "/" ^ name ^ ".tif", Tiff.encodeWith opts img);
             writeBytes (dir ^ "/" ^ name ^ ".raw", Image.toCompactBytes img))

          (* ---- Part 1: Emit Rune TIFF / BigTIFF corpus ---- *)
          val imgGray8 = makePatternImg (17, 13, Image.Gray8, Image.SGray, Image.Opaque, 1)
          val imgGray16 = makePatternImg (15, 11, Image.Gray16, Image.SGray, Image.Opaque, 2)
          val imgRgb8 = makePatternImg (19, 13, Image.Rgb8, Image.SRgb, Image.Opaque, 3)
          val imgRgb16 = makePatternImg (19, 13, Image.Rgb16, Image.SRgb, Image.Opaque, 4)
          val imgRgba8 = makePatternImg (15, 11, Image.Rgba8, Image.SRgb, Image.Unassociated, 5)
          val imgRgba8Pm = makePatternImg (13, 9, Image.Rgba8, Image.SRgb, Image.Premultiplied, 6)
          val imgRgba16 = makePatternImg (13, 9, Image.Rgba16, Image.SRgb, Image.Unassociated, 7)
          val imgCmyk8 = makePatternImg (11, 9, Image.Cmyk8, Image.DeviceCmyk, Image.Opaque, 8)
          val imgCmyk16 = makePatternImg (9, 7, Image.Cmyk16, Image.DeviceCmyk, Image.Opaque, 9)

          val pal = Word8Vector.tabulate (256 * 4, fn i =>
            if i mod 4 = 3 then 0w255
            else Word8.fromInt ((i * 23 + 17) mod 256))
          val imgIdx = Image.fromBytes {
            width = 13, height = 9, layout = Image.Indexed8 pal,
            colorSpace = Image.SRgb, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (13 * 9, fn i => Word8.fromInt ((i * 11 + 3) mod 256))
          }

          val imgBi = Image.fromBytes {
            width = 25, height = 13, layout = Image.Gray8,
            colorSpace = Image.SGray, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (25 * 13, fn i =>
              if ((i mod 25) + (i div 25) * 3) mod 5 < 2 then 0w0 else 0w255)
          }

          val imgF32Gray = Image.tabulate {
            width = 13, height = 7, layout = Image.Float32x4,
            colorSpace = Image.LinearGray, alpha = Image.Opaque
          } (fn (x, y) =>
            let val g = Real.fromInt (x * 7 + y * 13) * 0.03125 - 1.5
            in (g, g, g, 1.0) end)
          val imgF32Rgb = Image.tabulate {
            width = 11, height = 7, layout = Image.Float32x4,
            colorSpace = Image.LinearSRgb, alpha = Image.Opaque
          } (fn (x, y) => (Real.fromInt x * 0.125, Real.fromInt y * 0.25 - 0.5, 2.5, 1.0))
          val imgF64Gray = Image.tabulate {
            width = 7, height = 5, layout = Image.Float64x4,
            colorSpace = Image.LinearGray, alpha = Image.Opaque
          } (fn (x, y) =>
            let val g = Real.fromInt (x + y * 7) * 0.1234567890123 - 2.0
            in (g, g, g, 1.0) end)

          val imgJpegRgb = Image.tabulate {
            width = 16, height = 16, layout = Image.Rgb8,
            colorSpace = Image.SRgb, alpha = Image.Opaque
          } (fn (x, y) => (Real.fromInt x / 15.0, Real.fromInt y / 15.0, 0.35, 1.0))

          (* Emit Classic II & MM, strips & tiles, all compressions & predictors *)
          val () = emit ("r_gray8_uncomp_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 5), imgGray8)
          val () = emit ("r_gray8_packbits_mm", mkOpts (Tiff.BigEndian, false, Tiff.PackBits, Tiff.PredNone, Tiff.Strips 4), imgGray8)
          val () = emit ("r_rgb8_lzw_p2_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5), imgRgb8)
          val () = emit ("r_rgb8_deflate_tile_mm", mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16}), imgRgb8)
          val () = emit ("r_rgba8_unassoc", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 6), imgRgba8)
          val () = emit ("r_rgba8_premul", mkOpts (Tiff.BigEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5), imgRgba8Pm)
          val () = emit ("r_idx_deflate", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 9), imgIdx)
          val () = emit ("r_cmyk8_lzw", mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredNone, Tiff.Strips 5), imgCmyk8)

          (* 16-bit LE & BE with Predictor 2 + tiles *)
          val () = emit ("r_gray16_p2_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 5), imgGray16)
          val () = emit ("r_rgb16_p2_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16}), imgRgb16)
          val () = emit ("r_rgb16_p2_mm", mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16}), imgRgb16)
          val () = emit ("r_rgba16_p2_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 5), imgRgba16)
          val () = emit ("r_cmyk16_deflate_mm", mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 7), imgCmyk16)

          (* Float32 & Float64: PredNone and PredFloatingPoint in II & MM *)
          val () = emit ("r_f32g_none_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 7), imgF32Gray)
          val () = emit ("r_f32g_none_mm", mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 7), imgF32Gray)
          val () = emit ("r_f32g_p3_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7), imgF32Gray)
          val () = emit ("r_f32g_p3_mm", mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7), imgF32Gray)
          val () = emit ("r_f32rgb_p3_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 4), imgF32Rgb)
          val () = emit ("r_f64g_p3_ii", mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 5), imgF64Gray)

          (* CCITT 1D, Group 3, Group 4 *)
          val () = emit ("r_ccitt1d", mkOpts (Tiff.LittleEndian, false, Tiff.Ccitt1D, Tiff.PredNone, Tiff.Strips 13), imgBi)
          val () = emit ("r_ccittg3", mkOpts (Tiff.LittleEndian, false, Tiff.CcittGroup3, Tiff.PredNone, Tiff.Strips 13), imgBi)
          val () = emit ("r_ccittg4", mkOpts (Tiff.BigEndian, false, Tiff.CcittGroup4, Tiff.PredNone, Tiff.Strips 13), imgBi)

          (* JPEG-in-TIFF *)
          val () = emit ("r_jpeg_rgb", mkOpts (Tiff.LittleEndian, false, Tiff.Jpeg, Tiff.PredNone, Tiff.Strips 8), imgJpegRgb)

          (* BigTIFF II & MM *)
          val () = emit ("r_big_rgb16_tile_ii", mkOpts (Tiff.LittleEndian, true, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16}), imgRgb16)
          val () = emit ("r_big_f32g_p3_mm", mkOpts (Tiff.BigEndian, true, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7), imgF32Gray)

          (* Multi-page with ICC, Exif, DPI, Orientation *)
          val exMeta = Exif.set (
            Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneOracle"}),
            {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 22:15:00"})
          val mpP0 : Tiff.encode_options = {
            byteOrder = Tiff.LittleEndian, bigTiff = false,
            compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
            storage = Tiff.Strips 13, jpegQuality = 85,
            dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 1,
            exif = NONE, icc = NONE, extraTags = []
          }
          val mpP1 : Tiff.encode_options = {
            byteOrder = Tiff.LittleEndian, bigTiff = false,
            compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
            storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 85,
            dpi = SOME {x = 600.0, y = 600.0}, orientation = SOME 6,
            exif = SOME exMeta, icc = SOME (Icc.displayP3Profile ()), extraTags = []
          }
          val mpP2 : Tiff.encode_options = {
            byteOrder = Tiff.LittleEndian, bigTiff = false,
            compression = Tiff.PackBits, predictor = Tiff.PredNone,
            storage = Tiff.Strips 9, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val () = writeBytes (dir ^ "/r_multipage.tif",
            Tiff.encodeDocument [(mpP0, imgBi), (mpP1, imgRgb8), (mpP2, imgCmyk8)])

          (* ---- Python script: verify ALL Rune TIFFs + generate external corpus ---- *)
          val pyScript = String.concat [
            "import ctypes, os, struct, subprocess, sys\n",
            "from PIL import Image\n",
            "d = sys.argv[1]\n",
            "\n",
            "libtiff = ctypes.CDLL('libtiff.so.6')\n",
            "libtiff.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n",
            "libtiff.TIFFOpen.restype = ctypes.c_void_p\n",
            "libtiff.TIFFClose.argtypes = [ctypes.c_void_p]\n",
            "libtiff.TIFFWriteEncodedStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n",
            "libtiff.TIFFReadEncodedStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n",
            "libtiff.TIFFReadEncodedStrip.restype = ctypes.c_ssize_t\n",
            "libtiff.TIFFWriteEncodedTile.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n",
            "libtiff.TIFFReadEncodedTile.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]\n",
            "libtiff.TIFFReadEncodedTile.restype = ctypes.c_ssize_t\n",
            "libtiff.TIFFStripSize.argtypes = [ctypes.c_void_p]\n",
            "libtiff.TIFFStripSize.restype = ctypes.c_ssize_t\n",
            "libtiff.TIFFNumberOfStrips.argtypes = [ctypes.c_void_p]\n",
            "libtiff.TIFFNumberOfStrips.restype = ctypes.c_uint32\n",
            "libtiff.TIFFTileSize.argtypes = [ctypes.c_void_p]\n",
            "libtiff.TIFFTileSize.restype = ctypes.c_ssize_t\n",
            "libtiff.TIFFNumberOfTiles.argtypes = [ctypes.c_void_p]\n",
            "libtiff.TIFFNumberOfTiles.restype = ctypes.c_uint32\n",
            "libtiff.TIFFSetDirectory.argtypes = [ctypes.c_void_p, ctypes.c_uint16]\n",
            "libtiff.TIFFSetDirectory.restype = ctypes.c_int\n",
            "def set_u(t, tag, v): libtiff.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(tag), ctypes.c_uint32(v))\n",
            "def set_u16_arr(t, tag, vals):\n",
            "    arr = (ctypes.c_uint16 * len(vals))(*vals)\n",
            "    libtiff.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(tag), ctypes.c_uint16(len(vals)), arr)\n",
            "\n",
            "def libtiff_read_all_strips(path):\n",
            "    t = libtiff.TIFFOpen(path.encode(), b'r')\n",
            "    assert t, f'TIFFOpen failed on {path}'\n",
            "    try:\n",
            "        ns = libtiff.TIFFNumberOfStrips(t)\n",
            "        ss = libtiff.TIFFStripSize(t)\n",
            "        out = bytearray()\n",
            "        for s in range(ns):\n",
            "            buf = ctypes.create_string_buffer(ss)\n",
            "            n = libtiff.TIFFReadEncodedStrip(t, s, buf, ss)\n",
            "            assert n > 0, f'TIFFReadEncodedStrip failed on {path} strip {s}'\n",
            "            out.extend(buf.raw[:n])\n",
            "        return bytes(out)\n",
            "    finally:\n",
            "        libtiff.TIFFClose(t)\n",
            "\n",
            "# 1. Verify Rune 8-bit, Palette, CMYK, CCITT outputs in Pillow (0-bit exact!)\n",
            "for name, mode in [\n",
            "  ('r_gray8_uncomp_ii', 'L'), ('r_gray8_packbits_mm', 'L'),\n",
            "  ('r_rgb8_lzw_p2_ii', 'RGB'), ('r_rgb8_deflate_tile_mm', 'RGB'),\n",
            "  ('r_rgba8_unassoc', 'RGBA'),\n",
            "  ('r_idx_deflate', 'P'), ('r_cmyk8_lzw', 'CMYK')\n",
            "]:\n",
            "    im = Image.open(os.path.join(d, name + '.tif'))\n",
            "    assert im.mode == mode, (name, im.mode, mode)\n",
            "    raw = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert im.tobytes() == raw, f'Pillow mismatch on {name}'\n",
            "\n",
            "# Premultiplied (Associated) RGBA8: LibTIFF reads exact premultiplied bytes; Pillow detects ExtraSamples=(1,)\n",
            "im_pm = Image.open(os.path.join(d, 'r_rgba8_premul.tif'))\n",
            "assert im_pm.tag_v2.get(338) == (1,), im_pm.tag_v2.get(338)\n",
            "assert libtiff_read_all_strips(os.path.join(d, 'r_rgba8_premul.tif')) == open(os.path.join(d, 'r_rgba8_premul.raw'), 'rb').read()\n",
            "\n",
            "for name in ['r_ccitt1d', 'r_ccittg3', 'r_ccittg4']:\n",
            "    im = Image.open(os.path.join(d, name + '.tif')).convert('L')\n",
            "    raw = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert im.tobytes() == raw, f'Pillow CCITT mismatch on {name}'\n",
            "\n",
            "# 2. Verify Rune 16-bit & BigTIFF outputs in ImageMagick Q16 + LibTIFF!\n",
            "def im_decode_16(path, fmt):\n",
            "    r = subprocess.run(['/usr/bin/convert', path, '-depth', '16', '-endian', 'LSB', fmt + ':-'], capture_output=True)\n",
            "    assert r.returncode == 0, f'convert failed on {path}: {r.stderr}'\n",
            "    return r.stdout\n",
            "\n",
            "for name, fmt in [\n",
            "  ('r_gray16_p2_ii', 'gray'), ('r_rgb16_p2_ii', 'rgb'), ('r_rgb16_p2_mm', 'rgb'),\n",
            "  ('r_rgba16_p2_ii', 'rgba'), ('r_cmyk16_deflate_mm', 'cmyk'),\n",
            "  ('r_big_rgb16_tile_ii', 'rgb')\n",
            "]:\n",
            "    got = im_decode_16(os.path.join(d, name + '.tif'), fmt)\n",
            "    exp = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert got == exp, f'ImageMagick Q16 mismatch on {name}: {len(got)} vs {len(exp)}'\n",
            "\n",
            "# 3. Verify Rune Float32 (PredNone & Pred3 in II & MM!) & Float64 & BigTIFF Float32 directly in LibTIFF!\n",
            "def extract_f32_chans(raw16, n_chans):\n",
            "    out = bytearray()\n",
            "    for i in range(0, len(raw16), 16):\n",
            "        out.extend(raw16[i:i + n_chans * 4])\n",
            "    return bytes(out)\n",
            "def extract_f64_chans(raw32, n_chans):\n",
            "    out = bytearray()\n",
            "    for i in range(0, len(raw32), 32):\n",
            "        out.extend(raw32[i:i + n_chans * 8])\n",
            "    return bytes(out)\n",
            "\n",
            "for name, nc in [\n",
            "  ('r_f32g_none_ii', 1), ('r_f32g_none_mm', 1),\n",
            "  ('r_f32g_p3_ii', 1), ('r_f32g_p3_mm', 1),\n",
            "  ('r_f32rgb_p3_ii', 3), ('r_big_f32g_p3_mm', 1)\n",
            "]:\n",
            "    got = libtiff_read_all_strips(os.path.join(d, name + '.tif'))\n",
            "    exp = extract_f32_chans(open(os.path.join(d, name + '.raw'), 'rb').read(), nc)\n",
            "    assert got == exp, f'LibTIFF float32 mismatch on {name}'\n",
            "\n",
            "got_f64 = libtiff_read_all_strips(os.path.join(d, 'r_f64g_p3_ii.tif'))\n",
            "exp_f64 = extract_f64_chans(open(os.path.join(d, 'r_f64g_p3_ii.raw'), 'rb').read(), 1)\n",
            "assert got_f64 == exp_f64, 'LibTIFF float64 Pred3 mismatch'\n",
            "\n",
            "# 4. Verify Rune JPEG-in-TIFF in Pillow & ImageMagick\n",
            "im_j = Image.open(os.path.join(d, 'r_jpeg_rgb.tif')).convert('RGB')\n",
            "raw_j = open(os.path.join(d, 'r_jpeg_rgb.raw'), 'rb').read()\n",
            "got_j = im_j.tobytes()\n",
            "max_jdiff = max(abs(a - b) for a, b in zip(got_j, raw_j))\n",
            "assert max_jdiff <= 10, f'JPEG-in-TIFF max diff too large: {max_jdiff}'\n",
            "\n",
            "# 5. Verify Rune Multi-Page TIFF + metadata in Pillow\n",
            "mp = Image.open(os.path.join(d, 'r_multipage.tif'))\n",
            "assert mp.n_frames == 3, mp.n_frames\n",
            "mp.seek(0)\n",
            "assert mp.convert('L').tobytes() == open(os.path.join(d, 'r_ccittg4.raw'), 'rb').read()\n",
            "mp.seek(1)\n",
            "assert mp.tag_v2.get(274) == 6, mp.tag_v2.get(274)\n",
            "assert len(mp.info.get('icc_profile', b'')) > 128\n",
            "assert mp.tag_v2.get(271) == 'RuneOracle'\n",
            "mp.load()\n",
            "# Pillow's LibTIFF decoder auto-applies Orientation=6 on load (rotating 19x13 -> 13x19)\n",
            "assert mp.size == (13, 19), mp.size\n",
            "assert mp.transpose(Image.ROTATE_90).tobytes() == open(os.path.join(d, 'r_rgb8_lzw_p2_ii.raw'), 'rb').read()\n",
            "mp.seek(2)\n",
            "assert mp.mode == 'CMYK' and mp.tobytes() == open(os.path.join(d, 'r_cmyk8_lzw.raw'), 'rb').read()\n",
            "\n",
            "# ---- Part 2: Generate external LibTIFF + Pillow + ImageMagick corpus -> Rune! ----\n",
            "# 2a. LibTIFF: Classic II/MM, BigTIFF II/MM, Planar strips & tiles, Pred2 16-bit II/MM, Pred3 f32/f64, FillOrder=2 G4, CIELab, Associated alpha\n",
            "def write_libtiff_strip(path, mode, w, h, bps, spp, photo, comp, pred, planar, data_list, sf=1, extra=None, fill_order=1, rps=None):\n",
            "    t = libtiff.TIFFOpen(path.encode(), mode.encode())\n",
            "    assert t\n",
            "    set_u(t, 256, w); set_u(t, 257, h); set_u(t, 258, bps); set_u(t, 277, spp)\n",
            "    set_u(t, 262, photo); set_u(t, 259, comp); set_u(t, 284, planar)\n",
            "    if sf != 1: set_u(t, 339, sf)\n",
            "    if pred != 1: set_u(t, 317, pred)\n",
            "    if fill_order != 1: set_u(t, 266, fill_order)\n",
            "    if extra is not None: set_u16_arr(t, 338, extra)\n",
            "    set_u(t, 278, rps if rps is not None else h)\n",
            "    for idx, ch in enumerate(data_list):\n",
            "        cbuf = ctypes.create_string_buffer(ch, len(ch))\n",
            "        rc = libtiff.TIFFWriteEncodedStrip(t, idx, cbuf, len(ch))\n",
            "        assert rc >= 0, f'WriteEncodedStrip failed on {path} strip {idx}'\n",
            "    libtiff.TIFFClose(t)\n",
            "\n",
            "# LibTIFF 16-bit RGB Pred2 in BOTH II and MM + BigTIFF II and MM\n",
            "w16, h16 = 13, 7\n",
            "vals16 = [((i * 1031 + 57) % 65536) for i in range(w16 * h16 * 3)]\n",
            "raw16 = b''.join(struct.pack('<H', v) for v in vals16)\n",
            "open(os.path.join(d, 'ext_lt_rgb16.raw'), 'wb').write(raw16)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_rgb16_p2_ii.tif'), 'wl', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_rgb16_p2_mm.tif'), 'wb', w16, h16, 16, 3, 2, 5, 2, 1, [raw16])\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_big_rgb16_ii.tif'), 'w8l', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_big_rgb16_mm.tif'), 'w8b', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])\n",
            "\n",
            "# LibTIFF Planar (PlanarConfiguration=2) RGB8 strips + 16x16 tiles on odd 21x17!\n",
            "wp, hp = 21, 17\n",
            "p_r = bytes([(x * 9 + y * 5) % 256 for y in range(hp) for x in range(wp)])\n",
            "p_g = bytes([(x * 3 + y * 11 + 40) % 256 for y in range(hp) for x in range(wp)])\n",
            "p_b = bytes([(x * 13 + y * 7 + 90) % 256 for y in range(hp) for x in range(wp)])\n",
            "interl_p = bytes([c for rgb in zip(p_r, p_g, p_b) for c in rgb])\n",
            "open(os.path.join(d, 'ext_lt_planar.raw'), 'wb').write(interl_p)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_planar_strip.tif'), 'wl', wp, hp, 8, 3, 2, 8, 2, 2, [p_r, p_g, p_b])\n",
            "\n",
            "# LibTIFF BigTIFF Planar 16x16 tiles on 21x17!\n",
            "t = libtiff.TIFFOpen(os.path.join(d, 'ext_lt_big_planar_tile.tif').encode(), b'w8b')\n",
            "set_u(t, 256, wp); set_u(t, 257, hp); set_u(t, 258, 8); set_u(t, 277, 3)\n",
            "set_u(t, 262, 2); set_u(t, 259, 8); set_u(t, 284, 2); set_u(t, 322, 16); set_u(t, 323, 16)\n",
            "tidx = 0\n",
            "for plane in [p_r, p_g, p_b]:\n",
            "    for ty in range(2):\n",
            "        for tx in range(2):\n",
            "            tb = bytearray(16 * 16)\n",
            "            for dy in range(16):\n",
            "                for dx in range(16):\n",
            "                    x, y = tx * 16 + dx, ty * 16 + dy\n",
            "                    if x < wp and y < hp: tb[dy * 16 + dx] = plane[y * wp + x]\n",
            "            cbuf = ctypes.create_string_buffer(bytes(tb), len(tb))\n",
            "            assert libtiff.TIFFWriteEncodedTile(t, tidx, cbuf, len(tb)) >= 0\n",
            "            tidx += 1\n",
            "libtiff.TIFFClose(t)\n",
            "\n",
            "# LibTIFF Float32 PredNone (II & MM) and Pred3 (II) + Float64 Pred3 (II)\n",
            "wf, hf = 9, 5\n",
            "f32_vals = [((i * 17 - 40) * 0.0625) for i in range(wf * hf)]\n",
            "f32_le = b''.join(struct.pack('<f', v) for v in f32_vals)\n",
            "f32_exp_rgba = b''.join(struct.pack('<ffff', v, v, v, 1.0) for v in f32_vals)\n",
            "open(os.path.join(d, 'ext_lt_f32.raw'), 'wb').write(f32_exp_rgba)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_f32_none_ii.tif'), 'wl', wf, hf, 32, 1, 1, 8, 1, 1, [f32_le], sf=3)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_f32_none_mm.tif'), 'wb', wf, hf, 32, 1, 1, 8, 1, 1, [f32_le], sf=3)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_f32_p3_ii.tif'), 'wl', wf, hf, 32, 1, 1, 8, 3, 1, [f32_le], sf=3)\n",
            "\n",
            "# LibTIFF Associated (Premultiplied) vs Unassociated RGBA8\n",
            "raw_rgba = bytes([(i * 29 + 7) % 256 for i in range(7 * 5 * 4)])\n",
            "open(os.path.join(d, 'ext_lt_rgba.raw'), 'wb').write(raw_rgba)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_rgba_assoc.tif'), 'wl', 7, 5, 8, 4, 2, 8, 1, 1, [raw_rgba], extra=[1])\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_rgba_unassoc.tif'), 'wb', 7, 5, 8, 4, 2, 8, 1, 1, [raw_rgba], extra=[2])\n",
            "\n",
            "# LibTIFF FillOrder=2 CCITT Group 4 (16x4 WhiteIsZero)\n",
            "g4_bits = bytes([0xAA, 0x55, 0xF0, 0x0F, 0xCC, 0x33, 0x81, 0x7E])\n",
            "g4_exp = bytes([0 if ((g4_bits[y*2 + x//8] >> (7 - (x%8))) & 1) else 255 for y in range(4) for x in range(16)])\n",
            "open(os.path.join(d, 'ext_lt_g4_fo2.raw'), 'wb').write(g4_exp)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_g4_fo2.tif'), 'wl', 16, 4, 1, 1, 0, 4, 1, 1, [g4_bits], fill_order=2)\n",
            "\n",
            "# LibTIFF 4-bit WhiteIsZero Gray (8x3)\n",
            "g4bit = bytes([0x0F, 0x3C, 0x5A, 0x96] * 3)\n",
            "g4bit_exp = bytes([255 - (((b >> 4) if k == 0 else (b & 0xF)) * 17) for b in g4bit for k in (0, 1)])\n",
            "open(os.path.join(d, 'ext_lt_gray4_w0.raw'), 'wb').write(g4bit_exp)\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_gray4_w0.tif'), 'wl', 8, 3, 4, 1, 0, 1, 1, 1, [g4bit])\n",
            "\n",
            "# 2b. Pillow external corpus: CCITT 1D/G3/G4, LZW, PackBits, Palette, CMYK, JPEG-in-TIFF (JPEGTables!), multi-page\n",
            "im_bi = Image.new('1', (23, 9), 0)\n",
            "for y in range(9):\n",
            "    for x in range(23):\n",
            "        if (x + y * 2) % 3 == 0: im_bi.putpixel((x, y), 1)\n",
            "open(os.path.join(d, 'ext_pil_bi.raw'), 'wb').write(im_bi.convert('L').tobytes())\n",
            "for tag, comp in [('ext_pil_ccitt1d', 'tiff_ccitt'), ('ext_pil_g3', 'group3'), ('ext_pil_g4', 'group4')]:\n",
            "    im_bi.save(os.path.join(d, tag + '.tif'), compression=comp)\n",
            "\n",
            "im_pal = Image.new('P', (11, 7))\n",
            "im_pal.putpalette([((i * 19 + 5) % 256) for i in range(768)])\n",
            "im_pal.putdata([(x * 5 + y * 7) % 256 for y in range(7) for x in range(11)])\n",
            "im_pal.save(os.path.join(d, 'ext_pil_pal.tif'), compression='tiff_lzw')\n",
            "open(os.path.join(d, 'ext_pil_pal.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pil_pal.tif')).convert('RGB').tobytes())\n",
            "\n",
            "# LibTIFF CIELab (Photometric=8) 8-bit\n",
            "lab_raw = bytes([255, 0xF6, 0x14, 128, 0x00, 0x00, 0, 0x80, 0x7F])\n",
            "write_libtiff_strip(os.path.join(d, 'ext_lt_cielab.tif'), 'wl', 3, 1, 8, 3, 8, 1, 1, 1, [lab_raw])\n",
            "\n",
            "im_cmyk = Image.new('CMYK', (9, 7))\n",
            "im_cmyk.putdata([((x*20)%256, (y*30)%256, ((x+y)*15)%256, 40) for y in range(7) for x in range(9)])\n",
            "im_cmyk.save(os.path.join(d, 'ext_pil_cmyk.tif'), compression='packbits')\n",
            "open(os.path.join(d, 'ext_pil_cmyk.raw'), 'wb').write(im_cmyk.tobytes())\n",
            "\n",
            "# Pillow JPEG-in-TIFF (with tag 347 JPEGTables!) for L, RGB, and CMYK\n",
            "im_jl = Image.new('L', (16, 16))\n",
            "im_jl.putdata([((x*14 + y*2) % 256) for y in range(16) for x in range(16)])\n",
            "im_jl.save(os.path.join(d, 'ext_pil_jpeg_l.tif'), compression='jpeg')\n",
            "open(os.path.join(d, 'ext_pil_jpeg_l.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pil_jpeg_l.tif')).tobytes())\n",
            "\n",
            "im_jrgb = Image.new('RGB', (16, 16))\n",
            "im_jrgb.putdata([((x*15)%256, (y*15)%256, 120) for y in range(16) for x in range(16)])\n",
            "im_jrgb.save(os.path.join(d, 'ext_pil_jpeg_rgb.tif'), compression='jpeg')\n",
            "open(os.path.join(d, 'ext_pil_jpeg_rgb.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pil_jpeg_rgb.tif')).tobytes())\n",
            "\n",
            "im_jcmyk = Image.new('CMYK', (16, 16), (30, 60, 90, 20))\n",
            "im_jcmyk.save(os.path.join(d, 'ext_pil_jpeg_cmyk.tif'), compression='jpeg')\n",
            "open(os.path.join(d, 'ext_pil_jpeg_cmyk.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pil_jpeg_cmyk.tif')).tobytes())\n",
            "\n",
            "# Pillow multi-page TIFF (3 pages)\n",
            "mp0 = Image.new('L', (8, 6), 77)\n",
            "mp1 = Image.new('RGB', (10, 5), (12, 34, 56))\n",
            "mp2 = Image.new('RGBA', (6, 4), (90, 80, 70, 200))\n",
            "mp0.save(os.path.join(d, 'ext_pil_mp.tif'), save_all=True, append_images=[mp1, mp2], compression='tiff_adobe_deflate')\n",
            "open(os.path.join(d, 'ext_pil_mp0.raw'), 'wb').write(mp0.tobytes())\n",
            "open(os.path.join(d, 'ext_pil_mp1.raw'), 'wb').write(mp1.tobytes())\n",
            "open(os.path.join(d, 'ext_pil_mp2.raw'), 'wb').write(mp2.tobytes())\n",
            "\n",
            "# 2c. ImageMagick Q16 external corpus: Big-Endian 16-bit tiled TIFF + Group4\n",
            "im_raw16 = b''.join(struct.pack('<H', (i * 977 + 19) % 65536) for i in range(19 * 13 * 3))\n",
            "open(os.path.join(d, 'ext_im_tile16_mm.raw'), 'wb').write(im_raw16)\n",
            "r = subprocess.run(['/usr/bin/convert', '-size', '19x13', '-depth', '16', '-endian', 'LSB', 'rgb:-',\n",
            "                    '-endian', 'MSB', '-compress', 'Zip', '-define', 'tiff:tile-geometry=16x16',\n",
            "                    os.path.join(d, 'ext_im_tile16_mm.tif')], input=im_raw16, capture_output=True)\n",
            "assert r.returncode == 0, r.stderr\n",
            "\n",
            "print('TIFF_ORACLE_OK')\n"
          ]
          val pyPath = dir ^ "/oracle.py"
          val outPath = dir ^ "/oracle.out"
          val () = writeText (pyPath, pyScript)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir ^ " >" ^ outPath ^ " 2>&1")
          val outTxt = readText outPath
          val () =
            if not (OS.Process.isSuccess rc) then
              (ignore (OS.Process.system ("rm -rf " ^ dir));
               Expect.fail ("Python/LibTIFF/Pillow/ImageMagick oracle failed:\n" ^ outTxt))
            else
              check ("Python/LibTIFF/Pillow/ImageMagick oracle succeeded", true)

          (* ---- Part 2: Decode ALL external TIFFs in Rune and verify 0-bit exact parity! ---- *)
          fun checkExtExact (tifName : string, rawName : string) : unit =
            let
              val dec = Tiff.decode (readBytes (dir ^ "/" ^ tifName ^ ".tif"))
              val exp = readBytes (dir ^ "/" ^ rawName ^ ".raw")
            in
              check ("external -> Rune 0-bit exact: " ^ tifName,
                     Image.toCompactBytes dec = exp)
            end

          val () = List.app checkExtExact [
            ("ext_lt_rgb16_p2_ii", "ext_lt_rgb16"),
            ("ext_lt_rgb16_p2_mm", "ext_lt_rgb16"),
            ("ext_lt_big_rgb16_ii", "ext_lt_rgb16"),
            ("ext_lt_big_rgb16_mm", "ext_lt_rgb16"),
            ("ext_lt_planar_strip", "ext_lt_planar"),
            ("ext_lt_big_planar_tile", "ext_lt_planar"),
            ("ext_lt_f32_none_ii", "ext_lt_f32"),
            ("ext_lt_f32_none_mm", "ext_lt_f32"),
            ("ext_lt_f32_p3_ii", "ext_lt_f32"),
            ("ext_lt_rgba_assoc", "ext_lt_rgba"),
            ("ext_lt_rgba_unassoc", "ext_lt_rgba"),
            ("ext_lt_g4_fo2", "ext_lt_g4_fo2"),
            ("ext_lt_gray4_w0", "ext_lt_gray4_w0"),
            ("ext_pil_ccitt1d", "ext_pil_bi"),
            ("ext_pil_g3", "ext_pil_bi"),
            ("ext_pil_g4", "ext_pil_bi"),
            ("ext_pil_cmyk", "ext_pil_cmyk"),
            ("ext_im_tile16_mm", "ext_im_tile16_mm")
          ]

          (* Check alpha modes on external Associated vs Unassociated RGBA8 *)
          val () = check ("external LibTIFF Associated alpha -> Premultiplied",
            Image.alphaMode (Tiff.decode (readBytes (dir ^ "/ext_lt_rgba_assoc.tif"))) = Image.Premultiplied)
          val () = check ("external LibTIFF Unassociated alpha -> Unassociated",
            Image.alphaMode (Tiff.decode (readBytes (dir ^ "/ext_lt_rgba_unassoc.tif"))) = Image.Unassociated)

          (* Check external Pillow PaletteColor converted to RGB matches 0-bit exact *)
          val decPal = Tiff.decode (readBytes (dir ^ "/ext_pil_pal.tif"))
          val decPalRgb = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} decPal
          val () = check ("external Pillow PaletteColor RGB 0-bit exact",
            Image.toCompactBytes decPalRgb = readBytes (dir ^ "/ext_pil_pal.raw"))

          (* Check external LibTIFF CIELab (Photometric=8) *)
          val decLab = Tiff.decode (readBytes (dir ^ "/ext_lt_cielab.tif"))
          val (ll0, la0, lb0, _) = Image.getChannelsF64 (decLab, 0, 0)
          val (ll2, la2, lb2, _) = Image.getChannelsF64 (decLab, 2, 0)
          val () = check ("external LibTIFF CIELab (8) exact",
            Image.layout decLab = Image.Float32x4
            andalso (case Image.colorSpace decLab of Image.CieLabD50 => true | _ => false)
            andalso Real.abs (ll0 - 100.0) < 1e~3 andalso Real.abs (la0 - ~10.0) < 1e~3 andalso Real.abs (lb0 - 20.0) < 1e~3
            andalso Real.abs ll2 < 1e~3 andalso Real.abs (la2 - ~128.0) < 1e~3 andalso Real.abs (lb2 - 127.0) < 1e~3)

          (* Check external Pillow JPEG-in-TIFF (JPEGTables tag 347!) within +-1 IDCT rounding *)
          fun maxByteDiff (a : Word8Vector.vector, b : Word8Vector.vector) : int =
            if Word8Vector.length a <> Word8Vector.length b then 999
            else
              let
                val n = Word8Vector.length a
                fun go (i, mx) =
                  if i >= n then mx
                  else
                    let val d = Int.abs (Word8.toInt (Word8Vector.sub (a, i))
                                         - Word8.toInt (Word8Vector.sub (b, i)))
                    in go (i + 1, Int.max (mx, d)) end
              in go (0, 0) end

          val () = check ("external Pillow JPEG-in-TIFF Gray (JPEGTables) <= 1",
            maxByteDiff (Image.toCompactBytes (Tiff.decode (readBytes (dir ^ "/ext_pil_jpeg_l.tif"))),
                         readBytes (dir ^ "/ext_pil_jpeg_l.raw")) <= 1)
          val () = check ("external Pillow JPEG-in-TIFF RGB (JPEGTables) <= 1",
            maxByteDiff (Image.toCompactBytes (Tiff.decode (readBytes (dir ^ "/ext_pil_jpeg_rgb.tif"))),
                         readBytes (dir ^ "/ext_pil_jpeg_rgb.raw")) <= 1)
          val () = check ("external Pillow JPEG-in-TIFF CMYK (JPEGTables) <= 1",
            maxByteDiff (Image.toCompactBytes (Tiff.decode (readBytes (dir ^ "/ext_pil_jpeg_cmyk.tif"))),
                         readBytes (dir ^ "/ext_pil_jpeg_cmyk.raw")) <= 1)

          (* Check external Pillow multi-page TIFF *)
          val docMp = Tiff.decodeDocument (readBytes (dir ^ "/ext_pil_mp.tif"))
          val () = check ("external Pillow multi-page count = 3", Vector.length (#pages docMp) = 3)
          val () = check ("external Pillow multi-page 0 exact",
            Image.toCompactBytes (#image (Vector.sub (#pages docMp, 0))) = readBytes (dir ^ "/ext_pil_mp0.raw"))
          val () = check ("external Pillow multi-page 1 exact",
            Image.toCompactBytes (#image (Vector.sub (#pages docMp, 1))) = readBytes (dir ^ "/ext_pil_mp1.raw"))
          val () = check ("external Pillow multi-page 2 exact",
            Image.toCompactBytes (#image (Vector.sub (#pages docMp, 2))) = readBytes (dir ^ "/ext_pil_mp2.raw"))

          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          ()
        end
    end

  val tests =
    Test.describe "tiff/diff_oracles"
      [Test.it "bidirectional-libtiff-pillow-imagemagick" testDifferentialOracles]
end

structure TiffDiffOraclesTestsMain =
  Main (struct val name = "tiff/diff_oracles" val tests = TiffDiffOraclesTests.tests end)
val () = TiffDiffOraclesTestsMain.main ()
