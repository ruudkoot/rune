(* Bidirectional visual-geometry codecs between `lib/graphio` formats and
   `lib/graphviz`, plus TikZ/PGF `.tex` export and GEXF dynamic animation.

   Implements: GRAPH_IO_VIZ *)
structure GraphIoViz :> GRAPH_IO_VIZ =
struct
  structure G = Geom2d

  type node_style = {
    fill : Color.t option,
    stroke : Color.t option,
    strokeWidthPt : real option,
    shape : GraphShape.t option,
    label : string option
  }

  type edge_style = {
    stroke : Color.t option,
    widthPt : real option,
    label : string option,
    curved : bool
  }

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

  val defaultNodeStyle : node_style = {
    fill = NONE,
    stroke = NONE,
    strokeWidthPt = NONE,
    shape = NONE,
    label = NONE
  }

  val defaultEdgeStyle : edge_style = {
    stroke = NONE,
    widthPt = NONE,
    label = NONE,
    curved = false
  }

  (* ---- Numeric, String, and Color Helpers ---- *)

  fun trimAscii (s : string) : string =
    let
      val n = size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun lowerAscii (s : string) : string = String.map Char.toLower s

  fun parseRealStr (s0 : string) : real option =
    let
      val s = trimAscii s0
    in
      if s = "" then NONE
      else
        let
          val stripped =
            if String.sub (s, 0) = #"+" then String.extract (s, 1, NONE) else s
          val sml = String.translate (fn #"-" => "~" | c => String.str c) stripped
        in
          case Real.fromString sml of
            SOME x => if Real.isFinite x then SOME x else NONE
          | NONE => NONE
        end
    end

  fun parseIntStr (s0 : string) : int option =
    let
      val s = trimAscii s0
    in
      if s = "" then NONE
      else
        let
          val stripped =
            if String.sub (s, 0) = #"+" then String.extract (s, 1, NONE) else s
          val sml = String.translate (fn #"-" => "~" | c => String.str c) stripped
        in
          Int.fromString sml
        end
    end

  fun formatReal (x : real) : string =
    let
      val x0 = if Real.isFinite x then x else 0.0
      val xClean = if Real.abs x0 < 1.0e~9 then 0.0 else x0
      val raw = Real.toString xClean
      val ascii = String.translate (fn #"~" => "-" | c => String.str c) raw
    in
      if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") ascii then ascii
      else ascii ^ ".0"
    end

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

  fun parseColorOpt (s0 : string) : Color.t option =
    let val s = trimAscii s0
    in
      if s = "" then NONE
      else Color.parse s
    end

  fun shapeFromFormatName (s0 : string) : GraphShape.t option =
    let val s = lowerAscii (trimAscii s0)
    in
      if s = "" then NONE
      else if s = "rectangle" orelse s = "rect" orelse s = "box" orelse s = "square" then SOME GraphShape.Box
      else if s = "roundrectangle" orelse s = "roundedbox" orelse s = "round_rect" then SOME GraphShape.RoundedBox
      else if s = "ellipse" orelse s = "oval" then SOME GraphShape.Ellipse
      else if s = "circle" orelse s = "disc" then SOME GraphShape.Circle
      else if s = "diamond" then SOME GraphShape.Diamond
      else if s = "triangle" then SOME GraphShape.Triangle
      else if s = "hexagon" then SOME GraphShape.Hexagon
      else if s = "octagon" then SOME GraphShape.Octagon
      else if s = "trapezoid" orelse s = "trapezium" orelse s = "trapezoid2" then SOME GraphShape.Trapezium
      else if s = "parallelogram" then SOME GraphShape.Parallelogram
      else if s = "star" orelse s = "star5" orelse s = "star6" then SOME GraphShape.Star
      else if s = "fatarrow" then SOME GraphShape.RArrow
      else GraphShape.fromName s0
    end

  fun shapeToYfilesName (shp : GraphShape.t) : string =
    case shp of
      GraphShape.Box => "rectangle"
    | GraphShape.RoundedBox => "roundrectangle"
    | GraphShape.Stadium => "roundrectangle"
    | GraphShape.Pill => "roundrectangle"
    | GraphShape.Ellipse => "ellipse"
    | GraphShape.Circle => "ellipse"
    | GraphShape.DoubleCircle => "ellipse"
    | GraphShape.Diamond => "diamond"
    | GraphShape.Triangle => "triangle"
    | GraphShape.Hexagon => "hexagon"
    | GraphShape.Octagon => "octagon"
    | GraphShape.Trapezium => "trapezoid"
    | GraphShape.Parallelogram => "parallelogram"
    | GraphShape.Star => "star5"
    | _ => "rectangle"

  fun shapeToGexfName (shp : GraphShape.t) : string =
    case shp of
      GraphShape.Circle => "disc"
    | GraphShape.Ellipse => "disc"
    | GraphShape.DoubleCircle => "disc"
    | GraphShape.Triangle => "triangle"
    | GraphShape.Diamond => "diamond"
    | _ => "square"

  fun shapeToGmlName (shp : GraphShape.t) : string =
    case shp of
      GraphShape.RoundedBox => "roundrectangle"
    | GraphShape.Stadium => "roundrectangle"
    | GraphShape.Pill => "roundrectangle"
    | GraphShape.Ellipse => "oval"
    | GraphShape.Circle => "oval"
    | GraphShape.Diamond => "diamond"
    | GraphShape.Hexagon => "hexagon"
    | GraphShape.Octagon => "octagon"
    | GraphShape.Triangle => "triangle"
    | GraphShape.Trapezium => "trapezium"
    | GraphShape.Parallelogram => "parallelogram"
    | _ => "rectangle"

  fun boxCenterSize (b : G.box) : G.point * G.size =
    (G.boxCenter b, G.boxSize b)

  fun makeNodeBox (cx : real, cy : real, w : real, h : real, shp : GraphShape.t) : GraphGeom.node_geom =
    let
      val wPos = if Real.isFinite w andalso w > 0.0 then w else 30.0
      val hPos = if Real.isFinite h andalso h > 0.0 then h else 24.0
    in
      {
        node = 0,
        box = {
          minX = cx - 0.5 * wPos,
          minY = cy - 0.5 * hPos,
          maxX = cx + 0.5 * wPos,
          maxY = cy + 0.5 * hPos
        },
        center = G.pt (cx, cy),
        shape = shp
      }
    end

  fun defaultFallbackNode (u : int) : GraphGeom.node_geom =
    let
      val col = u mod 8
      val row = u div 8
      val cx = 40.0 + Real.fromInt col * 90.0
      val cy = 40.0 + Real.fromInt row * 70.0
    in
      {
        node = u,
        box = {minX = cx - 20.0, minY = cy - 12.0, maxX = cx + 20.0, maxY = cy + 12.0},
        center = G.pt (cx, cy),
        shape = GraphShape.RoundedBox
      }
    end

  fun segsToWaypoints (segs : G.segment list) : G.point list =
    case segs of
      [] => []
    | s0 :: _ =>
        let
          fun collect ([], acc) = List.rev acc
            | collect (seg :: rest, acc) =
                case seg of
                  G.SegLine (_, b) => collect (rest, b :: acc)
                | G.SegQuad (_, c, b) => collect (rest, b :: c :: acc)
                | G.SegCubic (_, c1, c2, b) => collect (rest, b :: c2 :: c1 :: acc)
                | G.SegArc a => collect (rest, #to a :: acc)
        in
          collect (segs, [G.segmentStart s0])
        end

  fun polyLineToSegments (pts : G.point list) : G.segment list =
    case pts of
      [] => []
    | [_] => []
    | p0 :: rest =>
        let
          fun go (_, [], acc) = List.rev acc
            | go (prev, p :: ps, acc) = go (p, ps, G.SegLine (prev, p) :: acc)
        in
          go (p0, rest, [])
        end

  (* ========================================================================
     1. yFiles GraphML (y:ShapeNode, y:GroupNode, y:PolyLineEdge, y:BezierEdge)
     ======================================================================== *)

  val yfilesNs = "http://www.yworks.com/xml/graphml"

  fun isYfilesElem (localName : string) (n : GraphMl.ext_node) : bool =
    case n of
      GraphMl.ExtElem el =>
        #localName el = localName
        andalso (case (#prefix el, #uri el) of
                   (SOME "y", _) => true
                 | (_, SOME u) => u = yfilesNs
                 | (NONE, NONE) => true
                 | _ => false)
    | GraphMl.ExtText _ => false

  fun yAttr (attrs : GraphMl.ext_attr list, name : string) : string option =
    case List.find (fn (a : GraphMl.ext_attr) => #localName a = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun extNodeText (nodes : GraphMl.ext_node list) : string =
    let
      val buf = CharBuf.new 32
      fun walk [] = ()
        | walk (GraphMl.ExtText s :: rest) = (CharBuf.pushString (buf, s); walk rest)
        | walk (GraphMl.ExtElem el :: rest) = (walk (#children el); walk rest)
    in
      walk nodes;
      trimAscii (CharBuf.toString buf)
    end

  fun findYChild (children : GraphMl.ext_node list, name : string) =
    case List.find (isYfilesElem name) children of
      SOME (GraphMl.ExtElem el) => SOME el
    | _ => NONE

  fun findYChildren (children : GraphMl.ext_node list, name : string) =
    List.mapPartial (fn n =>
      if isYfilesElem name n then
        case n of GraphMl.ExtElem el => SOME el | _ => NONE
      else NONE) children

  fun findNodeGraphicsXml (nodeKeys : string list, entries : GraphMl.data_entry list) : GraphMl.ext_node list option =
    let
      fun hasYNode (GraphMl.DataXml xs) =
            List.exists (fn n =>
              isYfilesElem "ShapeNode" n orelse isYfilesElem "GroupNode" n
              orelse isYfilesElem "GenericNode" n orelse isYfilesElem "ProxyAutoBoundsNode" n) xs
        | hasYNode _ = false
    in
      case List.find (fn (e : GraphMl.data_entry) =>
             List.exists (fn k => k = #key e) nodeKeys andalso hasYNode (#value e)) entries of
        SOME {value = GraphMl.DataXml xs, ...} => SOME xs
      | _ =>
          (case List.find (fn (e : GraphMl.data_entry) => hasYNode (#value e)) entries of
             SOME {value = GraphMl.DataXml xs, ...} => SOME xs
           | _ => NONE)
    end

  fun findEdgeGraphicsXml (edgeKeys : string list, entries : GraphMl.data_entry list) : GraphMl.ext_node list option =
    let
      fun hasYEdge (GraphMl.DataXml xs) =
            List.exists (fn n =>
              isYfilesElem "PolyLineEdge" n orelse isYfilesElem "BezierEdge" n
              orelse isYfilesElem "SplineEdge" n orelse isYfilesElem "GenericEdge" n) xs
        | hasYEdge _ = false
    in
      case List.find (fn (e : GraphMl.data_entry) =>
             List.exists (fn k => k = #key e) edgeKeys andalso hasYEdge (#value e)) entries of
        SOME {value = GraphMl.DataXml xs, ...} => SOME xs
      | _ =>
          (case List.find (fn (e : GraphMl.data_entry) => hasYEdge (#value e)) entries of
             SOME {value = GraphMl.DataXml xs, ...} => SOME xs
           | _ => NONE)
    end

  fun unwrapYNodeElem (xs : GraphMl.ext_node list) : (bool * {
        attrs : GraphMl.ext_attr list,
        children : GraphMl.ext_node list,
        localName : string,
        prefix : string option,
        uri : string option
      }) option =
    case List.find (fn n =>
           isYfilesElem "ShapeNode" n orelse isYfilesElem "GroupNode" n
           orelse isYfilesElem "GenericNode" n orelse isYfilesElem "ProxyAutoBoundsNode" n) xs of
      SOME (GraphMl.ExtElem el) =>
        if #localName el = "ProxyAutoBoundsNode" then
          case findYChild (#children el, "Realizers") of
            SOME realEl =>
              let
                val activeIdx =
                  case yAttr (#attrs realEl, "active") of
                    SOME s => Option.getOpt (parseIntStr s, 0)
                  | NONE => 0
                val groupElems = List.mapPartial (fn GraphMl.ExtElem c => SOME c | _ => NONE) (#children realEl)
                val chosen =
                  if activeIdx >= 0 andalso activeIdx < List.length groupElems then
                    SOME (List.nth (groupElems, activeIdx))
                  else
                    case groupElems of c :: _ => SOME c | [] => NONE
              in
                Option.map (fn c => (#localName c = "GroupNode", c)) chosen
              end
          | NONE => NONE
        else SOME (#localName el = "GroupNode", el)
    | _ => NONE

  fun parseYNodeGraphics (u : Graph.node_id, xs : GraphMl.ext_node list) : {
        geom : GraphGeom.node_geom option,
        style : node_style,
        labelBox : (string * G.box) option,
        isGroup : bool
      } =
    case unwrapYNodeElem xs of
      NONE => {geom = NONE, style = defaultNodeStyle, labelBox = NONE, isGroup = false}
    | SOME (isGroup, el) =>
        let
          val ch = #children el
          val shapeOpt =
            case findYChild (ch, "Shape") of
              SOME sEl => Option.mapPartial shapeFromFormatName (yAttr (#attrs sEl, "type"))
            | NONE => if isGroup then SOME GraphShape.RoundedBox else NONE
          val shp = Option.getOpt (shapeOpt, GraphShape.Box)
          val geomOpt =
            case findYChild (ch, "Geometry") of
              NONE => NONE
            | SOME gEl =>
                let
                  val x = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs gEl, "x")), 0.0)
                  val y = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs gEl, "y")), 0.0)
                  val w = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs gEl, "width")), 40.0)
                  val h = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs gEl, "height")), 24.0)
                  val wPos = if w > 0.0 then w else 40.0
                  val hPos = if h > 0.0 then h else 24.0
                in
                  SOME {
                    node = u,
                    box = {minX = x, minY = y, maxX = x + wPos, maxY = y + hPos},
                    center = G.pt (x + 0.5 * wPos, y + 0.5 * hPos),
                    shape = shp
                  }
                end
          val fillOpt =
            case findYChild (ch, "Fill") of
              NONE => NONE
            | SOME fEl =>
                if Option.map lowerAscii (yAttr (#attrs fEl, "transparent")) = SOME "true" then NONE
                else Option.mapPartial parseColorOpt (yAttr (#attrs fEl, "color"))
          val (strokeOpt, strokeWOpt) =
            case findYChild (ch, "BorderStyle") of
              NONE => (NONE, NONE)
            | SOME bEl =>
                (Option.mapPartial parseColorOpt (yAttr (#attrs bEl, "color")),
                 Option.mapPartial parseRealStr (yAttr (#attrs bEl, "width")))
          val (lblTxtOpt, lblBoxOpt) =
            case findYChild (ch, "NodeLabel") of
              NONE => (NONE, NONE)
            | SOME lEl =>
                let
                  val txt = extNodeText (#children lEl)
                  val txtOpt = if txt = "" then NONE else SOME txt
                  val bxOpt =
                    case (txtOpt, geomOpt) of
                      (SOME t, SOME ng) =>
                        let
                          val baseB = #box ng
                          val lx = case Option.mapPartial parseRealStr (yAttr (#attrs lEl, "x")) of
                                     SOME dx => #minX baseB + dx
                                   | NONE => #minX baseB
                          val ly = case Option.mapPartial parseRealStr (yAttr (#attrs lEl, "y")) of
                                     SOME dy => #minY baseB + dy
                                   | NONE => #minY baseB
                          val lw = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs lEl, "width")),
                                                  #maxX baseB - #minX baseB)
                          val lh = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs lEl, "height")),
                                                  #maxY baseB - #minY baseB)
                        in
                          SOME (t, {minX = lx, minY = ly, maxX = lx + Real.max (4.0, lw), maxY = ly + Real.max (4.0, lh)})
                        end
                    | _ => NONE
                in
                  (txtOpt, bxOpt)
                end
        in
          {
            geom = geomOpt,
            style = {
              fill = fillOpt,
              stroke = strokeOpt,
              strokeWidthPt = strokeWOpt,
              shape = shapeOpt,
              label = lblTxtOpt
            },
            labelBox = lblBoxOpt,
            isGroup = isGroup
          }
        end

  fun bezierPointsToSegments (startPt : G.point, pts : G.point list, endPt : G.point) : G.segment list =
    case pts of
      [] => [G.SegLine (startPt, endPt)]
    | [c] => [G.SegQuad (startPt, c, endPt)]
    | [c1, c2] => [G.SegCubic (startPt, c1, c2, endPt)]
    | _ =>
        let
          val n = List.length pts
        in
          if n mod 3 = 2 then
            (* Pattern: c1, c2, on1, c3, c4, on2, ..., ck1, ck2 *)
            let
              fun chunk (pCur, [c1, c2], acc) =
                    List.rev (G.SegCubic (pCur, c1, c2, endPt) :: acc)
                | chunk (pCur, c1 :: c2 :: onPt :: rest, acc) =
                    chunk (onPt, rest, G.SegCubic (pCur, c1, c2, onPt) :: acc)
                | chunk (pCur, rem, acc) =
                    List.rev (polyLineToSegments (pCur :: rem @ [endPt])) @ acc
            in
              chunk (startPt, pts, [])
            end
          else
            (* Smooth quadratic B-spline chain through midpoints *)
            let
              fun mid (a : G.point, b : G.point) = G.pt (0.5 * (#x a + #x b), 0.5 * (#y a + #y b))
              fun go (pCur, [lastC], acc) = List.rev (G.SegQuad (pCur, lastC, endPt) :: acc)
                | go (pCur, c1 :: c2 :: rest, acc) =
                    let val m = mid (c1, c2)
                    in go (m, c2 :: rest, G.SegQuad (pCur, c1, m) :: acc) end
                | go (pCur, [], acc) = List.rev (G.SegLine (pCur, endPt) :: acc)
            in
              go (startPt, pts, [])
            end
        end

  fun parseYEdgeGraphics (eid : Graph.edge_id, srcGeom : GraphGeom.node_geom, dstGeom : GraphGeom.node_geom,
                          xs : GraphMl.ext_node list) : {
        geom : GraphGeom.edge_geom option,
        style : edge_style,
        labelBox : (string * G.box) option
      } =
    let
      val edgeElemOpt =
        case List.find (fn n =>
               isYfilesElem "PolyLineEdge" n orelse isYfilesElem "BezierEdge" n
               orelse isYfilesElem "SplineEdge" n orelse isYfilesElem "GenericEdge" n) xs of
          SOME (GraphMl.ExtElem el) => SOME el
        | _ => NONE
    in
      case edgeElemOpt of
        NONE => {geom = NONE, style = defaultEdgeStyle, labelBox = NONE}
      | SOME el =>
          let
            val ch = #children el
            val isBezier = (#localName el = "BezierEdge" orelse #localName el = "SplineEdge")
            val (sx, sy, tx, ty, pts) =
              case findYChild (ch, "Path") of
                NONE => (0.0, 0.0, 0.0, 0.0, [])
              | SOME pEl =>
                  let
                    val sx0 = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs pEl, "sx")), 0.0)
                    val sy0 = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs pEl, "sy")), 0.0)
                    val tx0 = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs pEl, "tx")), 0.0)
                    val ty0 = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs pEl, "ty")), 0.0)
                    val ptElems = findYChildren (#children pEl, "Point")
                    val pList = List.mapPartial (fn ptEl =>
                      case (Option.mapPartial parseRealStr (yAttr (#attrs ptEl, "x")),
                            Option.mapPartial parseRealStr (yAttr (#attrs ptEl, "y"))) of
                        (SOME px, SOME py) => SOME (G.pt (px, py))
                      | _ => NONE) ptElems
                  in
                    (sx0, sy0, tx0, ty0, pList)
                  end
            val pStartRaw = G.pt (#x (#center srcGeom) + sx, #y (#center srcGeom) + sy)
            val pEndRaw = G.pt (#x (#center dstGeom) + tx, #y (#center dstGeom) + ty)
            val (pStart, pEnd) =
              if Real.abs sx < 1.0e~6 andalso Real.abs sy < 1.0e~6
                 andalso Real.abs tx < 1.0e~6 andalso Real.abs ty < 1.0e~6
                 andalso List.null pts then
                GraphShape.clipEdge {
                  srcShape = #shape srcGeom, srcBox = #box srcGeom,
                  dstShape = #shape dstGeom, dstBox = #box dstGeom
                }
              else (pStartRaw, pEndRaw)
            val segs =
              if isBezier then bezierPointsToSegments (pStart, pts, pEnd)
              else polyLineToSegments (pStart :: pts @ [pEnd])
            val (strokeOpt, widthOpt) =
              case findYChild (ch, "LineStyle") of
                NONE => (NONE, NONE)
              | SOME lEl =>
                  (Option.mapPartial parseColorOpt (yAttr (#attrs lEl, "color")),
                   Option.mapPartial parseRealStr (yAttr (#attrs lEl, "width")))
            val (lblTxtOpt, lblBoxOpt) =
              case findYChild (ch, "EdgeLabel") of
                NONE => (NONE, NONE)
              | SOME eEl =>
                  let
                    val txt = extNodeText (#children eEl)
                    val txtOpt = if txt = "" then NONE else SOME txt
                    val bxOpt =
                      case txtOpt of
                        NONE => NONE
                      | SOME t =>
                          let
                            val midPt = G.pt (0.5 * (#x pStart + #x pEnd), 0.5 * (#y pStart + #y pEnd))
                            val lw = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs eEl, "width")), 30.0)
                            val lh = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs eEl, "height")), 14.0)
                            val lx = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs eEl, "x")), #x midPt - 0.5 * lw)
                            val ly = Option.getOpt (Option.mapPartial parseRealStr (yAttr (#attrs eEl, "y")), #y midPt - 0.5 * lh)
                          in
                            SOME (t, {minX = lx, minY = ly, maxX = lx + Real.max (4.0, lw), maxY = ly + Real.max (4.0, lh)})
                          end
                  in
                    (txtOpt, bxOpt)
                  end
          in
            {
              geom = SOME {
                edge = eid,
                segments = segs,
                bendPoints = pts,
                junctionPoints = [],
                srcPort = NONE,
                dstPort = NONE
              },
              style = {
                stroke = strokeOpt,
                widthPt = widthOpt,
                label = lblTxtOpt,
                curved = isBezier
              },
              labelBox = lblBoxOpt
            }
          end
    end

  fun extractYfiles (doc : GraphMl.document) =
    let
      val {graph, hierarchy, clusterMap, keys, ...} = GraphMl.toGraph doc
      val groupClusterTbl : GraphHierarchy.cluster_id StringTable.table = StringTable.new 16
      val () = List.app (fn (cid, idOpt) =>
        if cid > 0 then
          case idOpt of
            SOME s => StringTable.insert (groupClusterTbl, s, cid)
          | NONE => ()
        else ()) clusterMap
      fun resolveGroupCluster (u : Graph.node_id, nl : GraphMl.node_payload) : GraphHierarchy.cluster_id option =
        case StringTable.find (groupClusterTbl, #mlId nl) of
          SOME cid =>
            if cid < GraphHierarchy.clusterCount hierarchy then SOME cid else NONE
        | NONE =>
            if u < GraphHierarchy.nodeCount hierarchy then
              SOME (GraphHierarchy.nodeCluster (hierarchy, u))
            else NONE
      val nodeKeys = List.mapPartial (fn (k : GraphMl.key_def) =>
        if #yfilesType k = SOME "nodegraphics" then SOME (#id k) else NONE) keys
      val edgeKeys = List.mapPartial (fn (k : GraphMl.key_def) =>
        if #yfilesType k = SOME "edgegraphics" then SOME (#id k) else NONE) keys

      val nNodes = Graph.nodeCount graph
      val nodeGeomsArr = Array.tabulate (nNodes, defaultFallbackNode)
      val nodeStylesRev = ref ([] : (Graph.node_id * node_style) list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)
      val clusterGeomsRev = ref ([] : GraphGeom.cluster_geom list)

      val () = Graph.foldNodes (fn (u, nl : GraphMl.node_payload, ()) =>
        case findNodeGraphicsXml (nodeKeys, #data nl) of
          NONE => nodeStylesRev := (u, defaultNodeStyle) :: !nodeStylesRev
        | SOME xs =>
            let
              val parsed = parseYNodeGraphics (u, xs)
              val () =
                case #geom parsed of
                  SOME ng => Array.update (nodeGeomsArr, u, ng)
                | NONE => ()
              val () = nodeStylesRev := (u, #style parsed) :: !nodeStylesRev
              val groupCidOpt =
                if #isGroup parsed then resolveGroupCluster (u, nl) else NONE
              val () =
                case #labelBox parsed of
                  SOME (txt, bx) =>
                    let
                      val owner =
                        case groupCidOpt of
                          SOME cid => GraphGeom.LabelCluster cid
                        | NONE => GraphGeom.LabelNode u
                    in
                      labelsRev := {
                        owner = owner,
                        text = txt,
                        box = bx,
                        anchor = G.boxCenter bx,
                        angleRad = 0.0,
                        followPath = NONE
                      } :: !labelsRev
                    end
                | NONE => ()
              val () =
                case groupCidOpt of
                  SOME cid =>
                    let
                      val bx = #box (Array.sub (nodeGeomsArr, u))
                    in
                      clusterGeomsRev := {
                        cluster = cid,
                        box = bx,
                        labelPos = SOME (G.pt (#minX bx + 6.0, #minY bx + 10.0))
                      } :: !clusterGeomsRev
                    end
                | NONE => ()
            in () end) () graph

      val edgeGeomsRev = ref ([] : GraphGeom.edge_geom list)
      val edgeStylesRev = ref ([] : (Graph.edge_id * edge_style) list)
      val () = Graph.foldEdges (fn (eid, info, ()) =>
        let
          val srcG = Array.sub (nodeGeomsArr, #src info)
          val dstG = Array.sub (nodeGeomsArr, #dst info)
          val ed = #data info
        in
          case findEdgeGraphicsXml (edgeKeys, #data ed) of
            NONE =>
              let
                val (p0, p1) = GraphShape.clipEdge {
                  srcShape = #shape srcG, srcBox = #box srcG,
                  dstShape = #shape dstG, dstBox = #box dstG
                }
              in
                edgeStylesRev := (eid, defaultEdgeStyle) :: !edgeStylesRev;
                edgeGeomsRev := {
                  edge = eid,
                  segments = [G.SegLine (p0, p1)],
                  bendPoints = [],
                  junctionPoints = [],
                  srcPort = #srcPort ed,
                  dstPort = #dstPort ed
                } :: !edgeGeomsRev
              end
          | SOME xs =>
              let
                val parsed = parseYEdgeGraphics (eid, srcG, dstG, xs)
                val eg =
                  case #geom parsed of
                    SOME g => {
                      edge = eid,
                      segments = #segments g,
                      bendPoints = #bendPoints g,
                      junctionPoints = [],
                      srcPort = #srcPort ed,
                      dstPort = #dstPort ed
                    }
                  | NONE =>
                      let
                        val (p0, p1) = GraphShape.clipEdge {
                          srcShape = #shape srcG, srcBox = #box srcG,
                          dstShape = #shape dstG, dstBox = #box dstG
                        }
                      in
                        {
                          edge = eid,
                          segments = [G.SegLine (p0, p1)],
                          bendPoints = [],
                          junctionPoints = [],
                          srcPort = #srcPort ed,
                          dstPort = #dstPort ed
                        }
                      end
              in
                edgeStylesRev := (eid, #style parsed) :: !edgeStylesRev;
                edgeGeomsRev := eg :: !edgeGeomsRev;
                case #labelBox parsed of
                  SOME (txt, bx) =>
                    labelsRev := {
                      owner = GraphGeom.LabelEdge eid,
                      text = txt,
                      box = bx,
                      anchor = G.boxCenter bx,
                      angleRad = 0.0,
                      followPath = NONE
                    } :: !labelsRev
                | NONE => ()
              end
        end) () graph

      val lay = GraphGeom.makeLayout {
        nodes = Vector.tabulate (nNodes, fn i => Array.sub (nodeGeomsArr, i)),
        ports = Vector.fromList [],
        clusters = Vector.fromList (List.rev (!clusterGeomsRev)),
        edges = Vector.fromList (List.rev (!edgeGeomsRev)),
        labels = Vector.fromList (List.rev (!labelsRev))
      }
    in
      {
        graph = graph,
        hierarchy = hierarchy,
        layout = lay,
        nodeStyles = List.rev (!nodeStylesRev),
        edgeStyles = List.rev (!edgeStylesRev)
      }
    end

  fun yfilesToDiagram (doc : GraphMl.document) : (GraphMl.node_payload, GraphMl.edge_payload) GraphViz.diagram =
    let
      val {graph, hierarchy, layout, nodeStyles, edgeStyles} = extractYfiles doc
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles
      val d0 = GraphViz.diagram graph
      val d1 =
        if GraphHierarchy.clusterCount hierarchy > 1 then
          GraphViz.withClusters hierarchy d0
        else d0
      val d2 =
        if Vector.length (#nodes layout) > 0 then
          GraphViz.withLayout (GraphViz.LayoutFixed layout) d1
        else d1
      val d3 = GraphViz.withNodeShape (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#shape st, GraphShape.RoundedBox)
        | NONE => GraphShape.RoundedBox) d2
      val d4 = GraphViz.withNodeSize (fn (u, _) =>
        case GraphGeom.findNode (layout, u) of
          SOME ng => G.boxSize (#box ng)
        | NONE => {width = 40.0, height = 24.0}) d3
      val d5 = GraphViz.withNodeFill (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#fill st, #nodeFill GraphTheme.publication)
        | NONE => #nodeFill GraphTheme.publication) d4
      val d6 = GraphViz.withNodeStroke (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#stroke st, #nodeStroke GraphTheme.publication)
        | NONE => #nodeStroke GraphTheme.publication) d5
      val d7 = GraphViz.withNodeLabel (fn (u, nl) =>
        case IntMap.find (nStyleMap, u) of
          SOME {label = SOME s, ...} => SOME s
        | _ => SOME (#mlId nl)) d6
      val d8 = GraphViz.withEdgeColor (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#stroke st, #edgeStroke GraphTheme.publication)
        | NONE => #edgeStroke GraphTheme.publication) d7
      val d9 = GraphViz.withEdgeWidth (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#widthPt st, #edgeWidthPt GraphTheme.publication)
        | NONE => #edgeWidthPt GraphTheme.publication) d8
      val d10 = GraphViz.withEdgeLabel (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME {label = SOME s, ...} => SOME s
        | _ => NONE) d9
    in
      d10
    end

  fun mkYAttr (name : string, value : string) : GraphMl.ext_attr =
    {uri = NONE, prefix = NONE, localName = name, value = value}

  fun mkYElem (name : string, attrs : GraphMl.ext_attr list, children : GraphMl.ext_node list) : GraphMl.ext_node =
    GraphMl.ExtElem {
      uri = SOME yfilesNs,
      prefix = SOME "y",
      localName = name,
      attrs = attrs,
      children = children
    }

  fun colorToHex6Opt (NONE) = NONE
    | colorToHex6Opt (SOME c) = SOME (Color.toHex6 c)

  fun findLabelTextForOwner (lay : GraphGeom.layout, owner : GraphGeom.label_owner) : GraphGeom.label_geom option =
    Vector.find (fn lg : GraphGeom.label_geom => #owner lg = owner) (#labels lay)

  fun buildYNodeGraphics (ng : GraphGeom.node_geom, lblOpt : GraphGeom.label_geom option,
                          isGroup : bool, fillHex : string, strokeHex : string) : GraphMl.ext_node =
    let
      val bx = #box ng
      val w = Real.max (1.0, #maxX bx - #minX bx)
      val h = Real.max (1.0, #maxY bx - #minY bx)
      val geomEl = mkYElem ("Geometry", [
        mkYAttr ("x", formatReal (#minX bx)),
        mkYAttr ("y", formatReal (#minY bx)),
        mkYAttr ("width", formatReal w),
        mkYAttr ("height", formatReal h)
      ], [])
      val fillEl = mkYElem ("Fill", [mkYAttr ("color", fillHex), mkYAttr ("transparent", "false")], [])
      val borderEl = mkYElem ("BorderStyle", [
        mkYAttr ("color", strokeHex),
        mkYAttr ("type", if isGroup then "dashed" else "line"),
        mkYAttr ("width", "1.0")
      ], [])
      val shapeEl = mkYElem ("Shape", [mkYAttr ("type", shapeToYfilesName (#shape ng))], [])
      val lblEls =
        case lblOpt of
          NONE => []
        | SOME lg =>
            [mkYElem ("NodeLabel", [
              mkYAttr ("x", formatReal (#minX (#box lg) - #minX bx)),
              mkYAttr ("y", formatReal (#minY (#box lg) - #minY bx)),
              mkYAttr ("width", formatReal (Real.max (4.0, #maxX (#box lg) - #minX (#box lg)))),
              mkYAttr ("height", formatReal (Real.max (4.0, #maxY (#box lg) - #minY (#box lg))))
            ], [GraphMl.ExtText (#text lg)])]
      val tagName = if isGroup then "GroupNode" else "ShapeNode"
    in
      mkYElem (tagName, [], [geomEl, fillEl, borderEl] @ lblEls @ [shapeEl])
    end

  fun segmentsAreCurved (segs : G.segment list) : bool =
    List.exists (fn s =>
      case s of
        G.SegLine _ => false
      | _ => true) segs

  fun segmentsToYBezierPoints (segs : G.segment list) : G.point list =
    let
      fun segToCubics (s : G.segment) =
        case s of
          G.SegLine (a, b) =>
            [(a, G.lerpPt (1.0 / 3.0) (a, b), G.lerpPt (2.0 / 3.0) (a, b), b)]
        | G.SegQuad (a, c, b) => [G.quadToCubic (a, c, b)]
        | G.SegCubic q => [q]
        | G.SegArc a => G.arcToCubics a
      val cubics = List.concat (List.map segToCubics segs)
      fun collect ([], acc) = List.rev acc
        | collect ([(_, c1, c2, _)], acc) = List.rev (c2 :: c1 :: acc)
        | collect ((_, c1, c2, pEnd) :: rest, acc) = collect (rest, pEnd :: c2 :: c1 :: acc)
    in
      collect (cubics, [])
    end

  fun buildYEdgeGraphics (eg : GraphGeom.edge_geom, srcCenter : G.point, dstCenter : G.point,
                          lblOpt : GraphGeom.label_geom option, strokeHex : string) : GraphMl.ext_node =
    let
      val segs = #segments eg
      val isCurved = segmentsAreCurved segs
      val (pStart, pEnd) =
        case segs of
          [] => (srcCenter, dstCenter)
        | s0 :: _ => (G.segmentStart s0, G.segmentEnd (List.last segs))
      val sx = #x pStart - #x srcCenter
      val sy = #y pStart - #y srcCenter
      val tx = #x pEnd - #x dstCenter
      val ty = #y pEnd - #y dstCenter
      val pts =
        if isCurved then segmentsToYBezierPoints segs
        else if not (List.null (#bendPoints eg)) then #bendPoints eg
        else
          let val wps = segsToWaypoints segs
          in
            case wps of
              _ :: midAndEnd =>
                (case List.rev midAndEnd of
                   _ :: revMid => List.rev revMid
                 | [] => [])
            | [] => []
          end
      val ptEls = List.map (fn p =>
        mkYElem ("Point", [mkYAttr ("x", formatReal (#x p)), mkYAttr ("y", formatReal (#y p))], [])) pts
      val pathEl = mkYElem ("Path", [
        mkYAttr ("sx", formatReal sx),
        mkYAttr ("sy", formatReal sy),
        mkYAttr ("tx", formatReal tx),
        mkYAttr ("ty", formatReal ty)
      ], ptEls)
      val lineEl = mkYElem ("LineStyle", [
        mkYAttr ("color", strokeHex),
        mkYAttr ("type", "line"),
        mkYAttr ("width", "1.0")
      ], [])
      val arrowsEl = mkYElem ("Arrows", [
        mkYAttr ("source", "none"),
        mkYAttr ("target", "standard")
      ], [])
      val lblEls =
        case lblOpt of
          NONE => []
        | SOME lg =>
            [mkYElem ("EdgeLabel", [
              mkYAttr ("x", formatReal (#minX (#box lg))),
              mkYAttr ("y", formatReal (#minY (#box lg))),
              mkYAttr ("width", formatReal (Real.max (4.0, #maxX (#box lg) - #minX (#box lg)))),
              mkYAttr ("height", formatReal (Real.max (4.0, #maxY (#box lg) - #minY (#box lg))))
            ], [GraphMl.ExtText (#text lg)])]
      val tagName = if isCurved then "BezierEdge" else "PolyLineEdge"
    in
      mkYElem (tagName, [], [pathEl, lineEl, arrowsEl] @ lblEls)
    end

  fun injectYfiles (doc : GraphMl.document, lay : GraphGeom.layout) : GraphMl.document =
    let
      val keys0 = #keys doc
      val nodeKeyId =
        case List.find (fn (k : GraphMl.key_def) => #yfilesType k = SOME "nodegraphics") keys0 of
          SOME k => #id k
        | NONE => "d_yfiles_node"
      val edgeKeyId =
        case List.find (fn (k : GraphMl.key_def) => #yfilesType k = SOME "edgegraphics") keys0 of
          SOME k => #id k
        | NONE => "d_yfiles_edge"
      val keys1 =
        (if List.exists (fn (k : GraphMl.key_def) => #id k = nodeKeyId) keys0 then []
         else [{id = nodeKeyId, domain = GraphMl.ForNode, attrName = "nodegraphics",
                attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "nodegraphics"}])
        @ (if List.exists (fn (k : GraphMl.key_def) => #id k = edgeKeyId) keys0 then []
           else [{id = edgeKeyId, domain = GraphMl.ForEdge, attrName = "edgegraphics",
                  attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "edgegraphics"}])
        @ keys0

      val nodeCenterTbl : G.point StringTable.table = StringTable.new 32
      val nextN = ref 0
      val nextE = ref 0

      fun upsertData (targetKey : string, xmlNode : GraphMl.ext_node, entries : GraphMl.data_entry list) =
        let
          val entry : GraphMl.data_entry = {key = targetKey, value = GraphMl.DataXml [xmlNode]}
          val rest = List.filter (fn (d : GraphMl.data_entry) => #key d <> targetKey) entries
        in
          entry :: rest
        end

      fun mapGraph (GraphMl.GraphDef g) : GraphMl.graph_def =
        let
          val nodes' = List.map mapNode (#nodes g)
          val edges' = List.map mapEdge (#edges g)
        in
          GraphMl.GraphDef {
            id = #id g,
            edgeDefault = #edgeDefault g,
            desc = #desc g,
            data = #data g,
            nodes = nodes',
            edges = edges',
            hyperedges = #hyperedges g
          }
        end
      and mapNode (GraphMl.NodeDef n) : GraphMl.node_def =
        let
          val u = !nextN
          val () = nextN := u + 1
          val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
          val () = StringTable.insert (nodeCenterTbl, #id n, #center ng)
          val lblOpt = findLabelTextForOwner (lay, GraphGeom.LabelNode u)
          val isGrp = Option.isSome (#subgraph n)
          val yNode = buildYNodeGraphics (ng, lblOpt, isGrp, "#ECEFF4", "#2E3440")
          val data' = upsertData (nodeKeyId, yNode, #data n)
          val sub' = Option.map mapGraph (#subgraph n)
        in
          GraphMl.NodeDef {
            id = #id n,
            desc = #desc n,
            data = data',
            ports = #ports n,
            subgraph = sub'
          }
        end
      and mapEdge (e : GraphMl.edge_def) : GraphMl.edge_def =
        let
          val eid = !nextE
          val () = nextE := eid + 1
          val srcC = Option.getOpt (StringTable.find (nodeCenterTbl, #source e), G.origin)
          val dstC = Option.getOpt (StringTable.find (nodeCenterTbl, #target e), G.origin)
          val eg =
            case GraphGeom.findEdge (lay, eid) of
              SOME g => g
            | NONE => {
                edge = eid,
                segments = [G.SegLine (srcC, dstC)],
                bendPoints = [],
                junctionPoints = [],
                srcPort = #sourcePort e,
                dstPort = #targetPort e
              }
          val lblOpt = findLabelTextForOwner (lay, GraphGeom.LabelEdge eid)
          val yEdge = buildYEdgeGraphics (eg, srcC, dstC, lblOpt, "#3B4252")
          val data' = upsertData (edgeKeyId, yEdge, #data e)
        in
          {
            id = #id e,
            source = #source e,
            target = #target e,
            sourcePort = #sourcePort e,
            targetPort = #targetPort e,
            directed = #directed e,
            desc = #desc e,
            data = data'
          }
        end

      val graphs' = List.map mapGraph (#graphs doc)
    in
      {keys = keys1, data = #data doc, desc = #desc doc, graphs = graphs'}
    end

  fun toYfilesGraphMl {id, graph, hierarchy, nodeLabel, edgeLabel} (cg : GraphViz.compiled_graph) : GraphMl.document =
    let
      val lay = #layout cg
      val gMl = Graph.mapNodes (fn (u, nd) =>
        let
          val lblOpt = nodeLabel (u, nd)
          val mlId = "n" ^ Int.toString u
          val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
          val lblGeomOpt =
            case lblOpt of
              SOME s => SOME {
                owner = GraphGeom.LabelNode u, text = s,
                box = #box ng, anchor = #center ng, angleRad = 0.0, followPath = NONE
              }
            | NONE => findLabelTextForOwner (lay, GraphGeom.LabelNode u)
          val yN = buildYNodeGraphics (ng, lblGeomOpt, false, "#ECEFF4", "#2E3440")
        in
          {
            mlId = mlId,
            desc = NONE,
            data = [{key = "d_yfiles_node", value = GraphMl.DataXml [yN]}],
            ports = []
          } : GraphMl.node_payload
        end) graph
      val gMl2 = Graph.mapEdges (fn (eid, ed) =>
        let
          val (u, v) = Graph.edgeEndpoints (graph, eid)
          val srcC = case GraphGeom.findNode (lay, u) of SOME ng => #center ng | NONE => G.origin
          val dstC = case GraphGeom.findNode (lay, v) of SOME ng => #center ng | NONE => G.origin
          val eg =
            case GraphGeom.findEdge (lay, eid) of
              SOME g => g
            | NONE => {
                edge = eid, segments = [G.SegLine (srcC, dstC)],
                bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE
              }
          val lblGeomOpt =
            case edgeLabel (eid, ed) of
              SOME s =>
                let val mid = G.pt (0.5 * (#x srcC + #x dstC), 0.5 * (#y srcC + #y dstC))
                in SOME {
                  owner = GraphGeom.LabelEdge eid, text = s,
                  box = {minX = #x mid - 12.0, minY = #y mid - 7.0, maxX = #x mid + 12.0, maxY = #y mid + 7.0},
                  anchor = mid, angleRad = 0.0, followPath = NONE
                } end
            | NONE => findLabelTextForOwner (lay, GraphGeom.LabelEdge eid)
          val yE = buildYEdgeGraphics (eg, srcC, dstC, lblGeomOpt, "#3B4252")
        in
          {
            mlId = SOME ("e" ^ Int.toString eid),
            desc = NONE,
            srcPort = #srcPort eg,
            dstPort = #dstPort eg,
            data = [{key = "d_yfiles_edge", value = GraphMl.DataXml [yE]}]
          } : GraphMl.edge_payload
        end) gMl
      val keys = [
        {id = "d_yfiles_node", domain = GraphMl.ForNode, attrName = "nodegraphics",
         attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "nodegraphics"},
        {id = "d_yfiles_edge", domain = GraphMl.ForEdge, attrName = "edgegraphics",
         attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "edgegraphics"}
      ]
      val doc0 = GraphMl.fromGraph {id = id, keys = keys, graph = gMl2, hierarchy = hierarchy}
      fun parseClusterSuffix (s : string) : int option =
        if String.isPrefix "cluster_" s then
          parseIntStr (String.extract (s, 8, NONE))
        else NONE
      fun patchClusterGraph (GraphMl.GraphDef g) =
        GraphMl.GraphDef {
          id = #id g,
          edgeDefault = #edgeDefault g,
          desc = #desc g,
          data = #data g,
          nodes = List.map patchClusterNode (#nodes g),
          edges = #edges g,
          hyperedges = #hyperedges g
        }
      and patchClusterNode (GraphMl.NodeDef n) =
        let
          val data' =
            case (findNodeGraphicsXml (["d_yfiles_node"], #data n), parseClusterSuffix (#id n)) of
              (NONE, SOME cid) =>
                let
                  val bx =
                    case GraphGeom.findCluster (lay, cid) of
                      SOME cg => #box cg
                    | NONE => {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 80.0}
                  val ng : GraphGeom.node_geom = {
                    node = cid,
                    box = bx,
                    center = G.boxCenter bx,
                    shape = GraphShape.RoundedBox
                  }
                  val lblOpt = findLabelTextForOwner (lay, GraphGeom.LabelCluster cid)
                  val yGrp = buildYNodeGraphics (ng, lblOpt, true, "#F7F9FC", "#A5B2C6")
                in
                  [{key = "d_yfiles_node", value = GraphMl.DataXml [yGrp]}]
                end
            | _ => #data n
        in
          GraphMl.NodeDef {
            id = #id n,
            desc = #desc n,
            data = data',
            ports = #ports n,
            subgraph = Option.map patchClusterGraph (#subgraph n)
          }
        end
    in
      {
        keys = #keys doc0,
        data = #data doc0,
        desc = #desc doc0,
        graphs = List.map patchClusterGraph (#graphs doc0)
      }
    end

  (* ========================================================================
     2. GEXF 1.3 viz:* & Temporal GraphDynamic Playback
     ======================================================================== *)

  val gexfVizNs = "http://gexf.net/1.3/viz"

  fun isGexfVizElem (name : string) (el : Gexf.ext_elem) : bool =
    #localName el = name
    andalso (case (#prefix el, #uri el) of
               (SOME "viz", _) => true
             | (_, SOME u) => u = gexfVizNs orelse String.isSuffix "/viz" u
             | _ => false)

  fun gexfExtAttr (attrs : Gexf.ext_attr list, name : string) : string option =
    case List.find (fn (a : Gexf.ext_attr) => #localName a = name) attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun parseGexfVizColor (attrs : Gexf.ext_attr list) : Color.t option =
    case (Option.mapPartial parseIntStr (gexfExtAttr (attrs, "r")),
          Option.mapPartial parseIntStr (gexfExtAttr (attrs, "g")),
          Option.mapPartial parseIntStr (gexfExtAttr (attrs, "b"))) of
      (SOME r, SOME g, SOME b) =>
        let
          val a = case Option.mapPartial parseRealStr (gexfExtAttr (attrs, "a")) of
                    SOME v => Real.max (0.0, Real.min (1.0, v))
                  | NONE => 1.0
        in
          SOME (Color.fromRgba8 (r, g, b, a))
        end
    | _ => Option.mapPartial parseColorOpt (gexfExtAttr (attrs, "hex"))

  fun parseGexfNodeExtensions (u : Graph.node_id, labelOpt : string option, exts : Gexf.ext_elem list) : {
        geom : GraphGeom.node_geom,
        hasPos : bool,
        style : node_style
      } =
    let
      val posOpt =
        case List.find (isGexfVizElem "position") exts of
          SOME el =>
            (case (Option.mapPartial parseRealStr (gexfExtAttr (#attrs el, "x")),
                   Option.mapPartial parseRealStr (gexfExtAttr (#attrs el, "y"))) of
               (SOME x, SOME y) => SOME (x, y)
             | _ => NONE)
        | NONE => NONE
      val sizeOpt =
        case List.find (isGexfVizElem "size") exts of
          SOME el => Option.mapPartial parseRealStr (gexfExtAttr (#attrs el, "value"))
        | NONE => NONE
      val colorOpt =
        case List.find (isGexfVizElem "color") exts of
          SOME el => parseGexfVizColor (#attrs el)
        | NONE => NONE
      val shapeOpt =
        case List.find (isGexfVizElem "shape") exts of
          SOME el => Option.mapPartial shapeFromFormatName (gexfExtAttr (#attrs el, "value"))
        | NONE => NONE
      val shp = Option.getOpt (shapeOpt, GraphShape.Circle)
      val sz =
        case sizeOpt of
          SOME v => if v > 0.0 then v else 24.0
        | NONE => 24.0
      val (hasPos, cx, cy) =
        case posOpt of
          SOME (x, y) => (true, x, y)
        | NONE =>
            let val fb = defaultFallbackNode u
            in (false, #x (#center fb), #y (#center fb)) end
      val ng0 = makeNodeBox (cx, cy, sz, sz, shp)
      val ng : GraphGeom.node_geom = {
        node = u,
        box = #box ng0,
        center = #center ng0,
        shape = #shape ng0
      }
    in
      {
        geom = ng,
        hasPos = hasPos,
        style = {
          fill = colorOpt,
          stroke = NONE,
          strokeWidthPt = NONE,
          shape = shapeOpt,
          label = labelOpt
        }
      }
    end

  fun extractGexfViz (doc : Gexf.document) =
    let
      val {graph, hierarchy, ...} = Gexf.toGraph doc
      val nNodes = Graph.nodeCount graph
      val nodeGeomsArr = Array.tabulate (nNodes, defaultFallbackNode)
      val nodeStylesRev = ref ([] : (Graph.node_id * node_style) list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)

      val () = Graph.foldNodes (fn (u, nl : Gexf.node_payload, ()) =>
        let
          val parsed = parseGexfNodeExtensions (u, #label nl, #extensions nl)
          val ng = #geom parsed
        in
          Array.update (nodeGeomsArr, u, ng);
          nodeStylesRev := (u, #style parsed) :: !nodeStylesRev;
          case #label nl of
            SOME txt =>
              if txt <> "" then
                labelsRev := {
                  owner = GraphGeom.LabelNode u,
                  text = txt,
                  box = #box ng,
                  anchor = #center ng,
                  angleRad = 0.0,
                  followPath = NONE
                } :: !labelsRev
              else ()
          | NONE => ()
        end) () graph

      val edgeGeomsRev = ref ([] : GraphGeom.edge_geom list)
      val edgeStylesRev = ref ([] : (Graph.edge_id * edge_style) list)
      val () = Graph.foldEdges (fn (eid, info, ()) =>
        let
          val srcG = Array.sub (nodeGeomsArr, #src info)
          val dstG = Array.sub (nodeGeomsArr, #dst info)
          val ed = #data info
          val exts = #extensions ed
          val colOpt =
            case List.find (isGexfVizElem "color") exts of
              SOME el => parseGexfVizColor (#attrs el)
            | NONE => NONE
          val thickOpt =
            case List.find (isGexfVizElem "thickness") exts of
              SOME el => Option.mapPartial parseRealStr (gexfExtAttr (#attrs el, "value"))
            | NONE => NONE
          val (p0, p1) = GraphShape.clipEdge {
            srcShape = #shape srcG, srcBox = #box srcG,
            dstShape = #shape dstG, dstBox = #box dstG
          }
        in
          edgeStylesRev := (eid, {
            stroke = colOpt,
            widthPt = thickOpt,
            label = #label ed,
            curved = false
          }) :: !edgeStylesRev;
          edgeGeomsRev := {
            edge = eid,
            segments = [G.SegLine (p0, p1)],
            bendPoints = [],
            junctionPoints = [],
            srcPort = NONE,
            dstPort = NONE
          } :: !edgeGeomsRev;
          case #label ed of
            SOME txt =>
              if txt <> "" then
                let val mid = G.pt (0.5 * (#x p0 + #x p1), 0.5 * (#y p0 + #y p1))
                in
                  labelsRev := {
                    owner = GraphGeom.LabelEdge eid,
                    text = txt,
                    box = {minX = #x mid - 12.0, minY = #y mid - 6.0, maxX = #x mid + 12.0, maxY = #y mid + 6.0},
                    anchor = mid,
                    angleRad = 0.0,
                    followPath = NONE
                  } :: !labelsRev
                end
              else ()
          | NONE => ()
        end) () graph

      val lay = GraphGeom.makeLayout {
        nodes = Vector.tabulate (nNodes, fn i => Array.sub (nodeGeomsArr, i)),
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList (List.rev (!edgeGeomsRev)),
        labels = Vector.fromList (List.rev (!labelsRev))
      }
    in
      {
        graph = graph,
        hierarchy = hierarchy,
        layout = lay,
        nodeStyles = List.rev (!nodeStylesRev),
        edgeStyles = List.rev (!edgeStylesRev)
      }
    end

  fun mkGexfVizElem (name : string, attrs : (string * string) list) : Gexf.ext_elem = {
    uri = SOME gexfVizNs,
    prefix = SOME "viz",
    localName = name,
    attrs = List.map (fn (k, v) => {uri = NONE, prefix = NONE, localName = k, value = v}) attrs,
    children = []
  }

  fun stripGexfViz (exts : Gexf.ext_elem list) : Gexf.ext_elem list =
    List.filter (fn el =>
      not (isGexfVizElem "position" el orelse isGexfVizElem "size" el
           orelse isGexfVizElem "color" el orelse isGexfVizElem "shape" el)) exts

  fun buildNodeVizExts (ng : GraphGeom.node_geom, fillOpt : Color.t option) : Gexf.ext_elem list =
    let
      val sz = G.boxSize (#box ng)
      val avgSz = 0.5 * (#width sz + #height sz)
      val posEl = mkGexfVizElem ("position", [
        ("x", formatReal (#x (#center ng))),
        ("y", formatReal (#y (#center ng))),
        ("z", "0.0")
      ])
      val sizeEl = mkGexfVizElem ("size", [("value", formatReal avgSz)])
      val shapeEl = mkGexfVizElem ("shape", [("value", shapeToGexfName (#shape ng))])
      val colorEls =
        case fillOpt of
          NONE => []
        | SOME c =>
            let
              val s8 = Color.toSrgb8 c
              val a = Color.alpha c
            in
              [mkGexfVizElem ("color", [
                ("r", Int.toString (Word8.toInt (#r s8))),
                ("g", Int.toString (Word8.toInt (#g s8))),
                ("b", Int.toString (Word8.toInt (#b s8))),
                ("a", formatReal a)
              ])]
            end
    in
      [posEl, sizeEl, shapeEl] @ colorEls
    end

  fun injectGexfViz (doc : Gexf.document, lay : GraphGeom.layout, {nodeFill}) : Gexf.document =
    let
      val nextN = ref 0
      fun walkNode (Gexf.GexfNode n) : Gexf.node_def =
        let
          val u = !nextN
          val () = nextN := u + 1
          val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
          val exts' = stripGexfViz (#extensions n) @ buildNodeVizExts (ng, nodeFill u)
          val ch' = List.map walkNode (#children n)
        in
          Gexf.GexfNode {
            id = #id n,
            label = #label n,
            pid = #pid n,
            parents = #parents n,
            startTime = #startTime n,
            endTime = #endTime n,
            timestamp = #timestamp n,
            spells = #spells n,
            attvalues = #attvalues n,
            children = ch',
            edges = #edges n,
            extensions = exts'
          }
        end
      val g = #graph doc
      val nodes' = List.map walkNode (#nodes g)
    in
      {
        version = #version doc,
        meta = #meta doc,
        graph = {
          mode = #mode g,
          defaultEdgeType = #defaultEdgeType g,
          timeFormat = #timeFormat g,
          timeRepr = #timeRepr g,
          startTime = #startTime g,
          endTime = #endTime g,
          attributeSets = #attributeSets g,
          nodes = nodes',
          edges = #edges g
        }
      }
    end

  fun toGexfWithViz {meta, graph, hierarchy, nodeLabel, edgeLabel, nodeColor} (cg : GraphViz.compiled_graph) : Gexf.document =
    let
      val lay = #layout cg
      val g2 = Graph.mapNodes (fn (u, nd) =>
        let
          val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
          val exts = buildNodeVizExts (ng, nodeColor (u, nd))
        in
          {
            gexfId = "n" ^ Int.toString u,
            label = nodeLabel (u, nd),
            attvalues = [],
            extensions = exts
          } : Gexf.node_payload
        end) graph
      val g3 = Graph.mapEdges (fn (eid, ed) =>
        {
          gexfId = SOME ("e" ^ Int.toString eid),
          label = edgeLabel (eid, ed),
          weight = 1.0,
          attvalues = [],
          extensions = []
        } : Gexf.edge_payload) g2
    in
      Gexf.fromGraph {
        meta = meta,
        attributeSets = [],
        graph = g3,
        hierarchy = hierarchy
      }
    end

  fun gexfToDiagram (doc : Gexf.document) : (Gexf.node_payload, Gexf.edge_payload) GraphViz.diagram =
    let
      val {graph, hierarchy, layout, nodeStyles, edgeStyles} = extractGexfViz doc
      val allHavePos =
        Graph.foldNodes (fn (_, nl : Gexf.node_payload, ok) =>
          ok andalso List.exists (isGexfVizElem "position") (#extensions nl)) true graph
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles
      val d0 = GraphViz.diagram graph
      val d1 =
        if GraphHierarchy.clusterCount hierarchy > 1 then GraphViz.withClusters hierarchy d0
        else d0
      val d2 =
        if allHavePos andalso Vector.length (#nodes layout) > 0 then
          GraphViz.withLayout (GraphViz.LayoutFixed layout) d1
        else d1
      val d3 = GraphViz.withNodeShape (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#shape st, GraphShape.Circle)
        | NONE => GraphShape.Circle) d2
      val d4 = GraphViz.withNodeSize (fn (u, _) =>
        case GraphGeom.findNode (layout, u) of
          SOME ng => G.boxSize (#box ng)
        | NONE => {width = 24.0, height = 24.0}) d3
      val d5 = GraphViz.withNodeFill (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#fill st, #nodeFill GraphTheme.gephi)
        | NONE => #nodeFill GraphTheme.gephi) d4
      val d6 = GraphViz.withNodeLabel (fn (u, nl) =>
        case #label nl of SOME s => SOME s | NONE => SOME (#gexfId nl)) d5
      val d7 = GraphViz.withEdgeColor (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#stroke st, #edgeStroke GraphTheme.gephi)
        | NONE => #edgeStroke GraphTheme.gephi) d6
      val d8 = GraphViz.withEdgeWidth (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#widthPt st, #edgeWidthPt GraphTheme.gephi)
        | NONE => #edgeWidthPt GraphTheme.gephi) d7
      val d9 = GraphViz.withEdgeLabel (fn (_, ed : Gexf.edge_payload) => #label ed) d8
    in
      d9
    end

  fun gexfDynamicFrames {book, theme, frames, morph, sizePt, engine} (doc : Gexf.document) : Draw.scene vector =
    let
      val () =
        if frames < 1 orelse frames > 10000 then
          raise GraphError.GraphError {
            code = GraphError.InvalidArgument,
            message = "GraphIoViz.gexfDynamicFrames: frames must be in [1, 10000]"
          }
        else ()
      val (wPt, hPt) =
        case sizePt of
          SOME (w, h) =>
            if Real.isFinite w andalso w > 0.0 andalso Real.isFinite h andalso h > 0.0 then (w, h)
            else raise GraphError.GraphError {
              code = GraphError.InvalidArgument,
              message = "GraphIoViz.gexfDynamicFrames: sizePt must be positive and finite"
            }
        | NONE => (360.0, 240.0)
      val dyn = Gexf.toDynamic doc
      val evs = GraphDynamic.events dyn
      fun evTime ev =
        case ev of
          GraphDynamic.AddNode {time, ...} => time
        | GraphDynamic.DelNode {time, ...} => time
        | GraphDynamic.AddEdge {time, ...} => time
        | GraphDynamic.DelEdge {time, ...} => time
        | GraphDynamic.SetWeight {time, ...} => time
      val rawTimes =
        (case GraphDynamic.timeBounds dyn of SOME (a, b) => [a, b] | NONE => [])
        @ List.map evTime evs
      val finiteTimes = ListSort.sort Real.compare (List.filter Real.isFinite rawTimes)
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, []) = dedup (xs, [x])
        | dedup (x :: xs, y :: ys) =
            if Real.abs (x - y) <= 1.0e~12 then dedup (xs, y :: ys)
            else dedup (xs, x :: y :: ys)
      val keyTimes = dedup (finiteTimes, [])
      val (tMin, tMax) =
        case keyTimes of
          [] => (0.0, 0.0)
        | [t0] => (t0, t0)
        | t0 :: rest => (t0, List.last rest)

      (* Precompute node style map across all nodes in static projection *)
      val {graph = staticG, layout = staticLay, nodeStyles, edgeStyles, ...} = extractGexfViz doc
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles

      (* Precompute keyframe layouts using warm-start for temporal stability *)
      val prevLayR = ref (NONE : GraphGeom.layout option)
      val keyLayouts = List.map (fn t =>
        let
          val gSnap = GraphDynamic.snapshotAt t dyn
          val lay =
            if Graph.nodeCount gSnap = 0 then GraphGeom.emptyLayout
            else
              let
                val d0 = GraphViz.diagram gSnap
                val d1 = GraphViz.withTheme theme d0
                val d2 = GraphViz.withSizePt (wPt, hPt) d1
                val d3 = GraphViz.withLayout engine d2
                val d4 = GraphViz.withNodeShape (fn (u, _) =>
                  case IntMap.find (nStyleMap, u) of
                    SOME st => Option.getOpt (#shape st, #nodeShape theme)
                  | NONE => #nodeShape theme) d3
                val d5 = GraphViz.withNodeFill (fn (u, _) =>
                  case IntMap.find (nStyleMap, u) of
                    SOME st => Option.getOpt (#fill st, #nodeFill theme)
                  | NONE => #nodeFill theme) d4
                val d6 = GraphViz.withNodeLabel (fn (u, nl : Gexf.node_payload) =>
                  case #label nl of SOME s => SOME s | NONE => SOME (#gexfId nl)) d5
                val d7 =
                  case !prevLayR of
                    SOME pl => GraphViz.withWarmStart pl d6
                  | NONE => d6
                val cg = GraphViz.compile book d7
              in
                prevLayR := SOME (#layout cg);
                #layout cg
              end
        in
          (t, lay)
        end) keyTimes

      fun layoutAt (t : real) : GraphGeom.layout =
        case List.find (fn (tk, _) => Real.abs (tk - t) <= 1.0e~9) keyLayouts of
          SOME (_, l) => l
        | NONE =>
            let
              val gSnap = GraphDynamic.snapshotAt t dyn
            in
              if Graph.nodeCount gSnap = 0 then GraphGeom.emptyLayout
              else
                #layout (GraphViz.compile book
                  (GraphViz.withSizePt (wPt, hPt)
                    (GraphViz.withTheme theme
                      (GraphViz.withLayout engine (GraphViz.diagram gSnap)))))
            end

      fun renderFrameAt (t : real) : Draw.scene =
        let
          val lay = GraphAnim.interpolateDynamic morph t (dyn, layoutAt)
          val gSnap = GraphDynamic.snapshotAt t dyn
          val margin = 12.0
          val fitted =
            if Vector.length (#nodes lay) = 0 then lay
            else GraphGeom.fitToBox (
              {minX = margin, minY = margin, maxX = Real.max (margin + 10.0, wPt - margin), maxY = Real.max (margin + 10.0, hPt - margin)},
              {marginPt = 0.0, preserveAspect = true}) lay
          val edgeSty : DrawPath.stroke_style = {
            widthPt = #edgeWidthPt theme,
            cap = DrawPath.CapRound, join = DrawPath.JoinRound,
            dash = #edgeDash theme, dashOffset = 0.0
          }
          val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
            let
              val col =
                case IntMap.find (eStyleMap, #edge eg) of
                  SOME st => Option.getOpt (#stroke st, #edgeStroke theme)
                | NONE => #edgeStroke theme
            in
              if List.null (#segments eg) then acc
              else Draw.Stroke {contours = [#segments eg], style = edgeSty, paint = Draw.Solid col} :: acc
            end) [] (#edges fitted)
          val nodeSty : DrawPath.stroke_style = {
            widthPt = #nodeStrokeWidthPt theme,
            cap = DrawPath.CapRound, join = DrawPath.JoinRound,
            dash = [], dashOffset = 0.0
          }
          val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
            let
              val col =
                case IntMap.find (nStyleMap, #node ng) of
                  SOME st => Option.getOpt (#fill st, #nodeFill theme)
                | NONE => #nodeFill theme
              val strokeC =
                case IntMap.find (nStyleMap, #node ng) of
                  SOME st => Option.getOpt (#stroke st, #nodeStroke theme)
                | NONE => #nodeStroke theme
            in
              GraphShape.render {
                shape = #shape ng, box = #box ng,
                fill = SOME (Draw.Solid col),
                stroke = SOME (Draw.Solid strokeC),
                strokeStyle = nodeSty
              } :: acc
            end) [] (#nodes fitted)
          val labelNodes = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
            if #text lg = "" then acc
            else
              GraphLabel.renderLabel {
                book = book, typeface = #typeface (#base theme),
                fontSizePt = #labelSizePt theme, paint = Draw.Solid (#labelColor theme),
                haloColor = #labelHaloColor theme, haloWidthPt = 1.2, label = lg
              } :: acc) [] (#labels fitted)
          val _ = (staticG, staticLay, gSnap)
        in
          {
            widthPt = wPt,
            heightPt = hPt,
            background = SOME (#background (#base theme)),
            root = Draw.Group (edgeNodes @ nodeNodes @ labelNodes)
          }
        end
    in
      Vector.tabulate (frames, fn i =>
        let
          val t =
            if frames = 1 then tMin
            else tMin + (tMax - tMin) * (Real.fromInt i / Real.fromInt (frames - 1))
        in
          renderFrameAt t
        end)
    end

  (* ========================================================================
     3. GML graphics (x/y/w/h/type/fill/Line)
     ======================================================================== *)

  fun extractGmlGraphics (doc : Gml.document) =
    let
      val {graph, ...} = Gml.toGraph doc
      val nNodes = Graph.nodeCount graph
      val nodeGeomsArr = Array.tabulate (nNodes, defaultFallbackNode)
      val nodeStylesRev = ref ([] : (Graph.node_id * node_style) list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)

      val () = Graph.foldNodes (fn (u, nl : Gml.node_payload, ()) =>
        let
          val gfx = Gml.findList ("graphics", #attrs nl)
          val (ng, style) =
            case gfx of
              NONE =>
                (defaultFallbackNode u,
                 {fill = NONE, stroke = NONE, strokeWidthPt = NONE, shape = NONE, label = #label nl})
            | SOME gks =>
                let
                  val fb = defaultFallbackNode u
                  val cx = Option.getOpt (Gml.findReal ("x", gks), #x (#center fb))
                  val cy = Option.getOpt (Gml.findReal ("y", gks), #y (#center fb))
                  val w = Option.getOpt (Gml.findReal ("w", gks), 40.0)
                  val h = Option.getOpt (Gml.findReal ("h", gks), 24.0)
                  val shpOpt = Option.mapPartial shapeFromFormatName (Gml.findString ("type", gks))
                  val shp = Option.getOpt (shpOpt, GraphShape.Box)
                  val fillOpt = Option.mapPartial parseColorOpt (Gml.findString ("fill", gks))
                  val strokeOpt = Option.mapPartial parseColorOpt (Gml.findString ("outline", gks))
                  val swOpt =
                    case Gml.findReal ("outline_width", gks) of
                      SOME x => SOME x
                    | NONE => Gml.findReal ("width", gks)
                  val ng0 = makeNodeBox (cx, cy, w, h, shp)
                in
                  ({node = u, box = #box ng0, center = #center ng0, shape = #shape ng0},
                   {fill = fillOpt, stroke = strokeOpt, strokeWidthPt = swOpt, shape = shpOpt, label = #label nl})
                end
        in
          Array.update (nodeGeomsArr, u, ng);
          nodeStylesRev := (u, style) :: !nodeStylesRev;
          case #label nl of
            SOME txt =>
              if txt <> "" then
                labelsRev := {
                  owner = GraphGeom.LabelNode u,
                  text = txt,
                  box = #box ng,
                  anchor = #center ng,
                  angleRad = 0.0,
                  followPath = NONE
                } :: !labelsRev
              else ()
          | NONE => ()
        end) () graph

      fun parseGmlLinePoints (gks : (string * Gml.value) list) : G.point list =
        let
          val lineOpt =
            case Gml.findList ("Line", gks) of
              SOME l => SOME l
            | NONE => Gml.findList ("line", gks)
        in
          case lineOpt of
            NONE => []
          | SOME kvs =>
              List.mapPartial (fn (k, v) =>
                if k = "point" then
                  case v of
                    Gml.GmlList pks =>
                      (case (Gml.findReal ("x", pks), Gml.findReal ("y", pks)) of
                         (SOME x, SOME y) => SOME (G.pt (x, y))
                       | _ => NONE)
                  | _ => NONE
                else NONE) kvs
        end

      val edgeGeomsRev = ref ([] : GraphGeom.edge_geom list)
      val edgeStylesRev = ref ([] : (Graph.edge_id * edge_style) list)
      val () = Graph.foldEdges (fn (eid, info, ()) =>
        let
          val srcG = Array.sub (nodeGeomsArr, #src info)
          val dstG = Array.sub (nodeGeomsArr, #dst info)
          val ed = #data info
          val gfx = Gml.findList ("graphics", #attrs ed)
          val (pts, colOpt, wOpt) =
            case gfx of
              NONE => ([], NONE, NONE)
            | SOME gks =>
                (parseGmlLinePoints gks,
                 Option.mapPartial parseColorOpt (Gml.findString ("fill", gks)),
                 Gml.findReal ("width", gks))
          val segs =
            if List.length pts >= 2 then polyLineToSegments pts
            else
              let
                val (p0, p1) = GraphShape.clipEdge {
                  srcShape = #shape srcG, srcBox = #box srcG,
                  dstShape = #shape dstG, dstBox = #box dstG
                }
              in
                [G.SegLine (p0, p1)]
              end
          val bends =
            case pts of
              _ :: rest =>
                (case List.rev rest of _ :: midRev => List.rev midRev | [] => [])
            | [] => []
        in
          edgeStylesRev := (eid, {stroke = colOpt, widthPt = wOpt, label = #label ed, curved = false}) :: !edgeStylesRev;
          edgeGeomsRev := {
            edge = eid,
            segments = segs,
            bendPoints = bends,
            junctionPoints = [],
            srcPort = NONE,
            dstPort = NONE
          } :: !edgeGeomsRev;
          case #label ed of
            SOME txt =>
              if txt <> "" then
                let
                  val p0 = G.segmentStart (List.hd segs)
                  val p1 = G.segmentEnd (List.last segs)
                  val mid = G.pt (0.5 * (#x p0 + #x p1), 0.5 * (#y p0 + #y p1))
                in
                  labelsRev := {
                    owner = GraphGeom.LabelEdge eid,
                    text = txt,
                    box = {minX = #x mid - 12.0, minY = #y mid - 6.0, maxX = #x mid + 12.0, maxY = #y mid + 6.0},
                    anchor = mid,
                    angleRad = 0.0,
                    followPath = NONE
                  } :: !labelsRev
                end
              else ()
          | NONE => ()
        end) () graph

      val lay = GraphGeom.makeLayout {
        nodes = Vector.tabulate (nNodes, fn i => Array.sub (nodeGeomsArr, i)),
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList (List.rev (!edgeGeomsRev)),
        labels = Vector.fromList (List.rev (!labelsRev))
      }
    in
      {
        graph = graph,
        layout = lay,
        nodeStyles = List.rev (!nodeStylesRev),
        edgeStyles = List.rev (!edgeStylesRev)
      }
    end

  fun injectGmlGraphics (doc : Gml.document, lay : GraphGeom.layout) : Gml.document =
    let
      val graphEntries =
        case Gml.findList ("graph", doc) of
          SOME xs => xs
        | NONE => GraphIoError.fail (GraphIoError.ValidationError, "GML", "missing 'graph [...]' block")
      val nextN = ref 0
      val nextE = ref 0
      fun upsertGmlKey (k : string, v : Gml.value, kvs : (string * Gml.value) list) =
        (k, v) :: List.filter (fn (k0, _) => k0 <> k) kvs

      fun updateEntry ("node", Gml.GmlList attrs) =
            let
              val u = !nextN
              val () = nextN := u + 1
              val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
              val sz = G.boxSize (#box ng)
              val oldGfx = Option.getOpt (Gml.findList ("graphics", attrs), [])
              val g1 = upsertGmlKey ("x", Gml.GmlReal (#x (#center ng)), oldGfx)
              val g2 = upsertGmlKey ("y", Gml.GmlReal (#y (#center ng)), g1)
              val g3 = upsertGmlKey ("w", Gml.GmlReal (#width sz), g2)
              val g4 = upsertGmlKey ("h", Gml.GmlReal (#height sz), g3)
              val g5 = upsertGmlKey ("type", Gml.GmlString (shapeToGmlName (#shape ng)), g4)
            in
              ("node", Gml.GmlList (upsertGmlKey ("graphics", Gml.GmlList g5, attrs)))
            end
        | updateEntry ("edge", Gml.GmlList attrs) =
            let
              val eid = !nextE
              val () = nextE := eid + 1
              val oldGfx = Option.getOpt (Gml.findList ("graphics", attrs), [])
              val cleanGfx = List.filter (fn (k, _) => k <> "Line" andalso k <> "line") oldGfx
              val gfx' =
                case GraphGeom.findEdge (lay, eid) of
                  NONE => cleanGfx
                | SOME eg =>
                    let
                      val pts = segsToWaypoints (#segments eg)
                      val ptItems = List.map (fn p =>
                        ("point", Gml.GmlList [("x", Gml.GmlReal (#x p)), ("y", Gml.GmlReal (#y p))])) pts
                    in
                      if List.null ptItems then cleanGfx
                      else ("Line", Gml.GmlList ptItems) :: cleanGfx
                    end
            in
              ("edge", Gml.GmlList (upsertGmlKey ("graphics", Gml.GmlList gfx', attrs)))
            end
        | updateEntry kv = kv

      val updatedEntries = List.map updateEntry graphEntries
    in
      ("graph", Gml.GmlList updatedEntries) :: List.filter (fn (k, _) => k <> "graph") doc
    end

  fun toGmlWithGraphics {graph, nodeLabel, edgeLabel, nodeFill, edgeColor} (cg : GraphViz.compiled_graph) : Gml.document =
    let
      val lay = #layout cg
      val g2 = Graph.mapNodes (fn (u, nd) =>
        let
          val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
          val sz = G.boxSize (#box ng)
          val fillPart =
            case nodeFill (u, nd) of
              SOME c => [("fill", Gml.GmlString (Color.toHex6 c))]
            | NONE => []
          val gfx = [
            ("x", Gml.GmlReal (#x (#center ng))),
            ("y", Gml.GmlReal (#y (#center ng))),
            ("w", Gml.GmlReal (#width sz)),
            ("h", Gml.GmlReal (#height sz)),
            ("type", Gml.GmlString (shapeToGmlName (#shape ng)))
          ] @ fillPart
        in
          {
            gmlId = IntInf.fromInt u,
            label = nodeLabel (u, nd),
            attrs = [("graphics", Gml.GmlList gfx)]
          } : Gml.node_payload
        end) graph
      val g3 = Graph.mapEdges (fn (eid, ed) =>
        let
          val colorPart =
            case edgeColor (eid, ed) of
              SOME c => [("fill", Gml.GmlString (Color.toHex6 c))]
            | NONE => []
          val linePart =
            case GraphGeom.findEdge (lay, eid) of
              NONE => []
            | SOME eg =>
                let
                  val pts = segsToWaypoints (#segments eg)
                  val ptItems = List.map (fn p =>
                    ("point", Gml.GmlList [("x", Gml.GmlReal (#x p)), ("y", Gml.GmlReal (#y p))])) pts
                in
                  if List.null ptItems then [] else [("Line", Gml.GmlList ptItems)]
                end
          val gfx = colorPart @ linePart
          val attrs = if List.null gfx then [] else [("graphics", Gml.GmlList gfx)]
        in
          {label = edgeLabel (eid, ed), attrs = attrs} : Gml.edge_payload
        end) g2
    in
      Gml.fromGraph {graph = g3, graphAttrs = []}
    end

  fun gmlToDiagram (doc : Gml.document) : (Gml.node_payload, Gml.edge_payload) GraphViz.diagram =
    let
      val {graph, layout, nodeStyles, edgeStyles} = extractGmlGraphics doc
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles
      val d0 = GraphViz.diagram graph
      val d1 =
        if Vector.length (#nodes layout) > 0 then GraphViz.withLayout (GraphViz.LayoutFixed layout) d0
        else d0
      val d2 = GraphViz.withNodeShape (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#shape st, GraphShape.Box)
        | NONE => GraphShape.Box) d1
      val d3 = GraphViz.withNodeSize (fn (u, _) =>
        case GraphGeom.findNode (layout, u) of
          SOME ng => G.boxSize (#box ng)
        | NONE => {width = 40.0, height = 24.0}) d2
      val d4 = GraphViz.withNodeFill (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#fill st, #nodeFill GraphTheme.publication)
        | NONE => #nodeFill GraphTheme.publication) d3
      val d5 = GraphViz.withNodeStroke (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#stroke st, #nodeStroke GraphTheme.publication)
        | NONE => #nodeStroke GraphTheme.publication) d4
      val d6 = GraphViz.withNodeLabel (fn (u, nl : Gml.node_payload) =>
        case #label nl of SOME s => SOME s | NONE => SOME (IntInf.toString (#gmlId nl))) d5
      val d7 = GraphViz.withEdgeColor (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#stroke st, #edgeStroke GraphTheme.publication)
        | NONE => #edgeStroke GraphTheme.publication) d6
      val d8 = GraphViz.withEdgeWidth (fn (e, _) =>
        case IntMap.find (eStyleMap, e) of
          SOME st => Option.getOpt (#widthPt st, #edgeWidthPt GraphTheme.publication)
        | NONE => #edgeWidthPt GraphTheme.publication) d7
      val d9 = GraphViz.withEdgeLabel (fn (_, ed : Gml.edge_payload) => #label ed) d8
    in
      d9
    end

  (* ========================================================================
     4. ELK JSON Layout Geometry
     ======================================================================== *)

  fun inferElkPortSide (opts : (string * string) list, lx : real, ly : real, nw : real, nh : real) : GraphPort.port_side =
    case List.find (fn (k, _) => k = "elk.port.side" orelse k = "port.side") opts of
      SOME (_, v) =>
        let val low = lowerAscii (trimAscii v)
        in
          if low = "north" then GraphPort.PortNorth
          else if low = "south" then GraphPort.PortSouth
          else if low = "east" then GraphPort.PortEast
          else if low = "west" then GraphPort.PortWest
          else GraphPort.PortFree
        end
    | NONE =>
        let
          val dW = Real.abs lx
          val dE = Real.abs (nw - lx)
          val dN = Real.abs ly
          val dS = Real.abs (nh - ly)
          val m = Real.min (Real.min (dW, dE), Real.min (dN, dS))
        in
          if Real.== (m, dN) then GraphPort.PortNorth
          else if Real.== (m, dS) then GraphPort.PortSouth
          else if Real.== (m, dE) then GraphPort.PortEast
          else GraphPort.PortWest
        end

  fun extractElkLayout (root as ElkIo.ElkNode rootRec : ElkIo.elk_node) =
    let
      val {graph, hierarchy, ...} = ElkIo.toGraph root
      val nodeGeomsRev = ref ([] : GraphGeom.node_geom list)
      val portGeomsRev = ref ([] : GraphGeom.port_geom list)
      val clusterGeomsRev = ref ([] : GraphGeom.cluster_geom list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)
      val rawEdgesRev = ref ([] : (real * real * ElkIo.elk_edge) list)
      val nextNodeR = ref 0
      val nextClusterR = ref 1 (* cluster 0 is root, matching ElkIo.toGraph *)

      fun walkChildren (ox : real, oy : real, children : ElkIo.elk_node list) : unit =
        List.app (fn (ElkIo.ElkNode n) =>
          let
            val uid = !nextNodeR
            val () = nextNodeR := uid + 1
            val lx = Option.getOpt (#x n, Real.fromInt (uid mod 8) * 90.0)
            val ly = Option.getOpt (#y n, Real.fromInt (uid div 8) * 70.0)
            val nw = case #width n of SOME w => if w > 0.0 then w else 40.0 | NONE => 40.0
            val nh = case #height n of SOME h => if h > 0.0 then h else 24.0 | NONE => 24.0
            val gx = ox + lx
            val gy = oy + ly
            val bx : G.box = {minX = gx, minY = gy, maxX = gx + nw, maxY = gy + nh}
            val shp = if List.null (#children n) then GraphShape.RoundedBox else GraphShape.Box
            val () = nodeGeomsRev := {
              node = uid, box = bx, center = G.boxCenter bx, shape = shp
            } :: !nodeGeomsRev

            val isCompound = not (List.null (#children n))
            val () =
              if isCompound then
                let val cid = !nextClusterR
                in
                  nextClusterR := cid + 1;
                  clusterGeomsRev := {
                    cluster = cid,
                    box = bx,
                    labelPos = SOME (G.pt (gx + 6.0, gy + 10.0))
                  } :: !clusterGeomsRev
                end
              else ()

            val () = List.app (fn (lbl : ElkIo.elk_label) =>
              if #text lbl = "" then ()
              else
                let
                  val lbx : G.box =
                    case (#x lbl, #y lbl) of
                      (SOME dx, SOME dy) =>
                        let
                          val lw = Option.getOpt (#width lbl, 30.0)
                          val lh = Option.getOpt (#height lbl, 14.0)
                        in
                          {minX = gx + dx, minY = gy + dy,
                           maxX = gx + dx + Real.max (4.0, lw), maxY = gy + dy + Real.max (4.0, lh)}
                        end
                    | _ => bx
                in
                  labelsRev := {
                    owner = GraphGeom.LabelNode uid,
                    text = #text lbl,
                    box = lbx,
                    anchor = G.boxCenter lbx,
                    angleRad = 0.0,
                    followPath = NONE
                  } :: !labelsRev
                end) (#labels n)

            val () = List.app (fn (p : ElkIo.elk_port) =>
              let
                val px0 = Option.getOpt (#x p, 0.0)
                val py0 = Option.getOpt (#y p, 0.5 * nh)
                val pw = Option.getOpt (#width p, 0.0)
                val ph = Option.getOpt (#height p, 0.0)
                val pPos = G.pt (gx + px0 + 0.5 * pw, gy + py0 + 0.5 * ph)
                val side = inferElkPortSide (#layoutOptions p, px0 + 0.5 * pw, py0 + 0.5 * ph, nw, nh)
              in
                portGeomsRev := {node = uid, port = #id p, side = side, pos = pPos} :: !portGeomsRev
              end) (#ports n)

            val () = walkChildren (gx, gy, #children n)
            val () = List.app (fn e => rawEdgesRev := (gx, gy, e) :: !rawEdgesRev) (#edges n)
          in
            ()
          end) children

      val rootOx = Option.getOpt (#x rootRec, 0.0)
      val rootOy = Option.getOpt (#y rootRec, 0.0)
      val () = walkChildren (rootOx, rootOy, #children rootRec)
      val () = List.app (fn e => rawEdgesRev := (rootOx, rootOy, e) :: !rawEdgesRev) (#edges rootRec)

      (* Match ElkIo.toGraph's edge expansion order (for hyperedges) *)
      val rawEdges = List.rev (!rawEdgesRev)
      val edgeOffsetArr = DynArray.new (32, (0.0, 0.0, {
        id = "", sources = [], targets = [], labels = [], sections = [],
        junctionPoints = [], layoutOptions = [], properties = []
      } : ElkIo.elk_edge))
      val () = List.app (fn (ex, ey, e : ElkIo.elk_edge) =>
        List.app (fn _ =>
          List.app (fn _ => DynArray.push (edgeOffsetArr, (ex, ey, e))) (#targets e))
          (#sources e)) rawEdges

      val edgeGeomsRev = ref ([] : GraphGeom.edge_geom list)
      val () = Graph.foldEdges (fn (eid, info, ()) =>
        let
          val (ox, oy, ee) =
            if eid < DynArray.length edgeOffsetArr then DynArray.sub (edgeOffsetArr, eid)
            else (0.0, 0.0, #data info)
          val shiftPt = fn ({x, y} : ElkIo.point) => G.pt (ox + x, oy + y)
          val segsAndBends =
            case #sections ee of
              [] => ([], [])
            | secs =>
                let
                  val sAll = ref ([] : G.segment list)
                  val bAll = ref ([] : G.point list)
                  val () = List.app (fn (sec : ElkIo.edge_section) =>
                    let
                      val sp = shiftPt (#startPoint sec)
                      val ep = shiftPt (#endPoint sec)
                      val bs = List.map shiftPt (#bendPoints sec)
                      val segs = polyLineToSegments (sp :: bs @ [ep])
                    in
                      sAll := !sAll @ segs;
                      bAll := !bAll @ bs
                    end) secs
                in
                  (!sAll, !bAll)
                end
          val juncs = List.map shiftPt (#junctionPoints ee)
        in
          edgeGeomsRev := {
            edge = eid,
            segments = #1 segsAndBends,
            bendPoints = #2 segsAndBends,
            junctionPoints = juncs,
            srcPort = NONE,
            dstPort = NONE
          } :: !edgeGeomsRev;
          List.app (fn (lbl : ElkIo.elk_label) =>
            if #text lbl = "" then ()
            else
              let
                val lw = Option.getOpt (#width lbl, 28.0)
                val lh = Option.getOpt (#height lbl, 14.0)
                val (lx, ly) =
                  case (#x lbl, #y lbl) of
                    (SOME x0, SOME y0) => (ox + x0, oy + y0)
                  | _ =>
                      case #1 segsAndBends of
                        s0 :: _ =>
                          let
                            val p0 = G.segmentStart s0
                            val p1 = G.segmentEnd (List.last (#1 segsAndBends))
                          in
                            (0.5 * (#x p0 + #x p1) - 0.5 * lw, 0.5 * (#y p0 + #y p1) - 0.5 * lh)
                          end
                      | [] => (ox, oy)
                val lbx : G.box = {minX = lx, minY = ly, maxX = lx + lw, maxY = ly + lh}
              in
                labelsRev := {
                  owner = GraphGeom.LabelEdge eid,
                  text = #text lbl,
                  box = lbx,
                  anchor = G.boxCenter lbx,
                  angleRad = 0.0,
                  followPath = NONE
                } :: !labelsRev
              end) (#labels ee)
        end) () graph

      val lay = GraphGeom.makeLayout {
        nodes = Vector.fromList (List.rev (!nodeGeomsRev)),
        ports = Vector.fromList (List.rev (!portGeomsRev)),
        clusters = Vector.fromList (List.rev (!clusterGeomsRev)),
        edges = Vector.fromList (List.rev (!edgeGeomsRev)),
        labels = Vector.fromList (List.rev (!labelsRev))
      }
    in
      {graph = graph, hierarchy = hierarchy, layout = lay}
    end

  fun injectElkLayout (root as ElkIo.ElkNode rootRec : ElkIo.elk_node, lay : GraphGeom.layout) : ElkIo.elk_node =
    let
      val nextN = ref 0
      val nextE = ref 0

      fun edgeGeomToSection (ox : real, oy : real, eg : GraphGeom.edge_geom) : ElkIo.edge_section list =
        case #segments eg of
          [] => []
        | s0 :: _ =>
            let
              val sp = G.segmentStart s0
              val ep = G.segmentEnd (List.last (#segments eg))
              val rawBends =
                if not (List.null (#bendPoints eg)) then #bendPoints eg
                else
                  case segsToWaypoints (#segments eg) of
                    _ :: rest =>
                      (case List.rev rest of _ :: midRev => List.rev midRev | [] => [])
                  | [] => []
              fun relPt (p : G.point) : ElkIo.point = {x = #x p - ox, y = #y p - oy}
            in
              [{
                id = SOME ("sec_" ^ Int.toString (#edge eg)),
                startPoint = relPt sp,
                endPoint = relPt ep,
                bendPoints = List.map relPt rawBends,
                incomingShape = NONE,
                outgoingShape = NONE,
                incomingSections = [],
                outgoingSections = []
              }]
            end

      fun updateEdges (ox : real, oy : real, es : ElkIo.elk_edge list) : ElkIo.elk_edge list =
        List.map (fn (e : ElkIo.elk_edge) =>
          let
            val eid = !nextE
            val () = nextE := eid + List.length (#sources e) * List.length (#targets e)
          in
            case GraphGeom.findEdge (lay, eid) of
              NONE => e
            | SOME eg =>
                {
                  id = #id e,
                  sources = #sources e,
                  targets = #targets e,
                  labels = #labels e,
                  sections = edgeGeomToSection (ox, oy, eg),
                  junctionPoints = List.map (fn p => {x = #x p - ox, y = #y p - oy}) (#junctionPoints eg),
                  layoutOptions = #layoutOptions e,
                  properties = #properties e
                }
          end) es

      fun updateNodes (ox : real, oy : real, ns : ElkIo.elk_node list) : ElkIo.elk_node list =
        List.map (fn (ElkIo.ElkNode n) =>
          let
            val uid = !nextN
            val () = nextN := uid + 1
            val (gx, gy, gwOpt, ghOpt) =
              case GraphGeom.findNode (lay, uid) of
                NONE => (ox + Option.getOpt (#x n, 0.0), oy + Option.getOpt (#y n, 0.0), #width n, #height n)
              | SOME ng =>
                  let
                    val bx = #box ng
                    val sz = G.boxSize bx
                  in
                    (#minX bx, #minY bx, SOME (#width sz), SOME (#height sz))
                  end
            val ports' = List.map (fn (p : ElkIo.elk_port) =>
              case GraphGeom.findPort (lay, uid, #id p) of
                NONE => p
              | SOME pg =>
                  let
                    val pw = Option.getOpt (#width p, 0.0)
                    val ph = Option.getOpt (#height p, 0.0)
                  in
                    {
                      id = #id p,
                      x = SOME (#x (#pos pg) - gx - 0.5 * pw),
                      y = SOME (#y (#pos pg) - gy - 0.5 * ph),
                      width = #width p,
                      height = #height p,
                      labels = #labels p,
                      layoutOptions = #layoutOptions p,
                      properties = #properties p
                    }
                  end) (#ports n)
            val children' = updateNodes (gx, gy, #children n)
            val edges' = updateEdges (gx, gy, #edges n)
          in
            ElkIo.ElkNode {
              id = #id n,
              x = SOME (gx - ox),
              y = SOME (gy - oy),
              width = gwOpt,
              height = ghOpt,
              labels = #labels n,
              ports = ports',
              children = children',
              edges = edges',
              layoutOptions = #layoutOptions n,
              properties = #properties n
            }
          end) ns

      val rootOx = Option.getOpt (#x rootRec, 0.0)
      val rootOy = Option.getOpt (#y rootRec, 0.0)
      val children' = updateNodes (rootOx, rootOy, #children rootRec)
      val edges' = updateEdges (rootOx, rootOy, #edges rootRec)
      val _ = root
    in
      ElkIo.ElkNode {
        id = #id rootRec,
        x = #x rootRec,
        y = #y rootRec,
        width = SOME (#widthPt lay),
        height = SOME (#heightPt lay),
        labels = #labels rootRec,
        ports = #ports rootRec,
        children = children',
        edges = edges',
        layoutOptions = #layoutOptions rootRec,
        properties = #properties rootRec
      }
    end

  fun toElkWithLayout {rootId, graph, hierarchy, nodeLabel, edgeLabel} (cg : GraphViz.compiled_graph) : ElkIo.elk_node =
    let
      val lay = #layout cg
      fun portSideOpt s =
        case s of
          GraphPort.PortNorth => [("elk.port.side", "NORTH")]
        | GraphPort.PortSouth => [("elk.port.side", "SOUTH")]
        | GraphPort.PortEast => [("elk.port.side", "EAST")]
        | GraphPort.PortWest => [("elk.port.side", "WEST")]
        | GraphPort.PortFree => []
    in
      ElkIo.fromGraph {
        rootId = rootId,
        layoutOptions = [],
        graph = graph,
        hierarchy = hierarchy,
        nodeInfo = fn (u, nd) =>
          let
            val ng = Option.getOpt (GraphGeom.findNode (lay, u), defaultFallbackNode u)
            val bx = #box ng
            val sz = G.boxSize bx
            val nodePorts = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
              if #node pg = u then
                {
                  id = #port pg,
                  x = SOME (#x (#pos pg) - #minX bx),
                  y = SOME (#y (#pos pg) - #minY bx),
                  width = SOME 4.0,
                  height = SOME 4.0,
                  labels = [],
                  layoutOptions = portSideOpt (#side pg),
                  properties = []
                } :: acc
              else acc) [] (#ports lay)
          in
            {
              id = "n" ^ Int.toString u,
              label = nodeLabel (u, nd),
              x = SOME (#minX bx),
              y = SOME (#minY bx),
              width = SOME (#width sz),
              height = SOME (#height sz),
              ports = nodePorts,
              layoutOptions = []
            }
          end,
        edgeInfo = fn (eid, ed) =>
          let
            val (secs, juncs, sp, dp) =
              case GraphGeom.findEdge (lay, eid) of
                NONE => ([], [], NONE, NONE)
              | SOME eg =>
                  let
                    val sec =
                      case #segments eg of
                        [] => []
                      | s0 :: _ =>
                          let
                            val p0 = G.segmentStart s0
                            val p1 = G.segmentEnd (List.last (#segments eg))
                            val bends =
                              if not (List.null (#bendPoints eg)) then #bendPoints eg
                              else
                                case segsToWaypoints (#segments eg) of
                                  _ :: rest =>
                                    (case List.rev rest of _ :: midRev => List.rev midRev | [] => [])
                                | [] => []
                          in
                            [{
                              id = SOME ("sec_" ^ Int.toString eid),
                              startPoint = {x = #x p0, y = #y p0},
                              endPoint = {x = #x p1, y = #y p1},
                              bendPoints = List.map (fn p => {x = #x p, y = #y p}) bends,
                              incomingShape = NONE,
                              outgoingShape = NONE,
                              incomingSections = [],
                              outgoingSections = []
                            }]
                          end
                  in
                    (sec,
                     List.map (fn p => {x = #x p, y = #y p}) (#junctionPoints eg),
                     #srcPort eg,
                     #dstPort eg)
                  end
          in
            {
              id = "e" ^ Int.toString eid,
              label = edgeLabel (eid, ed),
              srcPort = sp,
              dstPort = dp,
              sections = secs,
              junctionPoints = juncs,
              layoutOptions = []
            }
          end
      }
    end

  fun elkToDiagram (root : ElkIo.elk_node) : (ElkIo.elk_node, ElkIo.elk_edge) GraphViz.diagram =
    let
      val {graph, hierarchy, layout} = extractElkLayout root
      val d0 = GraphViz.diagram graph
      val d1 =
        if GraphHierarchy.clusterCount hierarchy > 1 then GraphViz.withClusters hierarchy d0
        else d0
      val d2 =
        if Vector.length (#nodes layout) > 0 then GraphViz.withLayout (GraphViz.LayoutFixed layout) d1
        else d1
      val d3 = GraphViz.withNodeSize (fn (u, _) =>
        case GraphGeom.findNode (layout, u) of
          SOME ng => G.boxSize (#box ng)
        | NONE => {width = 40.0, height = 24.0}) d2
      val d4 = GraphViz.withNodeLabel (fn (_, ElkIo.ElkNode n) =>
        case #labels n of
          lbl :: _ => SOME (#text lbl)
        | [] => SOME (#id n)) d3
      val d5 = GraphViz.withEdgeLabel (fn (_, e : ElkIo.elk_edge) =>
        case #labels e of
          lbl :: _ => SOME (#text lbl)
        | [] => NONE) d4
    in
      d5
    end

  (* ========================================================================
     5. TikZ / PGF .tex Export
     ======================================================================== *)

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
          message = "GraphIoViz.toTikz: scale must be positive and finite"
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

      val line = Pretty.text
      fun lines [] = Pretty.empty
        | lines [d] = d
        | lines (d :: ds) = Pretty.concat [d, Pretty.hardline, lines ds]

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
                val drawDoc = line (
                  "\\draw[fill=" ^ clusFillNm ^ ", draw=" ^ clusStrokeNm
                  ^ ", rounded corners=5pt, dashed, line width=0.8pt] "
                  ^ ptStr pLL ^ " rectangle " ^ ptStr pUR ^ ";")
                val lblDocs =
                  case lblOpt of
                    NONE => []
                  | SOME lg =>
                      [line ("\\node[anchor=north west, font=\\footnotesize\\bfseries, text=black] at ("
                             ^ tx (#minX bx + 4.0) ^ ", " ^ ty (#minY bx + 2.0) ^ ") {"
                             ^ escapeLatexText (#text lg) ^ "};")]
              in
                drawDoc :: (lblDocs @ acc)
              end) [] (#clusters lay)
          in
            [line "\\begin{scope}[on background layer]",
             Pretty.nest 2 (lines items),
             line "\\end{scope}"]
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
              val drawLine = line (
                "\\draw[" ^ arrowOpt ^ "draw=" ^ ecNm ^ ", line width=" ^ ew ^ "pt] "
                ^ startStr ^ segStr ^ ";")
              val juncs = List.map (fn jp =>
                line ("\\fill[" ^ ecNm ^ "] " ^ ptStr jp ^ " circle (2pt);")) (#junctionPoints eg)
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
              List.map line (contourToTikzDraw (GraphShape.outerContours (#shape ng, #box ng), fillNm, strokeNm))
            else []
          val drawAndFill =
            if isCustom then "draw=none, fill=none"
            else
              case #shape ng of
                GraphShape.Plain => "draw=none, fill=none"
              | GraphShape.Plaintext => "draw=none, fill=none"
              | GraphShape.Point => "draw=" ^ strokeNm ^ ", fill=" ^ strokeNm
              | _ => "draw=" ^ strokeNm ^ ", fill=" ^ fillNm
          val nodeLine = line (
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
            line ("\\filldraw[fill=" ^ portFillNm ^ ", draw=white, line width=0.5pt] "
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
                line ("\\node[fill=white, fill opacity=0.88, text opacity=1, inner sep=1.5pt, font=\\scriptsize"
                      ^ alignOpt ^ "] at " ^ ptStr (#anchor lg) ^ " {" ^ escapeLatexText txt ^ "};") :: acc
              end
          | GraphGeom.LabelPort _ =>
              line ("\\node[fill=white, fill opacity=0.85, text opacity=1, inner sep=1pt, font=\\tiny] at "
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
              [line ("\\node[font=\\bfseries] at (" ^ tx cx ^ ", " ^ ty topY ^ ") {" ^ escapeLatexText t ^ "};")]
            end

      val colorDefDocs = List.map (fn (nm, r, g, b) =>
        line ("\\definecolor{" ^ nm ^ "}{RGB}{" ^ Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b ^ "}"))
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
        lines [
          line ("\\begin{tikzpicture}" ^ picOpts),
          Pretty.nest 2 (lines picBody),
          line "\\end{tikzpicture}"
        ]

      val fullDoc =
        if not (#standalone opts) then tikzPic
        else
          let
            val docCls =
              if #documentClass opts = "standalone" then
                "\\documentclass[tikz,border=8pt]{standalone}"
              else "\\documentclass{" ^ #documentClass opts ^ "}"
            val preamble =
              [line docCls,
               line "\\usepackage{xcolor}",
               line "\\usepackage{tikz}",
               line "\\usepackage{amsmath,amssymb}"]
              @ (if #emitPreambleLibraries opts then
                   [line "\\usetikzlibrary{arrows.meta,shapes.geometric,shapes.symbols,backgrounds,fit,positioning,calc}"]
                 else [])
              @ (if #documentClass opts = "standalone" then []
                 else [line "\\pagestyle{empty}"])
          in
            lines (preamble @ [line "\\begin{document}", tikzPic, line "\\end{document}"])
          end
    in
      Pretty.render 120 fullDoc ^ "\n"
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
