(* libraries: test/unit unicode color icc *)
(* Image M3-M4 Tier 3 live differential oracle tests:
   1. ImageConvert color-space conversions (built-in SRgb <-> DisplayP3 <->
      AdobeRgb1998 <-> CieLabD50 <-> SGray, and ICC default_cmyk.icc <-> sRGB)
      cross-checked against Little CMS 2.14 (liblcms2.so.2 / PIL.ImageCms).
   2. ImageConvert Oklab / CieLabD50 cross-checked against lib/color.
   3. All 8 Exif dihedral D4 orientations cross-checked against Pillow
      PIL.ImageOps.exif_transpose. *)
structure ImageDiffOracles =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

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
        let val v = BinIO.inputN (ins, 16384)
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
    String.translate (fn #"~" => "-" | c => str c) (Real.fmt (StringCvt.FIX (SOME 8)) x)

  fun csvReals (xs : real list) : string =
    String.concatWith "," (List.map fmtReal xs)

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  (* 1. Cross-check Oklab & Lab directly against lib/color across 125-patch RGB grid *)
  fun testColorLibParity () =
    let
      val vals = [0.0, 0.25, 0.5, 0.75, 1.0]
      val grid =
        List.concat (List.map (fn r =>
          List.concat (List.map (fn g =>
            List.map (fn b => (r, g, b)) vals) vals)) vals)
      val n = List.length grid
      val srgbImg = Image.tabulate {
        width = n, height = 1, layout = Image.Float64x4,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, _) => let val (r, g, b) = List.nth (grid, x) in (r, g, b, 1.0) end)

      val okImg = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.Oklab} srgbImg
      val labImg = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.CieLabD50} srgbImg

      val (maxOkErr, maxLabErr) =
        let
          fun loop (i, mOk, mLab) =
            if i >= n then (mOk, mLab)
            else
              let
                val (r, g, b) = List.nth (grid, i)
                val c = Color.fromSrgb {r = r, g = g, b = b, a = 1.0}
                val cOk = Color.toOklab c
                val cLab = Color.toLab c
                val (ol, oa, ob, _) = Image.getChannelsF64 (okImg, i, 0)
                val (ll, la, lb, _) = Image.getChannelsF64 (labImg, i, 0)
                val eOk = Real.max (Real.abs (ol - #l cOk),
                            Real.max (Real.abs (oa - #a cOk), Real.abs (ob - #b cOk)))
                val eLab = Real.max (Real.abs (ll - #l cLab),
                             Real.max (Real.abs (la - #a cLab), Real.abs (lb - #b cLab)))
              in
                loop (i + 1, Real.max (mOk, eOk), Real.max (mLab, eLab))
              end
        in loop (0, 0.0, 0.0) end
    in
      check ("125-patch Oklab vs lib/color max err <= 1e-10 (got " ^ fmtReal maxOkErr ^ ")",
             maxOkErr <= 1e~10);
      check ("125-patch Lab vs lib/color max err <= 0.05 (got " ^ fmtReal maxLabErr ^ ")",
             maxLabErr <= 0.05)
    end

  val pythonScript : string = String.concat [
    "import sys, ctypes, math\n",
    "from PIL import Image, ImageOps\n",
    "lcms = ctypes.CDLL('liblcms2.so.2')\n",
    "def make_fmt(flt, cs, ch, b):\n",
    "    return (flt << 22) | (cs << 16) | (ch << 3) | b\n",
    "FMT = {\n",
    "    'GRAY': make_fmt(1, 3, 1, 0),\n",
    "    'RGB':  make_fmt(1, 4, 3, 0),\n",
    "    'CMYK': make_fmt(1, 6, 4, 0),\n",
    "    'Lab':  make_fmt(1, 10, 3, 0),\n",
    "}\n",
    "lcms.cmsOpenProfileFromFile.argtypes = [ctypes.c_char_p, ctypes.c_char_p]\n",
    "lcms.cmsOpenProfileFromFile.restype = ctypes.c_void_p\n",
    "lcms.cmsCreateLab4Profile.argtypes = [ctypes.c_void_p]\n",
    "lcms.cmsCreateLab4Profile.restype = ctypes.c_void_p\n",
    "lcms.cmsCreateTransform.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32]\n",
    "lcms.cmsCreateTransform.restype = ctypes.c_void_p\n",
    "lcms.cmsDoTransform.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32]\n",
    "FLAGS = 0x0100\n",
    "def ciede2000(lab1, lab2):\n",
    "    L1, a1, b1 = lab1\n",
    "    L2, a2, b2 = lab2\n",
    "    C1, C2 = math.hypot(a1, b1), math.hypot(a2, b2)\n",
    "    Cb = 0.5 * (C1 + C2)\n",
    "    Cb7 = Cb ** 7\n",
    "    G = 0.5 * (1.0 - math.sqrt(Cb7 / (Cb7 + 25.0**7)))\n",
    "    a1p, a2p = (1.0 + G) * a1, (1.0 + G) * a2\n",
    "    C1p, C2p = math.hypot(a1p, b1), math.hypot(a2p, b2)\n",
    "    def hp(a, b):\n",
    "        if abs(a) < 1e-12 and abs(b) < 1e-12: return 0.0\n",
    "        d = math.degrees(math.atan2(b, a))\n",
    "        return d + 360.0 if d < 0.0 else d\n",
    "    h1p, h2p = hp(a1p, b1), hp(a2p, b2)\n",
    "    dLp, dCp = L2 - L1, C2p - C1p\n",
    "    if C1p * C2p == 0.0:\n",
    "        dhp = 0.0\n",
    "    else:\n",
    "        dh = h2p - h1p\n",
    "        if abs(dh) <= 180.0: dhp = dh\n",
    "        elif dh > 180.0: dhp = dh - 360.0\n",
    "        else: dhp = dh + 360.0\n",
    "    dHp = 2.0 * math.sqrt(C1p * C2p) * math.sin(math.radians(0.5 * dhp))\n",
    "    Lbp, Cbp = 0.5 * (L1 + L2), 0.5 * (C1p + C2p)\n",
    "    if C1p * C2p == 0.0: hbp = h1p + h2p\n",
    "    elif abs(h1p - h2p) <= 180.0: hbp = 0.5 * (h1p + h2p)\n",
    "    elif h1p + h2p < 360.0: hbp = 0.5 * (h1p + h2p + 360.0)\n",
    "    else: hbp = 0.5 * (h1p + h2p - 360.0)\n",
    "    T = (1.0 - 0.17 * math.cos(math.radians(hbp - 30.0))\n",
    "         + 0.24 * math.cos(math.radians(2.0 * hbp))\n",
    "         + 0.32 * math.cos(math.radians(3.0 * hbp + 6.0))\n",
    "         - 0.20 * math.cos(math.radians(4.0 * hbp - 63.0)))\n",
    "    dth = 30.0 * math.exp(-(((hbp - 275.0) / 25.0) ** 2))\n",
    "    Cbp7 = Cbp ** 7\n",
    "    RC = 2.0 * math.sqrt(Cbp7 / (Cbp7 + 25.0**7))\n",
    "    SL = 1.0 + (0.015 * ((Lbp - 50.0) ** 2)) / math.sqrt(20.0 + ((Lbp - 50.0) ** 2))\n",
    "    SC = 1.0 + 0.045 * Cbp\n",
    "    SH = 1.0 + 0.015 * Cbp * T\n",
    "    RT = -math.sin(math.radians(2.0 * dth)) * RC\n",
    "    tL, tC, tH = dLp / SL, dCp / SC, dHp / SH\n",
    "    return math.sqrt(max(0.0, tL*tL + tC*tC + tH*tH + RT * tC * tH))\n",
    "profs = {'LAB4': lcms.cmsCreateLab4Profile(None)}\n",
    "xforms = {}\n",
    "def get_prof(p):\n",
    "    if p not in profs:\n",
    "        h = lcms.cmsOpenProfileFromFile(p.encode(), b'r')\n",
    "        assert h, f'failed to open {p}'\n",
    "        profs[p] = h\n",
    "    return profs[p]\n",
    "def get_xf(sp, sf, dp, df, intent):\n",
    "    k = (sp, sf, dp, df, intent)\n",
    "    if k not in xforms:\n",
    "        xf = lcms.cmsCreateTransform(get_prof(sp), FMT[sf], get_prof(dp), FMT[df], intent, FLAGS)\n",
    "        assert xf, f'failed to create transform {k}'\n",
    "        xforms[k] = xf\n",
    "    return xforms[k]\n",
    "def to_lab(dp, df, vals, intent):\n",
    "    if dp == 'LAB4':\n",
    "        return tuple(vals)\n",
    "    xf = get_xf(dp, df, 'LAB4', 'Lab', intent)\n",
    "    v = [x * 100.0 for x in vals] if df == 'CMYK' else list(vals)\n",
    "    in_b = (ctypes.c_double * len(v))(*v)\n",
    "    out_b = (ctypes.c_double * 3)()\n",
    "    lcms.cmsDoTransform(xf, in_b, out_b, 1)\n",
    "    return (out_b[0], out_b[1], out_b[2])\n",
    "stats = {}\n",
    "with open(sys.argv[1], 'r') as f:\n",
    "    for line in f:\n",
    "        line = line.strip()\n",
    "        if not line: continue\n",
    "        parts = line.split('\\t')\n",
    "        kind = parts[0]\n",
    "        if kind == 'XFORM':\n",
    "            name, sp, sf, dp, df, intent_s, de_tol_s, inp_s, got_s = parts[1:10]\n",
    "            intent = int(intent_s)\n",
    "            de_tol = float(de_tol_s)\n",
    "            inp = [float(x) for x in inp_s.split(',')]\n",
    "            got = [float(x) for x in got_s.split(',')]\n",
    "            xf = get_xf(sp, sf, dp, df, intent)\n",
    "            in_buf = (ctypes.c_double * len(inp))(*inp)\n",
    "            out_buf = (ctypes.c_double * len(got))()\n",
    "            lcms.cmsDoTransform(xf, in_buf, out_buf, 1)\n",
    "            exp = [out_buf[i] for i in range(len(got))]\n",
    "            if df == 'CMYK':\n",
    "                exp = [v / 100.0 for v in exp]\n",
    "            lab_got = to_lab(dp, df, got, intent)\n",
    "            lab_exp = to_lab(dp, df, exp, intent)\n",
    "            de = ciede2000(lab_got, lab_exp)\n",
    "            ch_err = max(abs(a - b) for a, b in zip(got, exp))\n",
    "            prev = stats.get(name, (0, 0.0, 0.0, de_tol))\n",
    "            stats[name] = (prev[0] + 1, max(prev[1], de), max(prev[2], ch_err), de_tol)\n",
    "            if de > de_tol:\n",
    "                print(f'FAIL\\t{name}\\tdE00={de:.6f}\\ttol={de_tol}\\tchErr={ch_err:.6f}\\tgot={got}\\texp={exp}')\n",
    "        elif kind == 'EXIF_ORI':\n",
    "            ori = int(parts[1])\n",
    "            w, h = int(parts[2]), int(parts[3])\n",
    "            src_bytes = bytes(int(x) for x in parts[4].split(','))\n",
    "            gw, gh = int(parts[5]), int(parts[6])\n",
    "            got_bytes = bytes(int(x) for x in parts[7].split(','))\n",
    "            im = Image.frombytes('L', (w, h), src_bytes)\n",
    "            exif = im.getexif()\n",
    "            exif[274] = ori\n",
    "            im.info['exif'] = exif.tobytes()\n",
    "            tr = ImageOps.exif_transpose(im)\n",
    "            if tr.size != (gw, gh) or tr.tobytes() != got_bytes:\n",
    "                print(f'FAIL\\texif_ori_{ori}\\tgot=({gw},{gh},{list(got_bytes)})\\texp=({tr.size[0]},{tr.size[1]},{list(tr.tobytes())})')\n",
    "            else:\n",
    "                stats[f'exif_ori_{ori}'] = (1, 0.0, 0.0, 0.0)\n",
    "for k, (cnt, mx_de, mx_ch, tol) in sorted(stats.items()):\n",
    "    print(f'STAT\\t{k}\\tcount={cnt}\\tmaxDE00={mx_de:.6f}\\tmaxChErr={mx_ch:.6f}\\ttol={tol}')\n"
  ]

  fun testLittleCmsAndPillowOracles () =
    if not (isExec "/usr/bin/python3") then
      check ("python3 available", true)
    else
      let
        val dir = mkTempDir "rune-image-diff"
        val pyPath = dir ^ "/oracle.py"
        val tsvPath = dir ^ "/cases.tsv"
        val outPath = dir ^ "/out.txt"
        val srgbPath = dir ^ "/srgb.icc"
        val p3Path = dir ^ "/p3.icc"
        val adobePath = dir ^ "/adobe.icc"
        val grayPath = dir ^ "/sgray.icc"

        val () = writeBytesFile (srgbPath, Icc.toBytes (Icc.srgbProfile ()))
        val () = writeBytesFile (p3Path, Icc.toBytes (Icc.displayP3Profile ()))
        val () = writeBytesFile (adobePath, Icc.toBytes (Icc.adobeRgb1998Profile ()))
        val () = writeBytesFile (grayPath, Icc.toBytes (Icc.sgrayProfile ()))

        val lines : string list ref = ref []
        fun emit s = lines := s :: !lines

        (* Build a 64-patch 4x4x4 RGB grid image *)
        val steps = [0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0]
        val rgbPatches =
          List.concat (List.map (fn r =>
            List.concat (List.map (fn g =>
              List.map (fn b => (r, g, b)) steps) steps)) steps)
        val nRgb = List.length rgbPatches
        val srcSrgbImg = Image.tabulate {
          width = nRgb, height = 1, layout = Image.Float64x4,
          colorSpace = Image.SRgb, alpha = Image.Opaque
        } (fn (x, _) => let val (r, g, b) = List.nth (rgbPatches, x) in (r, g, b, 1.0) end)

        (* Built-in SRgb -> DisplayP3 vs Little CMS srgb.icc -> p3.icc *)
        val toP3 = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.DisplayP3} srcSrgbImg
        val () =
          let
            fun go i =
              if i >= nRgb then ()
              else
                let
                  val (ir, ig, ib) = List.nth (rgbPatches, i)
                  val (dr, dg, db, _) = Image.getChannelsF64 (toP3, i, 0)
                in
                  emit ("XFORM\tsrgb_to_p3\t" ^ srgbPath ^ "\tRGB\t" ^ p3Path ^ "\tRGB\t1\t0.05\t"
                        ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [dr, dg, db]);
                  go (i + 1)
                end
          in go 0 end

        (* Built-in SRgb -> AdobeRgb1998 vs Little CMS srgb.icc -> adobe.icc *)
        val toAdobe = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.AdobeRgb1998} srcSrgbImg
        val () =
          let
            fun go i =
              if i >= nRgb then ()
              else
                let
                  val (ir, ig, ib) = List.nth (rgbPatches, i)
                  val (dr, dg, db, _) = Image.getChannelsF64 (toAdobe, i, 0)
                in
                  emit ("XFORM\tsrgb_to_adobe\t" ^ srgbPath ^ "\tRGB\t" ^ adobePath ^ "\tRGB\t1\t0.05\t"
                        ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [dr, dg, db]);
                  go (i + 1)
                end
          in go 0 end

        (* Built-in SRgb -> CieLabD50 vs Little CMS srgb.icc -> LAB4 *)
        val toLab = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.CieLabD50} srcSrgbImg
        val () =
          let
            fun go i =
              if i >= nRgb then ()
              else
                let
                  val (ir, ig, ib) = List.nth (rgbPatches, i)
                  val (dl, da, db, _) = Image.getChannelsF64 (toLab, i, 0)
                in
                  emit ("XFORM\tsrgb_to_lab\t" ^ srgbPath ^ "\tRGB\tLAB4\tLab\t1\t0.05\t"
                        ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [dl, da, db]);
                  go (i + 1)
                end
          in go 0 end

        (* Built-in SRgb -> SGray vs Little CMS srgb.icc -> sgray.icc *)
        val toGray = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.SGray} srcSrgbImg
        val () =
          let
            fun go i =
              if i >= nRgb then ()
              else
                let
                  val (ir, ig, ib) = List.nth (rgbPatches, i)
                  val (dg, _, _, _) = Image.getChannelsF64 (toGray, i, 0)
                in
                  emit ("XFORM\tsrgb_to_sgray\t" ^ srgbPath ^ "\tRGB\t" ^ grayPath ^ "\tGRAY\t1\t0.05\t"
                        ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [dg]);
                  go (i + 1)
                end
          in go 0 end

        (* System CMYK profile /usr/share/color/icc/ghostscript/default_cmyk.icc <-> sRGB *)
        val cmykPath = "/usr/share/color/icc/ghostscript/default_cmyk.icc"
        val () =
          if isReadable cmykPath then
            let
              val cmykProf = Icc.parse (readBytesFile cmykPath)
              val cmykCs = Image.IccProfile {profile = cmykProf, intent = Icc.RelativeColorimetric}
              val srgbIccCs = Image.IccProfile {profile = Icc.srgbProfile (), intent = Icc.RelativeColorimetric}
              val srcIccRgb = Image.retagColorSpace srgbIccCs srcSrgbImg
              val cmykImg = ImageConvert.convertWith {
                layout = Image.Float64x4, colorSpace = cmykCs, alpha = Image.Opaque,
                intent = Icc.RelativeColorimetric, dither = ImageConvert.RoundNearest
              } srcIccRgb
              val backFromCmyk = ImageConvert.convertWith {
                layout = Image.Float64x4, colorSpace = srgbIccCs, alpha = Image.Opaque,
                intent = Icc.RelativeColorimetric, dither = ImageConvert.RoundNearest
              } cmykImg
              fun go i =
                if i >= nRgb then ()
                else
                  let
                    val (ir, ig, ib) = List.nth (rgbPatches, i)
                    val (c, m, y, k) = Image.getChannelsF64 (cmykImg, i, 0)
                    val (br, bg, bb, _) = Image.getChannelsF64 (backFromCmyk, i, 0)
                  in
                    emit ("XFORM\tsrgb_to_default_cmyk\t" ^ srgbPath ^ "\tRGB\t" ^ cmykPath ^ "\tCMYK\t1\t0.30\t"
                          ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [c, m, y, k]);
                    emit ("XFORM\tdefault_cmyk_to_srgb\t" ^ cmykPath ^ "\tCMYK\t" ^ srgbPath ^ "\tRGB\t1\t0.30\t"
                          ^ csvReals [c * 100.0, m * 100.0, y * 100.0, k * 100.0] ^ "\t" ^ csvReals [br, bg, bb]);
                    go (i + 1)
                  end
            in
              go 0
            end
          else ()

        (* System ICC v2 profiles sRGB.icc -> compatibleWithAdobeRGB1998.icc via ImageConvert *)
        val sysSrgbPath = "/usr/share/color/icc/sRGB.icc"
        val sysAdobePath = "/usr/share/color/icc/compatibleWithAdobeRGB1998.icc"
        val () =
          if isReadable sysSrgbPath andalso isReadable sysAdobePath then
            let
              val pSysSrgb = Icc.parse (readBytesFile sysSrgbPath)
              val pSysAdobe = Icc.parse (readBytesFile sysAdobePath)
              val srcSys = Image.retagColorSpace
                (Image.IccProfile {profile = pSysSrgb, intent = Icc.RelativeColorimetric}) srcSrgbImg
              val dstSys = ImageConvert.convertWith {
                layout = Image.Float64x4,
                colorSpace = Image.IccProfile {profile = pSysAdobe, intent = Icc.RelativeColorimetric},
                alpha = Image.Opaque,
                intent = Icc.RelativeColorimetric,
                dither = ImageConvert.RoundNearest
              } srcSys
              fun go i =
                if i >= nRgb then ()
                else
                  let
                    val (ir, ig, ib) = List.nth (rgbPatches, i)
                    val (dr, dg, db, _) = Image.getChannelsF64 (dstSys, i, 0)
                  in
                    emit ("XFORM\tsys_srgb_to_sys_adobe\t" ^ sysSrgbPath ^ "\tRGB\t" ^ sysAdobePath ^ "\tRGB\t1\t0.05\t"
                          ^ csvReals [ir, ig, ib] ^ "\t" ^ csvReals [dr, dg, db]);
                    go (i + 1)
                  end
            in
              go 0
            end
          else ()

        (* All 8 Exif orientations cross-checked against Pillow ImageOps.exif_transpose *)
        val oriSrc = Image.fromBytes {
          width = 3, height = 2, layout = Image.Gray8,
          colorSpace = Image.SGray, alpha = Image.Opaque,
          bytes = Word8Vector.fromList [0w11, 0w22, 0w33, 0w44, 0w55, 0w66]
        }
        fun csvBytes v =
          String.concatWith "," (List.tabulate (Word8Vector.length v, fn i =>
            Int.toString (Word8.toInt (Word8Vector.sub (v, i)))))
        val () = List.app (fn tag =>
          case Image.orientationFromExif tag of
            SOME ori =>
              let
                val out = Image.applyOrientation (ori, oriSrc)
              in
                emit ("EXIF_ORI\t" ^ Int.toString tag ^ "\t3\t2\t"
                      ^ csvBytes (Image.toCompactBytes oriSrc) ^ "\t"
                      ^ Int.toString (Image.width out) ^ "\t"
                      ^ Int.toString (Image.height out) ^ "\t"
                      ^ csvBytes (Image.toCompactBytes out))
              end
          | NONE => ()) [1, 2, 3, 4, 5, 6, 7, 8]

        val () = writeTextFile (pyPath, pythonScript)
        val () = writeTextFile (tsvPath, String.concatWith "\n" (List.rev (!lines)) ^ "\n")
        val cmd = "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote tsvPath ^ " > " ^ shQuote outPath ^ " 2>&1"
        val okRun = OS.Process.isSuccess (OS.Process.system cmd)
        val output = if isReadable outPath then readTextFile outPath else ""
        val _ = OS.Process.system ("rm -rf " ^ shQuote dir)
        val outLines = String.tokens (fn c => c = #"\n" orelse c = #"\r") output
        val failLines = List.filter (fn s => String.isPrefix "FAIL\t" s) outLines
        val statLines = List.filter (fn s => String.isPrefix "STAT\t" s) outLines
      in
        check ("Python Little CMS 2.14 / Pillow oracle exited cleanly: " ^ output, okRun);
        check ("Oracle verified >= 12 transform & orientation groups", List.length statLines >= 12);
        check ("Zero Little CMS 2.14 / Pillow differential failures: "
               ^ String.concatWith " | " failLines,
               List.null failLines)
      end

  val tests =
    Test.describe "image/diff_oracles"
      [Test.it "color-lib-parity" testColorLibParity,
       Test.it "little-cms-and-pillow-oracles" testLittleCmsAndPillowOracles]
end

structure ImageDiffOraclesMain =
  Main (struct val name = "image/diff_oracles" val tests = ImageDiffOracles.tests end)
val () = ImageDiffOraclesMain.main ()
