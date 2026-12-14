(* Directed architecture / state-machine diagram demonstrating:
     - Rounded node boxes styled via CSS classes and custom properties
     - Auto-oriented cubic Bezier edges computed analytically with Geom2d
     - Reusable <symbol> icons instantiated via <use>
     - <feDropShadow> filter via SvgBuild.dropShadowFilter
     - Embedded <style> with @media (prefers-color-scheme: dark) and CSS
       custom properties (--bg, --fg, --accent)
     - Tight automatic viewport fitting via SvgEdit.fitViewBox
     - SVG 2 validation and Svg.pretty round-trip verification. *)
structure SvgDiagramExample =
struct
  type state_node = {
    id : string,
    title : string,
    subtitle : string,
    iconHref : string,
    box : Geom2d.box
  }

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("diagram example failed: " ^ msg)

  fun fmt2 (r : real) : string = SvgNum.formatWith 2 r

  fun formatViewBox (vb : Svg.view_box) : string =
    fmt2 (#minX vb) ^ " " ^ fmt2 (#minY vb) ^ " " ^
    fmt2 (#width vb) ^ " " ^ fmt2 (#height vb)

  val themeCss : string =
    ":root {\n" ^
    "  --bg: #f8fafc;\n" ^
    "  --fg: #0f172a;\n" ^
    "  --accent: #0284c7;\n" ^
    "  --card: #ffffff;\n" ^
    "  --muted: #475569;\n" ^
    "}\n" ^
    "@media (prefers-color-scheme: dark) {\n" ^
    "  :root {\n" ^
    "    --bg: #0f172a;\n" ^
    "    --fg: #f1f5f9;\n" ^
    "    --accent: #38bdf8;\n" ^
    "    --card: #1e293b;\n" ^
    "    --muted: #94a3b8;\n" ^
    "  }\n" ^
    "}\n" ^
    "svg { background: var(--bg); }\n" ^
    ".node-box { fill: var(--card); stroke: var(--accent); stroke-width: 2px; }\n" ^
    ".node-title { fill: var(--fg); font-family: sans-serif; font-size: 13px; font-weight: bold; }\n" ^
    ".node-sub { fill: var(--muted); font-family: sans-serif; font-size: 10px; }\n" ^
    ".node-icon { color: var(--accent); }\n" ^
    ".edge-path { fill: none; stroke: var(--accent); stroke-width: 2px; }\n" ^
    ".edge-label { fill: var(--fg); font-family: sans-serif; font-size: 10px; }"

  (* Reusable 16x16 <symbol> icons inheriting currentColor from .node-icon. *)
  fun iconSymbols () : Svg.node list =
    let
      val vb : Svg.view_box = {minX = 0.0, minY = 0.0, width = 16.0, height = 16.0}
      val boltSym =
        SvgBuild.symbol [SvgBuild.id "icon-bolt"] vb [
          SvgBuild.polygon [SvgBuild.fill SvgStyle.PaintCurrentColor] [
            Geom2d.pt (9.0, 1.0), Geom2d.pt (3.0, 9.0), Geom2d.pt (8.0, 9.0),
            Geom2d.pt (7.0, 15.0), Geom2d.pt (13.0, 7.0), Geom2d.pt (8.0, 7.0)
          ]
        ]
      val gearSym =
        SvgBuild.symbol [SvgBuild.id "icon-gear"] vb [
          SvgBuild.circle
            [SvgBuild.noFill, SvgBuild.stroke SvgStyle.PaintCurrentColor,
             SvgBuild.strokeWidth 2.0]
            {cx = 8.0, cy = 8.0, r = 5.0},
          SvgBuild.circle
            [SvgBuild.fill SvgStyle.PaintCurrentColor]
            {cx = 8.0, cy = 8.0, r = 2.0}
        ]
      val shieldSym =
        SvgBuild.symbol [SvgBuild.id "icon-shield"] vb [
          SvgBuild.path
            [SvgBuild.noFill, SvgBuild.stroke SvgStyle.PaintCurrentColor,
             SvgBuild.strokeWidth 1.8, SvgBuild.linejoin SvgStyle.RoundJoin]
            (SvgPath.ofPolygon [
              Geom2d.pt (8.0, 1.5), Geom2d.pt (13.5, 4.0),
              Geom2d.pt (12.5, 10.5), Geom2d.pt (8.0, 14.5),
              Geom2d.pt (3.5, 10.5), Geom2d.pt (2.5, 4.0)
            ])
        ]
      val checkSym =
        SvgBuild.symbol [SvgBuild.id "icon-check"] vb [
          SvgBuild.polyline
            [SvgBuild.noFill, SvgBuild.stroke SvgStyle.PaintCurrentColor,
             SvgBuild.strokeWidth 2.2, SvgBuild.linecap SvgStyle.RoundCap,
             SvgBuild.linejoin SvgStyle.RoundJoin]
            [Geom2d.pt (2.5, 8.5), Geom2d.pt (6.5, 12.5), Geom2d.pt (13.5, 4.0)]
        ]
    in
      [boltSym, gearSym, shieldSym, checkSym]
    end

  fun renderState (shadowId : string) (st : state_node) : Svg.node =
    let
      val b = #box st
      val sz = Geom2d.boxSize b
      val x = #minX b
      val y = #minY b
    in
      SvgBuild.g [SvgBuild.id (#id st), SvgBuild.role "group", SvgBuild.ariaLabel (#title st)] [
        SvgBuild.roundedRect
          [SvgBuild.cls "node-box", SvgBuild.filter shadowId]
          {x = x, y = y, width = #width sz, height = #height sz, rx = 10.0, ry = 10.0},
        SvgBuild.use
          [SvgBuild.cls "node-icon"]
          {href = #iconHref st, x = x + 12.0, y = y + 14.0},
        SvgBuild.text [SvgBuild.cls "node-title", SvgBuild.anchorStart]
          {x = x + 36.0, y = y + 26.0}
          (#title st),
        SvgBuild.text [SvgBuild.cls "node-sub", SvgBuild.anchorStart]
          {x = x + 12.0, y = y + 48.0}
          (#subtitle st)
      ]
    end

  (* Build an auto-oriented cubic Bezier edge between two node boxes.
     bend = 0.0 connects right-to-left horizontally; bend < 0.0 arches above via
     top ports; bend > 0.0 arches below via bottom ports. *)
  fun renderEdge
        (arrowId : string, edgeId : string, src : state_node, dst : state_node,
         bend : real, label : string)
      : {node : Svg.node, length : real, endDeg : real} =
    let
      val b1 = #box src
      val b2 = #box dst
      val cSrc = Geom2d.boxCenter b1
      val cDst = Geom2d.boxCenter b2
      val (p0, c1, c2, p3, labelDy) =
        if Real.abs bend < 1.0e~6 then
          let
            val startPt = Geom2d.pt (#maxX b1, #y cSrc)
            val endPt = Geom2d.pt (#minX b2 - 3.0, #y cDst)
            val span = Geom2d.subPt (endPt, startPt)
            val handleVec = Geom2d.scaleVec (0.4, Geom2d.vec (#dx span, 0.0))
          in
            (startPt,
             Geom2d.addVec (startPt, handleVec),
             Geom2d.addVec (endPt, Geom2d.scaleVec (~1.0, handleVec)),
             endPt,
             ~8.0)
          end
        else if bend < 0.0 then
          let
            val startPt = Geom2d.pt (#x cSrc, #minY b1)
            val endPt = Geom2d.pt (#x cDst, #minY b2 - 3.0)
            val lift = Geom2d.vec (0.0, bend)
          in
            (startPt,
             Geom2d.addVec (startPt, lift),
             Geom2d.addVec (endPt, lift),
             endPt,
             ~8.0)
          end
        else
          let
            val startPt = Geom2d.pt (#x cSrc, #maxY b1)
            val endPt = Geom2d.pt (#x cDst, #maxY b2 + 3.0)
            val drop = Geom2d.vec (0.0, bend)
          in
            (startPt,
             Geom2d.addVec (startPt, drop),
             Geom2d.addVec (endPt, drop),
             endPt,
             14.0)
          end
      val seg = Geom2d.SegCubic (p0, c1, c2, p3)
      val mid = Geom2d.evalSegment (seg, 0.5)
      val len = Geom2d.segmentLength seg
      val endDeg = Option.getOpt (Geom2d.endAngleRad seg, 0.0) * 180.0 / Math.pi
      val dPath : SvgPath.t = [
        SvgPath.MoveTo {rel = false, pt = p0},
        SvgPath.CubicTo {rel = false, c1 = c1, c2 = c2, pt = p3}
      ]
      val edgeGroup =
        SvgBuild.g [SvgBuild.id edgeId] [
          SvgBuild.path
            [SvgBuild.cls "edge-path", SvgBuild.markerEnd arrowId]
            dPath,
          SvgBuild.text [SvgBuild.cls "edge-label", SvgBuild.anchorMiddle]
            {x = #x mid, y = #y mid + labelDy}
            label
        ]
    in
      {node = edgeGroup, length = len, endDeg = endDeg}
    end

  fun main () =
    let
      val stIngest : state_node = {
        id = "state-ingest", title = "Ingest", subtitle = "svg / svgz bytes",
        iconHref = "#icon-bolt",
        box = Geom2d.boxFromRect {x = 40.0, y = 110.0, width = 128.0, height = 64.0}
      }
      val stParse : state_node = {
        id = "state-parse", title = "Parse", subtitle = "xml + microsyntax",
        iconHref = "#icon-gear",
        box = Geom2d.boxFromRect {x = 224.0, y = 110.0, width = 128.0, height = 64.0}
      }
      val stValidate : state_node = {
        id = "state-validate", title = "Validate", subtitle = "profile + id graph",
        iconHref = "#icon-shield",
        box = Geom2d.boxFromRect {x = 408.0, y = 110.0, width = 128.0, height = 64.0}
      }
      val stPublish : state_node = {
        id = "state-publish", title = "Publish", subtitle = "compact / pretty",
        iconHref = "#icon-check",
        box = Geom2d.boxFromRect {x = 592.0, y = 110.0, width = 128.0, height = 64.0}
      }

      val shadowId = "node-shadow"
      val arrowId = "edge-arrow"
      val shadowColor = Color.fromRgba8 (15, 23, 42, 0.24)
      val defsNode =
        SvgBuild.defs (
          SvgBuild.dropShadowFilter
            {id = shadowId, dx = 0.0, dy = 3.0, stdDeviation = 3.5, color = shadowColor}
          :: SvgBuild.arrowMarker
            {id = arrowId, size = 7.0, paint = SvgStyle.ContextStroke, bidirectional = false}
          :: iconSymbols ()
        )

      val e1 = renderEdge (arrowId, "edge-ingest-parse", stIngest, stParse, 0.0, "decode")
      val e2 = renderEdge (arrowId, "edge-parse-validate", stParse, stValidate, 0.0, "ast")
      val e3 = renderEdge (arrowId, "edge-validate-publish", stValidate, stPublish, 0.0, "valid")
      val e4 = renderEdge (arrowId, "edge-retry", stValidate, stParse, 56.0, "repair")
      val e5 = renderEdge (arrowId, "edge-cached", stIngest, stValidate, ~58.0, "cached")
      val edges = [e1, e2, e3, e4, e5]

      val states = [stIngest, stParse, stValidate, stPublish]

      (* Start with an oversized placeholder canvas, then shrink tightly via fitViewBox. *)
      val rawDoc =
        SvgBuild.doc {width = 1000.0, height = 500.0} [
          SvgBuild.title "SVG Pipeline State Machine",
          SvgBuild.desc "Directed state diagram with cubic Bezier transitions, reusable symbol icons, drop shadow, and dark mode.",
          SvgBuild.styleSheet themeCss,
          defsNode,
          SvgBuild.g [SvgBuild.id "edges"] (List.map #node edges),
          SvgBuild.g [SvgBuild.id "states"] (List.map (renderState shadowId) states)
        ]

      val fitCfg : SvgEdit.bounds_config = {
        includeStroke = true,
        dpi = 96.0,
        maxUseExpansion = 10000,
        maxRefDepth = 64,
        textMeasurer = SOME SvgEdit.heuristicTextMeasurer
      }
      val fitted = SvgEdit.fitViewBox {padding = 24.0, config = fitCfg} rawDoc

      val valid = SvgValidate.isValid Svg.Svg2 fitted
      val diags = SvgValidate.validate Svg.Svg2 fitted
      val () = need (valid andalso List.null diags, "SVG 2 validation failed")

      val fittedVb =
        case #viewBox (#root fitted) of
          SOME vb => vb
        | NONE => raise Fail "fitViewBox produced NONE viewBox"

      val prettySvg = Svg.pretty 72 fitted
      val reparsed = Svg.parse prettySvg
      val () = need (SvgValidate.isValid Svg.Svg2 reparsed, "reparsed pretty diagram invalid")
      val reparsedVb =
        case #viewBox (#root reparsed) of
          SOME vb => vb
        | NONE => raise Fail "reparsed diagram missing viewBox"
      val () =
        need (Real.abs (#width fittedVb - #width reparsedVb) < 1.0e~4
              andalso Real.abs (#height fittedVb - #height reparsedVb) < 1.0e~4,
              "viewBox changed across pretty round-trip")
    in
      print "SVG Architecture Diagram Example\n";
      print ("  states: " ^ Int.toString (List.length states) ^
             ", cubic-edges: " ^ Int.toString (List.length edges) ^ "\n");
      print ("  retry-edge: len=" ^ fmt2 (#length e4) ^
             " end-angle=" ^ fmt2 (#endDeg e4) ^ "deg\n");
      print ("  cached-edge: len=" ^ fmt2 (#length e5) ^
             " end-angle=" ^ fmt2 (#endDeg e5) ^ "deg\n");
      print ("  fitted-viewBox: " ^ formatViewBox fittedVb ^ "\n");
      print ("  svg2-valid: " ^ Bool.toString valid ^
             " (diagnostics=" ^ Int.toString (List.length diags) ^ ")\n");
      print ("  pretty-bytes: " ^ Int.toString (String.size prettySvg) ^ "\n");
      print (prettySvg ^ "\n")
    end
end

val () = SvgDiagramExample.main ()
