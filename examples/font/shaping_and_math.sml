(* Standalone Rune-only example: FontBook matched prose+math superfamilies
   (FontBook.latinModernPair with optical-size selection and seamless embedded
   fallback), UAX #9/24/14 BiDi + Script + LineBreak itemization (FontBidi),
   OpenType GSUB/GPOS shaping with Latin ligatures, kerning, tabular figures,
   and Arabic RTL contextual joining (FontShape), OpenType MATH LaTeX formula
   typesetting (FontMath: Euler's identity, Gaussian integral, quadratic
   formula, 2x2 rotation matrix + \text{...}), Knuth-Plass optimal mixed
   prose/$...$ paragraph layout on a single shared y = 0 baseline (FontLayout),
   linear-light rasterization to Image.t -> verified PNG (FontRaster + Png),
   and vector Draw -> SVG 2 export verified with SvgValidate. *)
structure FontShapingAndMathExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("shaping_and_math failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasBytesPrefix (v : Word8Vector.vector, prefix : int list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, p :: pr) =
            i < Word8Vector.length v
            andalso Word8.toInt (Word8Vector.sub (v, i)) = p
            andalso lp (i + 1, pr)
    in
      lp (0, prefix)
    end

  fun bytesEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun lp i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else lp (i + 1)
    in
      n = Word8Vector.length b andalso lp 0
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  (* Load targeted system Latin Modern optical-size prose + Latin Modern Math +
     DejaVu Sans (for Arabic RTL) when present on the host, falling back
     seamlessly to the embedded pure-SML OpenType text+math font offline. *)
  fun loadBook () : FontBook.t * bool * bool =
    let
      val candidatePaths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman8-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman12-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman17-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
      ]
      fun addIfPresent (path, b) =
        case readAllBytes path of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIfPresent (FontBook.default ()) candidatePaths
      val fs = FontBook.faces book
      val hasLm =
        List.exists (fn fi => #family fi = "Latin Modern Math") fs
        andalso List.exists (fn fi => #family fi = "Latin Modern Roman") fs
      val hasDejaVu =
        List.exists (fn fi => #family fi = "DejaVu Sans") fs
    in
      (book, hasLm, hasDejaVu)
    end

  fun countNonWhitePixels (img : Image.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      fun row (y, acc) =
        if y >= h then acc
        else
          let
            fun col (x, c) =
              if x >= w then c
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val isInk = r < 0w250 orelse g < 0w250 orelse b < 0w250
                in
                  col (x + 1, if isInk then c + 1 else c)
                end
          in
            row (y + 1, col (0, acc))
          end
    in
      row (0, 0)
    end

  fun countMathParts (b : FontMath.math_box) : int * int =
    List.foldl (fn (p, (gs, rs)) =>
      case p of
        FontMath.MathGlyph _ => (gs + 1, rs)
      | FontMath.MathRule _ => (gs, rs + 1)) (0, 0) (#prims b)

  fun nonIncreasing ([] : int list) : bool = true
    | nonIncreasing [_] = true
    | nonIncreasing (a :: (rest as b :: _)) = a >= b andalso nonIncreasing rest

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm, hasDejaVu) = loadBook ()
      val pair = FontBook.latinModernPair
      val proseQ = #prose pair

      (* 1. Optical-size prose + paired OpenType MATH resolution. *)
      val f8 = FontBook.resolveOptical (book, proseQ, 8.0)
      val f12 = FontBook.resolveOptical (book, proseQ, 12.0)
      val mathRes = FontBook.resolveMath (book, pair, 12.0)
      val () = need (Option.isSome (OpenType.rawTable (#font mathRes, "MATH")),
                     "resolved math face missing MATH table")
      val () = need (#effectiveSizePt mathRes > 0.0, "non-positive math effectiveSizePt")
      val ps8 = Option.getOpt (OpenType.postScriptName f8, "builtin")
      val ps12 = Option.getOpt (OpenType.postScriptName f12, "builtin")
      val mathFam = Option.getOpt (OpenType.familyName (#font mathRes), "builtin")
      val () =
        if hasLm then
          need (ps8 <> ps12 andalso mathFam = "Latin Modern Math",
                "expected distinct Latin Modern optical faces and Latin Modern Math")
        else ()

      (* 2. UAX #9 BiDi, UAX #24 Script, UAX #14 LineBreak, and OpenType shaping. *)
      val salamArab = Utf8.implode [0x0633, 0x0644, 0x0627, 0x0645]
      val shalomHeb = Utf8.implode [0x05E9, 0x05DC, 0x05D5, 0x05DD]
      val bidiSample = "Hello (" ^ salamArab ^ ") " ^ shalomHeb ^ " 2026"
      val bidi = FontBidi.itemize FontBidi.DirAuto bidiSample
      val visualRuns = FontBidi.reorderLineVisual (#runs bidi)
      val () = need (#baseLevel bidi = 0 andalso List.length visualRuns >= 3,
                     "BiDi itemization expected LTR base and >= 3 runs")
      val () = need (FontBidi.scriptOf 0x0633 = "Arab"
                     andalso FontBidi.scriptOf 0x05E9 = "Hebr"
                     andalso FontBidi.mirrorCodepoint (Char.ord #"(") = SOME (Char.ord #")"),
                     "script/mirror check failed")
      val breaks = FontBidi.lineBreakOpportunities "Optimal Knuth-Plass line breaking"
      val () = need (Vector.length breaks > 0, "empty lineBreakOpportunities")

      (* Latin ligatures ("fi"), kerning ("AV"), and tabular figures ("123.45"). *)
      val fiLiga = FontShape.shapeRun (book, proseQ, FontShape.defaultOptions 12.0, "fi")
      val fiNoLiga =
        FontShape.shapeRun (book, proseQ, {
          sizePt = 12.0, script = SOME "Latn", language = NONE,
          dir = FontBidi.Ltr, features = [{tag = "liga", value = 0}], tabularNums = true
        }, "fi")
      val avKern = FontShape.shapeRun (book, proseQ, FontShape.defaultOptions 12.0, "AV")
      val avNoKern =
        FontShape.shapeRun (book, proseQ, {
          sizePt = 12.0, script = SOME "Latn", language = NONE,
          dir = FontBidi.Ltr, features = [{tag = "kern", value = 0}], tabularNums = true
        }, "AV")
      val advAvKern = #advancePt (FontShape.measureRun avKern)
      val advAvNoKern = #advancePt (FontShape.measureRun avNoKern)
      val () = need (List.length fiNoLiga = 2 andalso advAvKern > 0.0,
                     "Latin shaping failed")
      val () =
        if hasLm then
          need (List.length fiLiga = 1 andalso advAvKern < advAvNoKern - 0.1,
                "Latin Modern 'fi' ligature or 'AV' kerning not applied")
        else ()

      (* Arabic RTL contextual joining + Lam-Alef rlig when DejaVu Sans is present. *)
      val dvQ : FontBook.query = {
        families = ["DejaVu Sans", "Rune Sans"], weight = 400,
        slant = FontBook.Upright, stretch = FontBook.NormalStretch, monospace = false
      }
      val arabGlyphs = FontShape.shapeRun (book, dvQ, {
        sizePt = 12.0, script = SOME "Arab", language = NONE,
        dir = FontBidi.Rtl, features = [], tabularNums = true
      }, salamArab)
      val arabClusters = List.map #cluster arabGlyphs
      val () = need (not (List.null arabGlyphs) andalso nonIncreasing arabClusters,
                     "Arabic RTL shaping failed monotonic cluster order")
      val () =
        if hasDejaVu then
          need (List.length arabGlyphs = 3,
                "DejaVu Sans expected 3 glyphs for Lam-Alef ligature in salam")
        else ()

      (* 3. OpenType MATH LaTeX formula gallery. *)
      val mathCfg = {typeface = pair, sizePt = 13.0, style = FontMath.DisplayStyle}
      val boxEuler = FontMath.typeset (book, mathCfg) "e^{i\\pi} + 1 = 0"
      val boxGauss = FontMath.typeset (book, mathCfg)
        "\\int_{-\\infty}^{\\infty} e^{-x^2}\\,\\mathrm{d}x = \\sqrt{\\pi}"
      val boxQuad = FontMath.typeset (book, mathCfg)
        "x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}"
      val boxMatrix = FontMath.typeset (book, mathCfg)
        "R(\\theta) = \\begin{pmatrix} \\cos\\theta & -\\sin\\theta \\\\ \\sin\\theta & \\cos\\theta \\end{pmatrix}, \\text{ for } \\theta \\in \\mathbb{R}"

      val (eGs, _) = countMathParts boxEuler
      val (gGs, gRs) = countMathParts boxGauss
      val (qGs, qRs) = countMathParts boxQuad
      val (mGs, _) = countMathParts boxMatrix
      val () = need (#widthPt boxEuler > 0.0 andalso eGs >= 6, "Euler identity layout failed")
      val () = need (#widthPt boxGauss > 0.0 andalso gGs >= 8 andalso gRs >= 1,
                     "Gaussian integral missing radical rule or glyphs")
      val () = need (#widthPt boxQuad > 0.0 andalso qGs >= 10 andalso qRs >= 2,
                     "Quadratic formula missing fraction bar or radical vinculum")
      val () = need (#widthPt boxMatrix > 0.0 andalso mGs >= 12,
                     "Rotation matrix + \\text{...} layout failed")
      val quadOutlines = FontMath.toOutlinesPt boxQuad
      val () = need (List.length quadOutlines >= 10, "FontMath.toOutlinesPt returned too few contours")

      (* 4. Knuth-Plass optimal mixed prose + inline $...$ LaTeX on shared y = 0 baseline. *)
      val mixedText =
        "By Euler's identity $e^{i\\pi} + 1 = 0$ and the quadratic root " ^
        "$x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}$, Rune typesets prose " ^
        "and inline math onto one shared $y = 0$ baseline with matched " ^
        "optical sizing and zero bitmap seams."
      val mixedPara = FontLayout.layoutMixedMath {
        book = book,
        typeface = pair,
        sizePt = 11.0,
        maxWidthPt = SOME 390.0,
        lineHeightFactor = 1.35,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.KnuthPlassOptimal,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } mixedText
      val paraLines = #lines mixedPara
      val totalParaGlyphs =
        List.foldl (fn (ln, acc) => acc + List.length (#glyphs ln)) 0 paraLines
      val totalParaRules =
        List.foldl (fn (ln, acc) => acc + List.length (#rules ln)) 0 paraLines
      val () = need (List.length paraLines >= 2 andalso totalParaGlyphs >= 60 andalso totalParaRules >= 2,
                     "mixed prose+math Knuth-Plass paragraph layout incomplete")

      (* 5. Rasterize paragraph + display equations to Image.t via FontRaster -> PNG. *)
      val canvasW = 540
      val canvasH = 380
      val bgImg = Image.tabulate {
        width = canvasW, height = canvasH,
        layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn _ => (0.99, 0.99, 1.0, 1.0))
      val cache = FontRaster.createCache {maxEntries = 512, maxBytes = 2097152}
      val ink = Color.fromRgb8 (20, 28, 42)
      val accent = Color.fromRgb8 (15, 76, 129)
      val img1 = FontRaster.compositeParagraph cache {
        dst = bgImg, xPx = 24.0, yPx = 22.0, color = ink,
        dpi = 96.0, hint = FontRaster.HintNone, lcd = false
      } mixedPara
      val img2 = FontRaster.compositeMathBox cache {
        dst = img1, xPx = 28.0, yPx = 150.0, color = accent, dpi = 96.0
      } boxEuler
      val img3 = FontRaster.compositeMathBox cache {
        dst = img2, xPx = 210.0, yPx = 150.0, color = ink, dpi = 96.0
      } boxGauss
      val img4 = FontRaster.compositeMathBox cache {
        dst = img3, xPx = 28.0, yPx = 235.0, color = ink, dpi = 96.0
      } boxQuad
      val imgFinal = FontRaster.compositeMathBox cache {
        dst = img4, xPx = 28.0, yPx = 325.0, color = accent, dpi = 96.0
      } boxMatrix

      val inkPixels = countNonWhitePixels imgFinal
      val () = need (inkPixels > 2000, "rasterized font+math canvas has too few ink pixels")

      val pngBytes = Png.encode imgFinal
      val () = need (hasBytesPrefix (pngBytes, [137, 80, 78, 71, 13, 10, 26, 10]),
                     "invalid PNG signature")
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = canvasW andalso #height pngHdr = canvasH,
                     "PNG header dimensions mismatch")
      val decodedImg = Png.decode pngBytes
      val () = need (bytesEqual (Image.toCompactBytes imgFinal, Image.toCompactBytes decodedImg),
                     "PNG lossless round-trip mismatch")

      (* 6. Vector Draw.scene -> SVG 2 export verified with SvgValidate. *)
      val vectorScene : Draw.scene = {
        widthPt = 440.0,
        heightPt = 300.0,
        background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = DrawPath.roundedRect ({minX = 8.0, minY = 8.0, maxX = 432.0, maxY = 292.0}, 8.0, 8.0),
            rule = Draw.NonZero,
            paint = Draw.Solid (Color.fromRgb8 (248, 250, 252))
          },
          Draw.Paragraph {
            origin = Geom2d.pt (20.0, 20.0),
            paragraph = mixedPara,
            paint = Draw.Solid ink
          },
          Draw.Math {origin = Geom2d.pt (24.0, 126.0), mathBox = boxEuler, paint = Draw.Solid accent},
          Draw.Math {origin = Geom2d.pt (165.0, 126.0), mathBox = boxGauss, paint = Draw.Solid ink},
          Draw.Math {origin = Geom2d.pt (24.0, 192.0), mathBox = boxQuad, paint = Draw.Solid ink},
          Draw.Math {origin = Geom2d.pt (24.0, 256.0), mathBox = boxMatrix, paint = Draw.Solid accent}
        ]
      }
      val svgDoc = SvgDraw.fromDraw vectorScene
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgStr = Svg.toString svgDoc
      val svgReparsed = Svg.parse svgStr
      val () = need (SvgValidate.isValid Svg.Svg2 svgReparsed, "reparsed SVG 2 invalid")

      (* Write verified PNG and SVG to --out DIR (or a temporary directory cleaned up on exit). *)
      val (pngDiskSize, svgDiskSize) =
        withOutputDir (outOpt, fn dir =>
          let
            val pngPath = OS.Path.concat (dir, "shaping_and_math.png")
            val svgPath = OS.Path.concat (dir, "shaping_and_math.svg")
            val () = writeBytes (pngPath, pngBytes)
            val () = writeText (svgPath, svgStr)
            val pSz = Position.toInt (OS.FileSys.fileSize pngPath)
            val sSz = Position.toInt (OS.FileSys.fileSize svgPath)
            val () = need (pSz = Word8Vector.length pngBytes andalso sSz = String.size svgStr,
                           "output file sizes mismatch")
          in
            (pSz, sSz)
          end)

      val cStats = FontRaster.cacheStats cache
    in
      print "Font Shaping and OpenType MATH Example\n";
      print ("  fontbook: faces=" ^ Int.toString (List.length (FontBook.faces book)) ^
             " latinModern=" ^ Bool.toString hasLm ^
             " optical=(8pt:" ^ ps8 ^ ", 12pt:" ^ ps12 ^ ")" ^
             " math=" ^ mathFam ^ "\n");
      print ("  bidi-shape: runs=" ^ Int.toString (List.length visualRuns) ^
             " fiLigaGlyphs=" ^ Int.toString (List.length fiLiga) ^
             " avKern=" ^ fmt2 advAvKern ^ "pt(noKern=" ^ fmt2 advAvNoKern ^ "pt)" ^
             " arabicRtlGlyphs=" ^ Int.toString (List.length arabGlyphs) ^ "\n");
      print ("  formulas: euler=" ^ fmt2 (#widthPt boxEuler) ^ "pt" ^
             " gauss=" ^ fmt2 (#widthPt boxGauss) ^ "pt" ^
             " quadratic=" ^ fmt2 (#widthPt boxQuad) ^ "pt(rules=" ^ Int.toString qRs ^ ")" ^
             " matrix=" ^ fmt2 (#widthPt boxMatrix) ^ "pt\n");
      print ("  mixed-layout: lines=" ^ Int.toString (List.length paraLines) ^
             " glyphs=" ^ Int.toString totalParaGlyphs ^
             " rules=" ^ Int.toString totalParaRules ^
             " size=" ^ fmt2 (#widthPt mixedPara) ^ "x" ^ fmt2 (#heightPt mixedPara) ^ "pt\n");
      print ("  raster-png: " ^ Int.toString canvasW ^ "x" ^ Int.toString canvasH ^
             " inkPixels=" ^ Int.toString inkPixels ^
             " cache=(entries=" ^ Int.toString (#entries cStats) ^
             ", hits=" ^ Int.toString (#hits cStats) ^
             ", misses=" ^ Int.toString (#misses cStats) ^ ")" ^
             " pngBytes=" ^ Int.toString pngDiskSize ^ "\n");
      print ("  vector-svg: valid=true diagnostics=0 svgBytes=" ^
             Int.toString svgDiskSize ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (shaping_and_math.png, shaping_and_math.svg)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: shaping_and_math [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FontShapingAndMathExample.main ()
