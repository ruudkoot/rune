(* Bidirectional visual-geometry codecs between `lib/graphio` formats and
   `lib/graphviz` plus GEXF dynamic animation.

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

  (* ---- Resource caps & safe numeric bounds ---- *)

  val vizIoLimits : GraphIoLimits.limits =
    let
      val ioLim = GraphIoLimits.defaultLimits
      val gvLim = GraphVizLimits.defaultLimits
    in
      {
        maxNodes = Int.min (#maxNodes ioLim, #maxNodes gvLim),
        maxEdges = Int.min (#maxEdges ioLim, #maxEdges gvLim),
        maxDepth = #maxDepth ioLim,
        maxXmlBytes = #maxXmlBytes ioLim,
        maxAttrCount = #maxAttrCount ioLim
      }
    end

  val maxCoord : real = 1.0e7
  val maxNodeSize : real = 1.0e5
  val maxStrokeWidth : real = 500.0
  val maxLabelBytes : int = 65536
  val maxPortNameBytes : int = 4096

  (* ---- Numeric, String, and Color Helpers ---- *)

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isWs (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isWs (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun lowerAscii (s : string) : string =
    String.map (fn c =>
      if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  (* Strict ASCII integer parser: rejects SML `~`, trailing garbage, and catches Overflow. *)
  fun parseStrictInt (s0 : string) : int option =
    let
      val t = trimAscii s0
      val len = String.size t
    in
      if len = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (neg, startIdx) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            i >= len orelse (isAsciiDigit (String.sub (t, i)) andalso allDigits (i + 1))
        in
          if startIdx >= len orelse not (allDigits startIdx) then NONE
          else
            let
              val digs = String.extract (t, startIdx, NONE)
              val smlStr = if neg then "~" ^ digs else digs
            in
              (Int.fromString smlStr handle Overflow => NONE)
            end
        end
    end

  (* Strict ASCII real parser: accurately parses `"1.e5"` and `"2."`, rejects SML `~`,
     trailing garbage, non-finite values, and catches Overflow. *)
  fun parseStrictReal (s0 : string) : real option =
    let
      val t = trimAscii s0
      val len = String.size t
      fun scanDigits i =
        if i < len andalso isAsciiDigit (String.sub (t, i)) then scanDigits (i + 1) else i
    in
      if len = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (neg, i0) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, i2, hasFrac) =
            if i1 < len andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1)
              in (true, j, j > i1 + 1) end
            else (false, i1, false)
        in
          if not (hasInt orelse hasFrac) then NONE
          else
            let
              val expInfoOpt =
                if i2 = len then SOME NONE
                else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
                  let
                    val (eNeg, eStart) =
                      if i2 + 1 < len andalso String.sub (t, i2 + 1) = #"-" then (true, i2 + 2)
                      else if i2 + 1 < len andalso String.sub (t, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val eEnd = scanDigits eStart
                  in
                    if eEnd > eStart andalso eEnd = len then
                      SOME (SOME (eNeg, String.substring (t, eStart, eEnd - eStart)))
                    else NONE
                  end
                else NONE
            in
              case expInfoOpt of
                NONE => NONE
              | SOME expOpt =>
                  let
                    val buf = CharBuf.new (len + 4)
                    val () = if neg then CharBuf.pushChar (buf, #"~") else ()
                    val () =
                      if hasInt then
                        CharBuf.pushSubstring (buf, Substring.substring (t, i0, i1 - i0))
                      else CharBuf.pushChar (buf, #"0")
                    val () =
                      if hasDot then
                        (CharBuf.pushChar (buf, #".");
                         if hasFrac then
                           CharBuf.pushSubstring (buf, Substring.substring (t, i1 + 1, i2 - (i1 + 1)))
                         else CharBuf.pushChar (buf, #"0"))
                      else ()
                    val () =
                      case expOpt of
                        NONE => ()
                      | SOME (eNeg, eDigs) =>
                          (CharBuf.pushChar (buf, #"e");
                           if eNeg then CharBuf.pushChar (buf, #"~") else ();
                           CharBuf.pushString (buf, eDigs))
                    val smlStr = CharBuf.toString buf
                  in
                    case (Real.fromString smlStr handle Overflow => NONE) of
                      SOME v => if Real.isFinite v then SOME v else NONE
                    | NONE => NONE
                  end
            end
        end
    end

  fun parseOptCoord (fmt : string, ctx : string, sOpt : string option) : real option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case parseStrictReal s of
           SOME v =>
             if Real.abs v <= maxCoord then SOME v
             else GraphIoError.fail (GraphIoError.ValidationError, fmt,
               ctx ^ " coordinate out of valid range: '" ^ s ^ "'")
         | NONE =>
             GraphIoError.fail (GraphIoError.ValidationError, fmt,
               "malformed numeric value for " ^ ctx ^ ": '" ^ s ^ "'"))

  fun parseReqCoord (fmt : string, ctx : string, sOpt : string option) : real =
    case parseOptCoord (fmt, ctx, sOpt) of
      SOME v => v
    | NONE =>
        GraphIoError.fail (GraphIoError.ValidationError, fmt,
          "missing required numeric attribute " ^ ctx)

  fun parseOptNonNegReal (fmt : string, ctx : string, maxVal : real, sOpt : string option) : real option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case parseStrictReal s of
           SOME v =>
             if v >= 0.0 andalso v <= maxVal then SOME v
             else GraphIoError.fail (GraphIoError.ValidationError, fmt,
               ctx ^ " out of valid range [0, " ^ Real.toString maxVal ^ "]: '" ^ s ^ "'")
         | NONE =>
             GraphIoError.fail (GraphIoError.ValidationError, fmt,
               "malformed numeric value for " ^ ctx ^ ": '" ^ s ^ "'"))

  fun parseReqPosReal (fmt : string, ctx : string, maxVal : real, sOpt : string option) : real =
    case sOpt of
      NONE =>
        GraphIoError.fail (GraphIoError.ValidationError, fmt,
          "missing required positive numeric attribute " ^ ctx)
    | SOME s =>
        (case parseStrictReal s of
           SOME v =>
             if v > 0.0 andalso v <= maxVal then v
             else GraphIoError.fail (GraphIoError.ValidationError, fmt,
               ctx ^ " must be in (0, " ^ Real.toString maxVal ^ "]: '" ^ s ^ "'")
         | NONE =>
             GraphIoError.fail (GraphIoError.ValidationError, fmt,
               "malformed numeric value for " ^ ctx ^ ": '" ^ s ^ "'"))

  fun parseReqNonNegReal (fmt : string, ctx : string, maxVal : real, sOpt : string option) : real =
    case parseOptNonNegReal (fmt, ctx, maxVal, sOpt) of
      SOME v => v
    | NONE =>
        GraphIoError.fail (GraphIoError.ValidationError, fmt,
          "missing required numeric attribute " ^ ctx)

  fun parseOptIntStrict (fmt : string, ctx : string, sOpt : string option) : int option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case parseStrictInt s of
           SOME n => SOME n
         | NONE =>
             GraphIoError.fail (GraphIoError.ValidationError, fmt,
               "malformed integer for " ^ ctx ^ ": '" ^ s ^ "'"))

  fun finiteOr (def : real, x : real) : real =
    if Real.isFinite x then x else def

  fun finitePos (def : real, x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x else def

  fun finiteNonNeg (def : real, x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x else def

  fun safePt (p : G.point) : G.point =
    G.pt (finiteOr (0.0, #x p), finiteOr (0.0, #y p))

  fun safeBox (b : G.box) : G.box =
    let
      val x0 = finiteOr (0.0, #minX b)
      val y0 = finiteOr (0.0, #minY b)
      val x1 = finiteOr (x0, #maxX b)
      val y1 = finiteOr (y0, #maxY b)
    in
      {minX = Real.min (x0, x1), minY = Real.min (y0, y1),
       maxX = Real.max (x0, x1), maxY = Real.max (y0, y1)}
    end

  fun formatIntInf (v : IntInf.int) : string =
    if IntInf.< (v, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ v)
    else IntInf.toString v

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

  fun makeNodeBox (cx : real, cy : real, w : real, h : real, shp : GraphShape.t) : GraphGeom.node_geom =
    let
      val cx' = finiteOr (0.0, cx)
      val cy' = finiteOr (0.0, cy)
      val wPos = if Real.isFinite w andalso w > 0.0 then w else 30.0
      val hPos = if Real.isFinite h andalso h > 0.0 then h else 24.0
    in
      {
        node = 0,
        box = {
          minX = cx' - 0.5 * wPos,
          minY = cy' - 0.5 * hPos,
          maxX = cx' + 0.5 * wPos,
          maxY = cy' + 0.5 * hPos
        },
        center = G.pt (cx', cy'),
        shape = shp
      }
    end

  fun defaultFallbackNode (u : int) : GraphGeom.node_geom =
    let
      val uSafe = if u < 0 then 0 else u
      val col = uSafe mod 8
      val row = uSafe div 8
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
                  G.SegLine (_, b) => collect (rest, safePt b :: acc)
                | G.SegQuad (_, c, b) => collect (rest, safePt b :: safePt c :: acc)
                | G.SegCubic (_, c1, c2, b) => collect (rest, safePt b :: safePt c2 :: safePt c1 :: acc)
                | G.SegArc a => collect (rest, safePt (#to a) :: acc)
        in
          collect (segs, [safePt (G.segmentStart s0)])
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

  (* ---- O(N + E + C + P + L) pre-indexed layout lookup ---- *)

  type indexed_layout = {
    nodes : GraphGeom.node_geom IntMap.map,
    edges : GraphGeom.edge_geom IntMap.map,
    clusters : GraphGeom.cluster_geom IntMap.map,
    portsByNode : GraphGeom.port_geom list IntMap.map,
    portsByKey : GraphGeom.port_geom StringMap.map IntMap.map,
    nodeLabels : GraphGeom.label_geom IntMap.map,
    edgeLabels : GraphGeom.label_geom IntMap.map,
    clusterLabels : GraphGeom.label_geom IntMap.map
  }

  fun indexLayout (lay : GraphGeom.layout) : indexed_layout =
    let
      val nodes = Vector.foldr (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      val edges = Vector.foldr (fn (eg : GraphGeom.edge_geom, m) =>
        IntMap.insert (m, #edge eg, eg)) IntMap.empty (#edges lay)
      val clusters = Vector.foldr (fn (cg : GraphGeom.cluster_geom, m) =>
        IntMap.insert (m, #cluster cg, cg)) IntMap.empty (#clusters lay)
      val (portsByNode, portsByKey) =
        Vector.foldr (fn (pg : GraphGeom.port_geom, (bn, bk)) =>
          let
            val u = #node pg
            val prevList = Option.getOpt (IntMap.find (bn, u), [])
            val prevMap = Option.getOpt (IntMap.find (bk, u), StringMap.empty)
          in
            (IntMap.insert (bn, u, pg :: prevList),
             IntMap.insert (bk, u, StringMap.insert (prevMap, #port pg, pg)))
          end) (IntMap.empty, IntMap.empty) (#ports lay)
      val (nodeLabels, edgeLabels, clusterLabels) =
        Vector.foldr (fn (lg : GraphGeom.label_geom, (nl, el, cl)) =>
          case #owner lg of
            GraphGeom.LabelNode u => (IntMap.insert (nl, u, lg), el, cl)
          | GraphGeom.LabelEdge e => (nl, IntMap.insert (el, e, lg), cl)
          | GraphGeom.LabelCluster c => (nl, el, IntMap.insert (cl, c, lg))
          | GraphGeom.LabelPort _ => (nl, el, cl))
          (IntMap.empty, IntMap.empty, IntMap.empty) (#labels lay)
    in
      {
        nodes = nodes,
        edges = edges,
        clusters = clusters,
        portsByNode = portsByNode,
        portsByKey = portsByKey,
        nodeLabels = nodeLabels,
        edgeLabels = edgeLabels,
        clusterLabels = clusterLabels
      }
    end

  fun findIdxPort (idx : indexed_layout, u : Graph.node_id, pid : GraphPort.port_id) : GraphGeom.port_geom option =
    case IntMap.find (#portsByKey idx, u) of
      NONE => NONE
    | SOME pm => StringMap.find (pm, pid)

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
      val maxDepth = #maxDepth vizIoLimits
      fun pushLim s =
        let val rem = maxLabelBytes - CharBuf.length buf
        in
          if rem <= 0 then ()
          else if String.size s <= rem then CharBuf.pushString (buf, s)
          else CharBuf.pushSubstring (buf, Substring.substring (s, 0, rem))
        end
      fun walk (depth : int, xs : GraphMl.ext_node list) =
        if depth > maxDepth orelse CharBuf.length buf >= maxLabelBytes then ()
        else
          List.app (fn n =>
            if CharBuf.length buf >= maxLabelBytes then ()
            else
              case n of
                GraphMl.ExtText s => pushLim s
              | GraphMl.ExtElem el => walk (depth + 1, #children el)) xs
    in
      walk (0, nodes);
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
                  Option.getOpt (parseOptIntStrict ("GraphML", "y:Realizers/@active", yAttr (#attrs realEl, "active")), 0)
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
                  val x = Option.getOpt (parseOptCoord ("GraphML", "y:Geometry/@x", yAttr (#attrs gEl, "x")), 0.0)
                  val y = Option.getOpt (parseOptCoord ("GraphML", "y:Geometry/@y", yAttr (#attrs gEl, "y")), 0.0)
                  val w = Option.getOpt (parseOptNonNegReal ("GraphML", "y:Geometry/@width", maxNodeSize, yAttr (#attrs gEl, "width")), 40.0)
                  val h = Option.getOpt (parseOptNonNegReal ("GraphML", "y:Geometry/@height", maxNodeSize, yAttr (#attrs gEl, "height")), 24.0)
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
                 parseOptNonNegReal ("GraphML", "y:BorderStyle/@width", maxStrokeWidth, yAttr (#attrs bEl, "width")))
          val (lblTxtOpt, lblBoxOpt) =
            case findYChild (ch, "NodeLabel") of
              NONE => (NONE, NONE)
            | SOME lEl =>
                let
                  val txt = extNodeText (#children lEl)
                  val txtOpt = if txt = "" then NONE else SOME txt
                  val lxOpt = parseOptCoord ("GraphML", "y:NodeLabel/@x", yAttr (#attrs lEl, "x"))
                  val lyOpt = parseOptCoord ("GraphML", "y:NodeLabel/@y", yAttr (#attrs lEl, "y"))
                  val lwOpt = parseOptNonNegReal ("GraphML", "y:NodeLabel/@width", maxNodeSize, yAttr (#attrs lEl, "width"))
                  val lhOpt = parseOptNonNegReal ("GraphML", "y:NodeLabel/@height", maxNodeSize, yAttr (#attrs lEl, "height"))
                  val bxOpt =
                    case (txtOpt, geomOpt) of
                      (SOME t, SOME ng) =>
                        let
                          val baseB = #box ng
                          val lx = case lxOpt of SOME dx => #minX baseB + dx | NONE => #minX baseB
                          val ly = case lyOpt of SOME dy => #minY baseB + dy | NONE => #minY baseB
                          val lw = Option.getOpt (lwOpt, #maxX baseB - #minX baseB)
                          val lh = Option.getOpt (lhOpt, #maxY baseB - #minY baseB)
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
                    List.rev acc @ polyLineToSegments (pCur :: rem @ [endPt])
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
                    val sx0 = Option.getOpt (parseOptCoord ("GraphML", "y:Path/@sx", yAttr (#attrs pEl, "sx")), 0.0)
                    val sy0 = Option.getOpt (parseOptCoord ("GraphML", "y:Path/@sy", yAttr (#attrs pEl, "sy")), 0.0)
                    val tx0 = Option.getOpt (parseOptCoord ("GraphML", "y:Path/@tx", yAttr (#attrs pEl, "tx")), 0.0)
                    val ty0 = Option.getOpt (parseOptCoord ("GraphML", "y:Path/@ty", yAttr (#attrs pEl, "ty")), 0.0)
                    val ptElems = findYChildren (#children pEl, "Point")
                    val pList = List.map (fn ptEl =>
                      let
                        val px = parseReqCoord ("GraphML", "y:Point/@x", yAttr (#attrs ptEl, "x"))
                        val py = parseReqCoord ("GraphML", "y:Point/@y", yAttr (#attrs ptEl, "y"))
                      in
                        G.pt (px, py)
                      end) ptElems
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
                   parseOptNonNegReal ("GraphML", "y:LineStyle/@width", maxStrokeWidth, yAttr (#attrs lEl, "width")))
            val (lblTxtOpt, lblBoxOpt) =
              case findYChild (ch, "EdgeLabel") of
                NONE => (NONE, NONE)
              | SOME eEl =>
                  let
                    val txt = extNodeText (#children eEl)
                    val txtOpt = if txt = "" then NONE else SOME txt
                    val lwOpt = parseOptNonNegReal ("GraphML", "y:EdgeLabel/@width", maxNodeSize, yAttr (#attrs eEl, "width"))
                    val lhOpt = parseOptNonNegReal ("GraphML", "y:EdgeLabel/@height", maxNodeSize, yAttr (#attrs eEl, "height"))
                    val lxOpt = parseOptCoord ("GraphML", "y:EdgeLabel/@x", yAttr (#attrs eEl, "x"))
                    val lyOpt = parseOptCoord ("GraphML", "y:EdgeLabel/@y", yAttr (#attrs eEl, "y"))
                    val bxOpt =
                      case txtOpt of
                        NONE => NONE
                      | SOME t =>
                          let
                            val midPt = G.pt (0.5 * (#x pStart + #x pEnd), 0.5 * (#y pStart + #y pEnd))
                            val lw = Option.getOpt (lwOpt, 30.0)
                            val lh = Option.getOpt (lhOpt, 14.0)
                            val lx = Option.getOpt (lxOpt, #x midPt - 0.5 * lw)
                            val ly = Option.getOpt (lyOpt, #y midPt - 0.5 * lh)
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

  fun extractYfilesInternal (doc : GraphMl.document) =
    let
      val {graph, hierarchy, clusterMap, keys, ...} = GraphMl.toGraphWithLimits vizIoLimits doc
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
            if cid > 0 andalso cid < GraphHierarchy.clusterCount hierarchy then SOME cid else NONE
        | NONE =>
            if u < GraphHierarchy.nodeCount hierarchy then
              let val cid = GraphHierarchy.nodeCluster (hierarchy, u)
              in if cid > 0 then SOME cid else NONE end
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
      val anyHasGeomRef = ref false

      val () = Graph.foldNodes (fn (u, nl : GraphMl.node_payload, ()) =>
        case findNodeGraphicsXml (nodeKeys, #data nl) of
          NONE => nodeStylesRev := (u, defaultNodeStyle) :: !nodeStylesRev
        | SOME xs =>
            let
              val parsed = parseYNodeGraphics (u, xs)
              val () =
                case #geom parsed of
                  SOME ng => (anyHasGeomRef := true; Array.update (nodeGeomsArr, u, ng))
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
      ({
        graph = graph,
        hierarchy = hierarchy,
        layout = lay,
        nodeStyles = List.rev (!nodeStylesRev),
        edgeStyles = List.rev (!edgeStylesRev)
      }, !anyHasGeomRef)
    end

  fun extractYfiles (doc : GraphMl.document) =
    #1 (extractYfilesInternal doc)

  fun yfilesToDiagram (doc : GraphMl.document) : (GraphMl.node_payload, GraphMl.edge_payload) GraphViz.diagram =
    let
      val ({graph, hierarchy, layout, nodeStyles, edgeStyles}, anyHasGeom) = extractYfilesInternal doc
      val idxLay = indexLayout layout
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles
      val d0 = GraphViz.diagram graph
      val d1 =
        if GraphHierarchy.clusterCount hierarchy > 1 then
          GraphViz.withClusters hierarchy d0
        else d0
      val d2 =
        if anyHasGeom andalso Vector.length (#nodes layout) > 0 then
          GraphViz.withLayout (GraphViz.LayoutFixed layout) d1
        else d1
      val d3 = GraphViz.withNodeShape (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#shape st, GraphShape.RoundedBox)
        | NONE => GraphShape.RoundedBox) d2
      val d4 = GraphViz.withNodeSize (fn (u, _) =>
        case IntMap.find (#nodes idxLay, u) of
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
      val d11 =
        if IntMap.isEmpty (#clusterLabels idxLay) then d10
        else
          GraphViz.withClusterLabel (fn cid =>
            Option.map #text (IntMap.find (#clusterLabels idxLay, cid))) d10
    in
      d11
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

  fun buildYNodeGraphics (ng : GraphGeom.node_geom, lblOpt : GraphGeom.label_geom option,
                          fallbackLblTxt : string option, isGroup : bool,
                          fillHex : string, fillTransparent : bool,
                          strokeHex : string, strokeW : real) : GraphMl.ext_node =
    let
      val bx = safeBox (#box ng)
      val w = Real.max (1.0, #maxX bx - #minX bx)
      val h = Real.max (1.0, #maxY bx - #minY bx)
      val sw = finitePos (1.0, strokeW)
      val geomEl = mkYElem ("Geometry", [
        mkYAttr ("x", formatReal (#minX bx)),
        mkYAttr ("y", formatReal (#minY bx)),
        mkYAttr ("width", formatReal w),
        mkYAttr ("height", formatReal h)
      ], [])
      val fillEl = mkYElem ("Fill", [
        mkYAttr ("color", fillHex),
        mkYAttr ("transparent", if fillTransparent then "true" else "false")
      ], [])
      val borderEl = mkYElem ("BorderStyle", [
        mkYAttr ("color", strokeHex),
        mkYAttr ("type", if isGroup then "dashed" else "line"),
        mkYAttr ("width", formatReal sw)
      ], [])
      val shapeEl = mkYElem ("Shape", [mkYAttr ("type", shapeToYfilesName (#shape ng))], [])
      val lblEls =
        case lblOpt of
          SOME lg =>
            let val lbx = safeBox (#box lg)
            in
              [mkYElem ("NodeLabel", [
                mkYAttr ("x", formatReal (#minX lbx - #minX bx)),
                mkYAttr ("y", formatReal (#minY lbx - #minY bx)),
                mkYAttr ("width", formatReal (Real.max (4.0, #maxX lbx - #minX lbx))),
                mkYAttr ("height", formatReal (Real.max (4.0, #maxY lbx - #minY lbx)))
              ], [GraphMl.ExtText (#text lg)])]
            end
        | NONE =>
            (case fallbackLblTxt of
               SOME txt =>
                 [mkYElem ("NodeLabel", [
                   mkYAttr ("x", "0.0"),
                   mkYAttr ("y", "0.0"),
                   mkYAttr ("width", formatReal (Real.max (4.0, w))),
                   mkYAttr ("height", formatReal (Real.max (4.0, h)))
                 ], [GraphMl.ExtText txt])]
             | NONE => [])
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
        | collect ([(_, c1, c2, _)], acc) = List.rev (safePt c2 :: safePt c1 :: acc)
        | collect ((_, c1, c2, pEnd) :: rest, acc) =
            collect (rest, safePt pEnd :: safePt c2 :: safePt c1 :: acc)
    in
      collect (cubics, [])
    end

  fun buildYEdgeGraphics (eg : GraphGeom.edge_geom, srcCenter : G.point, dstCenter : G.point,
                          lblOpt : GraphGeom.label_geom option, fallbackLblTxt : string option,
                          isDirected : bool, strokeHex : string, strokeW : real) : GraphMl.ext_node =
    let
      val sc = safePt srcCenter
      val dc = safePt dstCenter
      val segs = #segments eg
      val isCurved = segmentsAreCurved segs
      val (pStart, pEnd) =
        case segs of
          [] => (sc, dc)
        | s0 :: _ => (safePt (G.segmentStart s0), safePt (G.segmentEnd (List.last segs)))
      val sx = #x pStart - #x sc
      val sy = #y pStart - #y sc
      val tx = #x pEnd - #x dc
      val ty = #y pEnd - #y dc
      val pts =
        if isCurved then segmentsToYBezierPoints segs
        else if not (List.null (#bendPoints eg)) then List.map safePt (#bendPoints eg)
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
      val sw = finitePos (1.0, strokeW)
      val lineEl = mkYElem ("LineStyle", [
        mkYAttr ("color", strokeHex),
        mkYAttr ("type", "line"),
        mkYAttr ("width", formatReal sw)
      ], [])
      val arrowsEl = mkYElem ("Arrows", [
        mkYAttr ("source", "none"),
        mkYAttr ("target", if isDirected then "standard" else "none")
      ], [])
      val lblEls =
        case lblOpt of
          SOME lg =>
            let val lbx = safeBox (#box lg)
            in
              [mkYElem ("EdgeLabel", [
                mkYAttr ("x", formatReal (#minX lbx)),
                mkYAttr ("y", formatReal (#minY lbx)),
                mkYAttr ("width", formatReal (Real.max (4.0, #maxX lbx - #minX lbx))),
                mkYAttr ("height", formatReal (Real.max (4.0, #maxY lbx - #minY lbx)))
              ], [GraphMl.ExtText (#text lg)])]
            end
        | NONE =>
            (case fallbackLblTxt of
               SOME txt =>
                 let val mid = G.pt (0.5 * (#x pStart + #x pEnd), 0.5 * (#y pStart + #y pEnd))
                 in
                   [mkYElem ("EdgeLabel", [
                     mkYAttr ("x", formatReal (#x mid - 12.0)),
                     mkYAttr ("y", formatReal (#y mid - 7.0)),
                     mkYAttr ("width", "24.0"),
                     mkYAttr ("height", "14.0")
                   ], [GraphMl.ExtText txt])]
                 end
             | NONE => [])
      val tagName = if isCurved then "BezierEdge" else "PolyLineEdge"
    in
      mkYElem (tagName, [], [pathEl, lineEl, arrowsEl] @ lblEls)
    end

  fun extractExistingYNodeMeta (nodeKeys : string list, entries : GraphMl.data_entry list)
      : {fillHex : string, fillTransparent : bool, strokeHex : string, strokeW : real, labelTxt : string option} =
    let
      val def = {fillHex = "#ECEFF4", fillTransparent = false, strokeHex = "#2E3440", strokeW = 1.0, labelTxt = NONE}
    in
      case findNodeGraphicsXml (nodeKeys, entries) of
        NONE => def
      | SOME xs =>
          (case unwrapYNodeElem xs of
             NONE => def
           | SOME (_, el) =>
               let
                 val ch = #children el
                 val (fillHex, fillTransparent) =
                   case findYChild (ch, "Fill") of
                     SOME fEl =>
                       let
                         val tr = Option.map lowerAscii (yAttr (#attrs fEl, "transparent")) = SOME "true"
                         val hex =
                           case Option.mapPartial parseColorOpt (yAttr (#attrs fEl, "color")) of
                             SOME c => Color.toHex6 c
                           | NONE => "#ECEFF4"
                       in
                         (hex, tr)
                       end
                   | NONE => ("#ECEFF4", false)
                 val (strokeHex, strokeW) =
                   case findYChild (ch, "BorderStyle") of
                     SOME bEl =>
                       (case Option.mapPartial parseColorOpt (yAttr (#attrs bEl, "color")) of
                          SOME c => Color.toHex6 c
                        | NONE => "#2E3440",
                        case Option.mapPartial parseStrictReal (yAttr (#attrs bEl, "width")) of
                          SOME w => if w > 0.0 andalso w <= maxStrokeWidth then w else 1.0
                        | NONE => 1.0)
                   | NONE => ("#2E3440", 1.0)
                 val lblTxt =
                   case findYChild (ch, "NodeLabel") of
                     SOME lEl =>
                       let val t = extNodeText (#children lEl)
                       in if t = "" then NONE else SOME t end
                   | NONE => NONE
               in
                 {fillHex = fillHex, fillTransparent = fillTransparent,
                  strokeHex = strokeHex, strokeW = strokeW, labelTxt = lblTxt}
               end)
    end

  fun extractExistingYEdgeMeta (edgeKeys : string list, entries : GraphMl.data_entry list)
      : {strokeHex : string, strokeW : real, labelTxt : string option} =
    let
      val def = {strokeHex = "#3B4252", strokeW = 1.0, labelTxt = NONE}
    in
      case findEdgeGraphicsXml (edgeKeys, entries) of
        NONE => def
      | SOME xs =>
          (case List.find (fn n =>
                  isYfilesElem "PolyLineEdge" n orelse isYfilesElem "BezierEdge" n
                  orelse isYfilesElem "SplineEdge" n orelse isYfilesElem "GenericEdge" n) xs of
             SOME (GraphMl.ExtElem el) =>
               let
                 val ch = #children el
                 val (strokeHex, strokeW) =
                   case findYChild (ch, "LineStyle") of
                     SOME lEl =>
                       (case Option.mapPartial parseColorOpt (yAttr (#attrs lEl, "color")) of
                          SOME c => Color.toHex6 c
                        | NONE => "#3B4252",
                        case Option.mapPartial parseStrictReal (yAttr (#attrs lEl, "width")) of
                          SOME w => if w > 0.0 andalso w <= maxStrokeWidth then w else 1.0
                        | NONE => 1.0)
                   | NONE => ("#3B4252", 1.0)
                 val lblTxt =
                   case findYChild (ch, "EdgeLabel") of
                     SOME eEl =>
                       let val t = extNodeText (#children eEl)
                       in if t = "" then NONE else SOME t end
                   | NONE => NONE
               in
                 {strokeHex = strokeHex, strokeW = strokeW, labelTxt = lblTxt}
               end
           | _ => def)
    end

  fun injectYfiles (doc : GraphMl.document, lay : GraphGeom.layout) : GraphMl.document =
    let
      (* Validate GraphML references, duplicate IDs, nesting depth, and GraphVizLimits *)
      val {clusterMap, ...} = GraphMl.toGraphWithLimits vizIoLimits doc
      val idxLay = indexLayout lay

      val groupClusterTbl : GraphHierarchy.cluster_id StringTable.table = StringTable.new 16
      val () = List.app (fn (cid, idOpt) =>
        if cid > 0 then
          case idOpt of
            SOME s => StringTable.insert (groupClusterTbl, s, cid)
          | NONE => ()
        else ()) clusterMap

      val keys0 = #keys doc
      val existingNodeKeys = List.mapPartial (fn (k : GraphMl.key_def) =>
        if #yfilesType k = SOME "nodegraphics" then SOME (#id k) else NONE) keys0
      val existingEdgeKeys = List.mapPartial (fn (k : GraphMl.key_def) =>
        if #yfilesType k = SOME "edgegraphics" then SOME (#id k) else NONE) keys0
      val nodeKeyId =
        case existingNodeKeys of k :: _ => k | [] => "d_yfiles_node"
      val edgeKeyId =
        case existingEdgeKeys of k :: _ => k | [] => "d_yfiles_edge"
      val keys1 =
        (if List.exists (fn (k : GraphMl.key_def) => #id k = nodeKeyId) keys0 then []
         else [{id = nodeKeyId, domain = GraphMl.ForNode, attrName = "nodegraphics",
                attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "nodegraphics"}])
        @ (if List.exists (fn (k : GraphMl.key_def) => #id k = edgeKeyId) keys0 then []
           else [{id = edgeKeyId, domain = GraphMl.ForEdge, attrName = "edgegraphics",
                  attrType = GraphMl.AttrString, defaultVal = NONE, yfilesType = SOME "edgegraphics"}])
        @ keys0

      (* Pass 1: assign dense node IDs and record all node centers across ALL graphs *)
      val nodeIdTbl : int StringTable.table = StringTable.new 32
      val nodeCenterTbl : G.point StringTable.table = StringTable.new 32
      val nextN = ref 0

      fun indexGraph (depth : int, GraphMl.GraphDef g) : unit =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
          fun indexNode (GraphMl.NodeDef n) =
            let
              val u = !nextN
              val () = nextN := u + 1
              val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
            in
              StringTable.insert (nodeIdTbl, #id n, u);
              StringTable.insert (nodeCenterTbl, #id n, safePt (#center ng));
              case #subgraph n of
                NONE => ()
              | SOME sg => indexGraph (depth + 1, sg)
            end
        in
          List.app indexNode (#nodes g)
        end

      val () = List.app (fn g => indexGraph (1, g)) (#graphs doc)

      (* Pass 2: inject geometry into nodes and edges while preserving existing styles & labels *)
      val nextE = ref 0

      fun upsertData (targetKey : string, xmlNode : GraphMl.ext_node, entries : GraphMl.data_entry list) =
        let
          val entry : GraphMl.data_entry = {key = targetKey, value = GraphMl.DataXml [xmlNode]}
          val rest = List.filter (fn (d : GraphMl.data_entry) => #key d <> targetKey) entries
        in
          entry :: rest
        end

      fun mapGraph (depth : int, GraphMl.GraphDef g) : GraphMl.graph_def =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
          val defDir = (#edgeDefault g <> GraphMl.Undirected)
          val nodes' = List.map (fn n => mapNode (depth, n)) (#nodes g)
          val edges' = List.map (fn e => mapEdge (defDir, e)) (#edges g)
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
      and mapNode (depth : int, GraphMl.NodeDef n) : GraphMl.node_def =
        let
          val u = Option.getOpt (StringTable.find (nodeIdTbl, #id n), 0)
          val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
          val isGrp = Option.isSome (#subgraph n)
          val lblOpt =
            case IntMap.find (#nodeLabels idxLay, u) of
              SOME lg => SOME lg
            | NONE =>
                if isGrp then
                  Option.mapPartial (fn cid => IntMap.find (#clusterLabels idxLay, cid))
                    (StringTable.find (groupClusterTbl, #id n))
                else NONE
          val prevMeta = extractExistingYNodeMeta (existingNodeKeys, #data n)
          val yNode = buildYNodeGraphics (
            ng, lblOpt, #labelTxt prevMeta, isGrp,
            #fillHex prevMeta, #fillTransparent prevMeta, #strokeHex prevMeta, #strokeW prevMeta)
          val data' = upsertData (nodeKeyId, yNode, #data n)
          val sub' = Option.map (fn sg => mapGraph (depth + 1, sg)) (#subgraph n)
        in
          GraphMl.NodeDef {
            id = #id n,
            desc = #desc n,
            data = data',
            ports = #ports n,
            subgraph = sub'
          }
        end
      and mapEdge (defDir : bool, e : GraphMl.edge_def) : GraphMl.edge_def =
        let
          val eid = !nextE
          val () = nextE := eid + 1
          val isDir = Option.getOpt (#directed e, defDir)
          val srcC = Option.getOpt (StringTable.find (nodeCenterTbl, #source e), G.origin)
          val dstC = Option.getOpt (StringTable.find (nodeCenterTbl, #target e), G.origin)
          val eg =
            case IntMap.find (#edges idxLay, eid) of
              SOME g => g
            | NONE => {
                edge = eid,
                segments = [G.SegLine (srcC, dstC)],
                bendPoints = [],
                junctionPoints = [],
                srcPort = #sourcePort e,
                dstPort = #targetPort e
              }
          val lblOpt = IntMap.find (#edgeLabels idxLay, eid)
          val prevMeta = extractExistingYEdgeMeta (existingEdgeKeys, #data e)
          val yEdge = buildYEdgeGraphics (
            eg, srcC, dstC, lblOpt, #labelTxt prevMeta, isDir,
            #strokeHex prevMeta, #strokeW prevMeta)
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

      val graphs' = List.map (fn g => mapGraph (1, g)) (#graphs doc)
    in
      {keys = keys1, data = #data doc, desc = #desc doc, graphs = graphs'}
    end

  fun toYfilesGraphMl {id, graph, hierarchy, nodeLabel, edgeLabel} (cg : GraphViz.compiled_graph) : GraphMl.document =
    let
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Graph.nodeCount graph)
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount graph)
      val lay = #layout cg
      val idxLay = indexLayout lay
      val gMl = Graph.mapNodes (fn (u, nd) =>
        let
          val lblOpt = nodeLabel (u, nd)
          val mlId = "n" ^ Int.toString u
          val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
          val lblGeomOpt =
            case lblOpt of
              SOME s => SOME {
                owner = GraphGeom.LabelNode u, text = s,
                box = #box ng, anchor = #center ng, angleRad = 0.0, followPath = NONE
              }
            | NONE => IntMap.find (#nodeLabels idxLay, u)
          val yN = buildYNodeGraphics (ng, lblGeomOpt, NONE, false, "#ECEFF4", false, "#2E3440", 1.0)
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
          val isDir = Graph.edgeDirected (graph, eid)
          val srcC = case IntMap.find (#nodes idxLay, u) of SOME ng => #center ng | NONE => G.origin
          val dstC = case IntMap.find (#nodes idxLay, v) of SOME ng => #center ng | NONE => G.origin
          val eg =
            case IntMap.find (#edges idxLay, eid) of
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
            | NONE => IntMap.find (#edgeLabels idxLay, eid)
          val yE = buildYEdgeGraphics (eg, srcC, dstC, lblGeomOpt, NONE, isDir, "#3B4252", 1.0)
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
          let
            val rest = String.extract (s, 8, NONE)
            val headPart =
              case String.fields (fn c => c = #"_") rest of
                h :: _ => h
              | [] => ""
          in
            parseStrictInt headPart
          end
        else NONE
      fun patchClusterGraph (depth : int, GraphMl.GraphDef g) =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
        in
          GraphMl.GraphDef {
            id = #id g,
            edgeDefault = #edgeDefault g,
            desc = #desc g,
            data = #data g,
            nodes = List.map (fn n => patchClusterNode (depth, n)) (#nodes g),
            edges = #edges g,
            hyperedges = #hyperedges g
          }
        end
      and patchClusterNode (depth : int, GraphMl.NodeDef n) =
        let
          val data' =
            case (findNodeGraphicsXml (["d_yfiles_node"], #data n), parseClusterSuffix (#id n)) of
              (NONE, SOME cid) =>
                let
                  val bx =
                    case IntMap.find (#clusters idxLay, cid) of
                      SOME cg => safeBox (#box cg)
                    | NONE => {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 80.0}
                  val ng : GraphGeom.node_geom = {
                    node = cid,
                    box = bx,
                    center = G.boxCenter bx,
                    shape = GraphShape.RoundedBox
                  }
                  val lblOpt = IntMap.find (#clusterLabels idxLay, cid)
                  val yGrp = buildYNodeGraphics (ng, lblOpt, NONE, true, "#F7F9FC", false, "#A5B2C6", 1.0)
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
            subgraph = Option.map (fn sg => patchClusterGraph (depth + 1, sg)) (#subgraph n)
          }
        end
    in
      {
        keys = #keys doc0,
        data = #data doc0,
        desc = #desc doc0,
        graphs = List.map (fn g => patchClusterGraph (1, g)) (#graphs doc0)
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

  fun parseGexfRgbChannel (name : string, sOpt : string option) : int =
    case sOpt of
      NONE =>
        GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
          "viz:color missing required channel @" ^ name)
    | SOME s =>
        (case parseStrictInt s of
           SOME v =>
             if v >= 0 andalso v <= 255 then v
             else GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
               "viz:color/@" ^ name ^ " out of [0, 255]: '" ^ s ^ "'")
         | NONE =>
             GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
               "malformed integer for viz:color/@" ^ name ^ ": '" ^ s ^ "'"))

  fun parseGexfVizColor (attrs : Gexf.ext_attr list) : Color.t =
    let
      val rOpt = gexfExtAttr (attrs, "r")
      val gOpt = gexfExtAttr (attrs, "g")
      val bOpt = gexfExtAttr (attrs, "b")
      val hexOpt = gexfExtAttr (attrs, "hex")
      val aOpt =
        case gexfExtAttr (attrs, "a") of
          NONE => NONE
        | SOME aStr =>
            (case parseStrictReal aStr of
               SOME v =>
                 if v >= 0.0 andalso v <= 1.0 then SOME v
                 else GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
                   "viz:color/@a out of [0.0, 1.0]: '" ^ aStr ^ "'")
             | NONE =>
                 GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
                   "malformed float for viz:color/@a: '" ^ aStr ^ "'"))
    in
      case (rOpt, gOpt, bOpt, hexOpt) of
        (NONE, NONE, NONE, SOME hs) =>
          (case parseColorOpt hs of
             SOME c => (case aOpt of SOME a => Color.withAlpha a c | NONE => c)
           | NONE => GraphIoError.fail (GraphIoError.ValidationError, "GEXF",
               "malformed viz:color/@hex: '" ^ hs ^ "'"))
      | _ =>
          let
            val r = parseGexfRgbChannel ("r", rOpt)
            val g = parseGexfRgbChannel ("g", gOpt)
            val b = parseGexfRgbChannel ("b", bOpt)
            val a = Option.getOpt (aOpt, 1.0)
          in
            Color.fromRgba8 (r, g, b, a)
          end
    end

  fun parseGexfNodeExtensions (u : Graph.node_id, labelOpt : string option, exts : Gexf.ext_elem list) : {
        geom : GraphGeom.node_geom,
        hasPos : bool,
        style : node_style
      } =
    let
      val posOpt =
        case List.find (isGexfVizElem "position") exts of
          SOME el =>
            let
              val x = parseReqCoord ("GEXF", "viz:position/@x", gexfExtAttr (#attrs el, "x"))
              val y = parseReqCoord ("GEXF", "viz:position/@y", gexfExtAttr (#attrs el, "y"))
              val _ = parseOptCoord ("GEXF", "viz:position/@z", gexfExtAttr (#attrs el, "z"))
            in
              SOME (x, y)
            end
        | NONE => NONE
      val sizeOpt =
        case List.find (isGexfVizElem "size") exts of
          SOME el => SOME (parseReqPosReal ("GEXF", "viz:size/@value", maxNodeSize, gexfExtAttr (#attrs el, "value")))
        | NONE => NONE
      val colorOpt =
        case List.find (isGexfVizElem "color") exts of
          SOME el => SOME (parseGexfVizColor (#attrs el))
        | NONE => NONE
      val shapeOpt =
        case List.find (isGexfVizElem "shape") exts of
          SOME el => Option.mapPartial shapeFromFormatName (gexfExtAttr (#attrs el, "value"))
        | NONE => NONE
      val shp = Option.getOpt (shapeOpt, GraphShape.Circle)
      val sz = Option.getOpt (sizeOpt, 24.0)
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

  fun parseGexfEdgeViz (exts : Gexf.ext_elem list) : Color.t option * real option =
    let
      val colOpt =
        case List.find (isGexfVizElem "color") exts of
          SOME el => SOME (parseGexfVizColor (#attrs el))
        | NONE => NONE
      val thickOpt =
        case List.find (isGexfVizElem "thickness") exts of
          SOME el =>
            SOME (parseReqNonNegReal ("GEXF", "viz:thickness/@value", maxStrokeWidth, gexfExtAttr (#attrs el, "value")))
        | NONE => NONE
    in
      (colOpt, thickOpt)
    end

  fun extractGexfViz (doc : Gexf.document) =
    let
      val {graph, hierarchy, ...} = Gexf.toGraphWithLimits vizIoLimits doc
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
          val (colOpt, thickOpt) = parseGexfEdgeViz (#extensions ed)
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

  fun stripGexfViz (stripColor : bool, exts : Gexf.ext_elem list) : Gexf.ext_elem list =
    List.filter (fn el =>
      not (isGexfVizElem "position" el orelse isGexfVizElem "size" el
           orelse isGexfVizElem "shape" el
           orelse (stripColor andalso isGexfVizElem "color" el))) exts

  fun buildNodeVizExts (ng : GraphGeom.node_geom, zStr : string, fillOpt : Color.t option) : Gexf.ext_elem list =
    let
      val bx = safeBox (#box ng)
      val c = safePt (#center ng)
      val sz = G.boxSize bx
      val avgSz = finitePos (24.0, 0.5 * (#width sz + #height sz))
      val posEl = mkGexfVizElem ("position", [
        ("x", formatReal (#x c)),
        ("y", formatReal (#y c)),
        ("z", zStr)
      ])
      val sizeEl = mkGexfVizElem ("size", [("value", formatReal avgSz)])
      val shapeEl = mkGexfVizElem ("shape", [("value", shapeToGexfName (#shape ng))])
      val colorEls =
        case fillOpt of
          NONE => []
        | SOME col =>
            let
              val s8 = Color.toSrgb8 col
              val a = Real.max (0.0, Real.min (1.0, finiteOr (1.0, Color.alpha col)))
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
      (* Validate GEXF references, duplicate IDs, parent cycles, depth, and GraphVizLimits *)
      val {nodeIds, ...} = Gexf.toGraphWithLimits vizIoLimits doc
      val idTbl : int StringTable.table = StringTable.new (Int.max (16, List.length nodeIds))
      val () = List.app (fn (s, u) => StringTable.insert (idTbl, s, u)) nodeIds
      val idxLay = indexLayout lay

      fun walkNode (depth : int, Gexf.GexfNode n) : Gexf.node_def =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
          val u = Option.getOpt (StringTable.find (idTbl, #id n), 0)
          val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
          val existingZ =
            case List.find (isGexfVizElem "position") (#extensions n) of
              SOME el =>
                (case Option.mapPartial parseStrictReal (gexfExtAttr (#attrs el, "z")) of
                   SOME zv => formatReal zv
                 | NONE => "0.0")
            | NONE => "0.0"
          val fillOpt = nodeFill u
          val exts' = stripGexfViz (Option.isSome fillOpt, #extensions n) @ buildNodeVizExts (ng, existingZ, fillOpt)
          val ch' = List.map (fn ch => walkNode (depth + 1, ch)) (#children n)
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
      val nodes' = List.map (fn n => walkNode (1, n)) (#nodes g)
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
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Graph.nodeCount graph)
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount graph)
      val idxLay = indexLayout (#layout cg)
      val g2 = Graph.mapNodes (fn (u, nd) =>
        let
          val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
          val exts = buildNodeVizExts (ng, "0.0", nodeColor (u, nd))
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
      val idxLay = indexLayout layout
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
        case IntMap.find (#nodes idxLay, u) of
          SOME ng => G.boxSize (#box ng)
        | NONE => {width = 24.0, height = 24.0}) d3
      val d5 = GraphViz.withNodeFill (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#fill st, #nodeFill GraphTheme.gephi)
        | NONE => #nodeFill GraphTheme.gephi) d4
      val d6 = GraphViz.withNodeLabel (fn (_, nl) =>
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
            if Real.isFinite w andalso w > 0.0 andalso w <= maxNodeSize
               andalso Real.isFinite h andalso h > 0.0 andalso h <= maxNodeSize then (w, h)
            else raise GraphError.GraphError {
              code = GraphError.InvalidArgument,
              message = "GraphIoViz.gexfDynamicFrames: sizePt must be positive, finite, and bounded"
            }
        | NONE => (360.0, 240.0)

      val dyn = Gexf.toDynamicWithLimits vizIoLimits doc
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
      val (tMin, tMax) =
        let
          val finiteTs = List.filter Real.isFinite rawTimes
        in
          case finiteTs of
            [] => (0.0, 0.0)
          | t0 :: rest =>
              List.foldl (fn (x, (lo, hi)) => (Real.min (lo, x), Real.max (hi, x))) (t0, t0) rest
        end

      (* Validate static viz:* attributes and precompute per-node styles *)
      val {nodeStyles, ...} = extractGexfViz doc
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles

      (* Lazily compute and memoize only the keyframe timestamps actually needed by the requested frames *)
      val layoutCache : GraphGeom.layout StringTable.table = StringTable.new (Int.min (256, frames * 2 + 8))
      val prevLayR = ref (NONE : GraphGeom.layout option)

      fun timeKey (t : real) : string =
        if Real.== (t, 0.0) then "0.0" else Real.toString t

      fun layoutAt (t : real) : GraphGeom.layout =
        let
          val key = timeKey t
        in
          case StringTable.find (layoutCache, key) of
            SOME cached => cached
          | NONE =>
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
                      val d6 = GraphViz.withNodeLabel (fn (_, nl : Gexf.node_payload) =>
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
                StringTable.insert (layoutCache, key, lay);
                lay
              end
        end

      fun renderFrameAt (t : real) : Draw.scene =
        let
          val lay = GraphAnim.interpolateDynamic morph t (dyn, layoutAt)
          val gSnap = GraphDynamic.snapshotAt t dyn
          val snapEdgeStyleMap =
            List.foldl (fn ((eid, info), m) =>
              let val (colOpt, thickOpt) = parseGexfEdgeViz (#extensions (#data info))
              in IntMap.insert (m, eid, (colOpt, thickOpt)) end)
              IntMap.empty (Graph.edges gSnap)
          val margin = 12.0
          val fitted =
            if Vector.length (#nodes lay) = 0 then lay
            else GraphGeom.fitToBox (
              {minX = margin, minY = margin, maxX = Real.max (margin + 10.0, wPt - margin), maxY = Real.max (margin + 10.0, hPt - margin)},
              {marginPt = 0.0, preserveAspect = true}) lay
          val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
            let
              val (colOpt, thickOpt) =
                Option.getOpt (IntMap.find (snapEdgeStyleMap, #edge eg), (NONE, NONE))
              val col = Option.getOpt (colOpt, #edgeStroke theme)
              val lw = Option.getOpt (thickOpt, #edgeWidthPt theme)
              val edgeSty : DrawPath.stroke_style = {
                widthPt = if lw > 0.0 then lw else #edgeWidthPt theme,
                cap = DrawPath.CapRound, join = DrawPath.JoinRound,
                dash = #edgeDash theme, dashOffset = 0.0
              }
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
            else
              let
                val s = Real.fromInt i / Real.fromInt (frames - 1)
                val span = tMax - tMin
              in
                if Real.isFinite span then tMin + span * s
                else tMin * (1.0 - s) + tMax * s
              end
        in
          renderFrameAt t
        end)
    end

  (* ========================================================================
     3. GML graphics (x/y/w/h/type/fill/Line)
     ======================================================================== *)

  fun validateGmlRealAttr (ctx : string, gks : (string * Gml.value) list, key : string,
                           minVal : real, maxVal : real) : real option =
    case Gml.findAttr (key, gks) of
      NONE => NONE
    | SOME (Gml.GmlReal r) =>
        if Real.isFinite r andalso r >= minVal andalso r <= maxVal then SOME r
        else GraphIoError.fail (GraphIoError.ValidationError, "GML",
          ctx ^ "." ^ key ^ " out of valid range")
    | SOME (Gml.GmlInt n) =>
        let val r = Real.fromLargeInt n
        in
          if Real.isFinite r andalso r >= minVal andalso r <= maxVal then SOME r
          else GraphIoError.fail (GraphIoError.ValidationError, "GML",
            ctx ^ "." ^ key ^ " out of valid range")
        end
    | SOME _ =>
        GraphIoError.fail (GraphIoError.ValidationError, "GML",
          ctx ^ "." ^ key ^ " must be numeric")

  fun extractGmlGraphicsInternal (doc : Gml.document) =
    let
      val {graph, ...} = Gml.toGraphWithLimits vizIoLimits doc
      val nNodes = Graph.nodeCount graph
      val nodeGeomsArr = Array.tabulate (nNodes, defaultFallbackNode)
      val nodeStylesRev = ref ([] : (Graph.node_id * node_style) list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)
      val anyHasPosRef = ref false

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
                  val xOpt = validateGmlRealAttr ("node.graphics", gks, "x", ~maxCoord, maxCoord)
                  val yOpt = validateGmlRealAttr ("node.graphics", gks, "y", ~maxCoord, maxCoord)
                  val () =
                    if Option.isSome xOpt orelse Option.isSome yOpt then anyHasPosRef := true else ()
                  val cx = Option.getOpt (xOpt, #x (#center fb))
                  val cy = Option.getOpt (yOpt, #y (#center fb))
                  val w = Option.getOpt (validateGmlRealAttr ("node.graphics", gks, "w", 0.0, maxNodeSize), 40.0)
                  val h = Option.getOpt (validateGmlRealAttr ("node.graphics", gks, "h", 0.0, maxNodeSize), 24.0)
                  val shpOpt = Option.mapPartial shapeFromFormatName (Gml.findString ("type", gks))
                  val shp = Option.getOpt (shpOpt, GraphShape.Box)
                  val fillOpt = Option.mapPartial parseColorOpt (Gml.findString ("fill", gks))
                  val strokeOpt = Option.mapPartial parseColorOpt (Gml.findString ("outline", gks))
                  val swOpt =
                    case validateGmlRealAttr ("node.graphics", gks, "outline_width", 0.0, maxStrokeWidth) of
                      SOME x => SOME x
                    | NONE => validateGmlRealAttr ("node.graphics", gks, "width", 0.0, maxStrokeWidth)
                  val ng0 = makeNodeBox (cx, cy, if w > 0.0 then w else 40.0, if h > 0.0 then h else 24.0, shp)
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
                      (case (validateGmlRealAttr ("edge.graphics.Line.point", pks, "x", ~maxCoord, maxCoord),
                             validateGmlRealAttr ("edge.graphics.Line.point", pks, "y", ~maxCoord, maxCoord)) of
                         (SOME x, SOME y) => SOME (G.pt (x, y))
                       | _ => GraphIoError.fail (GraphIoError.ValidationError, "GML",
                           "edge.graphics.Line.point missing numeric x or y"))
                  | _ => GraphIoError.fail (GraphIoError.ValidationError, "GML",
                      "edge.graphics.Line.point must be a list")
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
                 validateGmlRealAttr ("edge.graphics", gks, "width", 0.0, maxStrokeWidth))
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
      ({
        graph = graph,
        layout = lay,
        nodeStyles = List.rev (!nodeStylesRev),
        edgeStyles = List.rev (!edgeStylesRev)
      }, !anyHasPosRef)
    end

  fun extractGmlGraphics (doc : Gml.document) =
    #1 (extractGmlGraphicsInternal doc)

  fun injectGmlGraphics (doc : Gml.document, lay : GraphGeom.layout) : Gml.document =
    let
      (* Validate GML structure, node/edge references, and GraphVizLimits *)
      val _ = Gml.toGraphWithLimits vizIoLimits doc
      val idxLay = indexLayout lay
      val nextN = ref 0
      val nextE = ref 0
      fun upsertGmlKey (k : string, v : Gml.value, kvs : (string * Gml.value) list) =
        (k, v) :: List.filter (fn (k0, _) => k0 <> k) kvs

      fun updateEntry ("node", Gml.GmlList attrs) =
            let
              val u = !nextN
              val () = nextN := u + 1
              val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
              val bx = safeBox (#box ng)
              val c = safePt (#center ng)
              val sz = G.boxSize bx
              val oldGfx = Option.getOpt (Gml.findList ("graphics", attrs), [])
              val g1 = upsertGmlKey ("x", Gml.GmlReal (#x c), oldGfx)
              val g2 = upsertGmlKey ("y", Gml.GmlReal (#y c), g1)
              val g3 = upsertGmlKey ("w", Gml.GmlReal (finitePos (40.0, #width sz)), g2)
              val g4 = upsertGmlKey ("h", Gml.GmlReal (finitePos (24.0, #height sz)), g3)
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
                case IntMap.find (#edges idxLay, eid) of
                  NONE => cleanGfx
                | SOME eg =>
                    let
                      val pts = segsToWaypoints (#segments eg)
                      val ptItems = List.map (fn p =>
                        ("point", Gml.GmlList [("x", Gml.GmlReal (finiteOr (0.0, #x p))),
                                               ("y", Gml.GmlReal (finiteOr (0.0, #y p)))])) pts
                    in
                      if List.null ptItems then cleanGfx
                      else ("Line", Gml.GmlList ptItems) :: cleanGfx
                    end
            in
              ("edge", Gml.GmlList (upsertGmlKey ("graphics", Gml.GmlList gfx', attrs)))
            end
        | updateEntry kv = kv

      (* Update the first top-level `graph` block in place to preserve surrounding metadata order *)
      val replacedRef = ref false
      val doc' = List.map (fn (k, v) =>
        if not (!replacedRef) andalso k = "graph" then
          case v of
            Gml.GmlList graphEntries =>
              (replacedRef := true;
               ("graph", Gml.GmlList (List.map updateEntry graphEntries)))
          | _ => (k, v)
        else (k, v)) doc
    in
      doc'
    end

  fun toGmlWithGraphics {graph, nodeLabel, edgeLabel, nodeFill, edgeColor} (cg : GraphViz.compiled_graph) : Gml.document =
    let
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Graph.nodeCount graph)
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount graph)
      val idxLay = indexLayout (#layout cg)
      val g2 = Graph.mapNodes (fn (u, nd) =>
        let
          val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
          val bx = safeBox (#box ng)
          val c = safePt (#center ng)
          val sz = G.boxSize bx
          val fillPart =
            case nodeFill (u, nd) of
              SOME col => [("fill", Gml.GmlString (Color.toHex6 col))]
            | NONE => []
          val gfx = [
            ("x", Gml.GmlReal (#x c)),
            ("y", Gml.GmlReal (#y c)),
            ("w", Gml.GmlReal (finitePos (40.0, #width sz))),
            ("h", Gml.GmlReal (finitePos (24.0, #height sz))),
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
              SOME col => [("fill", Gml.GmlString (Color.toHex6 col))]
            | NONE => []
          val linePart =
            case IntMap.find (#edges idxLay, eid) of
              NONE => []
            | SOME eg =>
                let
                  val pts = segsToWaypoints (#segments eg)
                  val ptItems = List.map (fn p =>
                    ("point", Gml.GmlList [("x", Gml.GmlReal (finiteOr (0.0, #x p))),
                                           ("y", Gml.GmlReal (finiteOr (0.0, #y p)))])) pts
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
      val ({graph, layout, nodeStyles, edgeStyles}, anyHasPos) = extractGmlGraphicsInternal doc
      val idxLay = indexLayout layout
      val nStyleMap = List.foldl (fn ((u, st), m) => IntMap.insert (m, u, st)) IntMap.empty nodeStyles
      val eStyleMap = List.foldl (fn ((e, st), m) => IntMap.insert (m, e, st)) IntMap.empty edgeStyles
      val d0 = GraphViz.diagram graph
      val d1 =
        if anyHasPos andalso Vector.length (#nodes layout) > 0 then
          GraphViz.withLayout (GraphViz.LayoutFixed layout) d0
        else d0
      val d2 = GraphViz.withNodeShape (fn (u, _) =>
        case IntMap.find (nStyleMap, u) of
          SOME st => Option.getOpt (#shape st, GraphShape.Box)
        | NONE => GraphShape.Box) d1
      val d3 = GraphViz.withNodeSize (fn (u, _) =>
        case IntMap.find (#nodes idxLay, u) of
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
      val d6 = GraphViz.withNodeLabel (fn (_, nl : Gml.node_payload) =>
        case #label nl of SOME s => SOME s | NONE => SOME (formatIntInf (#gmlId nl))) d5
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

  fun validateElkReal (ctx : string, r : real, minVal : real, maxVal : real) : real =
    if Real.isFinite r andalso r >= minVal andalso r <= maxVal then r
    else GraphIoError.fail (GraphIoError.ValidationError, "ELK",
      ctx ^ " out of valid range")

  fun validateElkRealOpt (ctx : string, rOpt : real option, minVal : real, maxVal : real) : real option =
    Option.map (fn r => validateElkReal (ctx, r, minVal, maxVal)) rOpt

  fun validateElkPoint (ctx : string, {x, y} : ElkIo.point) : ElkIo.point =
    {x = validateElkReal (ctx ^ ".x", x, ~maxCoord, maxCoord),
     y = validateElkReal (ctx ^ ".y", y, ~maxCoord, maxCoord)}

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

  fun extractElkLayoutInternal (root as ElkIo.ElkNode rootRec : ElkIo.elk_node) =
    let
      val {graph, hierarchy, nodeIds, portOwners} = ElkIo.toGraphWithLimits vizIoLimits root
      val nodeIdSet = List.foldl (fn ((nid, _), s) => StringSet.add (s, nid)) StringSet.empty nodeIds
      val portIdSet = List.foldl (fn ((pid, _), s) => StringSet.add (s, pid)) StringSet.empty portOwners
      val qualPortTbl : string StringTable.table = StringTable.new (Int.max (16, List.length portOwners))
      val () = List.app (fn (pid, ownerId) =>
        StringTable.insert (qualPortTbl, ownerId ^ "." ^ pid, pid)) portOwners

      fun resolveEndpointPort (ep : string) : string option =
        if StringSet.member (nodeIdSet, ep) then NONE
        else
          case StringTable.find (qualPortTbl, ep) of
            SOME pid => SOME pid
          | NONE => if StringSet.member (portIdSet, ep) then SOME ep else NONE

      val nodeGeomsRev = ref ([] : GraphGeom.node_geom list)
      val portGeomsRev = ref ([] : GraphGeom.port_geom list)
      val clusterGeomsRev = ref ([] : GraphGeom.cluster_geom list)
      val labelsRev = ref ([] : GraphGeom.label_geom list)
      val rawEdgesRev = ref ([] : (real * real * ElkIo.elk_edge) list)
      val nextNodeR = ref 0
      val nextClusterR = ref 1 (* cluster 0 is root, matching ElkIo.toGraph *)
      val anyHasPosRef = ref false

      fun walkChildren (depth : int, ox : real, oy : real, children : ElkIo.elk_node list) : unit =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
        in
          List.app (fn (ElkIo.ElkNode n) =>
            let
              val uid = !nextNodeR
              val () = nextNodeR := uid + 1
              val xOpt = validateElkRealOpt ("node.x", #x n, ~maxCoord, maxCoord)
              val yOpt = validateElkRealOpt ("node.y", #y n, ~maxCoord, maxCoord)
              val () =
                if Option.isSome xOpt orelse Option.isSome yOpt then anyHasPosRef := true else ()
              val lx = Option.getOpt (xOpt, Real.fromInt (uid mod 8) * 90.0)
              val ly = Option.getOpt (yOpt, Real.fromInt (uid div 8) * 70.0)
              val wOpt = validateElkRealOpt ("node.width", #width n, 0.0, maxNodeSize)
              val hOpt = validateElkRealOpt ("node.height", #height n, 0.0, maxNodeSize)
              val nw = case wOpt of SOME w => if w > 0.0 then w else 40.0 | NONE => 40.0
              val nh = case hOpt of SOME h => if h > 0.0 then h else 24.0 | NONE => 24.0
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
                let
                  val lxOpt = validateElkRealOpt ("label.x", #x lbl, ~maxCoord, maxCoord)
                  val lyOpt = validateElkRealOpt ("label.y", #y lbl, ~maxCoord, maxCoord)
                  val lwOpt = validateElkRealOpt ("label.width", #width lbl, 0.0, maxNodeSize)
                  val lhOpt = validateElkRealOpt ("label.height", #height lbl, 0.0, maxNodeSize)
                in
                  if #text lbl = "" then ()
                  else
                    let
                      val lbx : G.box =
                        case (lxOpt, lyOpt) of
                          (SOME dx, SOME dy) =>
                            let
                              val lw = Option.getOpt (lwOpt, 30.0)
                              val lh = Option.getOpt (lhOpt, 14.0)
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
                    end
                end) (#labels n)

              val () = List.app (fn (p : ElkIo.elk_port) =>
                let
                  val () =
                    if String.size (#id p) > maxPortNameBytes then
                      GraphIoError.fail (GraphIoError.LimitExceeded, "ELK",
                        "port id exceeds " ^ Int.toString maxPortNameBytes ^ " bytes")
                    else ()
                  val px0 = Option.getOpt (validateElkRealOpt ("port.x", #x p, ~maxCoord, maxCoord), 0.0)
                  val py0 = Option.getOpt (validateElkRealOpt ("port.y", #y p, ~maxCoord, maxCoord), 0.5 * nh)
                  val pw = Option.getOpt (validateElkRealOpt ("port.width", #width p, 0.0, maxNodeSize), 0.0)
                  val ph = Option.getOpt (validateElkRealOpt ("port.height", #height p, 0.0, maxNodeSize), 0.0)
                  val pPos = G.pt (gx + px0 + 0.5 * pw, gy + py0 + 0.5 * ph)
                  val side = inferElkPortSide (#layoutOptions p, px0 + 0.5 * pw, py0 + 0.5 * ph, nw, nh)
                in
                  portGeomsRev := {node = uid, port = #id p, side = side, pos = pPos} :: !portGeomsRev
                end) (#ports n)

              val () = walkChildren (depth + 1, gx, gy, #children n)
              val () = List.app (fn e => rawEdgesRev := (gx, gy, e) :: !rawEdgesRev) (#edges n)
            in
              ()
            end) children
        end

      val rootOx = Option.getOpt (validateElkRealOpt ("root.x", #x rootRec, ~maxCoord, maxCoord), 0.0)
      val rootOy = Option.getOpt (validateElkRealOpt ("root.y", #y rootRec, ~maxCoord, maxCoord), 0.0)
      val () = walkChildren (1, rootOx, rootOy, #children rootRec)
      val () = List.app (fn e => rawEdgesRev := (rootOx, rootOy, e) :: !rawEdgesRev) (#edges rootRec)

      val nodesVec = Vector.fromList (List.rev (!nodeGeomsRev))
      val portsVec = Vector.fromList (List.rev (!portGeomsRev))
      val portPosByKey : G.point StringMap.map IntMap.map =
        Vector.foldl (fn (pg : GraphGeom.port_geom, m) =>
          let val prev = Option.getOpt (IntMap.find (m, #node pg), StringMap.empty)
          in IntMap.insert (m, #node pg, StringMap.insert (prev, #port pg, #pos pg)) end)
          IntMap.empty portsVec

      fun findPortPos (u : int, pOpt : string option) : G.point option =
        case pOpt of
          NONE => NONE
        | SOME pid =>
            (case IntMap.find (portPosByKey, u) of
               SOME pm => StringMap.find (pm, pid)
             | NONE => NONE)

      (* Match ElkIo.toGraph's edge expansion order (for hyperedges), preserving port attachments *)
      val rawEdges = List.rev (!rawEdgesRev)
      val emptyEdge : ElkIo.elk_edge = {
        id = "", sources = [], targets = [], labels = [], sections = [],
        junctionPoints = [], layoutOptions = [], properties = []
      }
      val edgeOffsetArr = DynArray.new (32, (0.0, 0.0, emptyEdge, NONE : string option, NONE : string option))
      val () = List.app (fn (ex, ey, e : ElkIo.elk_edge) =>
        List.app (fn s =>
          let val sp = resolveEndpointPort s
          in
            List.app (fn t =>
              let val dp = resolveEndpointPort t
              in DynArray.push (edgeOffsetArr, (ex, ey, e, sp, dp)) end) (#targets e)
          end) (#sources e)) rawEdges

      val edgeGeomsRev = ref ([] : GraphGeom.edge_geom list)
      val () = Graph.foldEdges (fn (eid, info, ()) =>
        let
          val (ox, oy, ee, srcPortOpt, dstPortOpt) =
            if eid < DynArray.length edgeOffsetArr then DynArray.sub (edgeOffsetArr, eid)
            else (0.0, 0.0, #data info, NONE, NONE)
          fun shiftPt (ctx : string, rawP : ElkIo.point) : G.point =
            let val p = validateElkPoint (ctx, rawP)
            in G.pt (ox + #x p, oy + #y p) end
          val (segs, bends) =
            case #sections ee of
              [] =>
                let
                  val srcIdx = #src info
                  val dstIdx = #dst info
                  val fallbackSegs =
                    if srcIdx >= 0 andalso srcIdx < Vector.length nodesVec
                       andalso dstIdx >= 0 andalso dstIdx < Vector.length nodesVec then
                      let
                        val srcG = Vector.sub (nodesVec, srcIdx)
                        val dstG = Vector.sub (nodesVec, dstIdx)
                        val (p0, p1) =
                          case (findPortPos (srcIdx, srcPortOpt), findPortPos (dstIdx, dstPortOpt)) of
                            (SOME ps, SOME pd) => (ps, pd)
                          | (SOME ps, NONE) =>
                              (ps, GraphShape.clipSegmentToShape {
                                shape = #shape dstG, box = #box dstG,
                                insidePt = #center dstG, outsidePt = ps
                              })
                          | (NONE, SOME pd) =>
                              (GraphShape.clipSegmentToShape {
                                shape = #shape srcG, box = #box srcG,
                                insidePt = #center srcG, outsidePt = pd
                              }, pd)
                          | (NONE, NONE) =>
                              GraphShape.clipEdge {
                                srcShape = #shape srcG, srcBox = #box srcG,
                                dstShape = #shape dstG, dstBox = #box dstG
                              }
                      in
                        [G.SegLine (p0, p1)]
                      end
                    else []
                in
                  (fallbackSegs, [])
                end
            | secs =>
                let
                  val sRev = ref ([] : G.segment list)
                  val bRev = ref ([] : G.point list)
                  val () = List.app (fn (sec : ElkIo.edge_section) =>
                    let
                      val sp = shiftPt ("section.startPoint", #startPoint sec)
                      val ep = shiftPt ("section.endPoint", #endPoint sec)
                      val bs = List.map (fn bp => shiftPt ("section.bendPoint", bp)) (#bendPoints sec)
                      val secSegs = polyLineToSegments (sp :: bs @ [ep])
                    in
                      sRev := List.revAppend (secSegs, !sRev);
                      bRev := List.revAppend (bs, !bRev)
                    end) secs
                in
                  (List.rev (!sRev), List.rev (!bRev))
                end
          val juncs = List.map (fn jp => shiftPt ("edge.junctionPoint", jp)) (#junctionPoints ee)
        in
          edgeGeomsRev := {
            edge = eid,
            segments = segs,
            bendPoints = bends,
            junctionPoints = juncs,
            srcPort = srcPortOpt,
            dstPort = dstPortOpt
          } :: !edgeGeomsRev;
          List.app (fn (lbl : ElkIo.elk_label) =>
            let
              val lxOpt = validateElkRealOpt ("edge.label.x", #x lbl, ~maxCoord, maxCoord)
              val lyOpt = validateElkRealOpt ("edge.label.y", #y lbl, ~maxCoord, maxCoord)
              val lwOpt = validateElkRealOpt ("edge.label.width", #width lbl, 0.0, maxNodeSize)
              val lhOpt = validateElkRealOpt ("edge.label.height", #height lbl, 0.0, maxNodeSize)
            in
              if #text lbl = "" then ()
              else
                let
                  val lw = Real.max (4.0, Option.getOpt (lwOpt, 28.0))
                  val lh = Real.max (4.0, Option.getOpt (lhOpt, 14.0))
                  val (lx, ly) =
                    case (lxOpt, lyOpt) of
                      (SOME x0, SOME y0) => (ox + x0, oy + y0)
                    | _ =>
                        case segs of
                          s0 :: _ =>
                            let
                              val p0 = G.segmentStart s0
                              val p1 = G.segmentEnd (List.last segs)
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
                end
            end) (#labels ee)
        end) () graph

      val lay = GraphGeom.makeLayout {
        nodes = nodesVec,
        ports = portsVec,
        clusters = Vector.fromList (List.rev (!clusterGeomsRev)),
        edges = Vector.fromList (List.rev (!edgeGeomsRev)),
        labels = Vector.fromList (List.rev (!labelsRev))
      }
    in
      ({graph = graph, hierarchy = hierarchy, layout = lay}, !anyHasPosRef)
    end

  fun extractElkLayout (root : ElkIo.elk_node) =
    #1 (extractElkLayoutInternal root)

  fun injectElkLayout (root as ElkIo.ElkNode rootRec : ElkIo.elk_node, lay : GraphGeom.layout) : ElkIo.elk_node =
    let
      (* Validate ELK references, duplicate IDs, nesting depth, hyperedge counts, and GraphVizLimits *)
      val _ = ElkIo.toGraphWithLimits vizIoLimits root
      val idxLay = indexLayout lay
      val nextN = ref 0
      val nextE = ref 0

      fun edgeGeomToSection (ox : real, oy : real, eg : GraphGeom.edge_geom) : ElkIo.edge_section list =
        case #segments eg of
          [] => []
        | s0 :: _ =>
            let
              val sp = safePt (G.segmentStart s0)
              val ep = safePt (G.segmentEnd (List.last (#segments eg)))
              val rawBends =
                if not (List.null (#bendPoints eg)) then List.map safePt (#bendPoints eg)
                else
                  case segsToWaypoints (#segments eg) of
                    _ :: rest =>
                      (case List.rev rest of _ :: midRev => List.rev midRev | [] => [])
                  | [] => []
              fun relPt (p : G.point) : ElkIo.point = {
                x = finiteOr (0.0, #x p - ox),
                y = finiteOr (0.0, #y p - oy)
              }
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
            case IntMap.find (#edges idxLay, eid) of
              NONE => e
            | SOME eg =>
                {
                  id = #id e,
                  sources = #sources e,
                  targets = #targets e,
                  labels = #labels e,
                  sections = edgeGeomToSection (ox, oy, eg),
                  junctionPoints = List.map (fn p =>
                    let val sp = safePt p
                    in {x = finiteOr (0.0, #x sp - ox), y = finiteOr (0.0, #y sp - oy)} end) (#junctionPoints eg),
                  layoutOptions = #layoutOptions e,
                  properties = #properties e
                }
          end) es

      fun updateNodes (depth : int, ox : real, oy : real, ns : ElkIo.elk_node list) : ElkIo.elk_node list =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
        in
          List.map (fn (ElkIo.ElkNode n) =>
            let
              val uid = !nextN
              val () = nextN := uid + 1
              val (gx, gy, gwOpt, ghOpt) =
                case IntMap.find (#nodes idxLay, uid) of
                  NONE =>
                    (ox + finiteOr (0.0, Option.getOpt (#x n, 0.0)),
                     oy + finiteOr (0.0, Option.getOpt (#y n, 0.0)),
                     Option.map (fn w => finiteNonNeg (0.0, w)) (#width n),
                     Option.map (fn h => finiteNonNeg (0.0, h)) (#height n))
                | SOME ng =>
                    let
                      val bx = safeBox (#box ng)
                      val sz = G.boxSize bx
                    in
                      (#minX bx, #minY bx, SOME (finitePos (1.0, #width sz)), SOME (finitePos (1.0, #height sz)))
                    end
              val ports' = List.map (fn (p : ElkIo.elk_port) =>
                case findIdxPort (idxLay, uid, #id p) of
                  NONE => p
                | SOME pg =>
                    let
                      val pp = safePt (#pos pg)
                      val pw = finiteNonNeg (0.0, Option.getOpt (#width p, 0.0))
                      val ph = finiteNonNeg (0.0, Option.getOpt (#height p, 0.0))
                    in
                      {
                        id = #id p,
                        x = SOME (finiteOr (0.0, #x pp - gx - 0.5 * pw)),
                        y = SOME (finiteOr (0.0, #y pp - gy - 0.5 * ph)),
                        width = #width p,
                        height = #height p,
                        labels = #labels p,
                        layoutOptions = #layoutOptions p,
                        properties = #properties p
                      }
                    end) (#ports n)
              val children' = updateNodes (depth + 1, gx, gy, #children n)
              val edges' = updateEdges (gx, gy, #edges n)
            in
              ElkIo.ElkNode {
                id = #id n,
                x = SOME (finiteOr (0.0, gx - ox)),
                y = SOME (finiteOr (0.0, gy - oy)),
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
        end

      val rootOx = finiteOr (0.0, Option.getOpt (#x rootRec, 0.0))
      val rootOy = finiteOr (0.0, Option.getOpt (#y rootRec, 0.0))
      val children' = updateNodes (1, rootOx, rootOy, #children rootRec)
      val edges' = updateEdges (rootOx, rootOy, #edges rootRec)
    in
      ElkIo.ElkNode {
        id = #id rootRec,
        x = Option.map (fn v => finiteOr (0.0, v)) (#x rootRec),
        y = Option.map (fn v => finiteOr (0.0, v)) (#y rootRec),
        width = SOME (finiteNonNeg (0.0, #widthPt lay)),
        height = SOME (finiteNonNeg (0.0, #heightPt lay)),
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
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Graph.nodeCount graph)
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount graph)
      val lay = #layout cg
      val idxLay = indexLayout lay
      (* Track port-id multiplicity across nodes so shared port ids are qualified as "nU.portId" *)
      val portCountMap : int StringMap.map =
        Vector.foldl (fn (pg : GraphGeom.port_geom, m) =>
          let val prev = Option.getOpt (StringMap.find (m, #port pg), 0)
          in StringMap.insert (m, #port pg, prev + 1) end) StringMap.empty (#ports lay)
      fun resolveElkEdgePort (u : Graph.node_id, pOpt : string option) : string option =
        case pOpt of
          NONE => NONE
        | SOME pid =>
            (case findIdxPort (idxLay, u, pid) of
               NONE => NONE
             | SOME _ =>
                 if Option.getOpt (StringMap.find (portCountMap, pid), 0) > 1 then
                   SOME ("n" ^ Int.toString u ^ "." ^ pid)
                 else SOME pid)
      fun portSideOpt s =
        case s of
          GraphPort.PortNorth => [("elk.port.side", "NORTH")]
        | GraphPort.PortSouth => [("elk.port.side", "SOUTH")]
        | GraphPort.PortEast => [("elk.port.side", "EAST")]
        | GraphPort.PortWest => [("elk.port.side", "WEST")]
        | GraphPort.PortFree => []

      val rawRoot = ElkIo.fromGraph {
        rootId = rootId,
        layoutOptions = [],
        graph = graph,
        hierarchy = hierarchy,
        nodeInfo = fn (u, nd) =>
          let
            val ng = Option.getOpt (IntMap.find (#nodes idxLay, u), defaultFallbackNode u)
            val bx = safeBox (#box ng)
            val sz = G.boxSize bx
            val nodePorts = List.map (fn (pg : GraphGeom.port_geom) =>
              let val pp = safePt (#pos pg)
              in
                {
                  id = #port pg,
                  x = SOME (finiteOr (0.0, #x pp - #minX bx)),
                  y = SOME (finiteOr (0.0, #y pp - #minY bx)),
                  width = SOME 4.0,
                  height = SOME 4.0,
                  labels = [],
                  layoutOptions = portSideOpt (#side pg),
                  properties = []
                }
              end) (Option.getOpt (IntMap.find (#portsByNode idxLay, u), []))
          in
            {
              id = "n" ^ Int.toString u,
              label = nodeLabel (u, nd),
              x = SOME (#minX bx),
              y = SOME (#minY bx),
              width = SOME (finitePos (1.0, #width sz)),
              height = SOME (finitePos (1.0, #height sz)),
              ports = nodePorts,
              layoutOptions = []
            }
          end,
        edgeInfo = fn (eid, ed) =>
          let
            val (srcU, dstV) = Graph.edgeEndpoints (graph, eid)
            val (secs, juncs, sp, dp) =
              case IntMap.find (#edges idxLay, eid) of
                NONE => ([], [], NONE, NONE)
              | SOME eg =>
                  let
                    val sec =
                      case #segments eg of
                        [] => []
                      | s0 :: _ =>
                          let
                            val p0 = safePt (G.segmentStart s0)
                            val p1 = safePt (G.segmentEnd (List.last (#segments eg)))
                            val bends =
                              if not (List.null (#bendPoints eg)) then List.map safePt (#bendPoints eg)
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
                     List.map (fn p => let val q = safePt p in {x = #x q, y = #y q} end) (#junctionPoints eg),
                     resolveElkEdgePort (srcU, #srcPort eg),
                     resolveElkEdgePort (dstV, #dstPort eg))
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

      (* Post-patch synthetic cluster ElkNodes with cluster geometry and convert child coords to parent-relative *)
      fun parseClusterSuffix (s : string) : int option =
        if String.isPrefix "cluster_" s then
          let
            val rest = String.extract (s, 8, NONE)
            val headPart =
              case String.fields (fn c => c = #"_") rest of
                h :: _ => h
              | [] => ""
          in
            parseStrictInt headPart
          end
        else NONE

      fun computeGlobalSubtreeBox (depth : int, ElkIo.ElkNode n) : G.bbox =
        if depth > #maxDepth vizIoLimits then G.EmptyBox
        else
          case (#x n, #y n) of
            (SOME gx, SOME gy) =>
              let
                val w = Option.getOpt (#width n, 40.0)
                val h = Option.getOpt (#height n, 24.0)
              in
                G.Box {minX = gx, minY = gy, maxX = gx + w, maxY = gy + h}
              end
          | _ =>
              List.foldl (fn (ch, acc) =>
                G.unionBBox (acc, computeGlobalSubtreeBox (depth + 1, ch))) G.EmptyBox (#children n)

      fun relativizeNode (depth : int, parentOx : real, parentOy : real, ElkIo.ElkNode n) : ElkIo.elk_node =
        let
          val () = GraphIoLimits.checkDepth (vizIoLimits, depth)
          val (gx, gy, gwOpt, ghOpt, lbls') =
            if List.null (#children n) then
              (Option.getOpt (#x n, 0.0), Option.getOpt (#y n, 0.0), #width n, #height n, #labels n)
            else
              let
                val clusBoxOpt =
                  case parseClusterSuffix (#id n) of
                    SOME cid => Option.map (fn cg : GraphGeom.cluster_geom => safeBox (#box cg))
                                  (IntMap.find (#clusters idxLay, cid))
                  | NONE => NONE
                val bx =
                  case clusBoxOpt of
                    SOME b => b
                  | NONE =>
                      (case computeGlobalSubtreeBox (depth, ElkIo.ElkNode n) of
                         G.Box b => {minX = #minX b - 10.0, minY = #minY b - 10.0,
                                     maxX = #maxX b + 10.0, maxY = #maxY b + 10.0}
                       | G.EmptyBox => {minX = parentOx, minY = parentOy,
                                        maxX = parentOx + 80.0, maxY = parentOy + 60.0})
                val sz = G.boxSize bx
                val clusLbls =
                  case parseClusterSuffix (#id n) of
                    SOME cid =>
                      (case IntMap.find (#clusterLabels idxLay, cid) of
                         SOME lg => [{
                           id = NONE, text = #text lg,
                           x = SOME (finiteOr (0.0, #minX (#box lg) - #minX bx)),
                           y = SOME (finiteOr (0.0, #minY (#box lg) - #minY bx)),
                           width = SOME (Real.max (4.0, #maxX (#box lg) - #minX (#box lg))),
                           height = SOME (Real.max (4.0, #maxY (#box lg) - #minY (#box lg))),
                           layoutOptions = []
                         }]
                       | NONE => #labels n)
                  | NONE => #labels n
              in
                (#minX bx, #minY bx, SOME (finitePos (1.0, #width sz)), SOME (finitePos (1.0, #height sz)), clusLbls)
              end
          val children' = List.map (fn ch => relativizeNode (depth + 1, gx, gy, ch)) (#children n)
        in
          ElkIo.ElkNode {
            id = #id n,
            x = SOME (finiteOr (0.0, gx - parentOx)),
            y = SOME (finiteOr (0.0, gy - parentOy)),
            width = gwOpt,
            height = ghOpt,
            labels = lbls',
            ports = #ports n,
            children = children',
            edges = #edges n,
            layoutOptions = #layoutOptions n,
            properties = #properties n
          }
        end
    in
      case hierarchy of
        NONE => rawRoot
      | SOME h =>
          if GraphHierarchy.clusterCount h <= 1 then rawRoot
          else
            let val ElkIo.ElkNode r = rawRoot
            in
              ElkIo.ElkNode {
                id = #id r,
                x = #x r,
                y = #y r,
                width = SOME (finiteNonNeg (0.0, #widthPt lay)),
                height = SOME (finiteNonNeg (0.0, #heightPt lay)),
                labels = #labels r,
                ports = #ports r,
                children = List.map (fn ch => relativizeNode (1, 0.0, 0.0, ch)) (#children r),
                edges = #edges r,
                layoutOptions = #layoutOptions r,
                properties = #properties r
              }
            end
    end

  fun elkToDiagram (root : ElkIo.elk_node) : (ElkIo.elk_node, ElkIo.elk_edge) GraphViz.diagram =
    let
      val ({graph, hierarchy, layout}, anyHasPos) = extractElkLayoutInternal root
      val idxLay = indexLayout layout
      val d0 = GraphViz.diagram graph
      val d1 =
        if GraphHierarchy.clusterCount hierarchy > 1 then GraphViz.withClusters hierarchy d0
        else d0
      val d2 =
        if anyHasPos andalso Vector.length (#nodes layout) > 0 then
          GraphViz.withLayout (GraphViz.LayoutFixed layout) d1
        else d1
      val d3 = GraphViz.withNodeSize (fn (u, _) =>
        case IntMap.find (#nodes idxLay, u) of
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
end
