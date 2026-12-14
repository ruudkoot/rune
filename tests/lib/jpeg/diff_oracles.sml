(* libraries: test/unit unicode color icc exif image *)
(* JPEG M7-M8 Tier 3 live differential oracle tests against installed
   libjpeg-turbo 2.1.5 / Pillow 10.2.0 / ImageMagick 6.9.12 Q16:
   Bidirectional parity across SOF0 Baseline, SOF2 Progressive, 4:4:4/4:2:2/
   4:2:0/Grayscale, restart markers, odd dimensions (1x1, 7x13, 17x31), Exif
   Orientations 1..8, 187 KB multi-chunk default_cmyk.icc APP2, and Adobe
   inverted CMYK / inverted YCCK, asserting PSNR >= 48 dB and max diff <= 2 LSB. *)
structure JpegDiffOraclesTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun writeBytesFile (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun readBytesFile (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 32768)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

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

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "inf"
    else String.translate (fn #"~" => "-" | c => str c) (Real.fmt (StringCvt.FIX (SOME 2)) x)

  fun makePhotoTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
        val r = 0.5 + 0.45 * Math.sin (rx * 5.0 + ry * 2.0)
        val g = 0.1 + 0.8 * (0.6 * rx + 0.4 * ry)
        val b = 0.5 + 0.45 * Math.cos (ry * 6.0 - rx * 3.0)
      in (r, g, b, 1.0) end)

  fun makeGrayTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Gray8,
      colorSpace = Image.SGray, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
        val g = 0.5 + 0.45 * Math.sin (rx * 7.0 + ry * 4.0)
      in (g, g, g, 1.0) end)

  fun makeCmykTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Cmyk8,
      colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val fx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val fy = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
      in (0.85 * fx, 0.85 * fy, 0.85 * (1.0 - fx), 0.35 * fy) end)

  (* Compare two raw byte buffers of equal length as 8-bit channels: returns (psnrDb, maxDiff) *)
  fun byteMetrics (a : Word8Vector.vector, b : Word8Vector.vector) : real * int =
    let
      val n = Word8Vector.length a
      fun loop (i, sumSq, maxD) =
        if i >= n then (sumSq, maxD)
        else
          let
            val va = Word8.toInt (Word8Vector.sub (a, i))
            val vb = Word8.toInt (Word8Vector.sub (b, i))
            val d = Int.abs (va - vb)
          in
            loop (i + 1, sumSq + Real.fromInt (d * d), Int.max (maxD, d))
          end
      val (sumSq, maxD) = loop (0, 0.0, 0)
      val psnr =
        if sumSq <= 0.0 then Real.posInf
        else
          let val mse = sumSq / Real.fromInt n
          in 10.0 * Math.log10 ((255.0 * 255.0) / mse) end
    in
      (psnr, maxD)
    end

  fun testBidirectionalLibjpegAndImageMagick () =
    let
      val dir = mkTempDir "jpeg-oracle"
      val cmykIccPath = "/usr/share/color/icc/ghostscript/default_cmyk.icc"
      val hasCmykIcc = isReadable cmykIccPath
      val cmykProfOpt = if hasCmykIcc then SOME (Icc.parse (readBytesFile cmykIccPath)) else NONE

      (* ---- Part A: Rune encodes a full matrix of JPEGs to disk for Pillow/libjpeg-turbo + IM to decode ---- *)
      val photo48 = makePhotoTarget (48, 36)
      val gray48 = makeGrayTarget (48, 36)
      val cmyk32 = makeCmykTarget (32, 24)

      val runeCases : (string * Jpeg.encode_options * Image.t * string) list = [
        ("rune_sof0_444", {quality=90, subsampling=Jpeg.Sub444, progressive=false, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof0_422", {quality=90, subsampling=Jpeg.Sub422, progressive=false, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof0_420", {quality=90, subsampling=Jpeg.Sub420, progressive=false, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof0_gray", {quality=90, subsampling=Jpeg.Grayscale, progressive=false, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, gray48, "L"),
        ("rune_sof0_rst", {quality=90, subsampling=Jpeg.Sub420, progressive=false, optimizeHuffman=false, restartInterval=2, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof2_444", {quality=90, subsampling=Jpeg.Sub444, progressive=true, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof2_422", {quality=90, subsampling=Jpeg.Sub422, progressive=true, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof2_420", {quality=90, subsampling=Jpeg.Sub420, progressive=true, optimizeHuffman=true, restartInterval=3, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, photo48, "RGB"),
        ("rune_sof2_gray", {quality=90, subsampling=Jpeg.Grayscale, progressive=true, optimizeHuffman=true, restartInterval=2, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, gray48, "L"),
        ("rune_odd_1x1_base", {quality=90, subsampling=Jpeg.Sub420, progressive=false, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, makePhotoTarget (1, 1), "RGB"),
        ("rune_odd_7x13_prog", {quality=90, subsampling=Jpeg.Sub420, progressive=true, optimizeHuffman=true, restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, makePhotoTarget (7, 13), "RGB"),
        ("rune_odd_17x31_prog", {quality=90, subsampling=Jpeg.Sub420, progressive=true, optimizeHuffman=true, restartInterval=2, dct=Jpeg.FastIntLlm, customQuantTables=NONE, metadata=Jpeg.defaultMetadata}, makePhotoTarget (17, 31), "RGB"),
        ("rune_adobe_ycck_icc", {
          quality=92, subsampling=Jpeg.Sub420, progressive=false, optimizeHuffman=true,
          restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE,
          metadata = {jfif=NONE, exif=NONE, icc=cmykProfOpt, adobe=NONE, comments=["Rune YCCK"], rawAppMarkers=[]}
        }, cmyk32, "CMYK"),
        ("rune_adobe_cmyk_icc", {
          quality=92, subsampling=Jpeg.Sub444, progressive=false, optimizeHuffman=true,
          restartInterval=0, dct=Jpeg.FastIntLlm, customQuantTables=NONE,
          metadata = {jfif=NONE, exif=NONE, icc=cmykProfOpt,
                      adobe=SOME {version=100, flags0=0, flags1=0, transform=0},
                      comments=["Rune CMYK"], rawAppMarkers=[]}
        }, cmyk32, "CMYK")
      ]

      val runeDecodedMap : (string * Word8Vector.vector * int * int * string) list =
        List.map (fn (name, opts, img, modeStr) =>
          let
            val jpg = Jpeg.encodeWith opts img
            val () = writeBytesFile (dir ^ "/" ^ name ^ ".jpg", jpg)
            val dec = Jpeg.decode jpg
            val raw = Image.toCompactBytes dec
          in
            (name, raw, Image.width dec, Image.height dec, modeStr)
          end) runeCases

      (* ---- Part B: Python script decodes Rune's JPEGs AND generates libjpeg-turbo/IM JPEGs ---- *)
      val pyScript = String.concatWith "\n" [
        "import os, sys, subprocess",
        "from PIL import Image, ImageOps",
        "d = sys.argv[1]",
        "cmyk_icc_path = '/usr/share/color/icc/ghostscript/default_cmyk.icc'",
        "cmyk_icc = open(cmyk_icc_path, 'rb').read() if os.path.exists(cmyk_icc_path) else b''",
        "# 1. Decode every Rune-generated JPEG with Pillow (libjpeg-turbo 2.1.5)",
        "for fn in sorted(os.listdir(d)):",
        "    if fn.startswith('rune_') and fn.endswith('.jpg'):",
        "        name = fn[:-4]",
        "        im = Image.open(os.path.join(d, fn))",
        "        im.load()",
        "        open(os.path.join(d, name + '.pil.raw'), 'wb').write(im.tobytes())",
        "        if 'icc' in name and cmyk_icc:",
        "            got_icc = im.info.get('icc_profile', b'')",
        "            assert got_icc == cmyk_icc, f'ICC mismatch on {name}: {len(got_icc)} vs {len(cmyk_icc)}'",
        "        print(f'PIL_DECODED\\t{name}\\t{im.mode}\\t{im.width}\\t{im.height}')",
        "# 2. Generate libjpeg-turbo 2.1.5 & ImageMagick Q16 reference JPEGs for Rune to decode",
        "def make_rgb(w, h):",
        "    im = Image.new('RGB', (w, h))",
        "    px = im.load()",
        "    for y in range(h):",
        "        for x in range(w):",
        "            r = int((x * 230) / max(1, w - 1)) + 12",
        "            g = int((y * 230) / max(1, h - 1)) + 12",
        "            b = ((x * 11 + y * 19) % 220) + 18",
        "            px[x, y] = (r, g, b)",
        "    return im",
        "def make_gray(w, h):",
        "    im = Image.new('L', (w, h))",
        "    px = im.load()",
        "    for y in range(h):",
        "        for x in range(w):",
        "            px[x, y] = ((x * 7 + y * 13) % 240) + 8",
        "    return im",
        "def save_and_ref(name, im, **kw):",
        "    p = os.path.join(d, name + '.jpg')",
        "    im.save(p, format='JPEG', **kw)",
        "    dec = Image.open(p)",
        "    dec.load()",
        "    open(os.path.join(d, name + '.ref.raw'), 'wb').write(dec.tobytes())",
        "    print(f'ORACLE_GEN\\t{name}\\t{dec.mode}\\t{dec.width}\\t{dec.height}')",
        "rgb48 = make_rgb(48, 36)",
        "gray48 = make_gray(48, 36)",
        "save_and_ref('ora_sof0_444', rgb48, quality=90, subsampling=0, progressive=False)",
        "save_and_ref('ora_sof0_422', rgb48, quality=90, subsampling=1, progressive=False)",
        "save_and_ref('ora_sof0_420', rgb48, quality=90, subsampling=2, progressive=False)",
        "save_and_ref('ora_sof0_gray', gray48, quality=90, progressive=False)",
        "save_and_ref('ora_sof2_444', rgb48, quality=90, subsampling=0, progressive=True)",
        "save_and_ref('ora_sof2_422', rgb48, quality=90, subsampling=1, progressive=True)",
        "save_and_ref('ora_sof2_420', rgb48, quality=90, subsampling=2, progressive=True)",
        "save_and_ref('ora_sof2_gray', gray48, quality=90, progressive=True)",
        "save_and_ref('ora_odd_1x1', make_rgb(1, 1), quality=90, subsampling=2, progressive=False)",
        "save_and_ref('ora_odd_7x13', make_rgb(7, 13), quality=90, subsampling=2, progressive=True)",
        "save_and_ref('ora_odd_17x31', make_rgb(17, 31), quality=90, subsampling=2, progressive=True)",
        "# Restart markers via ImageMagick / libjpeg-turbo",
        "rgb48.save(os.path.join(d, 'src48.png'))",
        "rst_jpg = os.path.join(d, 'ora_im_rst.jpg')",
        "subprocess.run(['convert', os.path.join(d, 'src48.png'), '-quality', '90', '-define', 'jpeg:restart-interval=2', rst_jpg], check=True)",
        "dec_rst = Image.open(rst_jpg); dec_rst.load()",
        "open(os.path.join(d, 'ora_im_rst.ref.raw'), 'wb').write(dec_rst.tobytes())",
        "print(f'ORACLE_GEN\\tora_im_rst\\t{dec_rst.mode}\\t{dec_rst.width}\\t{dec_rst.height}')",
        "# Adobe inverted CMYK (Pillow transform=0) + 187 KB multi-chunk default_cmyk.icc",
        "cmyk = Image.new('CMYK', (32, 24))",
        "cpx = cmyk.load()",
        "for y in range(24):",
        "    for x in range(32):",
        "        cpx[x, y] = (int(x * 7), int(y * 10), 220 - int(x * 6), int(y * 4))",
        "save_and_ref('ora_pil_cmyk_icc', cmyk, quality=92, icc_profile=cmyk_icc if cmyk_icc else None)",
        "# Adobe inverted YCCK (ImageMagick transform=2) + 187 KB multi-chunk default_cmyk.icc",
        "cmyk.save(os.path.join(d, 'src_cmyk.tif'))",
        "ycck_jpg = os.path.join(d, 'ora_im_ycck_icc.jpg')",
        "im_cmd = ['convert', os.path.join(d, 'src_cmyk.tif'), '-quality', '92']",
        "if cmyk_icc: im_cmd += ['-profile', cmyk_icc_path]",
        "im_cmd += [ycck_jpg]",
        "subprocess.run(im_cmd, check=True)",
        "dec_ycck = Image.open(ycck_jpg); dec_ycck.load()",
        "open(os.path.join(d, 'ora_im_ycck_icc.ref.raw'), 'wb').write(dec_ycck.tobytes())",
        "print(f'ORACLE_GEN\\tora_im_ycck_icc\\t{dec_ycck.mode}\\t{dec_ycck.width}\\t{dec_ycck.height}')",
        "# Exif Orientations 1..8 via Pillow exif_transpose",
        "asym = make_rgb(24, 16)",
        "for ori in range(1, 9):",
        "    ex = Image.Exif()",
        "    ex[274] = ori",
        "    p = os.path.join(d, f'ora_ori_{ori}.jpg')",
        "    asym.save(p, format='JPEG', quality=95, subsampling=0, exif=ex.tobytes())",
        "    dec = ImageOps.exif_transpose(Image.open(p))",
        "    dec.load()",
        "    open(os.path.join(d, f'ora_ori_{ori}.ref.raw'), 'wb').write(dec.tobytes())",
        "    print(f'ORACLE_ORI\\t{ori}\\t{dec.width}\\t{dec.height}')",
        "# Also verify ImageMagick identify accepts Rune's CMYK YCCK + CMYK JPEGs",
        "for nm in ['rune_adobe_ycck_icc.jpg', 'rune_adobe_cmyk_icc.jpg', 'rune_sof2_420.jpg']:",
        "    out = subprocess.check_output(['identify', '-format', '%m %[colorspace] %wx%h', os.path.join(d, nm)]).decode().strip()",
        "    print(f'IM_IDENTIFY\\t{nm}\\t{out}')",
        ""
      ]

      val pyPath = dir ^ "/oracle.py"
      val outPath = dir ^ "/oracle.out"
      val () = writeTextFile (pyPath, pyScript)
      val cmd = "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dir ^ " > " ^ shQuote outPath ^ " 2>&1"
      val okRun = OS.Process.isSuccess (OS.Process.system cmd)
      val pyOut = if isReadable outPath then readTextFile outPath else ""
      val () = check ("Python libjpeg-turbo/Pillow/ImageMagick oracle script succeeded:\n" ^ pyOut, okRun)

      val worstPsnr = ref Real.posInf
      val worstMaxDiff = ref 0
      val caseCount = ref 0

      fun record (label : string, psnr : real, maxD : int) = (
        caseCount := !caseCount + 1;
        if psnr < !worstPsnr then worstPsnr := psnr else ();
        if maxD > !worstMaxDiff then worstMaxDiff := maxD else ();
        check (label ^ " PSNR=" ^ fmtReal psnr ^ " dB >= 48 dB, maxDiff=" ^ Int.toString maxD ^ " <= 2",
               psnr >= 48.0 andalso maxD <= 2)
      )

      (* Check Direction B: Rune-encoded JPEGs decoded by Pillow vs Rune *)
      val () = List.app (fn (name, runeRaw, _, _, _) =>
        let
          val pilRaw = readBytesFile (dir ^ "/" ^ name ^ ".pil.raw")
          val () = check (name ^ " byte length matches Pillow decode",
                          Word8Vector.length runeRaw = Word8Vector.length pilRaw)
          val (psnr, maxD) = byteMetrics (runeRaw, pilRaw)
        in
          record ("Rune->Pillow " ^ name, psnr, maxD)
        end) runeDecodedMap

      (* Check Direction A: Oracle-encoded JPEGs decoded by Rune vs Pillow/libjpeg-turbo *)
      val oraNames = [
        "ora_sof0_444", "ora_sof0_422", "ora_sof0_420", "ora_sof0_gray",
        "ora_sof2_444", "ora_sof2_422", "ora_sof2_420", "ora_sof2_gray",
        "ora_odd_1x1", "ora_odd_7x13", "ora_odd_17x31",
        "ora_im_rst", "ora_pil_cmyk_icc", "ora_im_ycck_icc"
      ]
      val () = List.app (fn name =>
        let
          val jpg = readBytesFile (dir ^ "/" ^ name ^ ".jpg")
          val refRaw = readBytesFile (dir ^ "/" ^ name ^ ".ref.raw")
          val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions jpg
          val runeRaw = Image.toCompactBytes (#image doc)
          val () = check (name ^ " byte length matches oracle decode",
                          Word8Vector.length runeRaw = Word8Vector.length refRaw)
          val (psnr, maxD) = byteMetrics (runeRaw, refRaw)
          val () =
            if hasCmykIcc andalso (name = "ora_pil_cmyk_icc" orelse name = "ora_im_ycck_icc") then
              check (name ^ " reassembled 187 KB multi-chunk ICC matches default_cmyk.icc byte-for-byte",
                     case #icc (#metadata (#info doc)) of
                       SOME p => Icc.toBytes p = Icc.toBytes (valOf cmykProfOpt)
                     | NONE => false)
            else ()
        in
          record ("Oracle->Rune " ^ name, psnr, maxD)
        end) oraNames

      (* Check all 8 Exif orientations against Pillow exif_transpose *)
      val () = List.app (fn ori =>
        let
          val name = "ora_ori_" ^ Int.toString ori
          val jpg = readBytesFile (dir ^ "/" ^ name ^ ".jpg")
          val refRaw = readBytesFile (dir ^ "/" ^ name ^ ".ref.raw")
          val img = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FastIntLlm, applyExifOrientation = true
          } jpg
          val runeRaw = Image.toCompactBytes img
          val () = check (name ^ " oriented length matches Pillow exif_transpose",
                          Word8Vector.length runeRaw = Word8Vector.length refRaw)
          val (psnr, maxD) = byteMetrics (runeRaw, refRaw)
        in
          record ("ExifOri " ^ name, psnr, maxD)
        end) [1, 2, 3, 4, 5, 6, 7, 8]

      val _ = OS.Process.system ("rm -rf " ^ shQuote dir)
    in
      print ("ORACLE_SUMMARY cases=" ^ Int.toString (!caseCount)
             ^ " worstPsnr=" ^ fmtReal (!worstPsnr) ^ "dB"
             ^ " worstMaxDiff=" ^ Int.toString (!worstMaxDiff) ^ "LSB\n");
      check ("verified >= 36 bidirectional oracle cases", !caseCount >= 36)
    end

  val tests =
    Test.describe "jpeg/diff_oracles"
      [Test.it "bidirectional-libjpeg-pillow-imagemagick" testBidirectionalLibjpegAndImageMagick]
end

structure JpegDiffOraclesMain =
  Main (struct val name = "jpeg/diff_oracles" val tests = JpegDiffOraclesTests.tests end)
val () = JpegDiffOraclesMain.main ()
