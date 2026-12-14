(* libraries: test/unit *)
(* Live differential oracle tests against Python 3 Pillow (PIL.Image.Exif and
   PIL.TiffImagePlugin.ImageFileDirectory_v2):
   1. Rune -> Pillow: verify Pillow parses Exif.toApp1Bytes and Exif.toBytes in
      both 'II' (LittleEndian) and 'MM' (BigEndian), including Ifd0, ExifIfd,
      GpsIfd, InteropIfd, Ifd1, and round-trips through real JPEG APP1 and
      PNG-3 eXIf containers.
   2. Pillow -> Rune: verify Exif.parseApp1 and Exif.parse decode Pillow-built
      Exif blobs in both 'II' and 'MM', including all 8 orientations, inch/cm
      DPI, sub-IFDs, signed/unsigned TIFF types, and real JPEG/PNG outputs. *)
structure ExifDiffOraclesTests =
struct
  val check = Expect.that

  fun writeBytes (path, v) =
    let val outs = BinIO.openOut path
    in BinIO.output (outs, v); BinIO.closeOut outs end

  fun readBytes path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins
    in
      BinIO.closeIn ins;
      v
    end

  fun writeText (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun readText path =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun buildRichRuneExif () =
    let
      val e0 = Exif.empty
      val e1 = Exif.setOrientation (e0, 6)
      val e2 = Exif.setDpi (e1, {x = 300.0, y = 150.5})
      val entries : Exif.entry list = [
        {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "Rune Optics"},
        {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "Model-X9"},
        {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "Rune Exif 2.32"},
        {ifd = Exif.Ifd0, tag = 0x0132, value = Exif.Ascii "2026:12:07 18:00:00"},
        {ifd = Exif.ExifIfd, tag = 0x829A, value = Exif.Rationals (Vector.fromList [(0w1, 0w250)])},
        {ifd = Exif.ExifIfd, tag = 0x829D, value = Exif.Rationals (Vector.fromList [(0w28, 0w10)])},
        {ifd = Exif.ExifIfd, tag = 0x8827, value = Exif.Shorts (Vector.fromList [400])},
        {ifd = Exif.ExifIfd, tag = 0x9000, value = Exif.Undefined (Byte.stringToBytes "0232")},
        {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 17:45:12"},
        {ifd = Exif.ExifIfd, tag = 0x9204, value = Exif.SRationals (Vector.fromList [(~1, 3)])},
        {ifd = Exif.GpsIfd, tag = 0x0000, value = Exif.Bytes (Word8Vector.fromList [0w2, 0w3, 0w0, 0w0])},
        {ifd = Exif.GpsIfd, tag = 0x0001, value = Exif.Ascii "N"},
        {ifd = Exif.GpsIfd, tag = 0x0002,
          value = Exif.Rationals (Vector.fromList [(0w52, 0w1), (0w22, 0w1), (0w1234, 0w100)])},
        {ifd = Exif.InteropIfd, tag = 0x0001, value = Exif.Ascii "R98"},
        {ifd = Exif.InteropIfd, tag = 0x0002, value = Exif.Undefined (Byte.stringToBytes "0100")},
        {ifd = Exif.Ifd1, tag = 0x0103, value = Exif.Shorts (Vector.fromList [6])},
        {ifd = Exif.Ifd1, tag = 0x011A, value = Exif.Rationals (Vector.fromList [(0w72, 0w1)])}
      ]
    in
      List.foldl (fn (ent, acc) => Exif.set (acc, ent)) e2 entries
    end

  fun testDifferentialPillow () =
    let
      val hasPy = OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])
      val hasPillow =
        hasPy andalso
        OS.Process.isSuccess (OS.Process.system "/usr/bin/python3 -c 'import PIL.Image' >/dev/null 2>&1")
    in
      if not hasPillow then
        check ("python3/Pillow absent (skipped)", true)
      else
        let
          val dir = "/tmp/rune-exif-diff-py"
          val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
          val rich = buildRichRuneExif ()

          (* Write Rune blobs: empty & rich, APP1 & raw TIFF, LittleEndian & BigEndian *)
          val () = writeBytes (dir ^ "/rune_empty_le.app1", Exif.toApp1Bytes Exif.LittleEndian Exif.empty)
          val () = writeBytes (dir ^ "/rune_empty_be.app1", Exif.toApp1Bytes Exif.BigEndian Exif.empty)
          val () = writeBytes (dir ^ "/rune_rich_le.app1", Exif.toApp1Bytes Exif.LittleEndian rich)
          val () = writeBytes (dir ^ "/rune_rich_be.app1", Exif.toApp1Bytes Exif.BigEndian rich)
          val () = writeBytes (dir ^ "/rune_rich_le.tiff", Exif.toBytes Exif.LittleEndian rich)
          val () = writeBytes (dir ^ "/rune_rich_be.tiff", Exif.toBytes Exif.BigEndian rich)

          val pyScript = String.concat [
            "import io, os, sys\n",
            "from PIL import Image, TiffImagePlugin\n",
            "from PIL.TiffImagePlugin import IFDRational\n",
            "d = sys.argv[1]\n",
            "\n",
            "def load_exif(path):\n",
            "    raw = open(path, 'rb').read()\n",
            "    e = Image.Exif()\n",
            "    e.load(raw)\n",
            "    return e, raw\n",
            "\n",
            "# 1. Verify empty Rune Exif blobs in Pillow\n",
            "for nm, exp_end in [('rune_empty_le.app1', '<'), ('rune_empty_be.app1', '>')]:\n",
            "    e, _ = load_exif(os.path.join(d, nm))\n",
            "    assert e.endian == exp_end, (nm, e.endian)\n",
            "    assert dict(e.items()) == {}, (nm, dict(e.items()))\n",
            "\n",
            "# 2. Verify rich Rune Exif blobs (APP1 and raw TIFF, LE and BE)\n",
            "for nm, exp_end in [\n",
            "    ('rune_rich_le.app1', '<'), ('rune_rich_be.app1', '>'),\n",
            "    ('rune_rich_le.tiff', '<'), ('rune_rich_be.tiff', '>')\n",
            "]:\n",
            "    e, raw = load_exif(os.path.join(d, nm))\n",
            "    assert e.endian == exp_end, (nm, e.endian)\n",
            "    assert e[0x010F] == 'Rune Optics', (nm, e.get(0x010F))\n",
            "    assert e[0x0110] == 'Model-X9', (nm, e.get(0x0110))\n",
            "    assert e[0x0112] == 6, (nm, e.get(0x0112))\n",
            "    assert abs(float(e[0x011A]) - 300.0) < 1e-6, (nm, e.get(0x011A))\n",
            "    assert abs(float(e[0x011B]) - 150.5) < 1e-6, (nm, e.get(0x011B))\n",
            "    assert e[0x0128] == 2, (nm, e.get(0x0128))\n",
            "    assert e[0x0131] == 'Rune Exif 2.32', (nm, e.get(0x0131))\n",
            "    assert e[0x0132] == '2026:12:07 18:00:00'\n",
            "    ex_ifd = e.get_ifd(0x8769)\n",
            "    assert abs(float(ex_ifd[0x829A]) - (1.0 / 250.0)) < 1e-9\n",
            "    assert abs(float(ex_ifd[0x829D]) - 2.8) < 1e-9\n",
            "    assert ex_ifd[0x8827] == 400\n",
            "    assert ex_ifd[0x9000] == b'0232'\n",
            "    assert ex_ifd[0x9003] == '2026:12:07 17:45:12'\n",
            "    assert abs(float(ex_ifd[0x9204]) - (-1.0 / 3.0)) < 1e-9\n",
            "    gps_ifd = e.get_ifd(0x8825)\n",
            "    assert gps_ifd[0x0000] == b'\\x02\\x03\\x00\\x00'\n",
            "    assert gps_ifd[0x0001] == 'N'\n",
            "    assert len(gps_ifd[0x0002]) == 3\n",
            "    assert abs(float(gps_ifd[0x0002][0]) - 52.0) < 1e-9\n",
            "    assert abs(float(gps_ifd[0x0002][1]) - 22.0) < 1e-9\n",
            "    assert abs(float(gps_ifd[0x0002][2]) - 12.34) < 1e-9\n",
            "    iop_ifd = e.get_ifd(0xA005)\n",
            "    assert iop_ifd[0x0001] == 'R98'\n",
            "    assert iop_ifd[0x0002] == b'0100'\n",
            "    # Also verify IFD1 via TiffImagePlugin\n",
            "    tiff = raw[6:] if raw.startswith(b'Exif\\x00\\x00') else raw\n",
            "    fp = io.BytesIO(tiff)\n",
            "    ifd0 = TiffImagePlugin.ImageFileDirectory_v2(tiff[:8])\n",
            "    fp.seek(8)\n",
            "    ifd0.load(fp)\n",
            "    assert ifd0.next != 0, f'{nm}: missing IFD1 next offset'\n",
            "    ifd1 = TiffImagePlugin.ImageFileDirectory_v2(tiff[:8])\n",
            "    fp.seek(ifd0.next)\n",
            "    ifd1.load(fp)\n",
            "    assert ifd1[0x0103] == 6\n",
            "    assert abs(float(ifd1[0x011A]) - 72.0) < 1e-9\n",
            "\n",
            "# 3. Embed Rune Exif in real JPEG (APP1) and PNG (eXIf) via Pillow and reload\n",
            "img = Image.new('RGB', (4, 4), (10, 20, 30))\n",
            "for tag, path in [('le', 'rune_rich_le.app1'), ('be', 'rune_rich_be.app1')]:\n",
            "    app1 = open(os.path.join(d, path), 'rb').read()\n",
            "    jpg_path = os.path.join(d, f'roundtrip_{tag}.jpg')\n",
            "    png_path = os.path.join(d, f'roundtrip_{tag}.png')\n",
            "    img.save(jpg_path, format='JPEG', exif=app1)\n",
            "    img.save(png_path, format='PNG', exif=app1)\n",
            "    im_j = Image.open(jpg_path)\n",
            "    ex_j = im_j.getexif()\n",
            "    assert ex_j[0x0112] == 6 and ex_j[0x010F] == 'Rune Optics'\n",
            "    assert ex_j.get_ifd(0x8769)[0x9003] == '2026:12:07 17:45:12'\n",
            "    im_p = Image.open(png_path)\n",
            "    ex_p = im_p.getexif()\n",
            "    assert ex_p[0x0112] == 6 and ex_p[0x010F] == 'Rune Optics'\n",
            "    assert ex_p.get_ifd(0x8769)[0x9003] == '2026:12:07 17:45:12'\n",
            "    # Save Pillow-extracted PNG eXIf raw TIFF payload and JPEG APP1 payload for Rune\n",
            "    open(os.path.join(d, f'pil_from_jpg_{tag}.app1'), 'wb').write(im_j.info['exif'])\n",
            "    open(os.path.join(d, f'pil_from_png_{tag}.tiff'), 'wb').write(im_p.info['exif'])\n",
            "\n",
            "# 4. Generate Pillow-authored Exif blobs in BOTH 'II' (<) and 'MM' (>)\n",
            "for tag, end in [('le', '<'), ('be', '>')]:\n",
            "    e = Image.Exif()\n",
            "    e.endian = end\n",
            "    e[0x010F] = 'PillowCam'\n",
            "    e[0x0110] = 'P10'\n",
            "    e[0x0112] = 8\n",
            "    e[0x011A] = IFDRational(100, 1)\n",
            "    e[0x011B] = IFDRational(150, 1)\n",
            "    e[0x0128] = 3  # pixels per cm -> * 2.54 = 254.0 x 381.0 DPI\n",
            "    e[0x0131] = 'Pillow 10.2.0'\n",
            "    e[0x8769] = {\n",
            "        0x829A: IFDRational(1, 500),\n",
            "        0x8827: 800,\n",
            "        0x9000: b'0232',\n",
            "        0x9003: '2026:12:07 20:15:00',\n",
            "        0x9204: IFDRational(-3, 2),\n",
            "        0xA005: {0x0001: 'R98', 0x0002: b'0100'}\n",
            "    }\n",
            "    e[0x8825] = {\n",
            "        0x0001: 'S',\n",
            "        0x0002: (IFDRational(33, 1), IFDRational(52, 1), IFDRational(753, 100)),\n",
            "        0x0003: 'E',\n",
            "        0x0004: (IFDRational(151, 1), IFDRational(12, 1), IFDRational(750, 100))\n",
            "    }\n",
            "    b = e.tobytes()\n",
            "    open(os.path.join(d, f'pil_gen_{tag}.app1'), 'wb').write(b)\n",
            "    open(os.path.join(d, f'pil_gen_{tag}.tiff'), 'wb').write(b[6:])\n",
            "\n",
            "# 5. Also generate all 8 orientations via Pillow (LE & BE)\n",
            "for orient in range(1, 9):\n",
            "    e = Image.Exif()\n",
            "    e.endian = '<' if orient % 2 == 1 else '>'\n",
            "    e[0x0112] = orient\n",
            "    open(os.path.join(d, f'pil_orient_{orient}.app1'), 'wb').write(e.tobytes())\n",
            "\n",
            "print('PILLOW_DIFF_OK')\n"
          ]
          val pyPath = dir ^ "/diff_exif.py"
          val outPath = dir ^ "/diff_exif.out"
          val () = writeText (pyPath, pyScript)
          val st = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir ^ " > " ^ outPath ^ " 2>&1")
          val pyOk = OS.Process.isSuccess st
          val () =
            if not pyOk then
              print ("PILLOW DIFF SCRIPT FAILED:\n" ^ readText outPath ^ "\n")
            else ()

          val runeParseOk = ref true
          fun assertTrue (label, b) =
            if b then ()
            else (runeParseOk := false; print ("RUNE DIFF FAIL: " ^ label ^ "\n"))

          val () =
            if pyOk then
              ( (* Verify Pillow-generated LE & BE APP1 and raw TIFF blobs *)
               List.app (fn (tag, expOrder) =>
                 let
                   val exApp1 = Exif.parseApp1 (readBytes (dir ^ "/pil_gen_" ^ tag ^ ".app1"))
                   val exTiff = Exif.parse (readBytes (dir ^ "/pil_gen_" ^ tag ^ ".tiff"))
                 in
                   assertTrue (tag ^ " app1 == tiff", Exif.entries exApp1 = Exif.entries exTiff);
                   assertTrue (tag ^ " byteOrder", Exif.byteOrder exApp1 = expOrder);
                   assertTrue (tag ^ " make", Exif.make exApp1 = SOME "PillowCam");
                   assertTrue (tag ^ " model", Exif.model exApp1 = SOME "P10");
                   assertTrue (tag ^ " software", Exif.software exApp1 = SOME "Pillow 10.2.0");
                   assertTrue (tag ^ " orientation 8", Exif.orientation exApp1 = SOME 8);
                   assertTrue (tag ^ " dpi cm->inch 254.0 x 381.0",
                     case Exif.dpi exApp1 of
                       SOME {x, y} => approx (x, 254.0, 1e~6) andalso approx (y, 381.0, 1e~6)
                     | NONE => false);
                   assertTrue (tag ^ " dateTimeOriginal",
                     Exif.dateTimeOriginal exApp1 = SOME "2026:12:07 20:15:00");
                   assertTrue (tag ^ " ExposureTime 1/500",
                     Exif.lookup (exApp1, Exif.ExifIfd, 0x829A) =
                       SOME (Exif.Rationals (Vector.fromList [(0w1, 0w500)])));
                   assertTrue (tag ^ " ISO 800",
                     Exif.lookup (exApp1, Exif.ExifIfd, 0x8827) =
                       SOME (Exif.Shorts (Vector.fromList [800])));
                   assertTrue (tag ^ " ExifVersion 0232",
                     Exif.lookup (exApp1, Exif.ExifIfd, 0x9000) =
                       SOME (Exif.Undefined (Byte.stringToBytes "0232")));
                   assertTrue (tag ^ " ExposureBias -3/2",
                     Exif.lookup (exApp1, Exif.ExifIfd, 0x9204) =
                       SOME (Exif.SRationals (Vector.fromList [(~3, 2)])));
                   assertTrue (tag ^ " InteropIndex R98",
                     Exif.lookup (exApp1, Exif.InteropIfd, 0x0001) = SOME (Exif.Ascii "R98"));
                   assertTrue (tag ^ " InteropVersion 0100",
                     Exif.lookup (exApp1, Exif.InteropIfd, 0x0002) =
                       SOME (Exif.Undefined (Byte.stringToBytes "0100")));
                   assertTrue (tag ^ " GPSLatitudeRef S",
                     Exif.lookup (exApp1, Exif.GpsIfd, 0x0001) = SOME (Exif.Ascii "S"));
                   assertTrue (tag ^ " GPSLatitude 3 rationals",
                     Exif.lookup (exApp1, Exif.GpsIfd, 0x0002) =
                       SOME (Exif.Rationals (Vector.fromList [(0w33, 0w1), (0w52, 0w1), (0w753, 0w100)])));
                   assertTrue (tag ^ " GPSLongitudeRef E",
                     Exif.lookup (exApp1, Exif.GpsIfd, 0x0003) = SOME (Exif.Ascii "E"));
                   assertTrue (tag ^ " GPSLongitude 3 rationals (750/100 reduced by Pillow to 15/2)",
                     Exif.lookup (exApp1, Exif.GpsIfd, 0x0004) =
                       SOME (Exif.Rationals (Vector.fromList [(0w151, 0w1), (0w12, 0w1), (0w15, 0w2)])))
                 end) [("le", Exif.LittleEndian), ("be", Exif.BigEndian)];

               (* Verify Pillow-saved JPEG APP1 and PNG eXIf round-tripped payloads *)
               List.app (fn (tag, expOrder) =>
                 let
                   val exJpg = Exif.parseApp1 (readBytes (dir ^ "/pil_from_jpg_" ^ tag ^ ".app1"))
                   val pngRaw = readBytes (dir ^ "/pil_from_png_" ^ tag ^ ".tiff")
                   (* Pillow stores PNG eXIf with Exif\0\0 in info['exif'] or raw TIFF *)
                   val exPng =
                     if Word8Vector.length pngRaw >= 6 andalso
                        Word8Vector.sub (pngRaw, 0) = 0wx45 andalso
                        Word8Vector.sub (pngRaw, 1) = 0wx78
                     then Exif.parseApp1 pngRaw
                     else Exif.parse pngRaw
                 in
                   assertTrue ("jpg " ^ tag ^ " byteOrder", Exif.byteOrder exJpg = expOrder);
                   assertTrue ("jpg " ^ tag ^ " matches rich entries",
                     Exif.entries exJpg = Exif.entries rich);
                   assertTrue ("png " ^ tag ^ " byteOrder", Exif.byteOrder exPng = expOrder);
                   assertTrue ("png " ^ tag ^ " matches rich entries",
                     Exif.entries exPng = Exif.entries rich)
                 end) [("le", Exif.LittleEndian), ("be", Exif.BigEndian)];

               (* Verify all 8 Pillow-generated orientations *)
               List.app (fn orient =>
                 let
                   val ex = Exif.parseApp1 (readBytes (dir ^ "/pil_orient_" ^ Int.toString orient ^ ".app1"))
                   val expOrder = if orient mod 2 = 1 then Exif.LittleEndian else Exif.BigEndian
                 in
                   assertTrue ("pil orient " ^ Int.toString orient,
                     Exif.orientation ex = SOME orient andalso Exif.byteOrder ex = expOrder)
                 end) [1, 2, 3, 4, 5, 6, 7, 8])
            else runeParseOk := false

          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("Pillow parsed all Rune Exif blobs (LE/BE, APP1/TIFF, 5 IFDs, JPEG/PNG round-trip)", pyOk);
          check ("Rune parsed all Pillow-generated Exif blobs (LE/BE, sub-IFDs, cm DPI, all 8 orientations)", !runeParseOk)
        end
    end

  val tests =
    Test.describe "exif/diff_oracles"
      [Test.it "differential-pillow-exif" testDifferentialPillow]
end

structure ExifDiffOraclesMain =
  Main (struct val name = "exif/diff_oracles" val tests = ExifDiffOraclesTests.tests end)
val () = ExifDiffOraclesMain.main ()
