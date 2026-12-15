(* Pure-SML Font Shaping, BiDi, Line Breaking, LaTeX OpenType MATH, and
   Analytical Glyph Rasterization Conformance Runner (docs/plans/lib/plot.md,
   M15). Cross-checks lib/font against installed system engines:
     1. libfribidi.so.0  -- UAX #9 BiDi embedding levels, BD16 brackets, mirroring
     2. libharfbuzz.so.0 -- OpenType GSUB/GPOS shaping (LM Roman, DejaVu Latin +
                            Arabic joining, LM Math ssty/dtls, system font sweep)
     3. libpango-1.0.so.0 -- UAX #14 line-break opportunities
     4. lualatex         -- Latin Modern mixed prose+math x-height, baseline,
                            unary/binary spacing, fractions, display vs text sums
     5. libfreetype.so.6 -- analytical GrayscaleAA & SubpixelLcdRgb coverage *)
structure FontConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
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
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun fmtFix (digits : int) (r : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c)
      (Real.fmt (StringCvt.FIX (SOME digits)) r)

  fun hexCps (s : string) : string =
    String.concatWith "," (List.map (fn cp => Int.fmt StringCvt.HEX cp) (Utf8.explode s))

  fun us (cps : int list) : string = Utf8.implode cps

  fun repeatStr (s : string, k : int) : string =
    String.concat (List.tabulate (k, fn _ => s))

  fun hasPyCdll (libName : string) : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c " ^ shQuote ("import ctypes; ctypes.CDLL('" ^ libName ^ "')") ^ " >/dev/null 2>&1"))

  (* ---- Result accumulator ---- *)

  type ctx = {
    oracleEnabled : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantSection (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME f => String.isSubstring f name

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS fontconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ section ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL fontconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, section : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP fontconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  (* ---- Binary helpers for security/bomb negative tests ---- *)

  fun putU16 (x : int) : Word8.word list =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))] end

  fun putU32 (x : int) : Word8.word list =
    let val u = Word32.fromInt x
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))] end

  fun putTag (s : string) : Word8.word list =
    List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun cov1 (gids : int list) : Word8.word list =
    putU16 1 @ putU16 (List.length gids) @ List.concat (List.map putU16 gids)

  (* ---- Section 1: Pure-SML Core & Self-Checks ---- *)

  fun runCoreChecks (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "core")) then ()
    else
      let
        (* 1a. Embedded unified text+math OpenType fallback *)
        val defBook = FontBook.default ()
        val defFaces = FontBook.faces defBook
        val defFont = FontBook.resolve (defBook, FontBook.defaultQuery)
        val defBytes = OpenType.toBytes defFont
        val defOk =
          List.length defFaces = 1
          andalso OpenType.verifyChecksums defBytes
          andalso Option.isSome (OpenType.rawTable (defFont, "MATH"))
          andalso Option.isSome (OpenType.glyphId (defFont, 65))
          andalso Option.isSome (OpenType.glyphId (defFont, 0x03B1))
        val () = recordBool (c, "core/embedded-fallback", defOk,
          "embedded unified text+math OpenType font passes verifyChecksums and carries MATH table")

        (* 1b. System FontBook optical sizes & typeface_pair x-height matching *)
        val sysFaces = FontBook.faces book
        val f5 = FontBook.resolveOptical (book, #prose FontBook.latinModernPair, 5.0)
        val f10 = FontBook.resolveOptical (book, #prose FontBook.latinModernPair, 10.0)
        val f17 = FontBook.resolveOptical (book, #prose FontBook.latinModernPair, 17.0)
        val rMathLm = FontBook.resolveMath (book, FontBook.latinModernPair, 10.0)
        val rMathDv = FontBook.resolveMath (book, FontBook.dejaVuPair, 10.0)
        val hasLm = isReadable "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
        val optOk =
          #unitsPerEm (OpenType.metrics f5) > 0
          andalso #unitsPerEm (OpenType.metrics f10) > 0
          andalso #unitsPerEm (OpenType.metrics f17) > 0
          andalso #effectiveSizePt rMathLm > 0.0
          andalso #effectiveSizePt rMathDv > 0.0
          andalso (not hasLm orelse List.length sysFaces >= 20)
        val () = recordBool (c, "core/fontbook-optical", optOk,
          Int.toString (List.length sysFaces) ^ " faces loaded; optical resolution & resolveMath active (LM eff="
          ^ fmtFix 2 (#effectiveSizePt rMathLm) ^ "pt, DV eff=" ^ fmtFix 2 (#effectiveSizePt rMathDv) ^ "pt)")

        (* 1c. FontLayout: Greedy vs Knuth-Plass & single-baseline mixed prose+math *)
        val prose = "Typography merges optical text metrics with mathematical notation seamlessly across lines of a publication paragraph."
        val kpOpts : FontLayout.paragraph_options = {
          book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
          maxWidthPt = SOME 180.0, lineHeightFactor = 1.25, baseDir = FontBidi.DirLtr,
          wrap = FontLayout.KnuthPlassOptimal, align = FontLayout.AlignLeft, tabularNums = true
        }
        val grOpts : FontLayout.paragraph_options = {
          book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
          maxWidthPt = SOME 180.0, lineHeightFactor = 1.25, baseDir = FontBidi.DirLtr,
          wrap = FontLayout.GreedyWrap, align = FontLayout.AlignLeft, tabularNums = true
        }
        val pKp = FontLayout.layoutParagraph kpOpts prose
        val pGr = FontLayout.layoutParagraph grOpts prose
        val mixedOpts : FontLayout.paragraph_options = {
          book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
          maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
          wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
        }
        val pMix = FontLayout.layoutMixedMath mixedOpts "Price \\$5 for $e^{i\\pi} + 1 = 0$ done"
        val layoutOk =
          List.length (#lines pKp) >= 2 andalso List.length (#lines pGr) >= 2
          andalso List.length (#lines pMix) = 1
          andalso #widthPt pMix > 40.0
          andalso not (List.null (#glyphs (List.hd (#lines pMix))))
        val () = recordBool (c, "core/layout-kp-mixed", layoutOk,
          "Knuth-Plass (" ^ Int.toString (List.length (#lines pKp)) ^ " lines), Greedy ("
          ^ Int.toString (List.length (#lines pGr)) ^ " lines), mixed prose+math width="
          ^ fmtFix 2 (#widthPt pMix) ^ "pt")

        (* 1d. FontRaster: HintNone vs HintAutoGrid, GrayscaleAA, SubpixelLcdRgb, Sdf, LRU cache *)
        val cache = FontRaster.createCache {maxEntries = 32, maxBytes = 65536}
        val gA = Option.valOf (OpenType.glyphId (f10, 65))
        val bmGray = FontRaster.rasterizeGlyph cache {
          font = f10, glyphId = gA, sizePx = 24.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
        }
        val bmGrayHit = FontRaster.rasterizeGlyph cache {
          font = f10, glyphId = gA, sizePx = 24.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
        }
        val bmHint = FontRaster.rasterizeGlyph cache {
          font = f10, glyphId = gA, sizePx = 14.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintAutoGrid, kind = FontRaster.GrayscaleAA
        }
        val bmLcd = FontRaster.rasterizeGlyph cache {
          font = f10, glyphId = gA, sizePx = 24.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.SubpixelLcdRgb
        }
        val bmSdf = FontRaster.rasterizeGlyph cache {
          font = f10, glyphId = gA, sizePx = 24.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.Sdf {spreadPx = 4.0}
        }
        val st = FontRaster.cacheStats cache
        val rasterOk =
          #width bmGray > 0 andalso #height bmGray > 0
          andalso #data bmGray = #data bmGrayHit
          andalso #width bmHint > 0 andalso #width bmLcd > 0 andalso #width bmSdf > 0
          andalso #hits st >= 1 andalso #bytes st <= 65536
        val () = recordBool (c, "core/raster-modes-cache", rasterOk,
          "GrayscaleAA/HintAutoGrid/SubpixelLcdRgb/Sdf rasterized; LRU hits="
          ^ Int.toString (#hits st) ^ " bytes=" ^ Int.toString (#bytes st))
      in
        ()
      end

  (* ---- Section 2: Security & Recursion-Bomb Negatives ---- *)

  fun runSecurityChecks (c : ctx) : unit =
    if not (wantSection (c, "security")) then ()
    else
      let
        val deepIso = repeatStr (Utf8.encode 0x2067, 200) ^ "abc" ^ repeatStr (Utf8.encode 0x2069, 200)
        val deepBr = repeatStr ("(", 120) ^ "a" ^ repeatStr (")", 120)
        val badUtf8 = "ok\255\254\192\128end"
        val rIso = FontBidi.itemize FontBidi.DirAuto deepIso
        val rBr = FontBidi.itemize FontBidi.DirAuto deepBr
        val rBad = FontBidi.itemize FontBidi.DirAuto badUtf8
        val maxLvl = List.foldl (fn (r : FontBidi.bidi_run, m) => Int.max (#level r, m)) 0 (#runs rIso)
        val bidiSecOk =
          maxLvl <= 127 andalso not (List.null (#runs rIso))
          andalso not (List.null (#runs rBr)) andalso not (List.null (#runs rBad))

        val base = OpenTypeOutline.createTrueType {
          familyName = "BombFont", styleName = "Regular", postScriptName = "BombFont-Regular",
          unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
          glyphs = [{name = "a", codepoints = [97], advanceWidth = 500, lsb = 0, contours = []}]
        }
        fun wrapSingleLk (feat, lkType, subBytes) =
          let
            val sl = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
                     @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
            val fl = putU16 1 @ putTag feat @ putU16 8 @ putU16 0 @ putU16 1 @ putU16 0
            val ll = putU16 1 @ putU16 4 @ putU16 lkType @ putU16 0 @ putU16 1 @ putU16 8 @ subBytes
            val slOff = 10
            val flOff = slOff + List.length sl
            val llOff = flOff + List.length fl
          in Word8Vector.fromList (putU32 0x00010000 @ putU16 slOff @ putU16 flOff @ putU16 llOff @ sl @ fl @ ll) end
        val cycSub = putU16 3 @ putU16 1 @ putU16 1 @ putU16 12 @ putU16 0 @ putU16 0 @ cov1 [1]
        val fCyc = OpenType.withRawTable (
          OpenType.withRawTable (base, "GSUB", wrapSingleLk ("liga", 5, cycSub)),
          "GPOS", wrapSingleLk ("kern", 7, cycSub))
        val qBomb : FontBook.query = {
          families = ["BombFont"], weight = 400, slant = FontBook.Upright,
          stretch = FontBook.NormalStretch, monospace = false
        }
        val gsCyc = FontShape.shapeRun (FontBook.addFont (FontBook.default (), fCyc), qBomb, FontShape.defaultOptions 12.0, "aaa")

        val multSub =
          putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [1]
          @ putU16 16 @ List.concat (List.tabulate (16, fn _ => putU16 1))
        val slM = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
                  @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
        val flM = putU16 1 @ putTag "liga" @ putU16 8 @ putU16 0 @ putU16 4
                  @ putU16 0 @ putU16 1 @ putU16 2 @ putU16 3
        val oneLk = putU16 2 @ putU16 0 @ putU16 1 @ putU16 8 @ multSub
        val lsz = List.length oneLk
        val llM = putU16 4 @ putU16 10 @ putU16 (10 + lsz) @ putU16 (10 + 2 * lsz) @ putU16 (10 + 3 * lsz)
                  @ oneLk @ oneLk @ oneLk @ oneLk
        val expGsub = Word8Vector.fromList (
          putU32 0x00010000 @ putU16 10 @ putU16 (10 + List.length slM)
          @ putU16 (10 + List.length slM + List.length flM) @ slM @ flM @ llM)
        val gsExp = FontShape.shapeRun (
          FontBook.addFont (FontBook.default (), OpenType.withRawTable (base, "GSUB", expGsub)),
          qBomb, FontShape.defaultOptions 12.0, "aaaaaaaaaa")

        fun raisesMathErr s =
          (ignore (FontMath.parseLatex s); false)
          handle FontMath.MathParseError _ => true
        val latexBombOk =
          raisesMathErr (repeatStr ("{", 80) ^ "x" ^ repeatStr ("}", 80))
          andalso raisesMathErr (repeatStr ("\\frac{1}{", 70) ^ "x" ^ repeatStr ("}", 70))
          andalso raisesMathErr (repeatStr ("\\left(", 70) ^ "x" ^ repeatStr ("\\right)", 70))

        val tinyCache = FontRaster.createCache {maxEntries = 8, maxBytes = 512}
        val fDef = FontBook.resolve (FontBook.default (), FontBook.defaultQuery)
        val gA = Option.valOf (OpenType.glyphId (fDef, 65))
        val bmHuge = FontRaster.rasterizeGlyph tinyCache {
          font = fDef, glyphId = gA, sizePx = 1.0e8, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
        }
        val bmNan = FontRaster.rasterizeGlyph tinyCache {
          font = fDef, glyphId = gA, sizePx = 0.0 / 0.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
        }
        val secOk =
          bidiSecOk andalso List.length gsCyc = 3 andalso List.length gsExp <= 80
          andalso latexBombOk andalso #width bmHuge = 0 andalso #width bmNan = 0
          andalso #bytes (FontRaster.cacheStats tinyCache) <= 512
      in
        recordBool (c, "security/bombs-and-caps", secOk,
          "BiDi depth cap, cyclic GSUB/GPOS (<=64), expansion bomb (<=8x), LaTeX nesting (>64), raster caps")
      end

  (* ---- Oracle 1: libfribidi.so.0 (UAX #9 BiDi levels, BD16 brackets, mirroring) ---- *)

  fun runFriBidiOracle (c : ctx) : unit =
    if not (wantSection (c, "fribidi")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "fribidi", "skipped (--no-oracle)")
    else if not (hasPyCdll "libfribidi.so.0") then
      recordSkip (c, "fribidi", "libfribidi.so.0 unavailable")
    else
      withTempDir "fontconf-fribidi" (fn dir =>
        let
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
            ("n0-nested-br", FontBidi.DirRtl, "([" ^ us [0x05E9, 0x05DC] ^ "])"),
            ("iso-rli", FontBidi.DirLtr, "a " ^ us [0x2067, 0x05D0, 0x05D1, 0x2069] ^ " b"),
            ("iso-lri", FontBidi.DirRtl, us [0x05D0, 0x20, 0x2066, 0x61, 0x62, 0x2069, 0x20, 0x05D1]),
            ("iso-fsi", FontBidi.DirLtr, "x " ^ us [0x2068, 0x0633, 0x0644, 0x2069] ^ " y"),
            ("num-sep", FontBidi.DirRtl, us [0x05D0] ^ " 12.34-56 " ^ us [0x05D1]),
            ("trail-ws", FontBidi.DirRtl, us [0x05D0] ^ " abc   ")
          ]
          fun dirTag FontBidi.DirAuto = "auto"
            | dirTag FontBidi.DirLtr = "ltr"
            | dirTag FontBidi.DirRtl = "rtl"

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

          val reorderBijectionOk =
            List.all (fn (_, bd, s) =>
              let
                val runs = #runs (FontBidi.itemize bd s)
                val vis = FontBidi.reorderLineVisual runs
              in List.length vis = List.length runs end) cases

          val rows =
            List.map (fn (nm, bd, s) =>
              let
                val res = FontBidi.itemize bd s
                val lvls = charLevels (s, #runs res)
              in
                String.concatWith "\t" [
                  nm, dirTag bd, hexCps s, Int.toString (#baseLevel res),
                  String.concatWith "," (List.map Int.toString lvls)
                ]
              end) cases

          val mirrorSample = [
            0x28, 0x29, 0x3C, 0x3E, 0x5B, 0x5D, 0x7B, 0x7D, 0xAB, 0xBB,
            0x2208, 0x220B, 0x2264, 0x2265, 0x27E8, 0x27E9, 0x41, 0x61, 0x30
          ]
          val mirrorRow =
            String.concatWith "," (List.map (fn cp =>
              let val m = case FontBidi.mirrorCodepoint cp of SOME v => v | NONE => cp
              in Int.fmt StringCvt.HEX cp ^ ":" ^ Int.fmt StringCvt.HEX m end) mirrorSample)

          val dataPath = joinPath (dir, "bidi.tsv")
          val pyPath = joinPath (dir, "check.py")
          val outPath = joinPath (dir, "result.txt")
          val () = writeTextFile (dataPath, String.concatWith "\n" rows ^ "\nMIRROR\t" ^ mirrorRow ^ "\n")
          val pyCode = String.concatWith "\n" [
            "import ctypes, sys",
            "fb = ctypes.CDLL('libfribidi.so.0')",
            "fb.fribidi_get_bidi_types.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32)]",
            "fb.fribidi_get_bracket_types.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_uint32)]",
            "fb.fribidi_get_par_embedding_levels_ex.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(ctypes.c_uint32), ctypes.POINTER(ctypes.c_int8)]",
            "fb.fribidi_get_par_embedding_levels_ex.restype = ctypes.c_int8",
            "fb.fribidi_get_mirror_char.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)]",
            "fb.fribidi_get_mirror_char.restype = ctypes.c_int",
            "PAR = {'auto': 0x100, 'ltr': 0x110, 'rtl': 0x111}",
            "errs = []",
            "ok = 0",
            "for line in open(sys.argv[1]):",
            "  parts = line.rstrip('\\n').split('\\t')",
            "  if parts[0] == 'MIRROR':",
            "    for tok in parts[1].split(','):",
            "      a, b = [int(x, 16) for x in tok.split(':')]",
            "      out = ctypes.c_uint32(a)",
            "      fb.fribidi_get_mirror_char(a, ctypes.byref(out))",
            "      if out.value != b:",
            "        errs.append(f'mirror {hex(a)}: rune={hex(b)} fb={hex(out.value)}')",
            "      else:",
            "        ok += 1",
            "    continue",
            "  nm, dt, hexstr, rbase, rlvls = parts",
            "  cps = [int(x, 16) for x in hexstr.split(',')]",
            "  n = len(cps)",
            "  arr = (ctypes.c_uint32 * n)(*cps)",
            "  btypes = (ctypes.c_uint32 * n)()",
            "  brtypes = (ctypes.c_uint32 * n)()",
            "  lvls = (ctypes.c_int8 * n)()",
            "  pdir = ctypes.c_uint32(PAR[dt])",
            "  fb.fribidi_get_bidi_types(arr, n, btypes)",
            "  fb.fribidi_get_bracket_types(arr, n, btypes, brtypes)",
            "  fb.fribidi_get_par_embedding_levels_ex(btypes, brtypes, n, ctypes.byref(pdir), lvls)",
            "  fb_base = 1 if (pdir.value & 1) else 0",
            "  fb_lvls = [int(lvls[i]) for i in range(n)]",
            "  rune_lvls = [int(x) for x in rlvls.split(',')]",
            "  if fb_base != int(rbase) or fb_lvls != rune_lvls:",
            "    errs.append(f'{nm}: base rune={rbase} fb={fb_base}, lvls rune={rune_lvls} fb={fb_lvls}')",
            "  else:",
            "    ok += 1",
            "with open(sys.argv[2], 'w') as out:",
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')",
            ""
          ]
          val () = writeTextFile (pyPath, pyCode)
          val rc = OS.Process.system (
            "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
          val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
          val ok = reorderBijectionOk andalso OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt
        in
          recordBool (c, "fribidi", ok,
            "libfribidi.so.0 UAX #9 BiDi levels, BD16 brackets & mirroring (" ^ resTxt ^ ")")
        end)

  (* ---- Oracle 2: libharfbuzz.so.0 (OpenType GSUB/GPOS shaping) ---- *)

  fun runHarfBuzzOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "harfbuzz")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "harfbuzz", "skipped (--no-oracle)")
    else
      let
        val lmPath = "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
        val lmMathPath = "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
        val dvPath = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
        val dvSerifPath = "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"
        val dvMathPath = "/usr/share/fonts/truetype/dejavu/DejaVuMathTeXGyre.ttf"
      in
        if not (hasPyCdll "libharfbuzz.so.0" andalso isReadable lmPath andalso isReadable dvPath andalso isReadable lmMathPath) then
          recordSkip (c, "harfbuzz", "libharfbuzz.so.0 or Latin Modern / DejaVu system fonts unavailable")
        else
          withTempDir "fontconf-hb" (fn dir =>
            let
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
              val qDvSerif : FontBook.query = {
                families = ["DejaVu Serif"], weight = 400, slant = FontBook.Upright,
                stretch = FontBook.NormalStretch, monospace = false
              }
              val qDvMath : FontBook.query = {
                families = ["DejaVu Math TeX Gyre"], weight = 400, slant = FontBook.Upright,
                stretch = FontBook.NormalStretch, monospace = false
              }

              val baseCases : (string * string * FontBook.query * string * FontBidi.dir * FontShape.feature list * string) list = [
                ("lm-fi-fl", lmPath, qLm, "Latn", FontBidi.Ltr, [], "fi fl ffi"),
                ("lm-kern-AV", lmPath, qLm, "Latn", FontBidi.Ltr, [], "AV To VA We"),
                ("lm-noliga", lmPath, qLm, "Latn", FontBidi.Ltr, [{tag = "liga", value = 0}], "fi fl"),
                ("lm-nokern", lmPath, qLm, "Latn", FontBidi.Ltr, [{tag = "kern", value = 0}], "AV To"),
                ("lm-digits", lmPath, qLm, "Latn", FontBidi.Ltr, [], "0123456789"),
                ("dv-fi-AV", dvPath, qDv, "Latn", FontBidi.Ltr, [], "fi AV"),
                ("dv-arab-salam", dvPath, qDv, "Arab", FontBidi.Rtl, [], us [0x0633, 0x0644, 0x0627, 0x0645]),
                ("dv-arab-word", dvPath, qDv, "Arab", FontBidi.Rtl, [], us [0x0627, 0x0644, 0x0639, 0x0631, 0x0628, 0x064A, 0x0629]),
                ("dv-arab-marhaba", dvPath, qDv, "Arab", FontBidi.Rtl, [], us [0x0645, 0x0631, 0x062D, 0x0628, 0x0627]),
                ("lmm-ssty1", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "ssty", value = 1}], "+x"),
                ("lmm-ssty2", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "ssty", value = 2}], "+x"),
                ("lmm-dtls", lmMathPath, qLmMath, "Zmth", FontBidi.Ltr, [{tag = "dtls", value = 1}], "ij")
              ]
              val extraSerif =
                if isReadable dvSerifPath then [("dvs-fi-AV", dvSerifPath, qDvSerif, "Latn", FontBidi.Ltr, [], "fi AV To")]
                else []
              val extraMath =
                if isReadable dvMathPath then [
                  ("dvm-ssty1", dvMathPath, qDvMath, "Zmth", FontBidi.Ltr, [{tag = "ssty", value = 1}], "+x"),
                  ("dvm-dtls", dvMathPath, qDvMath, "Zmth", FontBidi.Ltr, [{tag = "dtls", value = 1}], "ij")
                ] else []
              val cases = baseCases @ extraSerif @ extraMath

              fun runCase (nm, fpath, q, sc, d, feats, txt) =
                let
                  val f = FontBook.resolveOptical (book, q, 10.0)
                  val upm = Real.fromInt (#unitsPerEm (OpenType.metrics f))
                  val opts : FontShape.shape_options = {
                    sizePt = 10.0, script = SOME sc, language = NONE,
                    dir = d, features = feats, tabularNums = false
                  }
                  val gs = FontShape.shapeRun (book, q, opts, txt)
                  val gids = String.concatWith "," (List.map (fn g => Int.toString (#glyphId g)) gs)
                  val advs = String.concatWith "," (List.map (fn g => fmtInt (Real.round (#xAdvancePt g * upm / 10.0))) gs)
                  val fstr = String.concatWith "," (List.map (fn ft : FontShape.feature => #tag ft ^ "=" ^ Int.toString (#value ft)) feats)
                  val dirS = case d of FontBidi.Ltr => "ltr" | FontBidi.Rtl => "rtl"
                in
                  String.concatWith "\t" [nm, fpath, sc, dirS, fstr, hexCps txt, gids, advs]
                end

              val dataPath = joinPath (dir, "hb.tsv")
              val pyPath = joinPath (dir, "check.py")
              val outPath = joinPath (dir, "result.txt")
              val () = writeTextFile (dataPath, String.concatWith "\n" (List.map runCase cases) ^ "\n")
              val pyCode = String.concatWith "\n" [
                "import ctypes, sys",
                "hb = ctypes.CDLL('libharfbuzz.so.0')",
                "hb.hb_blob_create_from_file.argtypes = [ctypes.c_char_p]; hb.hb_blob_create_from_file.restype = ctypes.c_void_p",
                "hb.hb_face_create.argtypes = [ctypes.c_void_p, ctypes.c_uint]; hb.hb_face_create.restype = ctypes.c_void_p",
                "hb.hb_font_create.argtypes = [ctypes.c_void_p]; hb.hb_font_create.restype = ctypes.c_void_p",
                "hb.hb_buffer_create.restype = ctypes.c_void_p",
                "hb.hb_buffer_add_utf8.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_uint, ctypes.c_int]",
                "hb.hb_buffer_set_direction.argtypes = [ctypes.c_void_p, ctypes.c_int]",
                "hb.hb_buffer_set_script.argtypes = [ctypes.c_void_p, ctypes.c_uint32]",
                "hb.hb_tag_from_string.argtypes = [ctypes.c_char_p, ctypes.c_int]; hb.hb_tag_from_string.restype = ctypes.c_uint32",
                "hb.hb_feature_from_string.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_void_p]; hb.hb_feature_from_string.restype = ctypes.c_int",
                "hb.hb_shape.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint]",
                "hb.hb_buffer_get_glyph_infos.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]; hb.hb_buffer_get_glyph_infos.restype = ctypes.c_void_p",
                "hb.hb_buffer_get_glyph_positions.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)]; hb.hb_buffer_get_glyph_positions.restype = ctypes.c_void_p",
                "class GI(ctypes.Structure):",
                "  _fields_ = [('codepoint', ctypes.c_uint32), ('mask', ctypes.c_uint32), ('cluster', ctypes.c_uint32), ('v1', ctypes.c_uint32), ('v2', ctypes.c_uint32)]",
                "class GP(ctypes.Structure):",
                "  _fields_ = [('x_advance', ctypes.c_int32), ('y_advance', ctypes.c_int32), ('x_offset', ctypes.c_int32), ('y_offset', ctypes.c_int32), ('v1', ctypes.c_uint32)]",
                "class HF(ctypes.Structure):",
                "  _fields_ = [('tag', ctypes.c_uint32), ('value', ctypes.c_uint32), ('start', ctypes.c_uint), ('end', ctypes.c_uint)]",
                "fonts = {}",
                "def get_font(p):",
                "  if p not in fonts:",
                "    b = hb.hb_blob_create_from_file(p.encode())",
                "    fonts[p] = hb.hb_font_create(hb.hb_face_create(b, 0))",
                "  return fonts[p]",
                "errs = []",
                "ok = 0",
                "for line in open(sys.argv[1]):",
                "  nm, fpath, sc, dr, fstr, hexstr, rgids, radvs = line.rstrip('\\n').split('\\t')",
                "  txt = ''.join(chr(int(x, 16)) for x in hexstr.split(',')).encode('utf-8')",
                "  buf = hb.hb_buffer_create()",
                "  hb.hb_buffer_add_utf8(buf, txt, len(txt), 0, len(txt))",
                "  hb.hb_buffer_set_direction(buf, 4 if dr == 'ltr' else 5)",
                "  hb.hb_buffer_set_script(buf, hb.hb_tag_from_string(sc.encode(), 4))",
                "  flist = [x for x in fstr.split(',') if x]",
                "  farr = (HF * max(1, len(flist)))()",
                "  for i, fs in enumerate(flist):",
                "    hb.hb_feature_from_string(fs.encode(), len(fs), ctypes.byref(farr[i]))",
                "  hb.hb_shape(get_font(fpath), buf, farr if flist else None, len(flist))",
                "  cnt = ctypes.c_uint(0)",
                "  ip = hb.hb_buffer_get_glyph_infos(buf, ctypes.byref(cnt))",
                "  pp = hb.hb_buffer_get_glyph_positions(buf, ctypes.byref(cnt))",
                "  infos = (GI * cnt.value).from_address(ip)",
                "  poss = (GP * cnt.value).from_address(pp)",
                "  hb_gids = [infos[i].codepoint for i in range(cnt.value)]",
                "  hb_advs = [poss[i].x_advance for i in range(cnt.value)]",
                "  r_gids = [int(x) for x in rgids.split(',')]",
                "  r_advs = [int(x) for x in radvs.split(',')]",
                "  if hb_gids != r_gids or any(abs(a - b) > 2 for a, b in zip(hb_advs, r_advs)):",
                "    errs.append(f'{nm}: gids rune={r_gids} hb={hb_gids}; advs rune={r_advs} hb={hb_advs}')",
                "  else:",
                "    ok += 1",
                "with open(sys.argv[2], 'w') as out:",
                "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')",
                ""
              ]
              val () = writeTextFile (pyPath, pyCode)
              val rc = OS.Process.system (
                "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
              val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
              val ok = OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt
            in
              recordBool (c, "harfbuzz", ok,
                "libharfbuzz.so.0 GSUB/GPOS shaping across LM Roman, DejaVu Latin+Arabic, LM/DejaVu Math (" ^ resTxt ^ ")")
            end)
      end

  (* ---- Oracle 3: libpango-1.0.so.0 (UAX #14 line-break opportunities) ---- *)

  fun runPangoOracle (c : ctx) : unit =
    if not (wantSection (c, "pango")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "pango", "skipped (--no-oracle)")
    else if not (hasPyCdll "libpango-1.0.so.0") then
      recordSkip (c, "pango", "libpango-1.0.so.0 unavailable")
    else
      withTempDir "fontconf-pango" (fn dir =>
        let
          val samples = [
            "Hello world",
            "well-known fact",
            "1,234.56 USD",
            "a" ^ Utf8.encode 0x00A0 ^ "b c",
            "a" ^ Utf8.encode 0x2060 ^ "b c",
            us [0x4E2D, 0x6587, 0x6E2C, 0x8A66],
            "line1\nline2",
            "(alpha), beta; gamma.",
            "multi  space\nbreak"
          ]
          fun bkCode FontBidi.BreakMandatory = "M"
            | bkCode FontBidi.BreakAllowed = "A"
            | bkCode FontBidi.BreakProhibited = "P"
          val rows =
            List.map (fn s =>
              let
                val ops = FontBidi.lineBreakOpportunities s
                val ks = List.tabulate (Vector.length ops, fn i => bkCode (#2 (Vector.sub (ops, i))))
              in hexCps s ^ "\t" ^ String.concatWith "," ks end) samples
          val dataPath = joinPath (dir, "pango.tsv")
          val pyPath = joinPath (dir, "check.py")
          val outPath = joinPath (dir, "result.txt")
          val () = writeTextFile (dataPath, String.concatWith "\n" rows ^ "\n")
          val pyCode = String.concatWith "\n" [
            "import ctypes, sys",
            "pg = ctypes.CDLL('libpango-1.0.so.0')",
            "pg.pango_language_from_string.argtypes = [ctypes.c_char_p]; pg.pango_language_from_string.restype = ctypes.c_void_p",
            "pg.pango_get_log_attrs.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32), ctypes.c_int]",
            "lang = pg.pango_language_from_string(b'en')",
            "errs = []",
            "ok = 0",
            "for line in open(sys.argv[1]):",
            "  hexstr, rks = line.rstrip('\\n').split('\\t')",
            "  s = ''.join(chr(int(x, 16)) for x in hexstr.split(','))",
            "  b = s.encode('utf-8')",
            "  n = len(s)",
            "  attrs = (ctypes.c_uint32 * (n + 1))()",
            "  pg.pango_get_log_attrs(b, len(b), -1, lang, attrs, n + 1)",
            "  rlist = rks.split(',')",
            "  for i in range(n - 1):",
            "    a = attrs[i + 1]",
            "    p_mand = bool(a & 2)",
            "    p_brk = bool(a & 1)",
            "    p_kind = 'M' if p_mand else ('A' if p_brk else 'P')",
            "    if p_kind != rlist[i]:",
            "      errs.append(f'{s!r}[{i}]: rune={rlist[i]} pango={p_kind}')",
            "    else:",
            "      ok += 1",
            "with open(sys.argv[2], 'w') as out:",
            "  out.write(f'OK={ok} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')",
            ""
          ]
          val () = writeTextFile (pyPath, pyCode)
          val rc = OS.Process.system (
            "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
          val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
          val ok = OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt
        in
          recordBool (c, "pango", ok,
            "libpango-1.0.so.0 UAX #14 line-break opportunities (" ^ resTxt ^ ")")
        end)

  (* ---- Oracle 4: lualatex (Latin Modern mixed prose+math & OpenType MATH) ---- *)

  fun runLuaLatexOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "lualatex")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "lualatex", "skipped (--no-oracle)")
    else if not (isExec "/usr/bin/lualatex" andalso isExec "/usr/bin/python3"
                 andalso isReadable "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
                 andalso isReadable "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf") then
      recordSkip (c, "lualatex", "lualatex or Latin Modern fonts unavailable")
    else
      withTempDir "fontconf-lualatex" (fn dir =>
        let
          val pOpts : FontLayout.paragraph_options = {
            book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
            maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
            wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
          }
          val mixedP = FontLayout.layoutMixedMath pOpts "Value $x^2 + 1$"
          val mixedLn = List.hd (#lines mixedP)
          (* Verify shared baseline alignment: prose baseline and inline math baseline coincide at y = 0 *)
          val proseBaseOk =
            List.exists (fn g : FontLayout.positioned_glyph => Real.abs (#yPt g) < 0.01) (#glyphs mixedLn)
          fun mathCfg st = {typeface = FontBook.latinModernPair, sizePt = 10.0, style = st}
          val bBin = FontMath.typeset (book, mathCfg FontMath.TextStyle) "a - b"
          val bUnary = FontMath.typeset (book, mathCfg FontMath.TextStyle) "-x"
          val bScript = FontMath.typeset (book, mathCfg FontMath.TextStyle) "2^{n-1}"
          val bFrac = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\frac{a+b}{c+d}"
          val bSqrt = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\sqrt{x^2 + y^2}"
          val bDelim = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\left(\\frac{a}{b}\\right)"
          val bSumD = FontMath.typeset (book, mathCfg FontMath.DisplayStyle) "\\sum_{i=1}^{n} i^2"
          val bSumT = FontMath.typeset (book, mathCfg FontMath.TextStyle) "\\sum_{i=1}^{n} i^2"
          val bText = FontMath.typeset (book, mathCfg FontMath.TextStyle) "x > 0 \\text{ if } y = 1"

          val luaScript = String.concatWith "\n" [
            "local out = io.open('metrics.txt', 'w')",
            "local function dump(nm, b)",
            "  out:write(string.format('%s\\t%.4f\\t%.4f\\t%.4f\\n', nm, b.width/65536, b.height/65536, b.depth/65536))",
            "end",
            "dump('mixed', tex.box.bMixed)",
            "dump('bin', tex.box.bBin)",
            "dump('unary', tex.box.bUnary)",
            "dump('script', tex.box.bScript)",
            "dump('frac', tex.box.bFrac)",
            "dump('sqrt', tex.box.bSqrt)",
            "dump('delim', tex.box.bDelim)",
            "dump('sumD', tex.box.bSumD)",
            "dump('sumT', tex.box.bSumT)",
            "dump('mtext', tex.box.bText)",
            "local lmR = fontloader.open('/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf')",
            "local lmM = fontloader.open('/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf')",
            "out:write(string.format('ot_xh\\t%d\\t%d\\n', lmR.pfminfo.os2_xheight, lmM.pfminfo.os2_xheight))",
            "fontloader.close(lmR); fontloader.close(lmM)",
            "out:close()",
            ""
          ]
          val texDoc = String.concatWith "\n" [
            "\\documentclass[10pt]{article}",
            "\\usepackage{lmodern}",
            "\\usepackage{amsmath}",
            "\\begin{document}",
            "\\newbox\\bMixed\\newbox\\bBin\\newbox\\bUnary\\newbox\\bScript",
            "\\newbox\\bFrac\\newbox\\bSqrt\\newbox\\bDelim\\newbox\\bSumD\\newbox\\bSumT\\newbox\\bText",
            "\\setbox\\bMixed=\\hbox{Value $x^2 + 1$}",
            "\\setbox\\bBin=\\hbox{$a - b$}",
            "\\setbox\\bUnary=\\hbox{$-x$}",
            "\\setbox\\bScript=\\hbox{$2^{n-1}$}",
            "\\setbox\\bFrac=\\hbox{$\\displaystyle \\frac{a+b}{c+d}$}",
            "\\setbox\\bSqrt=\\hbox{$\\displaystyle \\sqrt{x^2 + y^2}$}",
            "\\setbox\\bDelim=\\hbox{$\\displaystyle \\left(\\frac{a}{b}\\right)$}",
            "\\setbox\\bSumD=\\hbox{$\\displaystyle \\sum_{i=1}^{n} i^2$}",
            "\\setbox\\bSumT=\\hbox{$\\textstyle \\sum_{i=1}^{n} i^2$}",
            "\\setbox\\bText=\\hbox{$x > 0 \\text{ if } y = 1$}",
            "\\directlua{dofile('measure.lua')}",
            "\\box\\bMixed",
            "\\end{document}",
            ""
          ]
          fun boxRow (nm : string, b : FontMath.math_box) : string =
            nm ^ "\t" ^ fmtFix 4 (#widthPt b) ^ "\t" ^ fmtFix 4 (#ascentPt b) ^ "\t" ^ fmtFix 4 (#descentPt b)
          val runeMetrics = String.concatWith "\n" [
            "mixed\t" ^ fmtFix 4 (#widthPt mixedLn) ^ "\t" ^ fmtFix 4 (#ascentPt mixedLn) ^ "\t" ^ fmtFix 4 (#descentPt mixedLn),
            boxRow ("bin", bBin),
            boxRow ("unary", bUnary),
            boxRow ("script", bScript),
            boxRow ("frac", bFrac),
            boxRow ("sqrt", bSqrt),
            boxRow ("delim", bDelim),
            boxRow ("sumD", bSumD),
            boxRow ("sumT", bSumT),
            boxRow ("mtext", bText)
          ] ^ "\n"
          val () = writeTextFile (joinPath (dir, "measure.lua"), luaScript)
          val () = writeTextFile (joinPath (dir, "t.tex"), texDoc)
          val () = writeTextFile (joinPath (dir, "rune.tsv"), runeMetrics)
          val pyCode = String.concatWith "\n" [
            "import subprocess, os, sys",
            "d = sys.argv[1]",
            "env = dict(os.environ, HOME=d, TEXMFVAR=d)",
            "r = subprocess.run(['/usr/bin/lualatex', '-interaction=nonstopmode', 't.tex'], cwd=d, env=env, capture_output=True, text=True, timeout=30)",
            "assert r.returncode == 0, 'lualatex failed'",
            "texm = {}",
            "xh_ok = False",
            "for l in open(os.path.join(d, 'metrics.txt')):",
            "  ps = l.strip().split('\\t')",
            "  if ps[0] == 'ot_xh':",
            "    xh_ok = (ps[1] == ps[2] == '431')",
            "  else:",
            "    texm[ps[0]] = [float(x) for x in ps[1:]]",
            "runem = {}",
            "for l in open(os.path.join(d, 'rune.tsv')):",
            "  ps = l.strip().split('\\t')",
            "  runem[ps[0]] = [float(x) for x in ps[1:]]",
            "errs = []",
            "if not xh_ok: errs.append('LM Roman/Math OS/2 x-height mismatch')",
            "keys = ['mixed', 'bin', 'unary', 'script', 'frac', 'sqrt', 'delim', 'sumD', 'sumT', 'mtext']",
            "for k in keys:",
            "  rw, rh, rd = runem[k]",
            "  tw, th, td = texm[k]",
            "  if abs(rw - tw) / max(1.0, tw) > 0.25:",
            "    errs.append(f'{k} width: rune={rw:.2f} tex={tw:.2f}')",
            "if not (runem['bin'][0] > runem['unary'][0] + 6.0 and texm['bin'][0] > texm['unary'][0] + 6.0):",
            "  errs.append('unary vs binary spacing mismatch')",
            "if not (runem['sumD'][1] + runem['sumD'][2] > runem['sumT'][1] + runem['sumT'][2] + 5.0):",
            "  errs.append('sumD vs sumT vertical height mismatch')",
            "with open(os.path.join(d, 'result.txt'), 'w') as out:",
            "  out.write(f'OK={len(keys) + 3 - len(errs)} ERRS={len(errs)}\\n' + '\\n'.join(errs) + '\\n')",
            ""
          ]
          val pyPath = joinPath (dir, "check.py")
          val outPath = joinPath (dir, "result.txt")
          val () = writeTextFile (pyPath, pyCode)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dir ^ " >/dev/null 2>&1")
          val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
          val ok = proseBaseOk andalso OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt
        in
          recordBool (c, "lualatex", ok,
            "lualatex Latin Modern text+math x-height, baseline, spacing, fractions & limits (" ^ resTxt ^ ")")
        end)

  (* ---- Oracle 5: libfreetype.so.6 (analytical GrayscaleAA & LCD coverage parity) ---- *)

  fun runFreeTypeOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "freetype")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "freetype", "skipped (--no-oracle)")
    else
      let
        val dvPath = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
        val lmPath = "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      in
        if not (hasPyCdll "libfreetype.so.6" andalso isReadable dvPath andalso isReadable lmPath) then
          recordSkip (c, "freetype", "libfreetype.so.6 or DejaVu/LM fonts unavailable")
        else
          withTempDir "fontconf-ft" (fn dir =>
            let
              val cache = FontRaster.createCache {maxEntries = 128, maxBytes = 1048576}
              val fDv = FontBook.resolve (book, {
                families = ["DejaVu Sans"], weight = 400, slant = FontBook.Upright,
                stretch = FontBook.NormalStretch, monospace = false
              })
              val fLm = FontBook.resolveOptical (book, #prose FontBook.latinModernPair, 10.0)
              val testPairs : (string * OpenType.font * int * int) list = [
                (dvPath, fDv, 65, 32), (dvPath, fDv, 79, 32), (dvPath, fDv, 103, 32),
                (dvPath, fDv, 83, 24), (dvPath, fDv, 0x03B1, 28), (dvPath, fDv, 56, 20),
                (lmPath, fLm, 65, 32), (lmPath, fLm, 72, 32), (lmPath, fLm, 79, 32),
                (lmPath, fLm, 120, 28), (lmPath, fLm, 103, 32), (lmPath, fLm, 83, 24)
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
                  String.concatWith "\t" [
                    fpath, Int.toString gid, Int.toString szPx,
                    fmtInt (#leftPx bmG), fmtInt (#topPx bmG),
                    Int.toString (#width bmG), Int.toString (#height bmG),
                    Int.toString (sumV (#data bmG)),
                    Int.toString (sumV (#data bmL) div 3),
                    hexGray
                  ]
                end

              val dataPath = joinPath (dir, "ft.tsv")
              val pyPath = joinPath (dir, "check.py")
              val outPath = joinPath (dir, "result.txt")
              val () = writeTextFile (dataPath, String.concatWith "\n" (List.map encodeBitmap testPairs) ^ "\n")
              val pyCode = String.concatWith "\n" [
                "import ctypes, sys",
                "ft = ctypes.CDLL('libfreetype.so.6')",
                "lib = ctypes.c_void_p()",
                "assert ft.FT_Init_FreeType(ctypes.byref(lib)) == 0",
                "class FT_Bitmap(ctypes.Structure):",
                "  _fields_ = [('rows', ctypes.c_uint), ('width', ctypes.c_uint), ('pitch', ctypes.c_int), ('buffer', ctypes.POINTER(ctypes.c_ubyte)), ('num_grays', ctypes.c_ushort), ('pixel_mode', ctypes.c_ubyte), ('palette_mode', ctypes.c_ubyte), ('palette', ctypes.c_void_p)]",
                "class FT_Glyph_Metrics(ctypes.Structure):",
                "  _fields_ = [('width', ctypes.c_long), ('height', ctypes.c_long), ('hbX', ctypes.c_long), ('hbY', ctypes.c_long), ('hAdv', ctypes.c_long), ('vbX', ctypes.c_long), ('vbY', ctypes.c_long), ('vAdv', ctypes.c_long)]",
                "class FT_Vector(ctypes.Structure):",
                "  _fields_ = [('x', ctypes.c_long), ('y', ctypes.c_long)]",
                "class FT_GlyphSlotRec(ctypes.Structure):",
                "  _fields_ = [('library', ctypes.c_void_p), ('face', ctypes.c_void_p), ('next', ctypes.c_void_p), ('glyph_index', ctypes.c_uint), ('generic_d', ctypes.c_void_p), ('generic_f', ctypes.c_void_p), ('metrics', FT_Glyph_Metrics), ('linearHoriAdvance', ctypes.c_long), ('linearVertAdvance', ctypes.c_long), ('advance', FT_Vector), ('format', ctypes.c_uint), ('bitmap', FT_Bitmap), ('bitmap_left', ctypes.c_int), ('bitmap_top', ctypes.c_int)]",
                "class FT_FaceRec(ctypes.Structure):",
                "  _fields_ = [('num_faces', ctypes.c_long), ('face_index', ctypes.c_long), ('face_flags', ctypes.c_long), ('style_flags', ctypes.c_long), ('num_glyphs', ctypes.c_long), ('family_name', ctypes.c_char_p), ('style_name', ctypes.c_char_p), ('num_fixed_sizes', ctypes.c_int), ('available_sizes', ctypes.c_void_p), ('num_charmaps', ctypes.c_int), ('charmaps', ctypes.c_void_p), ('gen_d', ctypes.c_void_p), ('gen_f', ctypes.c_void_p), ('bbox', ctypes.c_long * 4), ('units_per_EM', ctypes.c_ushort), ('ascender', ctypes.c_short), ('descender', ctypes.c_short), ('height', ctypes.c_short), ('max_advance_width', ctypes.c_short), ('max_advance_height', ctypes.c_short), ('underline_position', ctypes.c_short), ('underline_thickness', ctypes.c_short), ('glyph', ctypes.POINTER(FT_GlyphSlotRec))]",
                "faces = {}",
                "errs = []",
                "ok = 0",
                "max_mae = 0.0",
                "for line in open(sys.argv[1]):",
                "  fpath, gid, sz, rl, rt, rw, rh, rsumG, rsumL, rhex = line.rstrip('\\n').split('\\t')",
                "  gid, sz, rl, rt, rw, rh, rsumG, rsumL = map(int, [gid, sz, rl, rt, rw, rh, rsumG, rsumL])",
                "  if fpath not in faces:",
                "    fp = ctypes.POINTER(FT_FaceRec)()",
                "    assert ft.FT_New_Face(lib, fpath.encode(), 0, ctypes.byref(fp)) == 0",
                "    faces[fpath] = fp",
                "  fp = faces[fpath]",
                "  assert ft.FT_Set_Pixel_Sizes(fp, 0, sz) == 0",
                "  assert ft.FT_Load_Glyph(fp, gid, 2 | 8) == 0",
                "  assert ft.FT_Render_Glyph(fp.contents.glyph, 0) == 0",
                "  sl = fp.contents.glyph.contents",
                "  bm = sl.bitmap",
                "  fw, fh, fl, ft_top = bm.width, bm.rows, sl.bitmap_left, sl.bitmap_top",
                "  fsum = 0",
                "  fgrid = {}",
                "  for y in range(fh):",
                "    for x in range(fw):",
                "      v = bm.buffer[y * abs(bm.pitch) + x]",
                "      fsum += v",
                "      fgrid[(fl + x, -ft_top + y)] = v",
                "  rbytes = bytes.fromhex(rhex)",
                "  rgrid = {}",
                "  for y in range(rh):",
                "    for x in range(rw):",
                "      rgrid[(rl + x, -rt + y)] = rbytes[y * rw + x]",
                "  all_pts = set(fgrid.keys()) | set(rgrid.keys())",
                "  mae = sum(abs(fgrid.get(p, 0) - rgrid.get(p, 0)) for p in all_pts) / max(1, len(all_pts))",
                "  if mae > max_mae: max_mae = mae",
                "  rel_mass = abs(rsumG - fsum) / max(1.0, float(fsum))",
                "  rel_lcd = abs(rsumL - fsum) / max(1.0, float(fsum))",
                "  if rel_mass > 0.03 or rel_lcd > 0.04 or mae > 5.0:",
                "    errs.append(f'{fpath} g={gid} sz={sz}: rsumG={rsumG} rsumL={rsumL} fsum={fsum} mae={mae:.2f}')",
                "  else:",
                "    ok += 1",
                "with open(sys.argv[2], 'w') as out:",
                "  out.write(f'OK={ok} ERRS={len(errs)} maxMAE={max_mae:.2f}\\n' + '\\n'.join(errs) + '\\n')",
                ""
              ]
              val () = writeTextFile (pyPath, pyCode)
              val rc = OS.Process.system (
                "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
              val resTxt = if isReadable outPath then trim (readTextFile outPath) else "oracle script failed"
              val ok = OS.Process.isSuccess rc andalso String.isSubstring "ERRS=0" resTxt
            in
              recordBool (c, "freetype", ok,
                "libfreetype.so.6 analytical GrayscaleAA & LCD coverage on DejaVuSans & lmroman10 (" ^ resTxt ^ ")")
            end)
      end

  fun run (args : string list) : unit =
    let
      val oracleRef = ref true
      val verboseRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val helpRef = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external fontconf [--oracle-check|--no-oracle] [--filter SUBSTR] [-v|--verbose]\n"
      else
        let
          val c : ctx = {
            oracleEnabled = !oracleRef,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref []
          }
          val book = FontBook.withSystemFonts ()
          val () = runCoreChecks (c, book)
          val () = runSecurityChecks c
          val () = runFriBidiOracle c
          val () = runHarfBuzzOracle (c, book)
          val () = runPangoOracle c
          val () = runLuaLatexOracle (c, book)
          val () = runFreeTypeOracle (c, book)

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val status = if failN = 0 then "PASS" else "FAIL"
        in
          print ("SUMMARY fontconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " fontconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if failN = 0 then () else Posix.Process.exit 0w1
        end
    end
end
