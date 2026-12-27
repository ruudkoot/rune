(* Standalone Rune-only example: Combined GraphVizStat + Plot analytics
   dashboard in VizFigure, plus a smooth APNG layout-morphing animation
   (Layered -> Circular -> ForceAtlas2) rendered via GraphAnim -> DrawRaster ->
   Png.encodeAnimation:
     - Left panel: GraphVizStat Leiden-colored & PageRank-sized SBM network
     - Right column: Plot degree-distribution & PageRank centrality histograms
     - APNG morph: 9-frame Layered -> Circular -> ForceAtlas2 animation *)
structure GraphVizDashboardMorphExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("analytics_dashboard_and_morph failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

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
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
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

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()
      val rng = Random.fromSeed 0w20261221

      (* 1. Generate 36-node, 3-community SBM network and compute analytics *)
      val probs = Vector.fromList [
        Vector.fromList [0.60, 0.04, 0.03],
        Vector.fromList [0.04, 0.60, 0.04],
        Vector.fromList [0.03, 0.04, 0.60]
      ]
      val ({graph = sbmCsr, ...}, _) =
        GraphGen.sbmWithTruth {
          direction = GraphCsr.Undirected,
          sizes = [12, 12, 12],
          probs = probs
        } rng
      val sbmVw = GraphCsr.fullView sbmCsr
      val leidenRes = GraphCommunity.leiden GraphCommunity.defaultLeiden sbmVw
      val prRes = GraphCentrality.pageRank GraphCentrality.defaultPagerank sbmVw
      val degVec = GraphCentrality.degree GraphCentrality.TotalDegree sbmVw
      val degReals = Vector.map Real.fromInt degVec
      val prScores = #scores prRes

      val () = need (#count leidenRes = 3, "expected 3 Leiden communities on SBM")
      val () = need (#converged prRes, "PageRank did not converge")

      (* 2. Build side-by-side VizFigure dashboard: GraphVizStat + 2 Plot histograms *)
      val sbmGraph = Graph.fromCsr sbmCsr
      val netDiag =
        GraphViz.withTheme GraphTheme.publication (
          GraphViz.withTitle "Leiden Communities + PageRank Size" (
            GraphViz.withSizePt (340.0, 290.0) (
              GraphViz.withLayout (GraphViz.LayoutForce (GraphForce.withAlgorithm GraphForce.ForceAtlas2 GraphForce.defaultOptions)) (
                GraphViz.diagram sbmGraph))))
      val netStat =
        GraphVizStat.sizeByCentrality GraphVizStat.CentPageRank (
          GraphVizStat.colorByCommunity GraphVizStat.CommLeiden (
            GraphVizStat.fromDiagram netDiag))

      val pDegHist =
        Plot.withSizePt (240.0, 140.0) (
          Plot.withTitle "Degree Distribution" (
            Plot.withXLabel "Degree $k$" (
              Plot.withYLabel "Count" (
                Plot.plot2d [
                  Plot.withColor (Vector.sub (ColorPalette.okabeIto, 4)) (
                    Plot.histogram {bins = Stats.FreedmanDiaconis, density = false} degReals)
                ]))))

      val pPrHist =
        Plot.withSizePt (240.0, 140.0) (
          Plot.withTitle "PageRank Centrality" (
            Plot.withXLabel "PageRank" (
              Plot.withYLabel "Density" (
                Plot.plot2d [
                  Plot.withColor (Vector.sub (ColorPalette.okabeIto, 2)) (
                    Plot.histogram {bins = Stats.Sturges, density = true} prScores),
                  Plot.withColor (Vector.sub (ColorPalette.okabeIto, 5)) (
                    Plot.kde {bandwidth = Stats.Silverman, filled = false} prScores)
                ]))))

      val dashboardFig =
        VizFigure.withTheme VizTheme.publication (
          VizFigure.withTitle "Network Analytics Dashboard" (
            VizFigure.row 12.0 [
              VizFigure.single (GraphVizStat.toPanel netStat),
              VizFigure.col 10.0 [
                VizFigure.single (Plot.toPanel pDegHist),
                VizFigure.single (Plot.toPanel pPrHist)
              ]
            ]))

      val compiledDash = VizFigure.compile book dashboardFig
      val gvPanels = GraphViz.extractPanels compiledDash
      val plotCf = Plot.compile book dashboardFig
      val () = need (List.length gvPanels = 1 andalso Vector.length (#panels2d plotCf) = 2,
                     "expected 1 GraphViz panel and 2 Plot panels in dashboard")

      val dashScene = #scene compiledDash
      val dashSvgDoc = SvgDraw.fromDraw (uniqueSvgTagIds dashScene)
      val dashSvgDiags = SvgValidate.validate Svg.Svg2 dashSvgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 dashSvgDoc andalso List.null dashSvgDiags,
                     "dashboard SVG 2 validation failed")
      val dashSvgText = Svg.toString dashSvgDoc
      val dashImg = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) dashboardFig
      val dashPngBytes = Png.encode dashImg

      (* 3. APNG layout-morphing animation: Layered -> Circular -> ForceAtlas2 *)
      val morphW = 240.0
      val morphH = 180.0
      val fitBox : Geom2d.box = {minX = 16.0, minY = 16.0, maxX = morphW - 16.0, maxY = morphH - 16.0}
      val fitCfg = {marginPt = 4.0, preserveAspect = true}

      val gMorph = Graph.fromEdges Graph.Directed {
        nodes = List.tabulate (12, fn i => i),
        edges = [
          (0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ()),
          (2, 4, ()), (2, 5, ()), (3, 6, ()), (4, 6, ()),
          (4, 7, ()), (5, 7, ()), (6, 8, ()), (7, 8, ()),
          (8, 9, ()), (8, 10, ()), (9, 11, ()), (10, 11, ())
        ]
      }
      val lLayered = GraphGeom.fitToBox (fitBox, fitCfg)
        (GraphLayered.layout GraphLayered.defaultOptions gMorph)
      val lCircular = GraphGeom.fitToBox (fitBox, fitCfg)
        (GraphCircular.layout GraphCircular.defaultSingleCycleOptions gMorph)
      val lForce = GraphGeom.fitToBox (fitBox, fitCfg)
        (GraphForce.layout (GraphForce.withAlgorithm GraphForce.ForceAtlas2 GraphForce.defaultOptions) gMorph)

      val diffBox = GraphAnim.layoutDiff (lLayered, lCircular)
      val () = need (
        case diffBox of
          Geom2d.Box _ => true
        | Geom2d.EmptyBox => false,
        "expected non-empty layoutDiff between Layered and Circular layouts")
      val dirtyPx = GraphAnim.dirtyRectPx {
        dpi = 72.0, padPt = 2.0, widthPt = morphW, heightPt = morphH
      } (lLayered, lCircular)
      val () = need (Option.isSome dirtyPx, "expected non-empty dirtyRectPx")

      val seg1Frames = GraphAnim.renderMorphFrames {
        frames = 5,
        morph = GraphAnim.defaultMorph,
        book = book,
        theme = GraphTheme.publication,
        sizePt = SOME (morphW, morphH),
        from = lLayered,
        to = lCircular
      }
      val seg2Frames = GraphAnim.renderMorphFrames {
        frames = 5,
        morph = GraphAnim.defaultMorph,
        book = book,
        theme = GraphTheme.publication,
        sizePt = SOME (morphW, morphH),
        from = lCircular,
        to = lForce
      }
      val allScenes =
        Vector.fromList (
          Vector.foldr op:: [] seg1Frames
          @ List.tl (Vector.foldr op:: [] seg2Frames))
      val numFrames = Vector.length allScenes
      val () = need (numFrames = 9, "expected 9 morph frames across 2 transitions")

      val glyphCache = FontRaster.createCache {maxEntries = 128, maxBytes = 262144}
      val rasterOpts : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.1,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterFrames = Vector.map (fn sc =>
        DrawRaster.rasterizeWithCache (glyphCache, rasterOpts) sc) allScenes
      val apngInput = Vector.map (fn img => {
        delayNum = 1,
        delayDen = 10,
        image = img
      }) rasterFrames

      val apngBytes = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 0,
        trimSubRects = true,
        frames = apngInput
      }
      val apngDoc = Png.decodeDocument apngBytes
      val animInfo =
        case #animation apngDoc of
          SOME a => a
        | NONE => raise Fail "APNG missing animation chunk"
      val () = need (#numPlays animInfo = 0
                     andalso Vector.length (#frames animInfo) = numFrames,
                     "APNG frame count or numPlays mismatch")
      val coalesced = Png.coalesceAnimation apngDoc
      val () = need (Vector.length coalesced = numFrames,
                     "APNG coalesced frame count mismatch")
      val () =
        Vector.appi (fn (i, {image = recon, ...}) =>
          let
            val orig = Vector.sub (rasterFrames, i)
            val diff = ImageConvert.maxChannelDiff (orig, recon)
          in
            need (diff = 0, "APNG frame " ^ Int.toString i ^ " reconstruction diff=" ^ Int.toString diff)
          end) coalesced

      val (svgSz, pngSz, apngSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "analytics_dashboard.svg")
            val pPng = OS.Path.concat (dir, "analytics_dashboard.png")
            val pApng = OS.Path.concat (dir, "layout_morph.apng")
            val () = writeText (pSvg, dashSvgText)
            val () = writeBytes (pPng, dashPngBytes)
            val () = writeBytes (pApng, apngBytes)
          in
            (Position.toInt (OS.FileSys.fileSize pSvg),
             Position.toInt (OS.FileSys.fileSize pPng),
             Position.toInt (OS.FileSys.fileSize pApng))
          end)
    in
      print "Analytics Dashboard & Layout Morph APNG Example\n";
      print ("  SBM(36): leidenCommunities=" ^ Int.toString (#count leidenRes) ^
             " Q=" ^ fmt2 (#modularity leidenRes) ^
             " dashboardScene=" ^ fmt2 (#widthPt dashScene) ^ "x" ^ fmt2 (#heightPt dashScene) ^ "pt" ^
             " gvPanels=" ^ Int.toString (List.length gvPanels) ^
             " plotPanels=" ^ Int.toString (Vector.length (#panels2d plotCf)) ^ "\n");
      print ("  dashboardExports: svg2Bytes=" ^ Int.toString svgSz ^ "(diags=0)" ^
             " pngBytes=" ^ Int.toString pngSz ^
             " (" ^ Int.toString (Image.width dashImg) ^ "x" ^ Int.toString (Image.height dashImg) ^ ")\n");
      print ("  morphApng: Layered->Circular->ForceAtlas2 frames=" ^ Int.toString numFrames ^
             " canvas=240x180 apngBytes=" ^ Int.toString apngSz ^
             " maxChannelDiff=0\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (analytics_dashboard.{svg,png}, layout_morph.apng)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: analytics_dashboard_and_morph [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GraphVizDashboardMorphExample.main ()
