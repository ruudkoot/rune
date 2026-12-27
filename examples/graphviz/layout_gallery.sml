(* Standalone Rune-only example: Publication layout gallery showcasing all
   six 2D layout & routing families in lib/graphviz plus 3D graph projection:
     - Panel 0: Layered RankLR + ELK-style ports + yFiles swimlanes
     - Panel 1: OGDF planarization + Tamassia orthogonal layout on K5
     - Panel 2: Gephi ForceAtlas2 + Stress Majorization
     - Panel 3: Radial Twopi tree + CirclePack/Treemap verification
     - Panel 4: ggraph Weighted Chord + Arc/Hive/Matrix verification
     - Panel 5: 3D GraphViz3d Spherical + BspExactVector projection
   Composes all 6 panels in VizFigure.grid and exports SVG 2 & PNG. *)
structure GraphVizLayoutGalleryExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("layout_gallery failed: " ^ msg)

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

  fun mkPort (pid : string, side : GraphPort.port_side, ord : int) : GraphPort.port_spec = {
    id = pid,
    side = side,
    order = ord,
    ratio = NONE,
    borderOffsetPt = 0.0,
    localOffset = NONE,
    size = {width = 5.0, height = 5.0}
  }

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()
      val panelW = 240.0
      val panelH = 180.0

      (* ---- Panel 0: Layered RankLR + ELK ports + yFiles swimlanes ---- *)
      val l0 = GraphLayered.defaultOptions
      val layeredOpts : GraphLayered.options = {
        rankdir = GraphLayered.RankLR,
        cycleBreaker = #cycleBreaker l0,
        rankAssigner = #rankAssigner l0,
        crossingMinimizer = #crossingMinimizer l0,
        coordAssigner = #coordAssigner l0,
        edgeRouter = GraphLayered.RouteSpline,
        nodesepPt = #nodesepPt l0,
        ranksepPt = #ranksepPt l0,
        clusterPaddingPt = #clusterPaddingPt l0,
        defaultNodeSize = #defaultNodeSize l0,
        defaultNodeShape = #defaultNodeShape l0,
        nodeSize = #nodeSize l0,
        nodeShape = #nodeShape l0,
        nodePorts = #nodePorts l0,
        edgePorts = #edgePorts l0,
        rankConstraints = #rankConstraints l0,
        hierarchy = #hierarchy l0,
        hyperedges = #hyperedges l0,
        swimlaneOrientation = #swimlaneOrientation l0,
        swimlanes = #swimlanes l0,
        limits = #limits l0,
        crossingPasses = #crossingPasses l0,
        phaseHooks = #phaseHooks l0
      }
      val gLayered = Graph.fromEdges Graph.Directed {
        nodes = ["Source", "Parse", "Check", "Emit", "Sink"],
        edges = [(0, 1, ()), (1, 2, ()), (1, 3, ()), (2, 4, ()), (3, 4, ())]
      }
      fun nodePortsFn u =
        case u of
          1 => SOME {
            constraint = GraphPort.PortsFixedOrder,
            ports = [
              mkPort ("in", GraphPort.PortWest, 0),
              mkPort ("ok", GraphPort.PortEast, 0),
              mkPort ("err", GraphPort.PortEast, 1)
            ]
          }
        | _ => NONE
      fun edgePortsFn e =
        case e of
          1 => SOME {srcPort = SOME "ok", dstPort = NONE, weight = 1.0, minLen = 1}
        | 2 => SOME {srcPort = SOME "err", dstPort = NONE, weight = 1.0, minLen = 1}
        | _ => NONE
      val lanes : GraphLayered.swimlane_spec list = [
        {id = 0, label = "Frontend", order = 0, nodes = [0, 1, 2], minSizePt = 40.0},
        {id = 1, label = "Backend", order = 1, nodes = [3, 4], minSizePt = 40.0}
      ]
      val diagLayered =
        GraphViz.withTheme GraphTheme.elk (
          GraphViz.withTitle "Layered + ELK Ports + Swimlanes" (
            GraphViz.withSizePt (panelW, panelH) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withPorts {nodePorts = nodePortsFn, edgePorts = edgePortsFn} (
                  GraphViz.withSwimlanes (GraphLayered.LaneHorizontal, lanes) (
                    GraphViz.withLayout (GraphViz.LayoutLayered layeredOpts) (
                      GraphViz.diagram gLayered)))))))

      (* ---- Panel 1: OGDF Planarization + Tamassia Orthogonal on K5 ---- *)
      val gK5 = Graph.fromEdges Graph.Undirected {
        nodes = ["0", "1", "2", "3", "4"],
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()),
          (1, 2, ()), (1, 3, ()), (1, 4, ()),
          (2, 3, ()), (2, 4, ()), (3, 4, ())
        ]
      }
      val orthoRes = GraphOrtho.layoutWithResult GraphOrtho.defaultOptions gK5
      val () = need (#crossingCount orthoRes = 1
                     andalso GraphOrtho.isStrictlyOrthogonal (#layout orthoRes),
                     "OGDF Tamassia orthogonal on K5 failed orthogonality or crossing count")
      val schnyderLay =
        GraphOrtho.layout (GraphOrtho.withAlgorithm GraphOrtho.StraightSchnyder GraphOrtho.defaultOptions)
          (Graph.fromEdges Graph.Undirected {
            nodes = [0, 1, 2, 3],
            edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (0, 3, ()), (1, 3, ()), (2, 3, ())]
          })
      val () = need (Vector.length (#nodes schnyderLay) = 4, "StraightSchnyder failed")
      val diagOrtho =
        GraphViz.withTheme GraphTheme.classic (
          GraphViz.withTitle "OGDF Planarization + Tamassia" (
            GraphViz.withSizePt (panelW, panelH) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withLayout (GraphViz.LayoutOrtho GraphOrtho.defaultOptions) (
                  GraphViz.diagram gK5)))))

      (* ---- Panel 2: Gephi ForceAtlas2 + Stress Majorization ---- *)
      val gBarbell = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (12, fn i => Int.toString i),
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (5, 0, ()),
          (0, 3, ()), (1, 4, ()), (2, 5, ()),
          (6, 7, ()), (7, 8, ()), (8, 9, ()), (9, 10, ()), (10, 11, ()), (11, 6, ()),
          (6, 9, ()), (7, 10, ()), (8, 11, ()),
          (2, 6, ()), (5, 9, ())
        ]
      }
      val stressLay = GraphForce.layout GraphForce.defaultOptions gBarbell
      val stressMetrics = LayoutMetrics.evaluate (gBarbell, stressLay)
      val () = need (#normalizedStress stressMetrics >= 0.0, "Stress metrics invalid")
      val fa2Opts = GraphForce.withAlgorithm GraphForce.ForceAtlas2 GraphForce.defaultOptions
      val diagForce =
        GraphViz.withTheme GraphTheme.gephi (
          GraphViz.withTitle "ForceAtlas2 Multilevel/Barnes-Hut" (
            GraphViz.withSizePt (panelW, panelH) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withLayout (GraphViz.LayoutForce fa2Opts) (
                  GraphViz.diagram gBarbell)))))

      (* ---- Panel 3: Radial Twopi Tree (+ Tidy, Treemap, CirclePack verification) ---- *)
      val gTree = Graph.fromEdges Graph.Directed {
        nodes = List.tabulate (13, fn i => "v" ^ Int.toString i),
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()),
          (1, 4, ()), (1, 5, ()),
          (2, 6, ()), (2, 7, ()), (2, 8, ()),
          (3, 9, ()), (3, 10, ()),
          (5, 11, ()), (5, 12, ())
        ]
      }
      val tidyLay = GraphTree.layout GraphTree.defaultOptions gTree
      val () = need (Vector.length (#nodes tidyLay) = 13, "Tidy tree layout node count mismatch")
      val hHier = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | 1 => [3, 4] | _ => [],
        nodeCluster = fn u => 2 + (u mod 3),
        clusterCount = 5,
        nodeCount = 6
      }
      val treemapLay = GraphHierarchyLayout.layoutHierarchy GraphHierarchyLayout.defaultOptions hHier
      val circlePackRes =
        GraphHierarchyLayout.layoutHierarchyWithResult GraphHierarchyLayout.defaultCirclePackOptions hHier
      val () = need (Vector.length (#nodes treemapLay) = 6
                     andalso not (List.null (#circles circlePackRes)),
                     "Treemap or CirclePack layout failed")
      val diagTree =
        GraphViz.withTheme GraphTheme.publication (
          GraphViz.withTitle "Radial Twopi Tree" (
            GraphViz.withSizePt (panelW, panelH) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withLayout (GraphViz.LayoutTree GraphTree.defaultRadialOptions) (
                  GraphViz.diagram gTree)))))

      (* ---- Panel 4: ggraph Weighted Chord (+ Arc, Hive, Matrix verification) ---- *)
      val gRel = Graph.fromEdges Graph.Undirected {
        nodes = ["A", "B", "C", "D", "E", "F", "G", "H"],
        edges = [
          (0, 1, 2.0), (0, 2, 1.5), (1, 2, 1.0), (2, 3, 2.5),
          (3, 4, 1.5), (4, 5, 2.0), (5, 6, 1.5), (6, 7, 1.0),
          (4, 7, 1.5), (0, 4, 1.2)
        ]
      }
      val arcLay = GraphRelational.layout GraphRelational.defaultArcOptions gRel
      val hiveLay = GraphRelational.layout GraphRelational.defaultHiveOptions gRel
      val matLay = GraphRelational.layout GraphRelational.defaultMatrixOptions gRel
      val () = need (Vector.length (#nodes arcLay) = 8
                     andalso Vector.length (#nodes hiveLay) = 8
                     andalso Vector.length (#nodes matLay) = 8,
                     "ggraph relational layouts failed")
      val diagChord =
        GraphViz.withTheme GraphTheme.publication (
          GraphViz.withTitle "ggraph Weighted Chord" (
            GraphViz.withSizePt (panelW, panelH) (
              GraphViz.withNodeLabel (fn (_, s) => SOME s) (
                GraphViz.withLayout (GraphViz.LayoutRelational GraphRelational.defaultChordOptions) (
                  GraphViz.diagram gRel)))))

      (* ---- Panel 5: 3D GraphViz3d Spherical + BspExactVector ---- *)
      val gCube = Graph.fromEdges Graph.Undirected {
        nodes = ["0", "1", "2", "3", "4", "5", "6", "7"],
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
          (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 4, ()),
          (0, 4, ()), (1, 5, ()), (2, 6, ()), (3, 7, ())
        ]
      }
      val diag3d =
        GraphViz3d.withSizePt (panelW, panelH) (
          GraphViz3d.withTitle "3D Cube (Spherical + BSP)" (
            GraphViz3d.withAlgorithm GraphViz3d.Spherical3d (
              GraphViz3d.withHsr (Draw3d.BspExactVector {maxBspFragments = 20000}) (
                GraphViz3d.withNodeLabel (fn (_, s) => SOME ("v" ^ s)) (
                  GraphViz3d.diagram3d gCube)))))

      (* Compose 2x3 VizFigure gallery *)
      val galleryFig =
        VizFigure.withTheme VizTheme.publication (
          VizFigure.withTitle "Rune Graph Visualization Layout Gallery" (
            VizFigure.grid {rows = 2, cols = 3, gapPt = 10.0} [
              VizFigure.single (GraphViz.toPanel diagLayered),
              VizFigure.single (GraphViz.toPanel diagOrtho),
              VizFigure.single (GraphViz.toPanel diagForce),
              VizFigure.single (GraphViz.toPanel diagTree),
              VizFigure.single (GraphViz.toPanel diagChord),
              VizFigure.single (GraphViz3d.toPanel3d diag3d)
            ]))

      val compiled = VizFigure.compile book galleryFig
      val panels2d = GraphViz.extractPanels compiled
      val panels3d = GraphViz3d.extractPanels3d compiled
      val () = need (List.length panels2d = 5 andalso List.length panels3d = 1,
                     "expected 5 2D GraphViz panels and 1 3D panel")

      val scene = #scene compiled
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds scene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "layout_gallery SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val img = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) galleryFig
      val pngBytes = Png.encode img
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = Image.width img andalso #height pngHdr = Image.height img,
                     "PNG header mismatch")

      val (svgSz, pngSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "layout_gallery.svg")
            val pPng = OS.Path.concat (dir, "layout_gallery.png")
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPng, pngBytes)
          in
            (Position.toInt (OS.FileSys.fileSize pSvg),
             Position.toInt (OS.FileSys.fileSize pPng))
          end)
    in
      print "GraphViz Layout Gallery Example\n";
      print ("  families: layered+ports+swimlanes, ogdf-ortho(crossings=" ^
             Int.toString (#crossingCount orthoRes) ^ "), forceAtlas2+stress(S=" ^
             fmt2 (#normalizedStress stressMetrics) ^ "), radial+treemap+circlepack, chord+arc+hive+matrix, 3D-BSP\n");
      print ("  gallery: panels2d=" ^ Int.toString (List.length panels2d) ^
             " panels3d=" ^ Int.toString (List.length panels3d) ^
             " scene=" ^ fmt2 (#widthPt scene) ^ "x" ^ fmt2 (#heightPt scene) ^ "pt\n");
      print ("  exports: svg2Bytes=" ^ Int.toString svgSz ^ "(diags=0)" ^
             " pngBytes=" ^ Int.toString pngSz ^
             " (" ^ Int.toString (Image.width img) ^ "x" ^ Int.toString (Image.height img) ^ ")\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (layout_gallery.svg, layout_gallery.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: layout_gallery [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GraphVizLayoutGalleryExample.main ()
