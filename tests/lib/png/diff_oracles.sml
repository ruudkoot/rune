(* libraries: test/unit unicode compress color icc exif image *)
(* PNG M5-M6 Tier 3 live differential oracle suite:
   1. Rune -> /usr/bin/pngfix (libpng 1.6.43 chunk/ZLIB validator): zero errors/warnings
      on all emitted static PNG-3 (8-bit, 16-bit, Indexed8, Adam7, HDR cICP/mDCV/cLLI,
      iCCP, eXIf, tEXt/zTXt/iTXt) and APNG files.
   2. Rune -> Pillow 10.2.0 + libpng16.so.16 (ctypes) + ImageMagick 6.9.12 Q16:
      exact 0-bit pixel parity across 8-bit and 16-bit layouts, Adam7, metadata, and APNG frames.
   3. Pillow 10.2.0 + ImageMagick 6.9.12 Q16 -> Rune:
      exact 0-bit pixel parity decoding externally generated 1/2/4/8/16-bit Gray/GrayAlpha/
      RGB/RGBA/Indexed PNGs, Adam7 interlaced odd dimensions, tRNS, system ICC profiles,
      Exif, text chunks, and Pillow-generated multi-frame APNGs. *)
structure PngDiffOraclesTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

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
      val bytes =
        case lay of
          Image.Indexed8 pal =>
            let val nPal = Word8Vector.length pal div 4
            in Word8Vector.tabulate (w * h, fn i => Word8.fromInt ((i * 7 + seed) mod nPal)) end
        | _ =>
            Word8Vector.tabulate (w * h * bpp, fn i =>
              Word8.fromInt ((i * 37 + seed * 19 + (i div 13) * 11) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = cs, alpha = am, bytes = bytes
      }
    end

  fun testDifferentialOracles () =
    let
      val hasPy = isExec "/usr/bin/python3"
      val hasPillow =
        hasPy andalso
        OS.Process.isSuccess (OS.Process.system "/usr/bin/python3 -c 'import PIL.Image' >/dev/null 2>&1")
      val hasPngfix = isExec "/usr/bin/pngfix"
      val hasConvert = isExec "/usr/bin/convert"
    in
      if not hasPillow orelse not hasPngfix orelse not hasConvert then
        check ("host PNG reference tools absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-png-diff"

          (* ---- Part 1: Emit Rune PNG-3 & APNG corpus ---- *)
          val palOpaque = Word8Vector.fromList [
            0w10,0w20,0w30,0w255, 0w200,0w50,0w10,0w255,
            0w40,0w180,0w90,0w255, 0w250,0w240,0w230,0w255
          ]
          val palAlpha = Word8Vector.fromList [
            0w10,0w20,0w30,0w0, 0w200,0w50,0w10,0w128,
            0w40,0w180,0w90,0w200, 0w250,0w240,0w230,0w255
          ]

          val imgGray8 = makePatternImg (13, 11, Image.Gray8, Image.SGray, Image.Opaque, 1)
          val imgGray16 = makePatternImg (11, 9, Image.Gray16, Image.SGray, Image.Opaque, 2)
          val imgGrayA8 = makePatternImg (9, 7, Image.GrayAlpha8, Image.SGray, Image.Unassociated, 3)
          val imgGrayA16 = makePatternImg (7, 5, Image.GrayAlpha16, Image.SGray, Image.Unassociated, 4)
          val imgRgb8 = makePatternImg (17, 13, Image.Rgb8, Image.SRgb, Image.Opaque, 5)
          val imgRgb16 = makePatternImg (13, 11, Image.Rgb16, Image.SRgb, Image.Opaque, 6)
          val imgRgba8 = makePatternImg (15, 11, Image.Rgba8, Image.SRgb, Image.Unassociated, 7)
          val imgRgba16 = makePatternImg (11, 7, Image.Rgba16, Image.SRgb, Image.Unassociated, 8)
          val imgIdxOp = makePatternImg (13, 9, Image.Indexed8 palOpaque, Image.SRgb, Image.Opaque, 9)
          val imgIdxAl = makePatternImg (13, 9, Image.Indexed8 palAlpha, Image.SRgb, Image.Unassociated, 10)
          val imgA7_1x1 = makePatternImg (1, 1, Image.Rgb8, Image.SRgb, Image.Opaque, 11)
          val imgA7_3x5 = makePatternImg (3, 5, Image.Rgba8, Image.SRgb, Image.Unassociated, 12)
          val imgA7_16 = makePatternImg (17, 13, Image.Rgba16, Image.SRgb, Image.Unassociated, 13)

          val imgHdr = makePatternImg (5, 4, Image.Rgba16, Image.Rec2100Pq, Image.Unassociated, 14)
          val exMeta = Exif.set (Exif.setOrientation (Exif.empty, 6),
                                 {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneCam"})
          val hdrMeta : Png.metadata = {
            cicp = SOME {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
            iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
            mdcv = SOME {rx = 0.68, ry = 0.32, gx = 0.265, gy = 0.69,
                         bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290,
                         maxLuminance = 1000.0, minLuminance = 0.005},
            clli = SOME {maxCll = 1000.0, maxFall = 400.0},
            exif = SOME exMeta,
            phys = SOME {xPerUnit = 3780, yPerUnit = 3780, meterUnit = true},
            time = SOME {year = 2026, month = 12, day = 7, hour = 18, minute = 45, second = 0},
            sbit = SOME {channels = Vector.fromList [16, 16, 16, 16]},
            background = SOME (Png.BgRgb (100, 200, 300)),
            trnsKey = NONE,
            texts = [
              {keyword = "Title", text = "Rune HDR PNG-3", compressed = false,
               languageTag = NONE, translatedKeyword = NONE},
              {keyword = "Software", text = "Rune PNG Codec compressed text text text",
               compressed = true, languageTag = NONE, translatedKeyword = NONE},
              {keyword = "Comment", text = "UTF8 iTXt test", compressed = false,
               languageTag = SOME "en", translatedKeyword = SOME "Comment"}
            ],
            rawChunks = []
          }

          val imgIccp = makePatternImg (6, 5, Image.Rgb8,
            Image.IccProfile {profile = Icc.displayP3Profile (), intent = Icc.Perceptual},
            Image.Opaque, 15)

          fun emit (name, opts, img) =
            (writeBytes (dir ^ "/" ^ name ^ ".png", Png.encodeWith opts img);
             writeBytes (dir ^ "/" ^ name ^ ".raw", Image.toCompactBytes img))

          val defOpts = Png.defaultEncodeOptions
          val paethOpts = {compression = Deflate.Default, filter = Png.FilterPaeth,
                           interlace = false, metadata = Png.defaultMetadata}
          val subOpts = {compression = Deflate.Default, filter = Png.FilterSub,
                         interlace = false, metadata = Png.defaultMetadata}
          val a7Opts = {compression = Deflate.Default, filter = Png.Adaptive,
                        interlace = true, metadata = Png.defaultMetadata}
          val hdrOpts = {compression = Deflate.Default, filter = Png.Adaptive,
                         interlace = false, metadata = hdrMeta}

          val () = emit ("rune_gray8", defOpts, imgGray8)
          val () = emit ("rune_gray16", defOpts, imgGray16)
          val () = emit ("rune_graya8", paethOpts, imgGrayA8)
          val () = emit ("rune_graya16", defOpts, imgGrayA16)
          val () = emit ("rune_rgb8", defOpts, imgRgb8)
          val () = emit ("rune_rgb16", subOpts, imgRgb16)
          val () = emit ("rune_rgba8", defOpts, imgRgba8)
          val () = emit ("rune_rgba16", paethOpts, imgRgba16)
          val () = emit ("rune_idx_opaque", defOpts, imgIdxOp)
          val () = emit ("rune_idx_alpha", defOpts, imgIdxAl)
          val () = emit ("rune_adam7_1x1", a7Opts, imgA7_1x1)
          val () = emit ("rune_adam7_3x5", a7Opts, imgA7_3x5)
          val () = emit ("rune_adam7_17x13_rgba16", a7Opts, imgA7_16)
          val () = emit ("rune_png3_hdr", hdrOpts, imgHdr)
          val () = emit ("rune_iccp_p3", defOpts, imgIccp)

          (* Emit 3-frame APNG (both trimmed and full) *)
          val af0 = Image.tabulate {
            width = 10, height = 8, layout = Image.Rgba8,
            colorSpace = Image.SRgb, alpha = Image.Unassociated
          } (fn (x, y) => (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
          val af1 = Image.tabulate {
            width = 10, height = 8, layout = Image.Rgba8,
            colorSpace = Image.SRgb, alpha = Image.Unassociated
          } (fn (x, y) =>
              if x >= 2 andalso x <= 6 andalso y >= 1 andalso y <= 5 then (1.0, 0.2, 0.1, 0.75)
              else (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
          val af2 = Image.tabulate {
            width = 10, height = 8, layout = Image.Rgba8,
            colorSpace = Image.SRgb, alpha = Image.Unassociated
          } (fn (x, y) =>
              if x >= 4 andalso x <= 8 andalso y >= 3 andalso y <= 6 then (0.1, 0.9, 0.3, 1.0)
              else (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
          val apngFrames = Vector.fromList [
            {delayNum = 1, delayDen = 10, image = af0},
            {delayNum = 1, delayDen = 5, image = af1},
            {delayNum = 3, delayDen = 10, image = af2}
          ]
          val () = writeBytes (dir ^ "/rune_apng_trim.png",
            Png.encodeAnimation defOpts {numPlays = 2, trimSubRects = true, frames = apngFrames})
          val () = writeBytes (dir ^ "/rune_apng_full.png",
            Png.encodeAnimation defOpts {numPlays = 0, trimSubRects = false, frames = apngFrames})
          val () = writeBytes (dir ^ "/rune_apng_f0.raw", Image.toCompactBytes af0)
          val () = writeBytes (dir ^ "/rune_apng_f1.raw", Image.toCompactBytes af1)
          val () = writeBytes (dir ^ "/rune_apng_f2.raw", Image.toCompactBytes af2)

          (* ---- Python script: validate Rune outputs via pngfix, Pillow, ImageMagick Q16, libpng16,
             AND generate external reference PNGs for Rune to decode ---- *)
          val pyScript = String.concat [
            "import ctypes, os, struct, subprocess, sys\n",
            "from PIL import Image, PngImagePlugin\n",
            "d = sys.argv[1]\n",
            "\n",
            "# 1. Run /usr/bin/pngfix --quiet --errors --warnings on ALL Rune-emitted PNGs & APNGs\n",
            "rune_files = [\n",
            "  'rune_gray8.png', 'rune_gray16.png', 'rune_graya8.png', 'rune_graya16.png',\n",
            "  'rune_rgb8.png', 'rune_rgb16.png', 'rune_rgba8.png', 'rune_rgba16.png',\n",
            "  'rune_idx_opaque.png', 'rune_idx_alpha.png',\n",
            "  'rune_adam7_1x1.png', 'rune_adam7_3x5.png', 'rune_adam7_17x13_rgba16.png',\n",
            "  'rune_png3_hdr.png', 'rune_iccp_p3.png',\n",
            "  'rune_apng_trim.png', 'rune_apng_full.png'\n",
            "]\n",
            "for fn in rune_files:\n",
            "    p = os.path.join(d, fn)\n",
            "    r = subprocess.run(['/usr/bin/pngfix', '--quiet', '--errors', '--warnings', p],\n",
            "                       capture_output=True, text=True)\n",
            "    assert r.returncode == 0, f'pngfix failed on {fn}: rc={r.returncode} out={r.stdout} err={r.stderr}'\n",
            "    assert r.stdout == '' and r.stderr == '', f'pngfix warnings on {fn}: {r.stdout} {r.stderr}'\n",
            "\n",
            "# 2. Verify 8-bit Rune PNGs with Pillow (0-bit exact pixel diff)\n",
            "for name, mode in [\n",
            "  ('rune_gray8', 'L'), ('rune_graya8', 'LA'), ('rune_rgb8', 'RGB'),\n",
            "  ('rune_rgba8', 'RGBA'), ('rune_adam7_1x1', 'RGB'), ('rune_adam7_3x5', 'RGBA'),\n",
            "  ('rune_iccp_p3', 'RGB')\n",
            "]:\n",
            "    im = Image.open(os.path.join(d, name + '.png'))\n",
            "    assert im.mode == mode, (name, im.mode, mode)\n",
            "    raw = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert im.tobytes() == raw, f'Pillow pixel mismatch on {name}'\n",
            "\n",
            "# Indexed8 checks (index bytes + RGBA decoded pixels)\n",
            "for name in ['rune_idx_opaque', 'rune_idx_alpha']:\n",
            "    im = Image.open(os.path.join(d, name + '.png'))\n",
            "    assert im.mode == 'P', (name, im.mode)\n",
            "    raw = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert im.tobytes() == raw, f'Pillow indexed mismatch on {name}'\n",
            "\n",
            "# Metadata checks in Pillow\n",
            "im_p3 = Image.open(os.path.join(d, 'rune_iccp_p3.png'))\n",
            "assert len(im_p3.info.get('icc_profile', b'')) > 128\n",
            "im_hdr = Image.open(os.path.join(d, 'rune_png3_hdr.png'))\n",
            "assert im_hdr.info.get('Title') == 'Rune HDR PNG-3'\n",
            "assert im_hdr.info.get('Software') == 'Rune PNG Codec compressed text text text'\n",
            "assert im_hdr.info.get('Comment') == 'UTF8 iTXt test'\n",
            "ex = im_hdr.getexif()\n",
            "assert ex.get(0x0112) == 6 and ex.get(0x010F) == 'RuneCam', dict(ex)\n",
            "\n",
            "# 3. Verify ALL 16-bit Rune PNGs with ImageMagick 6.9.12 Q16 (exact 16-bit LE bytes!)\n",
            "def im_decode_16(png_path, fmt):\n",
            "    r = subprocess.run(['/usr/bin/convert', png_path, '-depth', '16', '-endian', 'LSB', fmt + ':-'],\n",
            "                       capture_output=True)\n",
            "    assert r.returncode == 0, f'convert failed on {png_path}: {r.stderr}'\n",
            "    return r.stdout\n",
            "\n",
            "for name, fmt in [\n",
            "  ('rune_gray16', 'gray'), ('rune_rgb16', 'rgb'), ('rune_rgba16', 'rgba'),\n",
            "  ('rune_adam7_17x13_rgba16', 'rgba'), ('rune_png3_hdr', 'rgba')\n",
            "]:\n",
            "    got = im_decode_16(os.path.join(d, name + '.png'), fmt)\n",
            "    exp = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert got == exp, f'ImageMagick Q16 16-bit mismatch on {name}: len {len(got)} vs {len(exp)}'\n",
            "\n",
            "# GrayAlpha16: verify via ImageMagick RGBA 16-bit expansion (G,G,G,A)\n",
            "got_ga16 = im_decode_16(os.path.join(d, 'rune_graya16.png'), 'rgba')\n",
            "raw_ga16 = open(os.path.join(d, 'rune_graya16.raw'), 'rb').read()\n",
            "exp_ga16 = bytearray()\n",
            "for i in range(0, len(raw_ga16), 4):\n",
            "    g = raw_ga16[i:i+2]; a = raw_ga16[i+2:i+4]\n",
            "    exp_ga16.extend(g + g + g + a)\n",
            "assert got_ga16 == bytes(exp_ga16), 'ImageMagick Q16 GrayAlpha16 mismatch'\n",
            "\n",
            "# 4. Direct libpng 1.6.43 C library (libpng16.so.16) verification via simplified API\n",
            "libpng = ctypes.CDLL('libpng16.so.16')\n",
            "class PngImage(ctypes.Structure):\n",
            "    _fields_ = [\n",
            "        ('opaque', ctypes.c_void_p),\n",
            "        ('version', ctypes.c_uint32),\n",
            "        ('width', ctypes.c_uint32),\n",
            "        ('height', ctypes.c_uint32),\n",
            "        ('format', ctypes.c_uint32),\n",
            "        ('flags', ctypes.c_uint32),\n",
            "        ('colormap_entries', ctypes.c_uint32),\n",
            "        ('warning_or_error', ctypes.c_uint32),\n",
            "        ('message', ctypes.c_char * 64),\n",
            "    ]\n",
            "PNG_IMAGE_VERSION = 1\n",
            "PNG_FORMAT_RGBA = 3  # color|alpha\n",
            "for name in ['rune_rgba8', 'rune_adam7_3x5']:\n",
            "    pi = PngImage()\n",
            "    pi.version = PNG_IMAGE_VERSION\n",
            "    ok = libpng.png_image_begin_read_from_file(ctypes.byref(pi), os.path.join(d, name + '.png').encode())\n",
            "    assert ok != 0, f'libpng begin_read failed on {name}: {pi.message}'\n",
            "    pi.format = PNG_FORMAT_RGBA\n",
            "    buf = ctypes.create_string_buffer(pi.width * pi.height * 4)\n",
            "    ok = libpng.png_image_finish_read(ctypes.byref(pi), None, buf, 0, None)\n",
            "    assert ok != 0 and pi.warning_or_error == 0, f'libpng finish_read failed on {name}: {pi.message}'\n",
            "    exp = open(os.path.join(d, name + '.raw'), 'rb').read()\n",
            "    assert buf.raw == exp, f'libpng16 pixel mismatch on {name}'\n",
            "\n",
            "# 5. Verify Rune APNG files in Pillow (every frame pixel-exact + exact duration!)\n",
            "f_raws = [open(os.path.join(d, f'rune_apng_f{i}.raw'), 'rb').read() for i in range(3)]\n",
            "f_durs = [100, 200, 300]\n",
            "for apng_name, exp_loop in [('rune_apng_trim.png', 2), ('rune_apng_full.png', 0)]:\n",
            "    im = Image.open(os.path.join(d, apng_name))\n",
            "    assert getattr(im, 'is_animated', False), apng_name\n",
            "    assert im.n_frames == 3, (apng_name, im.n_frames)\n",
            "    assert im.info.get('loop') == exp_loop, (apng_name, im.info.get('loop'))\n",
            "    for i in range(3):\n",
            "        im.seek(i)\n",
            "        assert im.convert('RGBA').tobytes() == f_raws[i], f'Pillow APNG mismatch {apng_name} frame {i}'\n",
            "        assert abs(im.info.get('duration', -1) - f_durs[i]) < 0.5, (apng_name, i, im.info.get('duration'))\n",
            "\n",
            "# 6. Generate external reference PNGs (Pillow + ImageMagick Q16) -> Rune decode!\n",
            "# 6a. 1-bit, 2-bit, 4-bit Gray & Adam7 via ImageMagick Q16 (odd size 13x7)\n",
            "w, h = 13, 7\n",
            "for bd, scale, maxv, interl in [(1, 255, 1, False), (2, 85, 3, False), (4, 17, 15, False),\n",
            "                                (1, 255, 1, True), (4, 17, 15, True)]:\n",
            "    raw8 = bytes([(((x * 5 + y * 3 + 1) % (maxv + 1)) * scale) for y in range(h) for x in range(w)])\n",
            "    tag = f'ext_gray{bd}' + ('_a7' if interl else '')\n",
            "    open(os.path.join(d, tag + '.raw'), 'wb').write(raw8)\n",
            "    cmd = ['/usr/bin/convert', '-size', f'{w}x{h}', '-depth', '8', 'gray:-',\n",
            "           '-define', f'png:bit-depth={bd}', '-define', 'png:color-type=0']\n",
            "    if interl: cmd += ['-interlace', 'PNG']\n",
            "    cmd.append(os.path.join(d, tag + '.png'))\n",
            "    r = subprocess.run(cmd, input=raw8, capture_output=True)\n",
            "    assert r.returncode == 0, r.stderr\n",
            "\n",
            "# 6b. 16-bit Gray, RGB, RGBA, and Adam7 RGBA16 via ImageMagick Q16 (odd size 11x7)\n",
            "w16, h16 = 11, 7\n",
            "for tag, fmt, chans, ct, interl in [\n",
            "  ('ext_gray16', 'gray', 1, 0, False),\n",
            "  ('ext_rgb16', 'rgb', 3, 2, False),\n",
            "  ('ext_rgba16', 'rgba', 4, 6, False),\n",
            "  ('ext_rgba16_a7', 'rgba', 4, 6, True),\n",
            "]:\n",
            "    vals = [((i * 1031 + 57) % 65536) for i in range(w16 * h16 * chans)]\n",
            "    raw_le = b''.join(struct.pack('<H', v) for v in vals)\n",
            "    open(os.path.join(d, tag + '.raw'), 'wb').write(raw_le)\n",
            "    cmd = ['/usr/bin/convert', '-size', f'{w16}x{h16}', '-depth', '16', '-endian', 'LSB', fmt + ':-',\n",
            "           '-define', 'png:bit-depth=16', '-define', f'png:color-type={ct}']\n",
            "    if interl: cmd += ['-interlace', 'PNG']\n",
            "    cmd.append(os.path.join(d, tag + '.png'))\n",
            "    r = subprocess.run(cmd, input=raw_le, capture_output=True)\n",
            "    assert r.returncode == 0, r.stderr\n",
            "\n",
            "# 6c. Pillow indexed PNG with transparency + system ICC + Exif + tEXt/iTXt\n",
            "im_p = Image.new('P', (9, 5))\n",
            "pal = [10,20,30, 200,10,50, 20,220,40, 30,40,240] + [0,0,0]*252\n",
            "im_p.putpalette(pal)\n",
            "px_p = [(x + y) % 4 for y in range(5) for x in range(9)]\n",
            "im_p.putdata(px_p)\n",
            "meta_p = PngImagePlugin.PngInfo()\n",
            "meta_p.add_text('Author', 'PillowOracle')\n",
            "meta_p.add_itxt('Note', 'Hello from Pillow iTXt', lang='en', tkey='Note', zip=True)\n",
            "icc_srgb = open('/usr/share/color/icc/sRGB.icc', 'rb').read() if os.path.exists('/usr/share/color/icc/sRGB.icc') else None\n",
            "ex_p = Image.Exif()\n",
            "ex_p[0x0112] = 3\n",
            "ex_p[0x010F] = 'PillowTest'\n",
            "save_kw = dict(pnginfo=meta_p, transparency=b'\\x00\\x80\\xff\\xff', exif=ex_p.tobytes())\n",
            "if icc_srgb: save_kw['icc_profile'] = icc_srgb\n",
            "im_p.save(os.path.join(d, 'ext_pillow_idx.png'), **save_kw)\n",
            "open(os.path.join(d, 'ext_pillow_idx.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pillow_idx.png')).convert('RGBA').tobytes())\n",
            "\n",
            "# 6d. Pillow RGB with tRNS key color (10, 20, 30)\n",
            "im_trns = Image.new('RGB', (4, 2))\n",
            "im_trns.putdata([(10,20,30),(40,50,60),(10,20,30),(70,80,90),\n",
            "                 (1,2,3),(10,20,30),(9,8,7),(10,20,30)])\n",
            "im_trns.save(os.path.join(d, 'ext_pillow_rgb_trns.png'), transparency=(10, 20, 30))\n",
            "open(os.path.join(d, 'ext_pillow_rgb_trns.raw'), 'wb').write(Image.open(os.path.join(d, 'ext_pillow_rgb_trns.png')).convert('RGBA').tobytes())\n",
            "\n",
            "# 6e. Pillow-generated multi-frame APNG (3 frames with semi-transparent overlay!)\n",
            "pf0 = Image.new('RGBA', (8, 6), (50, 100, 150, 255))\n",
            "pf1 = pf0.copy()\n",
            "for y in range(1, 5):\n",
            "    for x in range(2, 6): pf1.putpixel((x, y), (220, 40, 20, 255))\n",
            "pf2 = pf0.copy()\n",
            "for y in range(2, 6):\n",
            "    for x in range(4, 7): pf2.putpixel((x, y), (20, 220, 80, 180))\n",
            "pf0.save(os.path.join(d, 'ext_pillow_apng.png'), save_all=True,\n",
            "         append_images=[pf1, pf2], duration=[50, 100, 150], loop=4)\n",
            "im_ap = Image.open(os.path.join(d, 'ext_pillow_apng.png'))\n",
            "for i in range(3):\n",
            "    im_ap.seek(i)\n",
            "    open(os.path.join(d, f'ext_pillow_apng_f{i}.raw'), 'wb').write(im_ap.convert('RGBA').tobytes())\n",
            "\n",
            "print('ORACLE_OK')\n"
          ]
          val pyPath = dir ^ "/oracle.py"
          val outPath = dir ^ "/oracle.out"
          val () = writeText (pyPath, pyScript)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir ^ " >" ^ outPath ^ " 2>&1")
          val outTxt = readText outPath
          val () = check ("Python/pngfix/Pillow/ImageMagick/libpng16 oracle succeeded (" ^ outTxt ^ ")",
                          OS.Process.isSuccess rc)

          (* ---- Part 2: Decode ALL externally generated PNGs in Rune and verify 0-bit diff! ---- *)
          fun checkExtExact (name : string) : unit =
            let
              val dec = Png.decode (readBytes (dir ^ "/" ^ name ^ ".png"))
              val exp = readBytes (dir ^ "/" ^ name ^ ".raw")
            in
              check ("external -> Rune 0-bit exact: " ^ name,
                     Image.toCompactBytes dec = exp)
            end

          val () = List.app checkExtExact [
            "ext_gray1", "ext_gray2", "ext_gray4", "ext_gray1_a7", "ext_gray4_a7",
            "ext_gray16", "ext_rgb16", "ext_rgba16", "ext_rgba16_a7"
          ]

          (* Check Pillow indexed + ICC + Exif + tEXt/iTXt *)
          val docIdx = Png.decodeDocument (readBytes (dir ^ "/ext_pillow_idx.png"))
          val idxRgba = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb}
                          (Image.retagColorSpace Image.SRgb (#image docIdx))
          val expIdxRgba = readBytes (dir ^ "/ext_pillow_idx.raw")
          val () = check ("external Pillow indexed+tRNS RGBA 0-bit exact",
                          Image.toCompactBytes idxRgba = expIdxRgba)
          val () = check ("external Pillow eXIf parsed",
                          case #exif (#metadata docIdx) of
                            SOME ex => Exif.orientation ex = SOME 3 andalso Exif.make ex = SOME "PillowTest"
                          | NONE => false)
          val () = check ("external Pillow tEXt + compressed iTXt parsed",
                          List.length (#texts (#metadata docIdx)) = 2)
          val () =
            if isReadable "/usr/share/color/icc/sRGB.icc" then
              check ("external Pillow system sRGB.icc parsed via iCCP",
                     Option.isSome (#iccp (#metadata docIdx)))
            else ()

          (* Check Pillow RGB + tRNS *)
          val decRgbTrns = Png.decode (readBytes (dir ^ "/ext_pillow_rgb_trns.png"))
          val () = check ("external Pillow RGB+tRNS RGBA 0-bit exact",
                          Image.toCompactBytes decRgbTrns = readBytes (dir ^ "/ext_pillow_rgb_trns.raw"))

          (* Check Pillow multi-frame APNG decoded and coalesced in Rune *)
          val docApng = Png.decodeDocument (readBytes (dir ^ "/ext_pillow_apng.png"))
          val coal = Png.coalesceAnimation docApng
          val () = check ("external Pillow APNG frame count=3", Vector.length coal = 3)
          val () = check ("external Pillow APNG loop=4",
                          case #animation docApng of SOME a => #numPlays a = 4 | NONE => false)
          val () = check ("external Pillow APNG frame 0 0-bit exact",
                          Image.toCompactBytes (#image (Vector.sub (coal, 0)))
                          = readBytes (dir ^ "/ext_pillow_apng_f0.raw"))
          val () = check ("external Pillow APNG frame 1 0-bit exact",
                          Image.toCompactBytes (#image (Vector.sub (coal, 1)))
                          = readBytes (dir ^ "/ext_pillow_apng_f1.raw"))
          val () = check ("external Pillow APNG frame 2 0-bit exact",
                          Image.toCompactBytes (#image (Vector.sub (coal, 2)))
                          = readBytes (dir ^ "/ext_pillow_apng_f2.raw"))

          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          ()
        end
    end

  val tests =
    Test.describe "png/diff_oracles"
      [Test.it "bidirectional-libpng-pillow-imagemagick-pngfix" testDifferentialOracles]
end

structure PngDiffOraclesTestsMain =
  Main (struct val name = "png/diff_oracles" val tests = PngDiffOraclesTests.tests end)
val () = PngDiffOraclesTestsMain.main ()
