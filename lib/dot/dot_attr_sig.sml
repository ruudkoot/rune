(* Typed Graphviz DOT attribute catalog, geometry parsers, label macro
   expansion, and X11 / ColorBrewer colorscheme resolution.

   Area: Data formats *)
signature DOT_ATTR =
sig
  (* Graph layout direction (`rankdir`). *)
  datatype rankdir = RankTB | RankBT | RankLR | RankRL

  (* Edge spline routing mode (`splines`). *)
  datatype splines_mode =
      SplinesNone
    | SplinesLine
    | SplinesPolyline
    | SplinesCurved
    | SplinesOrtho
    | SplinesSpline
    | SplinesCompound

  (* Node overlap removal mode (`overlap`). *)
  datatype overlap_mode =
      OverlapTrue
    | OverlapFalse
    | OverlapScale
    | OverlapPrism
    | OverlapVoronoi
    | OverlapCompress
    | OverlapCustom of string

  (* Edge arrow direction (`dir`). *)
  datatype dir_type = DirForward | DirBack | DirBoth | DirNone

  (* Graphviz node shape (`shape`). *)
  datatype shape_kind =
      ShapeBox | ShapePolygon | ShapeEllipse | ShapeOval | ShapeCircle
    | ShapePoint | ShapeEgg | ShapeTriangle | ShapePlaintext | ShapePlain
    | ShapeDiamond | ShapeTrapezium | ShapeParallelogram | ShapeHouse
    | ShapePentagon | ShapeHexagon | ShapeSeptagon | ShapeOctagon
    | ShapeDoublecircle | ShapeDoubleoctagon | ShapeTripleoctagon
    | ShapeInvtriangle | ShapeInvtrapezium | ShapeInvhouse
    | ShapeMdiamond | ShapeMsquare | ShapeMcircle
    | ShapeRect | ShapeRectangle | ShapeSquare | ShapeStar | ShapeNone
    | ShapeUnderline | ShapeCylinder | ShapeNote | ShapeTab | ShapeFolder
    | ShapeBox3d | ShapeComponent
    | ShapeRecord | ShapeMrecord
    | ShapeCustom of string

  (* Graphviz `style` keyword tokens. *)
  datatype style_item =
      StyleSolid | StyleDashed | StyleDotted | StyleBold | StyleInvis
    | StyleFilled | StyleStriped | StyleWedged | StyleDiagonals
    | StyleRounded | StyleRadial | StyleTapered
    | StyleCustom of string

  (* 2D point in Graphviz points (`72 pt = 1 inch`). *)
  type point2 = {x : real, y : real}

  (* Bounding box `(llx, lly, urx, ury)` in points. *)
  type rect = {llx : real, lly : real, urx : real, ury : real}

  (* Parsed `pos` spline control sequence with optional start (`s,`) and end (`e,`) arrowheads. *)
  type spline_pos = {
    startPt : point2 option,
    endPt : point2 option,
    points : point2 list
  }

  (* Parsed node/edge/graph label: plain/escaped text or HTML-like label AST. *)
  datatype label_text =
      TextLabel of string
    | HtmlLabel of DotHtml.html_label

  (* Typed graph-level attributes. *)
  type graph_attrs = {
    layout : string option,
    rankdir : rankdir option,
    splines : splines_mode option,
    overlap : overlap_mode option,
    nodesep : real option,
    ranksep : real option,
    sep : (real * real) option,
    pad : (real * real) option,
    margin : (real * real) option,
    bgcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    fontcolor : Color.t option,
    label : label_text option,
    bb : rect option,
    lp : point2 option,
    compound : bool option,
    concentrate : bool option,
    raw : DotAst.attr list
  }

  (* Typed node-level attributes. *)
  type node_attrs = {
    shape : shape_kind option,
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    pos : point2 option,
    width : real option,
    height : real option,
    margin : (real * real) option,
    penwidth : real option,
    group : string option,
    rects : rect list,
    raw : DotAst.attr list
  }

  (* Typed edge-level attributes. *)
  type edge_attrs = {
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    headlabel : label_text option,
    taillabel : label_text option,
    xlabel : label_text option,
    arrowhead : string option,
    arrowtail : string option,
    arrowsize : real option,
    dir : dir_type option,
    penwidth : real option,
    constraint : bool option,
    minlen : int option,
    weight : real option,
    lhead : string option,
    ltail : string option,
    samehead : string option,
    sametail : string option,
    tailport : string option,
    headport : string option,
    pos : spline_pos option,
    lp : point2 option,
    raw : DotAst.attr list
  }

  (* Typed cluster subgraph attributes. *)
  type cluster_attrs = {
    style : style_item list,
    color : Color.t option,
    fillcolor : Color.t option,
    bgcolor : Color.t option,
    fontcolor : Color.t option,
    colorscheme : string option,
    fontname : string option,
    fontsize : real option,
    label : label_text option,
    bb : rect option,
    lp : point2 option,
    pencolor : Color.t option,
    penwidth : real option,
    raw : DotAst.attr list
  }

  (* Empty default graph attributes. *)
  val defaultGraphAttrs : graph_attrs

  (* Empty default node attributes. *)
  val defaultNodeAttrs : node_attrs

  (* Empty default edge attributes. *)
  val defaultEdgeAttrs : edge_attrs

  (* Empty default cluster attributes. *)
  val defaultClusterAttrs : cluster_attrs

  (* `parseGraphAttrs attrs` parses `attrs` into `graph_attrs`.

     Raises: `DotError.DotError` with `AttrError` on malformed typed values. *)
  val parseGraphAttrs : DotAst.attr list -> graph_attrs

  (* `parseNodeAttrs attrs` parses `attrs` into `node_attrs`.

     Raises: `DotError.DotError` with `AttrError` on malformed typed values. *)
  val parseNodeAttrs : DotAst.attr list -> node_attrs

  (* `parseEdgeAttrs attrs` parses `attrs` into `edge_attrs`.

     Raises: `DotError.DotError` with `AttrError` on malformed typed values. *)
  val parseEdgeAttrs : DotAst.attr list -> edge_attrs

  (* `parseClusterAttrs attrs` parses `attrs` into `cluster_attrs`.

     Raises: `DotError.DotError` with `AttrError` on malformed typed values. *)
  val parseClusterAttrs : DotAst.attr list -> cluster_attrs

  (* `mergeGraphAttrs (base, delta)` applies raw attributes `delta` onto `base`. *)
  val mergeGraphAttrs : graph_attrs * DotAst.attr list -> graph_attrs

  (* `mergeNodeAttrs (base, delta)` applies raw attributes `delta` onto `base`. *)
  val mergeNodeAttrs : node_attrs * DotAst.attr list -> node_attrs

  (* `mergeEdgeAttrs (base, delta)` applies raw attributes `delta` onto `base`. *)
  val mergeEdgeAttrs : edge_attrs * DotAst.attr list -> edge_attrs

  (* `graphAttrsToAst ga` encodes `ga` back into a `DotAst.attr list`. *)
  val graphAttrsToAst : graph_attrs -> DotAst.attr list

  (* `nodeAttrsToAst na` encodes `na` back into a `DotAst.attr list`. *)
  val nodeAttrsToAst : node_attrs -> DotAst.attr list

  (* `edgeAttrsToAst ea` encodes `ea` back into a `DotAst.attr list`. *)
  val edgeAttrsToAst : edge_attrs -> DotAst.attr list

  (* `clusterAttrsToAst ca` encodes `ca` back into a `DotAst.attr list`. *)
  val clusterAttrsToAst : cluster_attrs -> DotAst.attr list

  (* `resolveColor schemeOpt spec` resolves a Graphviz color specification.

     Supports `#RGB`, `#RRGGBB`, `#RRGGBBAA`, HSV `"h s v"` / `"h,s,v"`,
     inline `/scheme/name`, ColorBrewer scheme indices (`"blues5"` + `"3"`),
     X11 color names (including `gray0`..`gray100` and `1`..`4` shades),
     CSS/SVG names, and `"transparent"` / `"none"`.

     Example: `Option.isSome (DotAttr.resolveColor (SOME "blues5") "3")` *)
  val resolveColor : string option -> string -> Color.t option

  (* `resolveColorScheme scheme index` resolves 1-based color `index` in a ColorBrewer `scheme`.

     Example: `Option.isSome (DotAttr.resolveColorScheme "set19" 1)` *)
  val resolveColorScheme : string -> int -> Color.t option

  (* `parsePos s` parses a `"x,y"` or `"x,y!"` point string.

     Example: `case DotAttr.parsePos "12.5,34.0!" of SOME {x, y} => Real.== (x, 12.5) andalso Real.== (y, 34.0) | NONE => false` *)
  val parsePos : string -> point2 option

  (* `parseRect s` parses a `"llx,lly,urx,ury"` bounding box string.

     Example: `case DotAttr.parseRect "0,0,100,50" of SOME r => Real.== (#urx r, 100.0) | NONE => false` *)
  val parseRect : string -> rect option

  (* `parseSplinePos s` parses a Graphviz edge `pos` spline control string.

     Example: `case DotAttr.parseSplinePos "e,10,20 0,0 5,10" of SOME sp => Option.isSome (#endPt sp) andalso length (#points sp) = 2 | NONE => false` *)
  val parseSplinePos : string -> spline_pos option

  (* `parseMargin s` parses a `"x"` or `"x,y"` real pair.

     Example: `case DotAttr.parseMargin "0.11,0.055" of SOME (x, y) => Real.abs (x - 0.11) < 1e~9 andalso Real.abs (y - 0.055) < 1e~9 | NONE => false` *)
  val parseMargin : string -> (real * real) option

  (* `expandLabel spec` expands Graphviz placeholders (`\N`, `\E`, `\G`, `\T`, `\H`, `\L`)
     and `\"` / `\\` escapes in `label`.

     Example: `DotAttr.expandLabel {label = "\\N->\\G", nodeName = "a", edgeName = "", graphName = "G", tailName = "", headName = ""} = "a->G"` *)
  val expandLabel : {
    label : string,
    nodeName : string,
    edgeName : string,
    graphName : string,
    tailName : string,
    headName : string
  } -> string
end
