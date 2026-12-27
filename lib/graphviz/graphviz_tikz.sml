(* Standalone and embeddable TikZ/PGF `.tex` export for compiled GraphViz
   diagrams and explicit GraphGeom.layout scenes.

   Implements: GRAPH_VIZ_TIKZ *)
structure GraphVizTikz :> GRAPH_VIZ_TIKZ =
struct
  structure G = Geom2d

  type tikz_options = {
    standalone : bool,
    documentClass : string,
    scale : real,
    unit : string,
    emitPreambleLibraries : bool,
    nodeFillDefault : Color.t option,
    nodeStrokeDefault : Color.t option,
    edgeStrokeDefault : Color.t option,
    useCalcCoords : bool,
    flipY : bool,
    showPorts : bool,
    showClusters : bool,
    title : string option
  }

  val defaultTikzOptions : tikz_options = {
    standalone = false,
    documentClass = "article",
    scale = 1.0,
    unit = "pt",
    emitPreambleLibraries = true,
    nodeFillDefault = NONE,
    nodeStrokeDefault = NONE,
    edgeStrokeDefault = NONE,
    useCalcCoords = false,
    flipY = true,
    showPorts = true,
    showClusters = true,
    title = NONE
  }

  val standaloneTikzOptions : tikz_options = {
    standalone = true,
    documentClass = "article",
    scale = 1.0,
    unit = "pt",
    emitPreambleLibraries = true,
    nodeFillDefault = NONE,
    nodeStrokeDefault = NONE,
    edgeStrokeDefault = NONE,
    useCalcCoords = false,
    flipY = true,
    showPorts = true,
    showClusters = true,
    title = NONE
  }

  fun formatRealFixed (dp : int, x : real) : string =
    let
      val x0 = if Real.isFinite x then x else 0.0
      val xClean = if Real.abs x0 < 1.0e~6 then 0.0 else x0
      val s = String.translate (fn #"~" => "-" | c => String.str c)
                (Real.fmt (StringCvt.FIX (SOME dp)) xClean)
    in
      if s = "-0.00" orelse s = "-0.0" orelse s = "-0" then
        String.extract (s, 1, NONE)
      else s
    end

  fun escapeLatexText (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 16)
      fun pushPlainChar c =
        case c of
          #"\\" => CharBuf.pushString (buf, "\\textbackslash{}")
        | #"{" => CharBuf.pushString (buf, "\\{")
        | #"}" => CharBuf.pushString (buf, "\\}")
        | #"$" => CharBuf.pushString (buf, "\\$")
        | #"&" => CharBuf.pushString (buf, "\\&")
        | #"%" => CharBuf.pushString (buf, "\\%")
        | #"#" => CharBuf.pushString (buf, "\\#")
        | #"_" => CharBuf.pushString (buf, "\\_")
        | #"^" => CharBuf.pushString (buf, "\\textasciicircum{}")
        | #"~" => CharBuf.pushString (buf, "\\textasciitilde{}")
        | #"\n" => CharBuf.pushString (buf, "\\\\")
        | _ => CharBuf.pushChar (buf, c)

      (* Find matching unescaped $ ... $ math span *)
      fun findClosingDollar i =
        if i >= n then NONE
        else if String.sub (s, i) = #"\\" then findClosingDollar (i + 2)
        else if String.sub (s, i) = #"$" then SOME i
        else findClosingDollar (i + 1)

      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" andalso i + 1 < n andalso String.sub (s, i + 1) = #"$" then
              (CharBuf.pushString (buf, "\\$"); loop (i + 2))
            else if c = #"$" then
              (case findClosingDollar (i + 1) of
                 SOME j =>
                   (CharBuf.pushString (buf, String.substring (s, i, j - i + 1));
                    loop (j + 1))
               | NONE =>
                   (CharBuf.pushString (buf, "\\$"); loop (i + 1)))
            else
              (pushPlainChar c; loop (i + 1))
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun tikzShapeStyle (shp : GraphShape.t) : string * bool =
    case shp of
      GraphShape.Box => ("rectangle", false)
    | GraphShape.RoundedBox => ("rectangle, rounded corners=4pt", false)
    | GraphShape.Stadium => ("rectangle, rounded corners=10pt", false)
    | GraphShape.Pill => ("rectangle, rounded corners=10pt", false)
    | GraphShape.Circle => ("circle", false)
    | GraphShape.DoubleCircle => ("circle, double", false)
    | GraphShape.Ellipse => ("ellipse", false)
    | GraphShape.Diamond => ("diamond, aspect=1.6", false)
    | GraphShape.MDiamond => ("diamond, double, aspect=1.6", false)
    | GraphShape.MSquare => ("rectangle, double", false)
    | GraphShape.MCircle => ("circle, double", false)
    | GraphShape.Triangle => ("isosceles triangle, shape border rotate=90", false)
    | GraphShape.InvTriangle => ("isosceles triangle, shape border rotate=270", false)
    | GraphShape.Pentagon => ("regular polygon, regular polygon sides=5", false)
    | GraphShape.Hexagon => ("regular polygon, regular polygon sides=6", false)
    | GraphShape.Septagon => ("regular polygon, regular polygon sides=7", false)
    | GraphShape.Octagon => ("regular polygon, regular polygon sides=8", false)
    | GraphShape.DoubleOctagon => ("regular polygon, regular polygon sides=8, double", false)
    | GraphShape.TripleOctagon => ("regular polygon, regular polygon sides=8, double", false)
    | GraphShape.Trapezium => ("trapezium", false)
    | GraphShape.Star => ("star, star points=5", false)
    | GraphShape.Cylinder => ("cylinder, shape border rotate=90, aspect=0.35", false)
    | GraphShape.FlowchartDecision => ("diamond, aspect=1.6", false)
    | GraphShape.FlowchartProcess => ("rectangle", false)
    | GraphShape.FlowchartIo => ("trapezium, trapezium left angle=70, trapezium right angle=110", false)
    | GraphShape.FlowchartDb => ("cylinder, shape border rotate=90, aspect=0.35", false)
    | GraphShape.Plain => ("rectangle, draw=none, fill=none", false)
    | GraphShape.Plaintext => ("rectangle, draw=none, fill=none", false)
    | GraphShape.Point => ("circle, inner sep=1.5pt", false)
    | GraphShape.CustomContours _ => ("rectangle", true)
    | GraphShape.CustomDraw _ => ("rectangle", true)
    | _ => ("rectangle, rounded corners=3pt", false)

  datatype doc_line =
      Line of string
    | Nest of int * doc_line list

  fun renderDocLines (docs : doc_line list) : string =
    let
      val buf = CharBuf.new 1024
      fun pushSpaces 0 = ()
        | pushSpaces k = (CharBuf.pushChar (buf, #" "); pushSpaces (k - 1))
      fun walk (indent, []) = ()
        | walk (indent, Line s :: rest) =
            (pushSpaces indent;
             CharBuf.pushString (buf, s);
             CharBuf.pushChar (buf, #"\n");
             walk (indent, rest))
        | walk (indent, Nest (delta, inner) :: rest) =
            (walk (indent + delta, inner);
             walk (indent, rest))
    in
      walk (0, docs);
      CharBuf.toString buf
    end

  fun toTikzInternal (opts : tikz_options, isDirectedFn : Graph.edge_id -> bool,
                      lay : GraphGeom.layout, nodeLabelFn : Graph.node_id -> string option,
                      edgeLabelFn : Graph.edge_id -> string option,
                      nodeFillFn : Graph.node_id -> Color.t,
                      nodeStrokeFn : Graph.node_id -> Color.t,
                      edgeStrokeFn : Graph.edge_id -> Color.t,
                      edgeWidthFn : Graph.edge_id -> real) : string =
    let
      val () =
        if Real.isFinite (#scale opts) andalso #scale opts > 0.0 then ()
        else raise GraphError.GraphError {
          code = GraphError.InvalidArgument,
          message = "GraphVizTikz.toTikz: scale must be positive and finite"
        }
      val unitStr = #unit opts
      val maxY =
        case #bounds lay of
          G.Box b => #maxY b
        | G.EmptyBox => #heightPt lay

      fun tx (x : real) = formatRealFixed (2, x)
      fun ty (y : real) =
        let val y' = if #flipY opts then maxY - y else y
        in formatRealFixed (2, y') end
      fun ptStr (p : G.point) = "(" ^ tx (#x p) ^ ", " ^ ty (#y p) ^ ")"
      fun dimStr (v : real) = formatRealFixed (2, Real.max (1.0, v)) ^ unitStr

      (* Deduplicated RGB color definitions *)
      val colorTable : string StringTable.table = StringTable.new 16
      val colorDefsRev = ref ([] : (string * int * int * int) list)
      fun internColor (c : Color.t) : string =
        let
          val s8 = Color.toSrgb8 c
          val r = Word8.toInt (#r s8)
          val g = Word8.toInt (#g s8)
          val b = Word8.toInt (#b s8)
          val key = Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b
        in
          case StringTable.find (colorTable, key) of
            SOME nm => nm
          | NONE =>
              let val nm = "gvcol" ^ Int.toString (List.length (!colorDefsRev))
              in
                StringTable.insert (colorTable, key, nm);
                colorDefsRev := (nm, r, g, b) :: !colorDefsRev;
                nm
              end
        end

      (* Pre-register default colors *)
      val clusFillC = Color.fromRgb8 (247, 249, 252)
      val clusStrokeC = Color.fromRgb8 (165, 178, 198)
      val clusFillNm = internColor clusFillC
      val clusStrokeNm = internColor clusStrokeC
      val portFillNm = internColor (Color.fromRgb8 (48, 76, 120))

      (* Clusters *)
      val clusterDocs =
        if not (#showClusters opts) orelse Vector.length (#clusters lay) = 0 then []
        else
          let
            val items = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
              let
                val bx = #box cg
                val pLL = G.pt (#minX bx, #maxY bx)
                val pUR = G.pt (#maxX bx, #minY bx)
                val lblOpt = Vector.find (fn (lg : GraphGeom.label_geom) =>
                  #owner lg = GraphGeom.LabelCluster (#cluster cg)) (#labels lay)
                val drawDoc = Line (
                  "\\draw[fill=" ^ clusFillNm ^ ", draw=" ^ clusStrokeNm
                  ^ ", rounded corners=5pt, dashed, line width=0.8pt] "
                  ^ ptStr pLL ^ " rectangle " ^ ptStr pUR ^ ";")
                val lblDocs =
                  case lblOpt of
                    NONE => []
                  | SOME lg =>
                      [Line ("\\node[anchor=north west, font=\\footnotesize\\bfseries, text=black] at ("
                             ^ tx (#minX bx + 4.0) ^ ", " ^ ty (#minY bx + 2.0) ^ ") {"
                             ^ escapeLatexText (#text lg) ^ "};")]
              in
                drawDoc :: (lblDocs @ acc)
              end) [] (#clusters lay)
          in
            [Line "\\begin{scope}[on background layer]",
             Nest (2, items),
             Line "\\end{scope}"]
          end

      (* Edges *)
      fun segToTikzPath (s : G.segment) : string =
        case s of
          G.SegLine (_, b) => " -- " ^ ptStr b
        | G.SegQuad (a, c, b) =>
            let val (_, c1, c2, d) = G.quadToCubic (a, c, b)
            in " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d end
        | G.SegCubic (_, c1, c2, d) =>
            " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d
        | G.SegArc a =>
            let val cs = G.arcToCubics a
            in
              String.concat (List.map (fn (_, c1, c2, d) =>
                " .. controls " ^ ptStr c1 ^ " and " ^ ptStr c2 ^ " .. " ^ ptStr d) cs)
            end

      val edgeDocs = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        case #segments eg of
          [] => acc
        | s0 :: _ =>
            let
              val eid = #edge eg
              val ecNm = internColor (edgeStrokeFn eid)
              val ew = formatRealFixed (2, Real.max (0.3, edgeWidthFn eid))
              val arrowOpt = if isDirectedFn eid then "-{Stealth[length=5pt,width=3.8pt]}, " else ""
              val startStr = ptStr (G.segmentStart s0)
              val segStr = String.concat (List.map segToTikzPath (#segments eg))
              val drawLine = Line (
                "\\draw[" ^ arrowOpt ^ "draw=" ^ ecNm ^ ", line width=" ^ ew ^ "pt] "
                ^ startStr ^ segStr ^ ";")
              val juncs = List.map (fn jp =>
                Line ("\\fill[" ^ ecNm ^ "] " ^ ptStr jp ^ " circle (2pt);")) (#junctionPoints eg)
            in
              drawLine :: (juncs @ acc)
            end) [] (#edges lay)

      (* Nodes *)
      fun contourToTikzDraw (contours : G.segment list list, fillNm : string, strokeNm : string) : string list =
        List.mapPartial (fn segs =>
          case segs of
            [] => NONE
          | s0 :: _ =>
              SOME ("\\draw[fill=" ^ fillNm ^ ", draw=" ^ strokeNm ^ ", line width=0.9pt] "
                    ^ ptStr (G.segmentStart s0) ^ String.concat (List.map segToTikzPath segs) ^ " -- cycle;")) contours

      val nodeDocs = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        let
          val u = #node ng
          val sz = G.boxSize (#box ng)
          val fillC = nodeFillFn u
          val strokeC = nodeStrokeFn u
          val fillNm = internColor fillC
          val strokeNm = internColor strokeC
          val (shpOptStr, isCustom) = tikzShapeStyle (#shape ng)
          val lblStr = Option.getOpt (nodeLabelFn u, "")
          val hasNewline = CharVector.exists (fn c => c = #"\n") lblStr
          val alignOpt = if hasNewline then ", align=center" else ""
          val escapedLbl = escapeLatexText lblStr
          val customDraws =
            if isCustom then
              List.map Line (contourToTikzDraw (GraphShape.outerContours (#shape ng, #box ng), fillNm, strokeNm))
            else []
          val drawAndFill =
            if isCustom then "draw=none, fill=none"
            else
              case #shape ng of
                GraphShape.Plain => "draw=none, fill=none"
              | GraphShape.Plaintext => "draw=none, fill=none"
              | GraphShape.Point => "draw=" ^ strokeNm ^ ", fill=" ^ strokeNm
              | _ => "draw=" ^ strokeNm ^ ", fill=" ^ fillNm
          val nodeLine = Line (
            "\\node[" ^ shpOptStr ^ ", " ^ drawAndFill ^ ", line width=0.9pt, "
            ^ "minimum width=" ^ dimStr (#width sz) ^ ", minimum height=" ^ dimStr (#height sz)
            ^ ", inner sep=2pt" ^ alignOpt ^ "] (n" ^ Int.toString u ^ ") at "
            ^ ptStr (#center ng) ^ " {" ^ escapedLbl ^ "};")
        in
          customDraws @ (nodeLine :: acc)
        end) [] (#nodes lay)

      (* Ports *)
      val portDocs =
        if not (#showPorts opts) then []
        else
          Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
            Line ("\\filldraw[fill=" ^ portFillNm ^ ", draw=white, line width=0.5pt] "
                  ^ ptStr (#pos pg) ^ " circle (2pt);") :: acc) [] (#ports lay)

      (* Edge and port labels *)
      val labelDocs = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
        if #text lg = "" then acc
        else
          case #owner lg of
            GraphGeom.LabelNode _ => acc (* Already rendered inside \node *)
          | GraphGeom.LabelCluster _ => acc (* Rendered in cluster scope *)
          | GraphGeom.LabelEdge eid =>
              let
                val txt = case edgeLabelFn eid of SOME s => s | NONE => #text lg
                val hasNl = CharVector.exists (fn c => c = #"\n") txt
                val alignOpt = if hasNl then ", align=center" else ""
              in
                Line ("\\node[fill=white, fill opacity=0.88, text opacity=1, inner sep=1.5pt, font=\\scriptsize"
                      ^ alignOpt ^ "] at " ^ ptStr (#anchor lg) ^ " {" ^ escapeLatexText txt ^ "};") :: acc
              end
          | GraphGeom.LabelPort _ =>
              Line ("\\node[fill=white, fill opacity=0.85, text opacity=1, inner sep=1pt, font=\\tiny] at "
                    ^ ptStr (#anchor lg) ^ " {" ^ escapeLatexText (#text lg) ^ "};") :: acc) [] (#labels lay)

      (* Title *)
      val titleDocs =
        case #title opts of
          NONE => []
        | SOME t =>
            let
              val cx =
                case #bounds lay of
                  G.Box b => 0.5 * (#minX b + #maxX b)
                | G.EmptyBox => 0.5 * #widthPt lay
              val topY =
                case #bounds lay of
                  G.Box b => #minY b - 14.0
                | G.EmptyBox => ~14.0
            in
              [Line ("\\node[font=\\bfseries] at (" ^ tx cx ^ ", " ^ ty topY ^ ") {" ^ escapeLatexText t ^ "};")]
            end

      val colorDefDocs = List.map (fn (nm, r, g, b) =>
        Line ("\\definecolor{" ^ nm ^ "}{RGB}{" ^ Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b ^ "}"))
        (List.rev (!colorDefsRev))

      val picOpts =
        let
          val xPart = "x=1" ^ unitStr ^ ", y=1" ^ unitStr
          val scPart =
            if Real.abs (#scale opts - 1.0) <= 1.0e~9 then ""
            else ", scale=" ^ formatRealFixed (3, #scale opts)
        in
          "[" ^ xPart ^ scPart ^ "]"
        end

      val _ = #useCalcCoords opts

      val picBody =
        colorDefDocs @ clusterDocs @ edgeDocs @ nodeDocs @ portDocs @ labelDocs @ titleDocs
      val tikzPic =
        [Line ("\\begin{tikzpicture}" ^ picOpts),
         Nest (2, picBody),
         Line "\\end{tikzpicture}"]

      val fullDoc =
        if not (#standalone opts) then tikzPic
        else
          let
            val docCls =
              if #documentClass opts = "standalone" then
                "\\documentclass[tikz,border=8pt]{standalone}"
              else "\\documentclass{" ^ #documentClass opts ^ "}"
            val preamble =
              [Line docCls,
               Line "\\usepackage{xcolor}",
               Line "\\usepackage{tikz}",
               Line "\\usepackage{amsmath,amssymb}"]
              @ (if #emitPreambleLibraries opts then
                   [Line "\\usetikzlibrary{arrows.meta,shapes.geometric,shapes.symbols,backgrounds,fit,positioning,calc}"]
                 else [])
              @ (if #documentClass opts = "standalone" then []
                 else [Line "\\pagestyle{empty}"])
          in
            preamble @ [Line "\\begin{document}"] @ tikzPic @ [Line "\\end{document}"]
          end
    in
      renderDocLines fullDoc
    end

  fun toTikz (opts : tikz_options) (cg : GraphViz.compiled_graph) : string =
    let
      val lay = #layout cg
      val nodeLblMap = Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
        case #owner lg of
          GraphGeom.LabelNode u => IntMap.insert (m, u, #text lg)
        | _ => m) IntMap.empty (#labels lay)
      val edgeLblMap = Vector.foldl (fn (lg : GraphGeom.label_geom, m) =>
        case #owner lg of
          GraphGeom.LabelEdge e => IntMap.insert (m, e, #text lg)
        | _ => m) IntMap.empty (#labels lay)
      val defFill = Option.getOpt (#nodeFillDefault opts, #nodeFill GraphTheme.tikz)
      val defStroke = Option.getOpt (#nodeStrokeDefault opts, #nodeStroke GraphTheme.tikz)
      val defEdge = Option.getOpt (#edgeStrokeDefault opts, #edgeStroke GraphTheme.tikz)
    in
      toTikzInternal (
        opts,
        fn _ => true,
        lay,
        fn u => IntMap.find (nodeLblMap, u),
        fn e => IntMap.find (edgeLblMap, e),
        fn _ => defFill,
        fn _ => defStroke,
        fn _ => defEdge,
        fn _ => 0.9
      )
    end

  fun toTikzFromLayout (opts : tikz_options) {graph, layout, nodeLabel, edgeLabel} : string =
    let
      val defFill = Option.getOpt (#nodeFillDefault opts, #nodeFill GraphTheme.tikz)
      val defStroke = Option.getOpt (#nodeStrokeDefault opts, #nodeStroke GraphTheme.tikz)
      val defEdge = Option.getOpt (#edgeStrokeDefault opts, #edgeStroke GraphTheme.tikz)
      fun isDir eid =
        case Graph.findEdge (graph, eid) of
          SOME info => #directed info
        | NONE => Graph.direction graph <> Graph.Undirected
      fun nLbl u =
        case Graph.findNode (graph, u) of
          SOME nd => nodeLabel (u, nd)
        | NONE => NONE
      fun eLbl eid =
        case Graph.findEdge (graph, eid) of
          SOME info => edgeLabel (eid, #data info)
        | NONE => NONE
    in
      toTikzInternal (
        opts,
        isDir,
        layout,
        nLbl,
        eLbl,
        fn _ => defFill,
        fn _ => defStroke,
        fn _ => defEdge,
        fn _ => 0.9
      )
    end
end
