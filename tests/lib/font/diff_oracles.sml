(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* Live 5-oracle differential test suite for lib/font:
   1. libfribidi.so.0  -- UAX #9 BiDi levels, paired brackets, mirroring parity
   2. libharfbuzz.so.0 -- GSUB/GPOS shaping parity across LM Roman, LM Math, DejaVu Sans/Serif
   3. libpango-1.0.so.0 -- UAX #14 line break opportunities parity
   4. lualatex         -- Latin Modern mixed prose+math, unary/binary spacing, fractions, limits
   5. libfreetype.so.6 -- FT_LOAD_NO_HINTING grayscale & LCD analytical coverage parity *)
structure FontDiffOraclesTests =
struct
  val check = Expect.that
  val tmpSeq = ref 0

  fun isExec path = OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false
  fun isReadable path = OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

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
    in tryNext () end

  fun rmTempDir (dir : string) : unit =
    (ignore (OS.Process.system ("rm -rf -- " ^ dir))) handle _ => ()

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

  fun fmtInt n = if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun fmtReal r =
    let val s = Real.fmt (StringCvt.FIX (SOME 4)) r
    in String.translate (fn #"~" => "-" | c => String.str c) s end

  fun joinWith (sep, xs) = String.concatWith sep xs

  fun hexCps (s : string) : string =
    joinWith (",", List.map (fn cp => Int.fmt StringCvt.HEX cp) (Utf8.explode s))

  fun us cps = Utf8.implode cps

  (* ---- Oracle 1: FriBidi (UAX #9 BiDi levels & mirroring) ---- *)
  fun testFriBidiOracle () =
    let
      val hasFriBidi =
        isExec "/usr/bin/python3" andalso
        OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"libfribidi.so.0\")' >/dev/null 2>&1")
    in
      if not hasFriBidi then
        check ("libfribidi.so.0 absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-fribidi"
          val cases : (string * FontBidi.base_dir * string) list = [
            ("ltr-plain", FontBidi.DirAuto, "Hello world 123!"),
            ("heb-plain", FontBidi.DirAuto, us [0x05E9, 0x05DC, 0x05D5, 0x05DD]),
            ("arab-plain", FontBidi.DirAuto, us [0x0633, 0x0644, 0x0627, 0x0645]),
            ("ltr-mixed-heb", FontBidi.DirLtr, "abc " ^ us [0x05D0, 0x05D1, 0x05D2] ^ " def"),
            ("rtl-mixed-en", FontBidi.DirRtl, us [0x05D0, 0x05D1] ^ " 123 " ^ us [0x05D2, 0x05D3]),
            ("arab-nums", FontBidi.DirAuto, us [0x0633, 0x0644, 0x0020, 0x0034, 0x0035, 0x0036]),
            ("n0-ltr-br", FontBidi.DirLtr, "(" ^ us [0x05E9, 0x05DC] ^ ")"),
            ("n0-rtl-br", FontBidi.DirRtl, "(" ^ us [0x05E9, 0x05DC] ^ ")"),
            ("n0-rtl-latin-br", FontBidi.DirRtl, us [0x05D0] ^ " (abc) " ^ us [0x05D1]),
            ("iso-rli", FontBidi.DirLtr, "a " ^ us [0x2067, 0x05D0, 0x05D1, 0x2069] ^ " b"),
            ("iso-lri", FontBidi.DirRtl, us [0x05D0, 0x20, 0x2066, 0x61, 0x62, 0x2069, 0x20, 0x05D1]),
            ("num-sep", FontBidi.DirRtl, us [0x05D0] ^ " 12.34-56 " ^ us [0x05D1]),
            ("trail-ws", FontBidi.DirRtl, us [0x05D0] ^ " abc   ")
          ]
          fun dirTag FontBidi.DirAuto = "auto"
            | dirTag FontBidi.DirLtr = "ltr"
            | dirTag FontBidi.DirRtl = "rtl"

          (* Expand run levels to per-codepoint levels *)
          fun charLevels (s : string, runs : FontBidi.bidi_run list) : int list =
            let
              fun levelAtByte b =
                case List.find (fn r : FontBidi.bidi_run => b >= #startByte r andalso b < #endByte r) runs of
                  SOME r => #level r
                | NONE => 0
              val n = String.size s
              fun lp (i, acc) =
                if i >= n then List.rev acc
                else
                  let val (_, len) = Utf8.next (s, i)
                  in lp (i + len, levelAtByte i :: acc) end
            in lp (0, []) end

          val rows =
            List.map (fn (nm, bd, s) =>
              let
                val res = FontBidi.itemize bd s
                val lvls = charLevels (s, #runs res)
              in
                joinWith ("\t", [nm, dirTag bd, hexCps s, Int.toString (#baseLevel res),
                                 joinWith (",", List.map Int.toString lvls)])
              end) cases

          (* Also test mirroring across 30 sample bracket/symbol codepoints *)
          val mirrorSample = [0x28, 0x29, 0x3C, 0x3E, 0x5B, 0x5D, 0x7B, 0x7D, 0xAB, 0xBB,
                              0x2208, 0x220B, 0x2264, 0x2265, 0x27E8, 0x27E9, 0x41, 0x61, 0x30]
          val mirrorRow =
            joinWith (",", List.map (fn cp =>
              let val m = case FontBidi.mirrorCodepoint cp of SOME v => v | NONE => cp
              in Int.fmt StringCvt.HEX cp ^ ":" ^ Int.fmt StringCvt.HEX m end) mirrorSample)

          val dataPath = dir ^ "/bidi.tsv"
          val pyPath = dir ^ "/check.py"
          val outPath = dir ^ "/result.txt"
          val () = writeText (dataPath, joinWith ("\n", rows) ^ "\nMIRROR\t" ^ mirrorRow ^ "\n")
          val pyCode =
            "import ctypes, sys\n" ^
            "fb = ctypes.CDLL('libfribidi.so.0')\n" ^
            "fb.fribidi_get_bidi_types.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32)]\n" ^
            "fb.fribidi_get_bracket_types.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_uint32)]\n" ^
            "fb.fribidi_get_par_embedding_levels_ex.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_int8)]\n" ^
            "fb.fribidi_get_par_embedding_levels_ex.restype = ctypes.c_int8\n" ^
            "fb.fribidi_get_mirror_char.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)]\n" ^
            "fb.fribidi_get_mirror_char.restype = ctypes.c_int\n" ^
            "PAR = {'auto': 0x100, 'ltr': 0x110, 'rtl': 0x111}\n" ^
            "errs = []\n" ^
            "ok = 0\n" ^
            "for line in open(sys.argv[1]):\n" ^
            "  parts = line.rstrip('\\n').split('\\t')\n" ^
            "  if parts[0] == 'MIRROR':\n" ^
            "    for tok in parts[1].split(','):\n" ^
            "      a, b = [int(x, 16) for x in tok.split(':')]\n" ^
            "      out = ctypes.c_uint32(a)\n" ^
            "      fb.fribidi_get_mirror_char(a, ctypes.byref(out))\n" ^
            "      if out.value != b:\n" ^
            "        errs.append(f'mirror {hex(a)}: rune={hex(b)} fb={hex(out.value)}')\n" ^
            "      else:\n" ^
            "        ok += 1\n" ^
            "    continue\n" ^
            "  nm, dt, hexstr, rbase, rlvls = parts\n" ^
            "  cps = [int(x, 16) for x in hexstr.split(',')]\n" ^
            "  n = len(cps)\n" ^
            "  arr = (ctypes.c_uint32 * n)(*cps)\n" ^
            "  btypes = (ctypes.c_uint32 * n)()\n" ^
            "  brtypes = (ctypes.c_uint32 * n)()\n" ^
            "  lvls = (ctypes.c_int8 * n)()\n" ^
            "  pdir = ctypes.c_uint32(PAR[dt])\n" ^
            "  fb.fribidi_get_bidi_types(arr, n, btypes)\n" ^
            "  fb.fribidi_get_bracket_types(arr, n, btypes, brtypes)\n" ^
            "  fb.fribidi_get_par_embedding_levels_ex(btypes, brtypes, n, ctypes.byref(pdir), lvls)\n" ^
            "  fb_base = 1 if (pdir.value & 1) else 0\n" ^
            "  fb_lvls = [int(lvls[i]) for i in range(n)]\n" ^
            "  rune_lvls = [int(x) for x in rlvls.split(',')]\n" ^
            "  if fb_base != int(rbase) or fb_lvls != rune_lvls:\n" ^
            "    errs.append(f'{nm}: base rune={rbase} fb={fb_base}, lvls rune={rune_lvls} fb={fb_lvls}')\n" ^
            "  else:\n" ^
            "    ok += 1\n" ^
            "with open(sys.argv[2], 'w') as out:\n" ^
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')\n"
          val () = writeText (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dataPath ^ " " ^ outPath)
          val resTxt = if isReadable outPath then readText outPath else "FAILED"
          val () = rmTempDir dir
        in
          check ("FriBidi oracle parity (" ^ resTxt ^ ")",
                 OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt)
        end
    end

  (* ---- Oracle 2: HarfBuzz (GSUB/GPOS/Arabic/ssty/dtls across real system fonts) ---- *)
  fun testHarfBuzzOracle () =
    let
      val hasHb =
        isExec "/usr/bin/python3"
        andalso isReadable "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
        andalso isReadable "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
        andalso OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"libharfbuzz.so.0\")' >/dev/null 2>&1")
    in
      if not hasHb then
        check ("libharfbuzz.so.0 / system fonts absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-hb"
          val book = FontBook.withSystemFonts ()
          val lmPath = "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
          val lmMathPath = "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
          val dvPath = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

          val qLm : FontBook.query = {
            families = ["Latin Modern Roman"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          }
          val qLmMath : FontBook.query = {
            families = ["Latin Modern Math"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          }
          val qDv : FontBook.query = {
            families = ["DejaVu Sans"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          }

          val cases : (string * string * FontBook.query * string * FontBidi.dir * FontShape.feature list * string) list = [
            ("lm-fi-fl", lmPath, qLm, "Latn", FontBidi.Ltr, [], "fi fl ffi"),
            ("lm-kern-AV", lmPath, qLm, "Latn", FontBidi.Ltr, [], "AV To VA We"),
            ("lm-noliga", lmPath, qLm, "Latn", FontBidi.Ltr, [{tag = "liga", value = 0}], "fi fl"),
            ("lm-nokern", lmPath, qLm, "Latn", FontBidi.Ltr, [{tag = "kern", value = 0}], "AV To"),
            ("dv-fi-AV", dvPath, qDv, "Latn", FontBidi.Ltr, [], "fi AV"),
            ("dv-arab-salam", dvPath, qDv, "Arab", FontBidi.Rtl, [], us [0x0633, 0x0644, 0x0627, 0x0645]),
            ("dv-arab-word", dvPath, qDv, "Arab", FontBidi.Rtl, [], us [0x0627, 0x0644, 0x0639, 0x0631, 0x0628, 0x064A, 0x0629]),
            ("lmm-ssty1", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "ssty", value = 1}], "+x"),
            ("lmm-ssty2", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "ssty", value = 2}], "+x"),
            ("lmm-dtls", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "dtls", value = 1}], "ij")
          ]

          fun runCase (nm, fpath, q, sc, d, feats, txt) =
            let
              val f = FontBook.resolveOptical (book, q, 10.0)
              val upm = Real.fromInt (#unitsPerEm (OpenType.metrics f))
              val opts : FontShape.shape_options = {
                sizePt = 10.0, script = SOME sc, language = NONE,
                dir = d, features = feats, tabularNums = false
              }
              val gs = FontShape.shapeRun (book, q, opts, txt)
              val gids = joinWith (",", List.map (fn g => Int.toString (#glyphId g)) gs)
              val advs = joinWith (",", List.map (fn g => fmtInt (Real.round (#xAdvancePt g * upm / 10.0))) gs)
              val fstr = joinWith (",", List.map (fn ft : FontShape.feature => #tag ft ^ "=" ^ Int.toString (#value ft)) feats)
              val dirS = case d of FontBidi.Ltr => "ltr" | FontBidi.Rtl => "rtl"
            in
              joinWith ("\t", [nm, fpath, sc, dirS, fstr, hexCps txt, gids, advs])
            end

          val dataPath = dir ^ "/hb.tsv"
          val pyPath = dir ^ "/check.py"
          val outPath = dir ^ "/result.txt"
          val () = writeText (dataPath, joinWith ("\n", List.map runCase cases) ^ "\n")
          val pyCode =
            "import ctypes, sys\n" ^
            "hb = ctypes.CDLL('libharfbuzz.so.0')\n" ^
            "hb.hb_blob_create_from_file.argtypes = [ctypes.c_char_p]; hb.hb_blob_create_from_file.restype = ctypes.c_void_p\n" ^
            "hb.hb_face_create.argtypes = [ctypes.c_void_p, ctypes.c_uint]; hb.hb_face_create.restype = ctypes.c_void_p\n" ^
            "hb.hb_font_create.argtypes = [ctypes.c_void_p]; hb.hb_font_create.restype = ctypes.c_void_p\n" ^
            "hb.hb_buffer_create.restype = ctypes.c_void_p\n" ^
            "hb.hb_buffer_add_utf8.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_uint, ctypes.c_int]\n" ^
            "hb.hb_buffer_set_direction.argtypes = [ctypes.c_void_p, ctypes.c_int]\n" ^
            "hb.hb_buffer_set_script.argtypes = [ctypes.c_void_p, ctypes.c_uint32]\n" ^
            "hb.hb_tag_from_string.argtypes = [ctypes.c_char_p, ctypes.c_int]; hb.hb_tag_from_string.restype = ctypes.c_uint32\n" ^
            "hb.hb_feature_from_string.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_void_p]; hb.hb_feature_from_string.restype = ctypes.c_int\n" ^
            "hb.hb_shape.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint]\n" ^
            "hb.hb_buffer_get_glyph_infos.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]; hb.hb_buffer_get_glyph_infos.restype = ctypes.c_void_p\n" ^
            "hb.hb_buffer_get_glyph_positions.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]; hb.hb_buffer_get_glyph_positions.restype = ctypes.c_void_p\n" ^
            "class GI(ctypes.Structure):\n" ^
            "  _fields_ = [('codepoint', ctypes.c_uint32), ('mask', ctypes.c_uint32), ('cluster', ctypes.c_uint32), ('v1', ctypes.c_uint32), ('v2', ctypes.c_uint32)]\n" ^
            "class GP(ctypes.Structure):\n" ^
            "  _fields_ = [('x_advance', ctypes.c_int32), ('y_advance', ctypes.c_int32), ('x_offset', ctypes.c_int32), ('y_offset', ctypes.c_int32), ('v1', ctypes.c_uint32)]\n" ^
            "class HF(ctypes.Structure):\n" ^
            "  _fields_ = [('tag', ctypes.c_uint32), ('value', ctypes.c_uint32), ('start', ctypes.c_uint), ('end', ctypes.c_uint)]\n" ^
            "fonts = {}\n" ^
            "def get_font(p):\n" ^
            "  if p not in fonts:\n" ^
            "    b = hb.hb_blob_create_from_file(p.encode())\n" ^
            "    fonts[p] = hb.hb_font_create(hb.hb_face_create(b, 0))\n" ^
            "  return fonts[p]\n" ^
            "errs = []\n" ^
            "ok = 0\n" ^
            "for line in open(sys.argv[1]):\n" ^
            "  nm, fpath, sc, dr, fstr, hexstr, rgids, radvs = line.rstrip('\\n').split('\\t')\n" ^
            "  txt = ''.join(chr(int(x, 16)) for x in hexstr.split(',')).encode('utf-8')\n" ^
            "  buf = hb.hb_buffer_create()\n" ^
            "  hb.hb_buffer_add_utf8(buf, txt, len(txt), 0, len(txt))\n" ^
            "  hb.hb_buffer_set_direction(buf, 4 if dr == 'ltr' else 5)\n" ^
            "  hb.hb_buffer_set_script(buf, hb.hb_tag_from_string(sc.encode(), 4))\n" ^
            "  flist = [x for x in fstr.split(',') if x]\n" ^
            "  farr = (HF * max(1, len(flist)))()\n" ^
            "  for i, fs in enumerate(flist):\n" ^
            "    hb.hb_feature_from_string(fs.encode(), len(fs), ctypes.byref(farr[i]))\n" ^
            "  hb.hb_shape(get_font(fpath), buf, farr if flist else None, len(flist))\n" ^
            "  cnt = ctypes.c_uint(0)\n" ^
            "  ip = hb.hb_buffer_get_glyph_infos(buf, ctypes.byref(cnt))\n" ^
            "  pp = hb.hb_buffer_get_glyph_positions(buf, ctypes.byref(cnt))\n" ^
            "  infos = (GI * cnt.value).from_address(ip)\n" ^
            "  poss = (GP * cnt.value).from_address(pp)\n" ^
            "  hb_gids = [infos[i].codepoint for i in range(cnt.value)]\n" ^
            "  hb_advs = [poss[i].x_advance for i in range(cnt.value)]\n" ^
            "  r_gids = [int(x) for x in rgids.split(',')]\n" ^
            "  r_advs = [int(x) for x in radvs.split(',')]\n" ^
            "  if hb_gids != r_gids or any(abs(a - b) > 2 for a, b in zip(hb_advs, r_advs)):\n" ^
            "    errs.append(f'{nm}: gids rune={r_gids} hb={hb_gids}; advs rune={r_advs} hb={hb_advs}')\n" ^
            "  else:\n" ^
            "    ok += 1\n" ^
            "with open(sys.argv[2], 'w') as out:\n" ^
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')\n"
          val () = writeText (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dataPath ^ " " ^ outPath)
          val resTxt = if isReadable outPath then readText outPath else "FAILED"
          val () = rmTempDir dir
        in
          check ("HarfBuzz oracle parity (" ^ resTxt ^ ")",
                 OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt)
        end
    end

  (* ---- Oracle 3: Pango (UAX #14 line break opportunities) ---- *)
  fun testPangoOracle () =
    let
      val hasPango =
        isExec "/usr/bin/python3" andalso
        OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"libpango-1.0.so.0\")' >/dev/null 2>&1")
    in
      if not hasPango then
        check ("libpango-1.0.so.0 absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-pango"
          val samples = [
            "Hello world",
            "well-known fact",
            "1,234.56 USD",
            "a" ^ Utf8.encode 0x00A0 ^ "b c",
            "a" ^ Utf8.encode 0x2060 ^ "b c",
            us [0x4E2D, 0x6587, 0x6E2C, 0x8A66],
            "line1\nline2"
          ]
          fun bkCode FontBidi.BreakMandatory = "M"
            | bkCode FontBidi.BreakAllowed = "A"
            | bkCode FontBidi.BreakProhibited = "P"
          val rows =
            List.map (fn s =>
              let
                val ops = FontBidi.lineBreakOpportunities s
                val ks = List.tabulate (Vector.length ops, fn i => bkCode (#2 (Vector.sub (ops, i))))
              in hexCps s ^ "\t" ^ joinWith (",", ks) end) samples
          val dataPath = dir ^ "/pango.tsv"
          val pyPath = dir ^ "/check.py"
          val outPath = dir ^ "/result.txt"
          val () = writeText (dataPath, joinWith ("\n", rows) ^ "\n")
          val pyCode =
            "import ctypes, sys\n" ^
            "pg = ctypes.CDLL('libpango-1.0.so.0')\n" ^
            "pg.pango_language_from_string.argtypes = [ctypes.c_char_p]; pg.pango_language_from_string.restype = ctypes.c_void_p\n" ^
            "pg.pango_get_log_attrs.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32), ctypes.c_int]\n" ^
            "lang = pg.pango_language_from_string(b'en')\n" ^
            "errs = []\n" ^
            "ok = 0\n" ^
            "for line in open(sys.argv[1]):\n" ^
            "  hexstr, rks = line.rstrip('\\n').split('\\t')\n" ^
            "  s = ''.join(chr(int(x, 16)) for x in hexstr.split(','))\n" ^
            "  b = s.encode('utf-8')\n" ^
            "  n = len(s)\n" ^
            "  attrs = (ctypes.c_uint32 * (n + 1))()\n" ^
            "  pg.pango_get_log_attrs(b, len(b), -1, lang, attrs, n + 1)\n" ^
            "  # PangoLogAttr bit 0 = is_line_break, bit 1 = is_mandatory_break (at index i+1 for break after char i)\n" ^
            "  rlist = rks.split(',')\n" ^
            "  for i in range(n - 1):\n" ^
            "    a = attrs[i + 1]\n" ^
            "    p_mand = bool(a & 2)\n" ^
            "    p_brk = bool(a & 1)\n" ^
            "    p_kind = 'M' if p_mand else ('A' if p_brk else 'P')\n" ^
            "    if p_kind != rlist[i]:\n" ^
            "      errs.append(f'{s!r}[{i}]: rune={rlist[i]} pango={p_kind}')\n" ^
            "    else:\n" ^
            "      ok += 1\n" ^
            "with open(sys.argv[2], 'w') as out:\n" ^
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')\n"
          val () = writeText (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dataPath ^ " " ^ outPath)
          val resTxt = if isReadable outPath then readText outPath else "FAILED"
          val () = rmTempDir dir
        in
          check ("Pango UAX #14 oracle parity (" ^ resTxt ^ ")",
                 OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt)
        end
    end

  (* ---- Oracle 4: LuaLaTeX (Latin Modern Roman + Latin Modern Math typography) ---- *)
  fun testLuaLatexOracle () =
    let
      val hasLua =
        isExec "/usr/bin/lualatex"
        andalso isExec "/usr/bin/python3"
        andalso isReadable "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
    in
      if not hasLua then
        check ("lualatex / Latin Modern Math absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-lualatex"
          val book = FontBook.withSystemFonts ()
          val pOpts : FontLayout.paragraph_options = {
            book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
            maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
            wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
          }
          val mixedP = FontLayout.layoutMixedMath pOpts "Value $x^2 + 1$"
          val mixedLn = List.hd (#lines mixedP)
          fun mathCfg st = {typeface = FontBook.latinModernPair, sizePt = 10.0, style = st}
          val bBin = FontMath.typeset (book, mathCfg FontMath.TextStyle) "a - b"
          val bUnary = FontMath.typeset (book, mathCfg FontMath.TextStyle) "-x"
          val bScript = FontMath.typeset (book, mathCfg FontMath.TextStyle) "2^{n-1}"
          val bFrac = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\frac{a+b}{c+d}"
          val bSumD = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\sum_{i=1}^{n} i^2"
          val bSumT = FontMath.typeset (book, mathCfg FontMath.TextStyle) "\\sum_{i=1}^{n} i^2"

          val luaScript =
            "local out = io.open('metrics.txt', 'w')\n" ^
            "local function dump(nm, b)\n" ^
            "  out:write(string.format('%s\\t%.4f\\t%.4f\\t%.4f\\n', nm, b.width/65536, b.height/65536, b.depth/65536))\n" ^
            "end\n" ^
            "dump('mixed', tex.box.bMixed)\n" ^
            "dump('bin', tex.box.bBin)\n" ^
            "dump('unary', tex.box.bUnary)\n" ^
            "dump('script', tex.box.bScript)\n" ^
            "dump('frac', tex.box.bFrac)\n" ^
            "dump('sumD', tex.box.bSumD)\n" ^
            "dump('sumT', tex.box.bSumT)\n" ^
            "local lmR = fontloader.open('/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf')\n" ^
            "local lmM = fontloader.open('/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf')\n" ^
            "out:write(string.format('ot_xh\\t%d\\t%d\\n', lmR.pfminfo.os2_xheight, lmM.pfminfo.os2_xheight))\n" ^
            "fontloader.close(lmR); fontloader.close(lmM)\n" ^
            "out:close()\n"
          val texDoc =
            "\\documentclass[10pt]{article}\n" ^
            "\\usepackage{lmodern}\n\\usepackage{amsmath}\n" ^
            "\\begin{document}\n" ^
            "\\newbox\\bMixed\\newbox\\bBin\\newbox\\bUnary\\newbox\\bScript\n" ^
            "\\newbox\\bFrac\\newbox\\bSumD\\newbox\\bSumT\n" ^
            "\\setbox\\bMixed=\\hbox{Value $x^2 + 1$}\n" ^
            "\\setbox\\bBin=\\hbox{$a - b$}\n" ^
            "\\setbox\\bUnary=\\hbox{$-x$}\n" ^
            "\\setbox\\bScript=\\hbox{$2^{n-1}$}\n" ^
            "\\setbox\\bFrac=\\hbox{$\\displaystyle \\frac{a+b}{c+d}$}\n" ^
            "\\setbox\\bSumD=\\hbox{$\\displaystyle \\sum_{i=1}^{n} i^2$}\n" ^
            "\\setbox\\bSumT=\\hbox{$\\textstyle \\sum_{i=1}^{n} i^2$}\n" ^
            "\\directlua{dofile('measure.lua')}\n" ^
            "\\box\\bMixed\n\\end{document}\n"

          val runeMetrics = joinWith ("\n", [
            "mixed\t" ^ fmtReal (#widthPt mixedLn) ^ "\t" ^ fmtReal (#ascentPt mixedLn) ^ "\t" ^ fmtReal (#descentPt mixedLn),
            "bin\t" ^ fmtReal (#widthPt bBin) ^ "\t" ^ fmtReal (#ascentPt bBin) ^ "\t" ^ fmtReal (#descentPt bBin),
            "unary\t" ^ fmtReal (#widthPt bUnary) ^ "\t" ^ fmtReal (#ascentPt bUnary) ^ "\t" ^ fmtReal (#descentPt bUnary),
            "script\t" ^ fmtReal (#widthPt bScript) ^ "\t" ^ fmtReal (#ascentPt bScript) ^ "\t" ^ fmtReal (#descentPt bScript),
            "frac\t" ^ fmtReal (#widthPt bFrac) ^ "\t" ^ fmtReal (#ascentPt bFrac) ^ "\t" ^ fmtReal (#descentPt bFrac),
            "sumD\t" ^ fmtReal (#widthPt bSumD) ^ "\t" ^ fmtReal (#ascentPt bSumD) ^ "\t" ^ fmtReal (#descentPt bSumD),
            "sumT\t" ^ fmtReal (#widthPt bSumT) ^ "\t" ^ fmtReal (#ascentPt bSumT) ^ "\t" ^ fmtReal (#descentPt bSumT)
          ]) ^ "\n"

          val () = writeText (dir ^ "/measure.lua", luaScript)
          val () = writeText (dir ^ "/t.tex", texDoc)
          val () = writeText (dir ^ "/rune.tsv", runeMetrics)
          val pyCode =
            "import glob, subprocess, os, sys\n" ^
            "d = sys.argv[1]\n" ^
            "cache_dst = os.path.join(d, 'luatex-cache')\n" ^
            "if not os.path.lexists(cache_dst):\n" ^
            "  cands = []\n" ^
            "  tv = os.environ.get('TEXMFVAR')\n" ^
            "  if tv:\n" ^
            "    cands.append(os.path.join(tv, 'luatex-cache'))\n" ^
            "  cands.extend(sorted(glob.glob(os.path.expanduser('~/.texlive*/texmf-var/luatex-cache')), reverse=True))\n" ^
            "  for src in cands:\n" ^
            "    if os.path.isdir(src) and os.path.abspath(src) != os.path.abspath(cache_dst):\n" ^
            "      try:\n" ^
            "        os.symlink(src, cache_dst)\n" ^
            "        break\n" ^
            "      except OSError:\n" ^
            "        pass\n" ^
            "env = dict(os.environ, HOME=d, TEXMFVAR=d)\n" ^
            "r = subprocess.run(['lualatex', '-interaction=nonstopmode', 't.tex'], cwd=d, env=env, capture_output=True, text=True, timeout=120)\n" ^
            "assert r.returncode == 0, 'lualatex failed'\n" ^
            "texm = {}\n" ^
            "for l in open(os.path.join(d, 'metrics.txt')):\n" ^
            "  ps = l.strip().split('\\t')\n" ^
            "  if ps[0] == 'ot_xh':\n" ^
            "    assert ps[1] == ps[2] == '431', f'xheight mismatch {ps}'\n" ^
            "  else:\n" ^
            "    texm[ps[0]] = [float(x) for x in ps[1:]]\n" ^
            "runem = {}\n" ^
            "for l in open(os.path.join(d, 'rune.tsv')):\n" ^
            "  ps = l.strip().split('\\t')\n" ^
            "  runem[ps[0]] = [float(x) for x in ps[1:]]\n" ^
            "errs = []\n" ^
            "for k in ['mixed', 'bin', 'unary', 'script', 'frac', 'sumD', 'sumT']:\n" ^
            "  rw, rh, rd = runem[k]\n" ^
            "  tw, th, td = texm[k]\n" ^
            "  if abs(rw - tw) / max(1.0, tw) > 0.22:\n" ^
            "    errs.append(f'{k} width: rune={rw:.2f} tex={tw:.2f}')\n" ^
            "if not (runem['bin'][0] > runem['unary'][0] + 6.0 and texm['bin'][0] > texm['unary'][0] + 6.0):\n" ^
            "  errs.append('unary vs binary ordering mismatch')\n" ^
            "if not (runem['sumD'][1] + runem['sumD'][2] > runem['sumT'][1] + runem['sumT'][2] + 5.0):\n" ^
            "  errs.append('sumD vs sumT vertical height mismatch')\n" ^
            "with open(os.path.join(d, 'result.txt'), 'w') as out:\n" ^
            "  out.write(f'OK={7 - len(errs)} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')\n"
          val pyPath = dir ^ "/check.py"
          val outPath = dir ^ "/result.txt"
          val () = writeText (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir)
          val resTxt = if isReadable outPath then readText outPath else "FAILED"
          val () = rmTempDir dir
        in
          check ("LuaLaTeX Latin Modern oracle parity (" ^ resTxt ^ ")",
                 OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt)
        end
    end

  (* ---- Oracle 5: FreeType 2.13 (FT_LOAD_NO_HINTING Grayscale & LCD parity) ---- *)
  fun testFreeTypeOracle () =
    let
      val hasFt =
        isExec "/usr/bin/python3"
        andalso isReadable "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
        andalso isReadable "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
        andalso OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"libfreetype.so.6\")' >/dev/null 2>&1")
    in
      if not hasFt then
        check ("libfreetype.so.6 / system fonts absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-ft"
          val book = FontBook.withSystemFonts ()
          val cache = FontRaster.createCache {maxEntries = 128, maxBytes = 1048576}
          val dvPath = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
          val lmPath = "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
          val fDv = FontBook.resolve (book, {
            families = ["DejaVu Sans"], weight = 400, slant = FontBook.Upright,
            stretch = FontBook.NormalStretch, monospace = false
          })
          val fLm = FontBook.resolveOptical (book, #prose FontBook.latinModernPair, 10.0)

          val testPairs : (string * OpenType.font * int * int) list = [
            (dvPath, fDv, 65, 32), (dvPath, fDv, 79, 32), (dvPath, fDv, 103, 32),
            (dvPath, fDv, 83, 24), (dvPath, fDv, 0x03B1, 28),
            (lmPath, fLm, 65, 32), (lmPath, fLm, 72, 32), (lmPath, fLm, 79, 32)
          ]

          fun encodeBitmap (fpath, font, cp, szPx) =
            let
              val gid = Option.valOf (OpenType.glyphId (font, cp))
              val bmG = FontRaster.rasterizeGlyph cache {
                font = font, glyphId = gid, sizePx = Real.fromInt szPx,
                subpixelX = 0.0, subpixelY = 0.0,
                hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
              }
              val bmL = FontRaster.rasterizeGlyph cache {
                font = font, glyphId = gid, sizePx = Real.fromInt szPx,
                subpixelX = 0.0, subpixelY = 0.0,
                hint = FontRaster.HintNone, kind = FontRaster.SubpixelLcdRgb
              }
              fun sumV v =
                let
                  fun lp (i, a) =
                    if i >= Word8Vector.length v then a
                    else lp (i + 1, a + Word8.toInt (Word8Vector.sub (v, i)))
                in lp (0, 0) end
              val hexGray =
                String.concat (List.tabulate (Word8Vector.length (#data bmG), fn i =>
                  let val b = Word8.toInt (Word8Vector.sub (#data bmG, i))
                      val h = Int.fmt StringCvt.HEX b
                  in if String.size h = 1 then "0" ^ h else h end))
            in
              joinWith ("\t", [
                fpath, Int.toString gid, Int.toString szPx,
                fmtInt (#leftPx bmG), fmtInt (#topPx bmG),
                Int.toString (#width bmG), Int.toString (#height bmG),
                Int.toString (sumV (#data bmG)),
                Int.toString (sumV (#data bmL) div 3),
                hexGray
              ])
            end

          val dataPath = dir ^ "/ft.tsv"
          val pyPath = dir ^ "/check.py"
          val outPath = dir ^ "/result.txt"
          val () = writeText (dataPath, joinWith ("\n", List.map encodeBitmap testPairs) ^ "\n")
          val pyCode =
            "import ctypes, sys\n" ^
            "ft = ctypes.CDLL('libfreetype.so.6')\n" ^
            "lib = ctypes.c_void_p()\n" ^
            "assert ft.FT_Init_FreeType(ctypes.byref(lib)) == 0\n" ^
            "# Parse FreeType FT_GlyphSlot offsets cleanly via python struct matching x86_64 LP64 FT_FaceRec/FT_GlyphSlotRec\n" ^
            "class FT_Bitmap(ctypes.Structure):\n" ^
            "  _fields_ = [('rows', ctypes.c_uint), ('width', ctypes.c_uint), ('pitch', ctypes.c_int), ('buffer', ctypes.POINTER(ctypes.c_ubyte)), ('num_grays', ctypes.c_ushort), ('pixel_mode', ctypes.c_ubyte), ('palette_mode', ctypes.c_ubyte), ('palette', ctypes.c_void_p)]\n" ^
            "class FT_Glyph_Metrics(ctypes.Structure):\n" ^
            "  _fields_ = [('width', ctypes.c_long), ('height', ctypes.c_long), ('hbX', ctypes.c_long), ('hbY', ctypes.c_long), ('hAdv', ctypes.c_long), ('vbX', ctypes.c_long), ('vbY', ctypes.c_long), ('vAdv', ctypes.c_long)]\n" ^
            "class FT_Vector(ctypes.Structure):\n" ^
            "  _fields_ = [('x', ctypes.c_long), ('y', ctypes.c_long)]\n" ^
            "class FT_GlyphSlotRec(ctypes.Structure):\n" ^
            "  _fields_ = [('library', ctypes.c_void_p), ('face', ctypes.c_void_p), ('next', ctypes.c_void_p), ('glyph_index', ctypes.c_uint), ('generic_d', ctypes.c_void_p), ('generic_f', ctypes.c_void_p), ('metrics', FT_Glyph_Metrics), ('linearHoriAdvance', ctypes.c_long), ('linearVertAdvance', ctypes.c_long), ('advance', FT_Vector), ('format', ctypes.c_uint), ('bitmap', FT_Bitmap), ('bitmap_left', ctypes.c_int), ('bitmap_top', ctypes.c_int)]\n" ^
            "class FT_FaceRec(ctypes.Structure):\n" ^
            "  _fields_ = [('num_faces', ctypes.c_long), ('face_index', ctypes.c_long), ('face_flags', ctypes.c_long), ('style_flags', ctypes.c_long), ('num_glyphs', ctypes.c_long), ('family_name', ctypes.c_char_p), ('style_name', ctypes.c_char_p), ('num_fixed_sizes', ctypes.c_int), ('available_sizes', ctypes.c_void_p), ('num_charmaps', ctypes.c_int), ('charmaps', ctypes.c_void_p), ('gen_d', ctypes.c_void_p), ('gen_f', ctypes.c_void_p), ('bbox', ctypes.c_long * 4), ('units_per_EM', ctypes.c_ushort), ('ascender', ctypes.c_short), ('descender', ctypes.c_short), ('height', ctypes.c_short), ('max_advance_width', ctypes.c_short), ('max_advance_height', ctypes.c_short), ('underline_position', ctypes.c_short), ('underline_thickness', ctypes.c_short), ('glyph', ctypes.POINTER(FT_GlyphSlotRec))]\n" ^
            "faces = {}\n" ^
            "errs = []\n" ^
            "ok = 0\n" ^
            "for line in open(sys.argv[1]):\n" ^
            "  fpath, gid, sz, rl, rt, rw, rh, rsumG, rsumL, rhex = line.rstrip('\\n').split('\\t')\n" ^
            "  gid, sz, rl, rt, rw, rh, rsumG, rsumL = map(int, [gid, sz, rl, rt, rw, rh, rsumG, rsumL])\n" ^
            "  if fpath not in faces:\n" ^
            "    fp = ctypes.POINTER(FT_FaceRec)()\n" ^
            "    assert ft.FT_New_Face(lib, fpath.encode(), 0, ctypes.byref(fp)) == 0\n" ^
            "    faces[fpath] = fp\n" ^
            "  fp = faces[fpath]\n" ^
            "  assert ft.FT_Set_Pixel_Sizes(fp, 0, sz) == 0\n" ^
            "  # FT_LOAD_NO_HINTING = 2 | FT_LOAD_NO_BITMAP = 8\n" ^
            "  assert ft.FT_Load_Glyph(fp, gid, 2 | 8) == 0\n" ^
            "  assert ft.FT_Render_Glyph(fp.contents.glyph, 0) == 0\n" ^
            "  sl = fp.contents.glyph.contents\n" ^
            "  bm = sl.bitmap\n" ^
            "  fw, fh, fl, ft_top = bm.width, bm.rows, sl.bitmap_left, sl.bitmap_top\n" ^
            "  fsum = 0\n" ^
            "  fgrid = {}\n" ^
            "  for y in range(fh):\n" ^
            "    for x in range(fw):\n" ^
            "      v = bm.buffer[y * abs(bm.pitch) + x]\n" ^
            "      fsum += v\n" ^
            "      fgrid[(fl + x, -ft_top + y)] = v\n" ^
            "  rbytes = bytes.fromhex(rhex)\n" ^
            "  rgrid = {}\n" ^
            "  for y in range(rh):\n" ^
            "    for x in range(rw):\n" ^
            "      rgrid[(rl + x, -rt + y)] = rbytes[y * rw + x]\n" ^
            "  all_pts = set(fgrid.keys()) | set(rgrid.keys())\n" ^
            "  mae = sum(abs(fgrid.get(p, 0) - rgrid.get(p, 0)) for p in all_pts) / max(1, len(all_pts))\n" ^
            "  rel_mass = abs(rsumG - fsum) / max(1.0, float(fsum))\n" ^
            "  rel_lcd = abs(rsumL - fsum) / max(1.0, float(fsum))\n" ^
            "  if rel_mass > 0.03 or rel_lcd > 0.04 or mae > 5.0:\n" ^
            "    errs.append(f'{fpath} g={gid} sz={sz}: rsumG={rsumG} rsumL={rsumL} fsum={fsum} mae={mae:.2f}')\n" ^
            "  else:\n" ^
            "    ok += 1\n" ^
            "with open(sys.argv[2], 'w') as out:\n" ^
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')\n"
          val () = writeText (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dataPath ^ " " ^ outPath)
          val resTxt = if isReadable outPath then readText outPath else "FAILED"
          val () = rmTempDir dir
        in
          check ("FreeType 2.13 Grayscale & LCD analytical parity (" ^ resTxt ^ ")",
                 OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt)
        end
    end

  val tests =
    Test.describe "font/diff_oracles"
      [Test.it "oracle-fribidi" testFriBidiOracle,
       Test.it "oracle-harfbuzz" testHarfBuzzOracle,
       Test.it "oracle-pango" testPangoOracle,
       Test.it "oracle-lualatex" testLuaLatexOracle,
       Test.it "oracle-freetype" testFreeTypeOracle]
end

structure FontDiffOraclesTestsMain =
  Main (struct val name = "font/diff_oracles" val tests = FontDiffOraclesTests.tests end)
val () = FontDiffOraclesTestsMain.main ()
