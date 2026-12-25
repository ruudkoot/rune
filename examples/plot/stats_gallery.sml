(* Standalone Rune-only example: R/ggplot2-grade statistical publication gallery
   combining lib/stats/core (Dist, Stats) and pure-native lib/plot (Plot, PlotStat):
     - Typed polymorphic 'row dataset with PlotStat.scatterBy, smoothOlsBy,
       smoothLoessBy, boxplotBy (notched), violinBy, and facetWrap small multiples
     - 2x3 gallery: Scatter+OLS+LOESS CI ribbons, Histogram+KDE+Rug, Notched
       Boxplot+StripJitter, Violin+InnerBoxplot, ECDF+95% DKW band, QQ-Normal+95%
       envelope
     - Plus Plot.pairs 3x3 scatter matrix and Plot.jointPlot marginal layout
   Verifies Plot.compile + Plot.hitTestFigure (HitPoint2d and HitBoxplot),
   pure-native Plot.toImage -> Png.encode & Tiff.encode, and Alternative A1
   bridges Plot.toDraw -> SvgDraw.fromDraw (SvgValidate 0 diagnostics) and
   PdfDraw.fromDrawBytes (%PDF-2.0, PdfValidate 0 diagnostics). *)
structure PlotStatsGalleryExample =
struct
  structure G2 = Geom2d

  type obs_row = {
    group : string,
    x : real,
    y : real,
    z : real
  }

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("stats_gallery failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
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

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => #family fi = "Latin Modern Math") (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  (* Deterministic Box-Muller synthetic scientific dataset across 3 groups. *)
  fun makeDataset () : obs_row PlotStat.dataset =
    let
      val st = ref (Word64.fromInt 20261208)
      fun nextU () : real =
        let
          val s = Word64.+ (Word64.* (!st, 0wx5851f42d4c957f2d), 0wx14057b7ef767814f)
          val () = st := s
          val hi = Word64.toInt (Word64.>> (s, 0w33))
        in
          (Real.fromInt hi + 1.0) / 2147483649.0
        end
      fun nextNormal () : real =
        let
          val u1 = nextU ()
          val u2 = nextU ()
        in
          Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
        end
      fun mkGroup (name : string, n : int, offset : real, slope : real, zShift : real) : obs_row list =
        List.tabulate (n, fn i =>
          let
            val x = 0.5 + 9.0 * (Real.fromInt i + 0.5) / Real.fromInt n
            val eps = 0.75 * nextNormal ()
            val y = offset + slope * x + 0.55 * Math.sin (0.65 * x) + eps
            val z = zShift + 0.45 * y + 0.6 * nextNormal ()
          in
            {group = name, x = x, y = y, z = z}
          end)
    in
      Vector.fromList (
        mkGroup ("Alpha", 24, 1.8, 0.75, 0.0)
        @ mkGroup ("Beta", 24, 3.6, 0.85, 1.5)
        @ mkGroup ("Gamma", 24, 5.2, 0.65, 3.0))
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm) = loadPublicationBook ()
      val theme = PlotTheme.publication
      val ds = makeDataset ()
      val allX = Vector.map #x ds
      val allY = Vector.map #y ds
      val allZ = Vector.map #z ds
      val allXY = Vector.map (fn r => (#x r, #y r)) ds

      (* 1. Direct lib/stats/core Dist & Stats quantitative verification. *)
      val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
      val q975 = Dist.quantile stdNorm 0.975
      val () = need (approx (1.0e~12, q975, 1.959963984540054)
                     andalso approx (1.0e~12, Dist.cdf stdNorm q975, 0.975),
                     "Dist.Normal quantile/cdf consistency failed")
      val sumY = Stats.summarize allY
      val olsAll = Stats.ols (allX, allY)
      val ecdfY = Stats.ecdf allY
      val qqY = Stats.qqNormal allY
      val corXY = Stats.corPearson (allX, allY)
      val rhoXY = Stats.corSpearman (allX, allY)
      val () = need (#n sumY = 72 andalso #rSquared olsAll > 0.45
                     andalso #dkwBand95 ecdfY > 0.05 andalso #dkwBand95 ecdfY < 0.25
                     andalso Vector.length (#theoretical qqY) = 72
                     andalso corXY > 0.65 andalso rhoXY > 0.65,
                     "Stats quantitative summary assertions failed")

      (* 2. Compose 2x3 statistical publication gallery. *)
      val rugPts = Vector.map (fn yv => (yv, 0.005)) allY

      (* Cell 0: Polymorphic 'row scatterBy + OLS & LOESS 95% CI smooths. *)
      val pScatterSmooth =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "Scatter, OLS & LOESS (95% CI)" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$y$" (
                    Plot.withLegend Plot.LegendTopLeft (
                      Plot.plot2d (
                        PlotStat.scatterBy {
                          x = #x, y = #y, colorBy = SOME #group, sizeBy = NONE
                        } ds
                        @ PlotStat.smoothOlsBy {
                            x = #x, y = #y, groupBy = NONE, showCi95 = true
                          } ds
                        @ PlotStat.smoothLoessBy {
                            x = #x, y = #y, groupBy = NONE, span = 0.65, showCi95 = true
                          } ds))))))))

      (* Cell 1: Histogram (Freedman-Diaconis) + KDE (Sheather-Jones) + Rug. *)
      val pHistKdeRug =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "Histogram, KDE & Rug" (
                Plot.withXLabel "$y$" (
                  Plot.withYLabel "Density" (
                    Plot.plot2d [
                      Plot.withLabel "Hist (FD)" (
                        Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} allY),
                      Plot.withLabel "KDE (SJ)" (
                        Plot.withColor (Vector.sub (ColorPalette.okabeIto, 5)) (
                          Plot.kde {bandwidth = Stats.SheatherJones, filled = true} allY)),
                      Plot.withLabel "Rug" (
                        Plot.withColor (Color.fromRgb8 (30, 41, 59)) (
                          Plot.withMarker (Plot.MarkerPlus, 2.5) (
                            Plot.scatter rugPts))),
                      Plot.vline (#mean sumY)
                    ]))))))

      (* Cell 2: Notched Tukey Boxplot (PlotStat.boxplotBy). *)
      val pBoxplot =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "Notched Tukey Boxplots" (
                Plot.withXLabel "Group" (
                  Plot.withYLabel "$y$" (
                    Plot.plot2d [
                      PlotStat.boxplotBy {group = #group, y = #y, notched = true} ds
                    ]))))))

      (* Cell 3: Mirrored Violin + Inner Boxplot (PlotStat.violinBy). *)
      val pViolin =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "Violin Distributions" (
                Plot.withXLabel "Group" (
                  Plot.withYLabel "$y$" (
                    Plot.plot2d [
                      PlotStat.violinBy {group = #group, y = #y, showBoxplot = true} ds
                    ]))))))

      (* Cell 4: ECDF with 95% DKW simultaneous confidence band. *)
      val pEcdf =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "ECDF + 95% DKW Band" (
                Plot.withXLabel "$y$" (
                  Plot.withYLabel "$\\hat{F}_n(y)$" (
                    Plot.plot2d [
                      Plot.withLabel "ECDF" (
                        Plot.ecdf {showConfidence95 = true} allY)
                    ]))))))

      (* Cell 5: Normal Q-Q Plot with 95% order-statistic envelope. *)
      val pQqNorm =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (220.0, 165.0) (
              Plot.withTitle "Normal Q-Q Envelope" (
                Plot.withXLabel "Theoretical $z$" (
                  Plot.withYLabel "Sample $y$" (
                    Plot.plot2d [
                      Plot.withLabel "Q-Q" (
                        Plot.qqNorm {showEnvelope95 = true} allY)
                    ]))))))

      val galleryFig =
        Plot.grid {rows = 2, cols = 3, gapPt = 10.0}
          [pScatterSmooth, pHistKdeRug, pBoxplot, pViolin, pEcdf, pQqNorm]

      (* 3. Also construct & verify PlotStat.facetWrap, Plot.pairs, and Plot.jointPlot. *)
      val facetFig =
        PlotStat.facetWrap {by = #group, cols = 3, freeScales = false} (fn (grp, sub) =>
          Plot.withTheme theme (
            Plot.withSizePt (180.0, 140.0) (
              Plot.withTitle ("Group " ^ grp) (
                Plot.plot2d (
                  PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub
                  @ PlotStat.smoothOlsBy {x = #x, y = #y, groupBy = NONE, showCi95 = true} sub))))) ds
      val cfFacet = Plot.compile book facetFig
      val () = need (Vector.length (#panels2d cfFacet) = 3,
                     "facetWrap expected 3 panels")
      val fp0 = Vector.sub (#panels2d cfFacet, 0)
      val fp2 = Vector.sub (#panels2d cfFacet, 2)
      val () = need (approx (1.0e~9, #1 (#xLim fp0), #1 (#xLim fp2))
                     andalso approx (1.0e~9, #2 (#yLim fp0), #2 (#yLim fp2)),
                     "facetWrap with freeScales=false did not align limits")

      val pairsFig =
        Plot.pairs {names = Vector.fromList ["x", "y", "z"], theme = theme}
          (Vector.fromList [allX, allY, allZ])
      val cfPairs = Plot.compile book pairsFig
      val () = need (Vector.length (#panels2d cfPairs) = 9,
                     "Plot.pairs expected 9 panels for 3 variables")

      val jointFig =
        Plot.jointPlot {
          title = SOME "Joint $X$ vs $Y$", xLabel = "$x$", yLabel = "$y$", theme = theme
        } allXY
      val cfJoint = Plot.compile book jointFig
      val () = need (Vector.length (#panels2d cfJoint) = 3,
                     "Plot.jointPlot expected 3 aligned panels")

      (* 4. Compile 2x3 gallery & verify Plot.hitTestFigure (HitPoint2d + HitBoxplot). *)
      val cf = Plot.compile book galleryFig
      val () = need (Vector.length (#panels2d cf) = 6, "expected 6 panels in stats gallery")

      val pv0 = Vector.sub (#panels2d cf, 0)
      val row0 = Vector.sub (ds, 0)
      val sp0 = #dataToScreen pv0 (#x row0, #y row0)
      val inv0 = #screenToData pv0 sp0
      val () = need (
        case inv0 of
          SOME (rx, ry) => approx (1.0e~8, rx, #x row0) andalso approx (1.0e~8, ry, #y row0)
        | NONE => false,
        "panel 0 screenToData o dataToScreen mismatch")
      val hits0 = Plot.hitTestFigure (cf, sp0, 3.0)
      val hitPtOk = List.exists (fn
        Plot.HitPoint2d {panelId = 0, series = "Alpha", index = 0, x, y} =>
          approx (1.0e~8, x, #x row0) andalso approx (1.0e~8, y, #y row0)
      | _ => false) hits0
      val () = need (hitPtOk, "hitTestFigure failed to pick Alpha point 0 on panel 0")

      val pvBox = Vector.sub (#panels2d cf, 2)
      val betaYs =
        Vector.fromList (List.mapPartial (fn r => if #group r = "Beta" then SOME (#y r) else NONE)
                                         (Vector.foldr op:: [] ds))
      val betaStats = Stats.boxplot betaYs
      val spBetaBox = #dataToScreen pvBox (1.0, #median betaStats)
      val hitsBox = Plot.hitTestFigure (cf, spBetaBox, 2.0)
      val hitBoxOk = List.exists (fn
        Plot.HitBoxplot {panelId = 2, category = "Beta", stats} =>
          approx (1.0e~8, #median stats, #median betaStats)
      | _ => false) hitsBox
      val () = need (hitBoxOk, "hitTestFigure failed to pick Beta HitBoxplot on panel 2")

      (* 5. Pure-native raster output: Plot.toImage -> Png.encode & Tiff.encode. *)
      val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) galleryFig
      val imgW = Image.width rasterImg
      val imgH = Image.height rasterImg
      val () = need (imgW > 600 andalso imgH > 300, "stats gallery raster dimensions too small")
      val pngBytes = Png.encode rasterImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")
      val tiffBytes = Tiff.encode rasterImg
      val tiffHdrs = Tiff.inspectHeaders tiffBytes
      val () = need (Vector.length tiffHdrs = 1
                     andalso #width (Vector.sub (tiffHdrs, 0)) = imgW,
                     "TIFF header mismatch")

      (* 6. Alternative A1 bridges: Plot.toDraw -> SvgDraw.fromDraw & PdfDraw.fromDrawBytes. *)
      val drawScene = Plot.toDraw book galleryFig
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "stats_gallery SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Statistical Plotting Gallery",
        author = SOME "Rune PlotStat Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0 andalso Pdf.pageCount pdfDoc = 1
                     andalso List.null pdfDiags,
                     "stats_gallery PDF 2.0 validation failed")

      (* Write outputs to --out DIR (or a temporary directory cleaned up on exit). *)
      val (pngSz, tiffSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "stats_gallery.png")
            val pTiff = OS.Path.concat (dir, "stats_gallery.tif")
            val pSvg = OS.Path.concat (dir, "stats_gallery.svg")
            val pPdf = OS.Path.concat (dir, "stats_gallery.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeBytes (pTiff, tiffBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pTiff)
            val s3 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s4 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = Word8Vector.length tiffBytes
                           andalso s3 = String.size svgText
                           andalso s4 = Word8Vector.length pdfBytes,
                           "output artifact size mismatch")
            val () =
              case outOpt of
                NONE => ()
              | SOME _ =>
                  let
                    fun saveExtra (stem : string, fig : Plot.figure) : unit =
                      let
                        val sc = Plot.toDraw book fig
                        val svgS = Svg.toString (SvgDraw.fromDraw sc)
                        val pdfB = PdfDraw.fromDrawBytes (book, pdfOpts) sc
                      in
                        writeText (OS.Path.concat (dir, stem ^ ".svg"), svgS);
                        writeBytes (OS.Path.concat (dir, stem ^ ".pdf"), pdfB)
                      end
                  in
                    saveExtra ("stats_facet", facetFig);
                    saveExtra ("stats_pairs", pairsFig);
                    saveExtra ("stats_joint", jointFig)
                  end
          in (s1, s2, s3, s4) end)
    in
      print "Statistical Plotting Gallery Example\n";
      print ("  dataset: n=" ^ Int.toString (Vector.length ds) ^
             " groups=3 olsR2=" ^ fmt2 (#rSquared olsAll) ^
             " pearsonR=" ^ fmt2 corXY ^
             " dkw95=" ^ fmt2 (#dkwBand95 ecdfY) ^
             " latinModern=" ^ Bool.toString hasLm ^ "\n");
      print ("  layouts: galleryPanels=" ^ Int.toString (Vector.length (#panels2d cf)) ^
             " facetWrap=" ^ Int.toString (Vector.length (#panels2d cfFacet)) ^
             " pairs=" ^ Int.toString (Vector.length (#panels2d cfPairs)) ^
             " jointPlot=" ^ Int.toString (Vector.length (#panels2d cfJoint)) ^
             " hitPoint=" ^ Bool.toString hitPtOk ^
             " hitBoxplot=" ^ Bool.toString hitBoxOk ^ "\n");
      print ("  native-raster: " ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^
             " pngBytes=" ^ Int.toString pngSz ^
             " tiffBytes=" ^ Int.toString tiffSz ^ "\n");
      print ("  a1-vector: svg2Bytes=" ^ Int.toString svgSz ^ "(diags=0)" ^
             " pdf2Bytes=" ^ Int.toString pdfSz ^ "(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (stats_gallery.{png,tif,svg,pdf}, stats_{facet,pairs,joint}.{svg,pdf})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: stats_gallery [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PlotStatsGalleryExample.main ()
