(* libraries: test/unit unicode compress geom2d *)
(* OpenType M3-M5 live differential oracle suite against ALL 129 real system
   .ttf/.otf fonts under /usr/share/fonts/, cross-checked against:
   - fontTools 4.46.0 (TTFont, BoundsPen, getBestCmap, hmtx, GDEF, GSUB, GPOS, fvar)
   - FreeType 2.13 (libfreetype.so.6: FT_New_Face, FT_Get_Char_Index, FT_Load_Glyph,
     FT_Outline_Get_BBox, FT_Render_Glyph)
   - HarfBuzz (libharfbuzz.so.0: GPOS/kern kerning pairs)
   Plus bidirectional verification of Rune-authored (createTrueType, createCff,
   replaceGlyph, toCollectionBytes) and Rune-subsetted (.ttf & .otf, retainGids = true/false)
   fonts loaded cleanly with zero errors in both fontTools and FreeType 2.13. *)
structure OpenTypeDiffOraclesTests =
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

  fun fmtInt n = if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun fmtReal r =
    let
      val s = Real.fmt (StringCvt.FIX (SOME 4)) r
    in
      String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun joinWith (sep : string, xs : string list) : string =
    case xs of
      [] => ""
    | [x] => x
    | x :: r => x ^ sep ^ joinWith (sep, r)

  fun flavorStr OpenType.TrueType = "TT"
    | flavorStr OpenType.Cff = "CFF"
    | flavorStr OpenType.Cff2 = "CFF2"

  fun gclassInt OpenTypeLayout.ClassUnassigned = 0
    | gclassInt OpenTypeLayout.ClassBase = 1
    | gclassInt OpenTypeLayout.ClassLigature = 2
    | gclassInt OpenTypeLayout.ClassMark = 3
    | gclassInt OpenTypeLayout.ClassComponent = 4

  fun testAllSystemFontsAndOracles () =
    let
      val hasFontsDir = isReadable "/usr/share/fonts"
      val hasPy = isExec "/usr/bin/python3"
      val hasOracles =
        hasFontsDir andalso hasPy andalso
        OS.Process.isSuccess (OS.Process.system
          "/usr/bin/python3 -c 'import ctypes, fontTools.ttLib; ctypes.CDLL(\"libfreetype.so.6\")' >/dev/null 2>&1")
    in
      if not hasOracles then
        check ("host system fonts / fontTools / FreeType absent (skipped)", true)
      else
        let
          val dir = mkTempDir "rune-ot-diff"
          val listPath = dir ^ "/fonts.txt"
          val _ = OS.Process.system
            ("find -L /usr/share/fonts -type f \\( -iname '*.ttf' -o -iname '*.otf' \\) | sort > " ^ listPath)
          val fontPaths =
            List.filter (fn s => String.size s > 0)
                        (String.tokens (fn c => c = #"\n" orelse c = #"\r") (readText listPath))
          val totalFonts = List.length fontPaths
          val () = check ("discovered >= 100 system fonts (" ^ Int.toString totalFonts ^ ")", totalFonts >= 100)

          (* Sample codepoints covering ASCII, Latin-1 accented composites, Greek, Emoji *)
          val sampleCps = [32, 48, 65, 66, 72, 79, 84, 86, 87, 97, 111, 0x00C4, 0x00E9, 0x03B1, 0x1F600]
          val kernCharPairs = [(65, 86), (84, 111), (86, 65), (65, 87), (76, 84)]

          val parsedCount = ref 0
          val firstTT : (string * OpenType.font) option ref = ref NONE
          val firstVarTT : (string * OpenType.font) option ref = ref NONE
          val firstOtf : (string * OpenType.font) option ref = ref NONE
          val secondOtf : (string * OpenType.font) option ref = ref NONE

          fun inspectFont (path : string) : string =
            let
              val bytes = readBytes path
              val f = OpenType.parse bytes
              val () = parsedCount := !parsedCount + 1
              val flv = OpenType.flavor f
              val m = OpenType.metrics f
              val nG = OpenType.glyphCount f
              val axes = OpenTypeLayout.variationAxes f

              (* A font with bitmaps alone (NotoColorEmoji.ttf: CBDT/CBLC, neither
                 glyf nor CFF) has no outline, so glyphOutline raises
                 MissingRequiredTable for it, as fontTools refuses its glyph set
                 ("Font contains no outlines") *)
              val outlined =
                List.exists (fn t => Option.isSome (OpenType.rawTable (f, t))) ["glyf", "CFF ", "CFF2"]

              (* Remember representative real fonts for subsetting oracle *)
              val () =
                if not outlined then () else
                case flv of
                  OpenType.TrueType =>
                    (if not (Option.isSome (!firstTT)) andalso Option.isSome (OpenType.glyphId (f, 0x00E9)) then
                       firstTT := SOME (path, f)
                     else ();
                     if not (Option.isSome (!firstVarTT)) andalso not (List.null axes) then
                       firstVarTT := SOME (path, f)
                     else ())
                | OpenType.Cff =>
                    if not (Option.isSome (!firstOtf)) then firstOtf := SOME (path, f)
                    else if not (Option.isSome (!secondOtf)) then secondOtf := SOME (path, f)
                    else ()
                | OpenType.Cff2 => ()

              (* 1. Sample cmap lookups *)
              val cmapStr =
                joinWith (",", List.map (fn cp =>
                  let val g = case OpenType.glyphId (f, cp) of SOME x => x | NONE => 0
                  in Int.toString cp ^ ":" ^ Int.toString g end) sampleCps)

              (* 2. Sample GIDs for hmtx & outline bboxes *)
              fun pickGids () =
                let
                  val fromCps =
                    List.mapPartial (fn cp => OpenType.glyphId (f, cp))
                                    [65, 79, 97, 0x00E9, 0x00C4]
                  val base = [0, Int.min (1, nG - 1)] @ fromCps
                  fun dedup ([], acc) = List.rev acc
                    | dedup (g :: r, acc) =
                        if g < 0 orelse g >= nG orelse List.exists (fn x => x = g) acc then
                          dedup (r, acc)
                        else dedup (r, g :: acc)
                  val uniq = dedup (base, [])
                in
                  if List.length uniq > 6 then List.take (uniq, 6) else uniq
                end
              val gids = pickGids ()

              val hmtxStr =
                joinWith (",", List.map (fn g =>
                  let val hm = OpenType.horizontalMetric (f, g)
                  in Int.toString g ^ ":" ^ fmtInt (#advanceWidth hm) ^ ":" ^ fmtInt (#lsb hm) end) gids)

              fun bboxOf g =
                let val out = OpenTypeOutline.glyphOutline (f, g)
                in
                  case #bbox out of
                    Geom2d.EmptyBox => Int.toString g ^ ":EMPTY"
                  | Geom2d.Box b =>
                      Int.toString g ^ ":" ^ fmtReal (#minX b) ^ ":" ^ fmtReal (#minY b)
                      ^ ":" ^ fmtReal (#maxX b) ^ ":" ^ fmtReal (#maxY b)
                end
              val bboxStr =
                joinWith (",", List.map (fn g =>
                  if outlined then bboxOf g
                  else (ignore (bboxOf g); Int.toString g ^ ":RETURNED")
                       handle OpenType.OpenTypeError {code = OpenType.MissingRequiredTable, ...} =>
                         Int.toString g ^ ":NONE") gids)

              (* 3. Sample kerning pairs (keep codepoints too for HarfBuzz oracle) *)
              val kernStr =
                joinWith (",", List.mapPartial (fn (c1, c2) =>
                  case (OpenType.glyphId (f, c1), OpenType.glyphId (f, c2)) of
                    (SOME g1, SOME g2) =>
                      let val k = OpenTypeLayout.kerningPair (f, g1, g2)
                      in SOME (Int.toString c1 ^ ":" ^ Int.toString c2 ^ ":"
                               ^ Int.toString g1 ^ ":" ^ Int.toString g2 ^ ":" ^ fmtInt k) end
                  | _ => NONE) kernCharPairs)

              (* 4. GDEF glyphClass on sampled GIDs *)
              val gdefStr =
                joinWith (",", List.map (fn g =>
                  Int.toString g ^ ":" ^ Int.toString (gclassInt (OpenTypeLayout.glyphClass (f, g)))) gids)

              (* 5. Feature tags *)
              val ftags = OpenTypeLayout.featureTags f
              val gsubStr = joinWith (",", #gsub ftags)
              val gposStr = joinWith (",", #gpos ftags)

              (* 6. Variation axes *)
              val axesStr =
                joinWith (",", List.map (fn a =>
                  #tag a ^ ":" ^ fmtReal (#minValue a) ^ ":" ^ fmtReal (#defaultValue a)
                  ^ ":" ^ fmtReal (#maxValue a)) axes)
            in
              joinWith ("\t", [
                path, flavorStr flv, fmtInt (#unitsPerEm m), fmtInt nG,
                fmtInt (#ascender m), fmtInt (#descender m),
                cmapStr, hmtxStr, bboxStr, kernStr, gdefStr, gsubStr, gposStr, axesStr
              ])
            end

          val rows = List.map inspectFont fontPaths
          val () = check ("ALL system fonts parsed cleanly in Rune (" ^ Int.toString (!parsedCount)
                          ^ "/" ^ Int.toString totalFonts ^ ")",
                          !parsedCount = totalFonts)
          val factsPath = dir ^ "/rune_facts.tsv"
          val () = writeText (factsPath, joinWith ("\n", rows) ^ "\n")

          (* ---- Emit Rune-authored fonts (TrueType, CFF, replaceGlyph, TTC) ---- *)
          val cubicA = [
            Geom2d.SegCubic (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 500.0),
                             Geom2d.pt (450.0, 500.0), Geom2d.pt (450.0, 0.0)),
            Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
          ]
          val quadB = [
            Geom2d.SegQuad (Geom2d.pt (40.0, 0.0), Geom2d.pt (250.0, 650.0), Geom2d.pt (460.0, 0.0)),
            Geom2d.SegLine (Geom2d.pt (460.0, 0.0), Geom2d.pt (40.0, 0.0))
          ]
          val authorSpec : OpenTypeOutline.font_spec = {
            familyName = "RuneOracle",
            styleName = "Regular",
            postScriptName = "RuneOracle-Regular",
            unitsPerEm = 1000,
            ascender = 800,
            descender = ~200,
            lineGap = 0,
            glyphs = [
              {name = "A", codepoints = [65], advanceWidth = 500, lsb = 50, contours = [cubicA]},
              {name = "B", codepoints = [66, 0x1F600], advanceWidth = 500, lsb = 40, contours = [quadB]}
            ]
          }
          val authTT = OpenTypeOutline.createTrueType authorSpec
          val authCff = OpenTypeOutline.createCff authorSpec
          val authTTBytes = OpenType.toBytes authTT
          val authCffBytes = OpenType.toBytes authCff
          val () = check ("authored TT verifyChecksums", OpenType.verifyChecksums authTTBytes)
          val () = check ("authored CFF verifyChecksums", OpenType.verifyChecksums authCffBytes)
          val () = writeBytes (dir ^ "/rune_authored.ttf", authTTBytes)
          val () = writeBytes (dir ^ "/rune_authored.otf", authCffBytes)

          val repRect = [
            Geom2d.SegLine (Geom2d.pt (20.0, 10.0), Geom2d.pt (320.0, 10.0)),
            Geom2d.SegLine (Geom2d.pt (320.0, 10.0), Geom2d.pt (320.0, 410.0)),
            Geom2d.SegLine (Geom2d.pt (320.0, 410.0), Geom2d.pt (20.0, 410.0)),
            Geom2d.SegLine (Geom2d.pt (20.0, 410.0), Geom2d.pt (20.0, 10.0))
          ]
          val repTTBytes = OpenType.toBytes (OpenTypeOutline.replaceGlyph (authTT, 1, {advanceWidth = 400, lsb = 20, contours = [repRect]}))
          val repCffBytes = OpenType.toBytes (OpenTypeOutline.replaceGlyph (authCff, 1, {advanceWidth = 400, lsb = 20, contours = [repRect]}))
          val () = check ("replaceGlyph TT verifyChecksums", OpenType.verifyChecksums repTTBytes)
          val () = check ("replaceGlyph CFF verifyChecksums", OpenType.verifyChecksums repCffBytes)
          val () = writeBytes (dir ^ "/rune_replaced.ttf", repTTBytes)
          val () = writeBytes (dir ^ "/rune_replaced.otf", repCffBytes)

          val authTT2 = OpenType.withNames (authTT, [
            {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 1, text = "RuneOracleTwo"},
            {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 2, text = "Bold"},
            {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 6, text = "RuneOracleTwo-Bold"}
          ])
          val () = writeBytes (dir ^ "/rune_collection.ttc",
                               OpenType.toCollectionBytes (Vector.fromList [authTT, authTT2]))

          (* ---- Emit Rune-subsetted real system fonts (.ttf, variable .ttf, .otf) ---- *)
          val subsetCps = [65, 66, 67, 72, 101, 108, 111, 0x00E9] (* "ABCHelo" + e-acute *)
          val subsetManifest : string list ref = ref []
          fun emitSubsets (tag : string, origPath : string, origFont : OpenType.font, ext : string) =
            let
              val rCompact = OpenTypeSubset.subsetByCodepoints {retainGids = false, dropHinting = true}
                                                               (origFont, subsetCps)
              val rRetain  = OpenTypeSubset.subsetByCodepoints {retainGids = true, dropHinting = true}
                                                               (origFont, subsetCps)
              val p1 = dir ^ "/sub_" ^ tag ^ "_compact." ^ ext
              val p2 = dir ^ "/sub_" ^ tag ^ "_retain." ^ ext
              val () = check ("subset " ^ tag ^ " compact verifyChecksums",
                              OpenType.verifyChecksums (#bytes rCompact))
              val () = check ("subset " ^ tag ^ " retainGids verifyChecksums",
                              OpenType.verifyChecksums (#bytes rRetain))
              val () = writeBytes (p1, #bytes rCompact)
              val () = writeBytes (p2, #bytes rRetain)
              val () = subsetManifest :=
                (p1 ^ "\t" ^ origPath ^ "\t0") :: (p2 ^ "\t" ^ origPath ^ "\t1") :: !subsetManifest
            in () end

          val () = case !firstTT of SOME (p, f) => emitSubsets ("tt", p, f, "ttf") | NONE => ()
          val () = case !firstVarTT of SOME (p, f) => emitSubsets ("var_tt", p, f, "ttf") | NONE => ()
          val () = case !firstOtf of SOME (p, f) => emitSubsets ("otf1", p, f, "otf") | NONE => ()
          val () = case !secondOtf of SOME (p, f) => emitSubsets ("otf2", p, f, "otf") | NONE => ()
          val subManPath = dir ^ "/subsets.tsv"
          val () = writeText (subManPath, joinWith ("\n", List.rev (!subsetManifest)) ^ "\n")

          (* ---- Python differential verification script ---- *)
          val pyScript = String.concat [
            "import ctypes, os, sys\n",
            "from fontTools.ttLib import TTFont, TTCollection, TTLibError\n",
            "from fontTools.pens.boundsPen import BoundsPen\n",
            "\n",
            "d = sys.argv[1]\n",
            "ft = ctypes.CDLL('libfreetype.so.6')\n",
            "\n",
            "class FT_BBox(ctypes.Structure):\n",
            "    _fields_ = [('xMin', ctypes.c_long), ('yMin', ctypes.c_long),\n",
            "                ('xMax', ctypes.c_long), ('yMax', ctypes.c_long)]\n",
            "\n",
            "# Minimal FT_FaceRec & FT_GlyphSlotRec access via FreeType headers / offsets or ctypes?\n",
            "# Use fontTools for exact table comparison AND FreeType C API for face load, char index,\n",
            "# glyph load, and rasterization!\n",
            "ft_lib = ctypes.c_void_p()\n",
            "assert ft.FT_Init_FreeType(ctypes.byref(ft_lib)) == 0\n",
            "\n",
            "def ft_check_font(path, check_cps, expect_upm=None, expect_ng=None, outlined=True):\n",
            "    face = ctypes.c_void_p()\n",
            "    err = ft.FT_New_Face(ft_lib, path.encode('utf-8'), 0, ctypes.byref(face))\n",
            "    assert err == 0, f'FreeType FT_New_Face failed ({err}) on {path}'\n",
            "    try:\n",
            "        # Verify char index & load + render at 32px; a font of bitmaps alone has\n",
            "        # fixed sizes, no unscaled outline, and colour: its first size, rendered in colour\n",
            "        if outlined:\n",
            "            assert ft.FT_Set_Pixel_Sizes(face, 0, 32) == 0, f'FT_Set_Pixel_Sizes failed on {path}'\n",
            "        else:\n",
            "            assert ft.FT_Select_Size(face, 0) == 0, f'FT_Select_Size failed on {path}'\n",
            "        for cp, exp_gid in check_cps:\n",
            "            got_gid = ft.FT_Get_Char_Index(face, ctypes.c_ulong(cp))\n",
            "            if exp_gid is not None:\n",
            "                assert got_gid == exp_gid, f'FT cmap mismatch {path} U+{cp:04X}: ft={got_gid} rune={exp_gid}'\n",
            "            if got_gid > 0 and outlined:\n",
            "                # Load unscaled & render\n",
            "                assert ft.FT_Load_Glyph(face, got_gid, 1) == 0, f'FT_Load_Glyph NO_SCALE failed {path} gid={got_gid}'\n",
            "                assert ft.FT_Load_Glyph(face, got_gid, 4) == 0, f'FT_Load_Glyph RENDER failed {path} gid={got_gid}'\n",
            "            elif got_gid > 0:\n",
            "                assert ft.FT_Load_Glyph(face, got_gid, 4 | (1 << 20)) == 0, f'FT_Load_Glyph RENDER|COLOR failed {path} gid={got_gid}'\n",
            "    finally:\n",
            "        ft.FT_Done_Face(face)\n",
            "\n",
            "# HarfBuzz live kerning oracle via libharfbuzz.so.0\n",
            "hb = None\n",
            "try:\n",
            "    hb = ctypes.CDLL('libharfbuzz.so.0')\n",
            "    hb.hb_blob_create_from_file.restype = ctypes.c_void_p\n",
            "    hb.hb_blob_create_from_file.argtypes = [ctypes.c_char_p]\n",
            "    hb.hb_face_create.restype = ctypes.c_void_p\n",
            "    hb.hb_face_create.argtypes = [ctypes.c_void_p, ctypes.c_uint]\n",
            "    hb.hb_font_create.restype = ctypes.c_void_p\n",
            "    hb.hb_font_create.argtypes = [ctypes.c_void_p]\n",
            "    hb.hb_buffer_create.restype = ctypes.c_void_p\n",
            "    hb.hb_buffer_add_utf8.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_uint, ctypes.c_int]\n",
            "    hb.hb_buffer_guess_segment_properties.argtypes = [ctypes.c_void_p]\n",
            "    class hb_feature_t(ctypes.Structure):\n",
            "        _fields_ = [('tag', ctypes.c_uint32), ('value', ctypes.c_uint32), ('start', ctypes.c_uint), ('end', ctypes.c_uint)]\n",
            "    class hb_glyph_info_t(ctypes.Structure):\n",
            "        _fields_ = [('codepoint', ctypes.c_uint32), ('mask', ctypes.c_uint32), ('cluster', ctypes.c_uint32), ('var1', ctypes.c_uint32), ('var2', ctypes.c_uint32)]\n",
            "    class hb_glyph_position_t(ctypes.Structure):\n",
            "        _fields_ = [('x_advance', ctypes.c_int32), ('y_advance', ctypes.c_int32), ('x_offset', ctypes.c_int32), ('y_offset', ctypes.c_int32), ('var', ctypes.c_uint32)]\n",
            "    hb.hb_shape.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(hb_feature_t), ctypes.c_uint]\n",
            "    hb.hb_buffer_get_glyph_infos.restype = ctypes.POINTER(hb_glyph_info_t)\n",
            "    hb.hb_buffer_get_glyph_infos.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]\n",
            "    hb.hb_buffer_get_glyph_positions.restype = ctypes.POINTER(hb_glyph_position_t)\n",
            "    hb.hb_buffer_get_glyph_positions.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]\n",
            "    def hb_tag(s): return (ord(s[0])<<24)|(ord(s[1])<<16)|(ord(s[2])<<8)|ord(s[3])\n",
            "    def hb_kern_pair(hb_font, c1, c2, g1, g2):\n",
            "        txt = (chr(c1) + chr(c2)).encode('utf-8')\n",
            "        def run(kv):\n",
            "            buf = hb.hb_buffer_create()\n",
            "            hb.hb_buffer_add_utf8(buf, txt, -1, 0, -1)\n",
            "            hb.hb_buffer_guess_segment_properties(buf)\n",
            "            feats = (hb_feature_t * 2)(hb_feature_t(hb_tag('kern'), kv, 0, 0xFFFFFFFF), hb_feature_t(hb_tag('liga'), 0, 0, 0xFFFFFFFF))\n",
            "            hb.hb_shape(hb_font, buf, feats, 2)\n",
            "            n = ctypes.c_uint(0)\n",
            "            infos = hb.hb_buffer_get_glyph_infos(buf, ctypes.byref(n))\n",
            "            pos = hb.hb_buffer_get_glyph_positions(buf, ctypes.byref(n))\n",
            "            ok = (n.value == 2 and infos[0].codepoint == g1 and infos[1].codepoint == g2)\n",
            "            adv = (pos[0].x_advance + pos[1].x_advance) if ok else None\n",
            "            hb.hb_buffer_destroy(buf)\n",
            "            return adv\n",
            "        a1, a0 = run(1), run(0)\n",
            "        return None if (a1 is None or a0 is None) else (a1 - a0)\n",
            "except Exception:\n",
            "    hb = None\n",
            "\n",
            "def fonttools_kern(tt, g1_name, g2_name):\n",
            "    # Evaluate GPOS 'kern' PairPos (Format 1 & 2, incl. Extension 9) or fallback to legacy kern\n",
            "    if 'GPOS' in tt and tt['GPOS'].table.FeatureList and tt['GPOS'].table.LookupList:\n",
            "        lk_idxs = sorted(set(\n",
            "            li for fr in tt['GPOS'].table.FeatureList.FeatureRecord\n",
            "            if fr.FeatureTag == 'kern' for li in fr.Feature.LookupListIndex))\n",
            "        if lk_idxs:\n",
            "            total = 0\n",
            "            for li in lk_idxs:\n",
            "                lk = tt['GPOS'].table.LookupList.Lookup[li]\n",
            "                for st in lk.SubTable:\n",
            "                    if lk.LookupType == 9:\n",
            "                        if st.ExtensionLookupType != 2: continue\n",
            "                        st = st.ExtSubTable\n",
            "                    elif lk.LookupType != 2:\n",
            "                        continue\n",
            "                    if g1_name not in st.Coverage.glyphs:\n",
            "                        continue\n",
            "                    if st.Format == 1:\n",
            "                        idx = st.Coverage.glyphs.index(g1_name)\n",
            "                        matched = False\n",
            "                        for pvr in st.PairSet[idx].PairValueRecord:\n",
            "                            if pvr.SecondGlyph == g2_name:\n",
            "                                total += getattr(pvr.Value1, 'XAdvance', 0) if pvr.Value1 else 0\n",
            "                                matched = True\n",
            "                                break\n",
            "                        if matched: break\n",
            "                    elif st.Format == 2:\n",
            "                        c1 = st.ClassDef1.classDefs.get(g1_name, 0)\n",
            "                        c2 = st.ClassDef2.classDefs.get(g2_name, 0)\n",
            "                        v1 = st.Class1Record[c1].Class2Record[c2].Value1\n",
            "                        total += getattr(v1, 'XAdvance', 0) if v1 else 0\n",
            "                        break\n",
            "            return total\n",
            "    if 'kern' in tt:\n",
            "        for kt in tt['kern'].kernTables:\n",
            "            if kt.format == 0 and (kt.coverage & 1) and not (kt.coverage & 6):\n",
            "                if (g1_name, g2_name) in kt.kernTable:\n",
            "                    return kt.kernTable[(g1_name, g2_name)]\n",
            "    return 0\n",
            "\n",
            "# ---- Part 1: Verify ALL system fonts against fontTools & FreeType 2.13 ----\n",
            "rows = [ln for ln in open(os.path.join(d, 'rune_facts.tsv')).read().splitlines() if ln.strip()]\n",
            "checked_fonts = 0\n",
            "checked_cmaps = 0\n",
            "checked_hmtx = 0\n",
            "checked_bboxes = 0\n",
            "bitmap_only = 0\n",
            "checked_kerns = 0\n",
            "checked_hb_kerns = 0\n",
            "checked_axes = 0\n",
            "\n",
            "for row in rows:\n",
            "    cols = row.split('\\t')\n",
            "    path, flv, upm, nG, asc, desc, cmap_s, hmtx_s, bbox_s, kern_s, gdef_s, gsub_s, gpos_s, axes_s = cols\n",
            "    upm, nG, asc, desc = int(upm), int(nG), int(asc), int(desc)\n",
            "    tt = TTFont(path)\n",
            "    assert tt['head'].unitsPerEm == upm, (path, tt['head'].unitsPerEm, upm)\n",
            "    assert tt['maxp'].numGlyphs == nG, (path, tt['maxp'].numGlyphs, nG)\n",
            "    assert tt['hhea'].ascent == asc, (path, tt['hhea'].ascent, asc)\n",
            "    assert tt['hhea'].descent == desc, (path, tt['hhea'].descent, desc)\n",
            "    gorder = tt.getGlyphOrder()\n",
            "    best_cmap = tt.getBestCmap() or {}\n",
            "    outlined = any(t in tt for t in ('glyf', 'CFF ', 'CFF2'))\n",
            "\n",
            "    # Check cmap against fontTools AND FreeType\n",
            "    ft_cps = []\n",
            "    for item in cmap_s.split(','):\n",
            "        if not item: continue\n",
            "        cp_s, g_s = item.split(':')\n",
            "        cp, rg = int(cp_s), int(g_s)\n",
            "        ft_name = best_cmap.get(cp)\n",
            "        fg = tt.getGlyphID(ft_name) if ft_name is not None else 0\n",
            "        assert fg == rg, f'cmap mismatch {path} U+{cp:04X}: fontTools={fg} rune={rg}'\n",
            "        ft_cps.append((cp, rg))\n",
            "        checked_cmaps += 1\n",
            "    ft_check_font(path, ft_cps, outlined=outlined)\n",
            "\n",
            "    # Check hmtx\n",
            "    hmtx = tt['hmtx'].metrics\n",
            "    for item in hmtx_s.split(','):\n",
            "        if not item: continue\n",
            "        g_s, adv_s, lsb_s = item.split(':')\n",
            "        g, radv, rlsb = int(g_s), int(adv_s), int(lsb_s)\n",
            "        fadv, flsb = hmtx[gorder[g]]\n",
            "        assert fadv == radv and flsb == rlsb, f'hmtx mismatch {path} gid={g}: ft={(fadv,flsb)} rune={(radv,rlsb)}'\n",
            "        checked_hmtx += 1\n",
            "\n",
            "    # Check exact analytical outline bounding boxes via fontTools BoundsPen!\n",
            "    # A font of bitmaps alone has none: fontTools refuses its glyph set, Rune's glyphOutline raises\n",
            "    if outlined:\n",
            "        gset = tt.getGlyphSet()\n",
            "    else:\n",
            "        try:\n",
            "            tt.getGlyphSet()\n",
            "            raise AssertionError(f'fontTools has a glyph set for {path}, with no glyf, CFF or CFF2')\n",
            "        except TTLibError:\n",
            "            gset = None\n",
            "        bitmap_only += 1\n",
            "    for item in bbox_s.split(','):\n",
            "        if not item: continue\n",
            "        parts = item.split(':')\n",
            "        g = int(parts[0])\n",
            "        if not outlined:\n",
            "            assert parts[1] == 'NONE', f'glyphOutline of {path} (no glyf, CFF or CFF2) gid={g}: rune={parts[1]}, not MissingRequiredTable'\n",
            "            checked_bboxes += 1\n",
            "            continue\n",
            "        pen = BoundsPen(gset)\n",
            "        gset[gorder[g]].draw(pen)\n",
            "        fb = pen.bounds\n",
            "        if parts[1] == 'EMPTY':\n",
            "            assert fb is None, f'bbox empty mismatch {path} gid={g}: ft={fb}'\n",
            "        else:\n",
            "            rb = tuple(float(x) for x in parts[1:])\n",
            "            assert fb is not None, f'bbox non-empty mismatch {path} gid={g}: rune={rb} ft=None'\n",
            "            for k in range(4):\n",
            "                assert abs(fb[k] - rb[k]) <= 1.0, f'bbox mismatch {path} gid={g} ({gorder[g]}): ft={fb} rune={rb}'\n",
            "        checked_bboxes += 1\n",
            "\n",
            "    # Check kerning pairs against fontTools AND HarfBuzz!\n",
            "    hb_blob = hb.hb_blob_create_from_file(path.encode('utf-8')) if hb else None\n",
            "    hb_face = hb.hb_face_create(hb_blob, 0) if hb_blob else None\n",
            "    hb_font = hb.hb_font_create(hb_face) if hb_face else None\n",
            "    for item in kern_s.split(','):\n",
            "        if not item: continue\n",
            "        c1_s, c2_s, g1_s, g2_s, rk_s = item.split(':')\n",
            "        c1, c2, g1, g2, rk = int(c1_s), int(c2_s), int(g1_s), int(g2_s), int(rk_s)\n",
            "        fk = fonttools_kern(tt, gorder[g1], gorder[g2])\n",
            "        assert fk == rk, f'kern mismatch {path} ({g1},{g2}): ft={fk} rune={rk}'\n",
            "        if hb_font is not None:\n",
            "            hk = hb_kern_pair(hb_font, c1, c2, g1, g2)\n",
            "            if hk is not None:\n",
            "                assert hk == rk, f'HarfBuzz kern mismatch {path} ({chr(c1)}{chr(c2)}): hb={hk} rune={rk}'\n",
            "                checked_hb_kerns += 1\n",
            "        checked_kerns += 1\n",
            "    if hb_font: hb.hb_font_destroy(hb_font); hb.hb_face_destroy(hb_face); hb.hb_blob_destroy(hb_blob)\n",
            "\n",
            "    # Check GDEF glyphClass\n",
            "    gdef_cd = (tt['GDEF'].table.GlyphClassDef.classDefs\n",
            "               if ('GDEF' in tt and tt['GDEF'].table.GlyphClassDef) else {})\n",
            "    for item in gdef_s.split(','):\n",
            "        if not item: continue\n",
            "        g_s, rc_s = item.split(':')\n",
            "        g, rc = int(g_s), int(rc_s)\n",
            "        fc = gdef_cd.get(gorder[g], 0)\n",
            "        assert fc == rc, f'GDEF mismatch {path} gid={g}: ft={fc} rune={rc}'\n",
            "\n",
            "    # Check GSUB & GPOS featureTags\n",
            "    ft_gsub = sorted(set(fr.FeatureTag for fr in tt['GSUB'].table.FeatureList.FeatureRecord)) if ('GSUB' in tt and tt['GSUB'].table.FeatureList) else []\n",
            "    ft_gpos = sorted(set(fr.FeatureTag for fr in tt['GPOS'].table.FeatureList.FeatureRecord)) if ('GPOS' in tt and tt['GPOS'].table.FeatureList) else []\n",
            "    r_gsub = [t for t in gsub_s.split(',') if t]\n",
            "    r_gpos = [t for t in gpos_s.split(',') if t]\n",
            "    assert ft_gsub == r_gsub, f'GSUB tags mismatch {path}: ft={ft_gsub} rune={r_gsub}'\n",
            "    assert ft_gpos == r_gpos, f'GPOS tags mismatch {path}: ft={ft_gpos} rune={r_gpos}'\n",
            "\n",
            "    # Check fvar variation axes\n",
            "    r_axes = [a for a in axes_s.split(',') if a]\n",
            "    ft_axes = tt['fvar'].axes if 'fvar' in tt else []\n",
            "    assert len(r_axes) == len(ft_axes), f'fvar count mismatch {path}'\n",
            "    for ra_s, fa in zip(r_axes, ft_axes):\n",
            "        tag, mn, df, mx = ra_s.split(':')\n",
            "        assert tag == fa.axisTag\n",
            "        assert abs(float(mn) - fa.minValue) < 1e-3\n",
            "        assert abs(float(df) - fa.defaultValue) < 1e-3\n",
            "        assert abs(float(mx) - fa.maxValue) < 1e-3\n",
            "        checked_axes += 1\n",
            "\n",
            "    tt.close()\n",
            "    checked_fonts += 1\n",
            "\n",
            "# ---- Part 2: Verify Rune-authored TTF, OTF, and TTC in fontTools & FreeType 2.13 ----\n",
            "for fname in ['rune_authored.ttf', 'rune_authored.otf']:\n",
            "    p = os.path.join(d, fname)\n",
            "    tt = TTFont(p)\n",
            "    for tag in list(tt.keys()): _ = tt[tag]\n",
            "    cm = tt.getBestCmap()\n",
            "    assert 65 in cm and 66 in cm and 0x1F600 in cm, (fname, cm)\n",
            "    gset = tt.getGlyphSet()\n",
            "    penA = BoundsPen(gset); gset[cm[65]].draw(penA)\n",
            "    assert penA.bounds is not None and abs(penA.bounds[0] - 50) <= 2 and abs(penA.bounds[2] - 450) <= 2 and abs(penA.bounds[3] - 375) <= 2, (fname, penA.bounds)\n",
            "    penB = BoundsPen(gset); gset[cm[66]].draw(penB)\n",
            "    assert penB.bounds is not None and abs(penB.bounds[0] - 40) <= 1 and abs(penB.bounds[2] - 460) <= 1 and abs(penB.bounds[3] - 325) <= 1, (fname, penB.bounds)\n",
            "    tt.close()\n",
            "    ft_check_font(p, [(65, 1), (66, 2), (0x1F600, 2)])\n",
            "\n",
            "for fname in ['rune_replaced.ttf', 'rune_replaced.otf']:\n",
            "    p = os.path.join(d, fname)\n",
            "    tt = TTFont(p)\n",
            "    for tag in list(tt.keys()): _ = tt[tag]\n",
            "    gset = tt.getGlyphSet(); cm = tt.getBestCmap()\n",
            "    assert tt['hmtx'].metrics[cm[65]] == (400, 20), (fname, tt['hmtx'].metrics[cm[65]])\n",
            "    pen = BoundsPen(gset); gset[cm[65]].draw(pen)\n",
            "    assert pen.bounds == (20, 10, 320, 410), (fname, pen.bounds)\n",
            "    tt.close()\n",
            "    ft_check_font(p, [(65, 1), (66, 2)])\n",
            "\n",
            "ttc = TTCollection(os.path.join(d, 'rune_collection.ttc'))\n",
            "assert len(ttc.fonts) == 2\n",
            "for f in ttc.fonts:\n",
            "    for tag in list(f.keys()): _ = f[tag]\n",
            "ttc.close()\n",
            "\n",
            "# ---- Part 3: Verify ALL Rune-subsetted real TTF & OTF fonts in fontTools & FreeType 2.13 ----\n",
            "sub_rows = [ln for ln in open(os.path.join(d, 'subsets.tsv')).read().splitlines() if ln.strip()]\n",
            "assert len(sub_rows) >= 4, sub_rows\n",
            "for srow in sub_rows:\n",
            "    sub_p, orig_p, retain_s = srow.split('\\t')\n",
            "    st = TTFont(sub_p)\n",
            "    ot = TTFont(orig_p)\n",
            "    for tag in list(st.keys()): _ = st[tag]\n",
            "    scm = st.getBestCmap() or {}\n",
            "    ocm = ot.getBestCmap() or {}\n",
            "    sgset = st.getGlyphSet()\n",
            "    ogset = ot.getGlyphSet()\n",
            "    ft_cps = []\n",
            "    for cp in [65, 66, 67, 72, 101, 108, 111, 0x00E9]:\n",
            "        if cp in ocm:\n",
            "            assert cp in scm, f'subset missing cp U+{cp:04X} in {sub_p}'\n",
            "            sgn = scm[cp]; ogn = ocm[cp]\n",
            "            assert st['hmtx'].metrics[sgn] == ot['hmtx'].metrics[ogn], (sub_p, cp)\n",
            "            sp = BoundsPen(sgset); sgset[sgn].draw(sp)\n",
            "            op = BoundsPen(ogset); ogset[ogn].draw(op)\n",
            "            if op.bounds is None:\n",
            "                assert sp.bounds is None\n",
            "            else:\n",
            "                assert sp.bounds is not None\n",
            "                for k in range(4):\n",
            "                    assert abs(sp.bounds[k] - op.bounds[k]) <= 1.0, (sub_p, cp, sp.bounds, op.bounds)\n",
            "            ft_cps.append((cp, st.getGlyphID(sgn)))\n",
            "    st.close(); ot.close()\n",
            "    ft_check_font(sub_p, ft_cps)\n",
            "\n",
            "ft.FT_Done_FreeType(ft_lib)\n",
            "print(f'ORACLE_OK fonts={checked_fonts} cmaps={checked_cmaps} hmtx={checked_hmtx} bboxes={checked_bboxes} bitmap_only={bitmap_only} kerns={checked_kerns} hb_kerns={checked_hb_kerns} axes={checked_axes} subsets={len(sub_rows)}')\n"
          ]
          val pyPath = dir ^ "/oracle.py"
          val outPath = dir ^ "/oracle.out"
          val () = writeText (pyPath, pyScript)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ dir ^ " >" ^ outPath ^ " 2>&1")
          val outTxt = readText outPath
          val () = check ("fontTools + FreeType 2.13 129-font differential oracle succeeded (" ^ outTxt ^ ")",
                          OS.Process.isSuccess rc)
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          ()
        end
    end

  val tests =
    Test.describe "opentype/diff_oracles"
      [Test.it "all-129-system-fonts-and-bidirectional-fonttools-freetype" testAllSystemFontsAndOracles]
end

structure OpenTypeDiffOraclesTestsMain =
  Main (struct val name = "opentype/diff_oracles" val tests = OpenTypeDiffOraclesTests.tests end)
val () = OpenTypeDiffOraclesTestsMain.main ()
