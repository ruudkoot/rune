(* Complete vector node-shape catalog supporting Graphviz polygons,
   synthetic-biology glyphs, flowchart and UML symbols, `DrawTable`-backed
   records, custom `DrawPath`/`Draw.node` shapes, and exact ray clipping.

   Area: Graphics *)
signature GRAPH_SHAPE =
sig
  (* ---- Types ---- *)

  (* Node shape specification covering Graphviz, TikZ, yFiles, UML, SBOL, and custom geometry.

     Figure: Representative `GraphShape` catalog including geometric, 3D/container, synthetic-biology, and flowchart shapes.

         let
           val book = FontBook.default ()
           val items = [
             ("box", Box), ("ellipse", Ellipse), ("diamond", Diamond),
             ("hexagon", Hexagon), ("star", Star), ("doublecircle", DoubleCircle),
             ("Mdiamond", MDiamond), ("egg", Egg), ("cylinder", Cylinder),
             ("note", Note), ("folder", Folder), ("box3d", Box3d),
             ("component", Component), ("promoter", Promoter), ("cds", Cds),
             ("terminator", Terminator), ("utr", Utr), ("assembly", Assembly),
             ("rarrow", RArrow), ("flowchartIo", FlowchartIo)
           ]
           val cols = 5
           val cellW = 78.0
           val cellH = 54.0
           val w = 16.0 + Real.fromInt cols * cellW
           val h = 16.0 + 4.0 * cellH
           val tf = FontBook.latinModernPair
           val fillP = Draw.Solid (Color.fromRgb8 (236, 243, 252))
           val strokeP = Draw.Solid (Color.fromRgb8 (45, 85, 145))
           val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           fun drawOne (idx, (lbl, shp)) =
             let
               val r = idx div cols
               val c = idx mod cols
               val x = 8.0 + Real.fromInt c * cellW
               val y = 8.0 + Real.fromInt r * cellH
               val sbox = {minX = x + 14.0, minY = y + 6.0, maxX = x + cellW - 14.0, maxY = y + 32.0}
               val shpNode = render {shape = shp, box = sbox, fill = SOME fillP, stroke = SOME strokeP, strokeStyle = sty}
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = tf, sizePt = 7.2, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } lbl
               val tx = x + 0.5 * (cellW - #widthPt para)
               val txtNode = Draw.Paragraph {origin = Geom2d.pt (tx, y + 36.0), paragraph = para, paint = Draw.Solid Color.black}
             in
               Draw.Group [shpNode, txtNode]
             end
         in
           {
             widthPt = w,
             heightPt = h,
             background = SOME Color.white,
             root = Draw.Group (List.tabulate (List.length items, fn i => drawOne (i, List.nth (items, i))))
           }
         end *)
  datatype t =
      Box
    | Ellipse
    | Circle
    | Diamond
    | Triangle
    | Pentagon
    | Hexagon
    | Septagon
    | Octagon
    | Parallelogram
    | Trapezium
    | House
    | InvHouse
    | InvTriangle
    | Star
    | DoubleCircle
    | DoubleOctagon
    | TripleOctagon
    | MDiamond
    | MSquare
    | MCircle
    | Plaintext
    | Plain
    | Point
    | Egg
    | Cylinder
    | Note
    | Tab
    | Folder
    | Box3d
    | Component
    | Promoter
    | Cds
    | Terminator
    | Utr
    | PrimerSite
    | RestrictionSite
    | FivePOverhang
    | ThreePOverhang
    | NOverhang
    | Assembly
    | Signature
    | Insulator
    | RiboSite
    | RnaStab
    | ProteaseSite
    | ProteinStab
    | RPromoter
    | RArrow
    | LArrow
    | LPromoter
    | Record
    | MRecord
    | UmlClass
    | FlowchartProcess
    | FlowchartDecision
    | FlowchartIo
    | FlowchartDb
    | RoundedBox
    | Stadium
    | Pill
    | Polygon of {
        sides : int,
        skew : real,
        distortion : real,
        orientationDeg : real,
        peripheries : int
      }
    | CustomContours of Geom2d.segment list list
    | CustomDraw of {
        bounds : Geom2d.box,
        node : Draw.node,
        contours : Geom2d.segment list list
      }

  (* ---- Catalog and lookup ---- *)

  (* Canonical `(name, shape)` catalog for all named shapes.

     Example: `List.length allNamedShapes >= 58` *)
  val allNamedShapes : (string * t) list

  (* `fromName s` parses a Graphviz, UML, SBOL, or flowchart shape name into `t`.

     Accepts canonical names as well as standard aliases (`rect`, `rectangle`, `square`, `oval`, `none`).

     Example: `(case fromName "Mdiamond" of SOME MDiamond => true | _ => false) andalso not (Option.isSome (fromName "unknown_shape"))` *)
  val fromName : string -> t option

  (* `toName s` returns the canonical string name of shape `s`.

     Example: `toName FlowchartDecision = "flowchartDecision"` *)
  val toName : t -> string

  (* `customPath contours` constructs a scalable vector shape from `DrawPath` contours.

     Example: `toName (customPath (DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0})) = "custom"` *)
  val customPath : Geom2d.segment list list -> t

  (* `customNode {node, contours}` constructs a custom `Draw.node` shape with explicit boundary `contours`.

     Example: `let val c = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0} val s = customNode {node = Draw.Fill {contours = c, rule = Draw.NonZero, paint = Draw.Solid Color.black}, contours = c} in toName s = "custom" end` *)
  val customNode : {node : Draw.node, contours : Geom2d.segment list list} -> t

  (* ---- Contours, rendering, and tables ---- *)

  (* `outerContours (shape, box)` extracts the outer closed boundary contours fitted inside `box`.

     Example: `not (List.null (outerContours (Diamond, {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0})))` *)
  val outerContours : t * Geom2d.box -> Geom2d.segment list list

  (* `detailContours (shape, box)` extracts secondary interior stroke contours such as double rings or 3D creases.

     Example: `not (List.null (detailContours (DoubleCircle, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0})))` *)
  val detailContours : t * Geom2d.box -> Geom2d.segment list list

  (* `allContours (shape, box)` returns `outerContours (shape, box) @ detailContours (shape, box)`.

     Example: `List.length (allContours (Box, {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0})) = 1` *)
  val allContours : t * Geom2d.box -> Geom2d.segment list list

  (* `render cfg` lowers `shape` inside `#box cfg` to a `Draw.node` with optional fill and stroke paints.

     Example: `case Draw.bounds (render {shape = Hexagon, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, fill = SOME (Draw.Solid Color.white), stroke = SOME (Draw.Solid Color.black), strokeStyle = DrawPath.defaultStroke}) of Geom2d.Box _ => true | Geom2d.EmptyBox => false` *)
  val render : {
    shape : t,
    box : Geom2d.box,
    fill : Draw.paint option,
    stroke : Draw.paint option,
    strokeStyle : DrawPath.stroke_style
  } -> Draw.node

  (* `layoutTableShape cfg` builds and lays out `Record`, `MRecord`, or `UmlClass` nodes via `DrawTable`.

     Returns the rendered `Draw.node`, overall dimensions, outer box contours, and named cell port bounds.

     Figure: `DrawTable`-backed `Record`, `MRecord`, and `UmlClass` shapes with nested compartments and named ports.

         let
           val book = FontBook.default ()
           val tf = FontBook.latinModernPair
           val recRes = layoutTableShape {
             shape = Record, book = book, typeface = tf, fontSizePt = 9.0,
             label = "<in> in | { AST | <mid> IR } | <out> out",
             fill = SOME (Color.fromRgb8 (238, 244, 252)),
             stroke = Color.fromRgb8 (45, 85, 145), strokeWidthPt = 1.1,
             textColor = Color.fromRgb8 (20, 32, 52)
           }
           val mrecRes = layoutTableShape {
             shape = MRecord, book = book, typeface = tf, fontSizePt = 9.0,
             label = "{ Stage A | { <p1> lex | <p2> parse } } | Stage B",
             fill = SOME (Color.fromRgb8 (236, 248, 240)),
             stroke = Color.fromRgb8 (40, 120, 75), strokeWidthPt = 1.1,
             textColor = Color.fromRgb8 (20, 48, 30)
           }
           val umlRes = layoutTableShape {
             shape = UmlClass, book = book, typeface = tf, fontSizePt = 8.8,
             label = "GraphCsr | + nodes : int\\l+ edges : int\\l | + outEdges(u)\\l",
             fill = SOME (Color.fromRgb8 (252, 246, 232)),
             stroke = Color.fromRgb8 (155, 105, 30), strokeWidthPt = 1.1,
             textColor = Color.fromRgb8 (52, 36, 12)
           }
           fun place (x, y, title, res : {node : Draw.node, size : Geom2d.size, contours : Geom2d.segment list list, ports : (string * Geom2d.box) list}) =
             let
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = tf, sizePt = 8.5, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (x, y), paragraph = para, paint = Draw.Solid Color.black}
               val shifted = Draw.translate (x, y + 18.0) (#node res)
             in
               Draw.Group [lbl, shifted]
             end
         in
           {
             widthPt = 400.0,
             heightPt = 148.0,
             background = SOME Color.white,
             root = Draw.Group [
               place (14.0, 12.0, "Record", recRes),
               place (165.0, 12.0, "MRecord", mrecRes),
               place (14.0, 72.0, "UmlClass", umlRes)
             ]
           }
         end

     Example: `let val r = layoutTableShape {shape = Record, book = FontBook.default (), typeface = FontBook.latinModernPair, fontSizePt = 10.0, label = "{a|<p>b|c}", fill = SOME Color.white, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black} in List.length (#ports r) = 1 andalso #width (#size r) > 0.0 end` *)
  val layoutTableShape : {
    shape : t,
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    fontSizePt : real,
    label : string,
    fill : Color.t option,
    stroke : Color.t,
    strokeWidthPt : real,
    textColor : Color.t
  } -> {
    node : Draw.node,
    size : Geom2d.size,
    contours : Geom2d.segment list list,
    ports : (string * Geom2d.box) list
  }

  (* ---- Boundary ray clipping and containment ---- *)

  (* `clipRay {shape, box, origin, dir}` intersects ray `(origin, dir)` with `shape` fitted to `box` via `Geom2dMesh.rayIntersectShape`.

     Example: `case clipRay {shape = Diamond, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, origin = Geom2d.pt (10.0, 10.0), dir = Geom2d.vec (1.0, 0.0)} of SOME p => Real.abs (#x p - 20.0) < 1.0e~9 | NONE => false` *)
  val clipRay : {
    shape : t,
    box : Geom2d.box,
    origin : Geom2d.point,
    dir : Geom2d.vec
  } -> Geom2d.point option

  (* `clipEdge {srcShape, srcBox, dstShape, dstBox}` clips the centerline segment between source and destination node shapes.

     Example: `let val (p, q) = clipEdge {srcShape = Box, srcBox = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, dstShape = Box, dstBox = {minX = 40.0, minY = 0.0, maxX = 60.0, maxY = 20.0}} in Real.abs (#x p - 20.0) < 1.0e~9 andalso Real.abs (#x q - 40.0) < 1.0e~9 end` *)
  val clipEdge : {
    srcShape : t,
    srcBox : Geom2d.box,
    dstShape : t,
    dstBox : Geom2d.box
  } -> Geom2d.point * Geom2d.point

  (* `clipSegmentToShape {shape, box, insidePt, outsidePt}` clips a segment leaving `insidePt` toward `outsidePt` at the boundary of `shape`.

     Example: `let val p = clipSegmentToShape {shape = Circle, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, insidePt = Geom2d.pt (10.0, 10.0), outsidePt = Geom2d.pt (40.0, 10.0)} in Real.abs (#x p - 20.0) < 1.0e~6 end` *)
  val clipSegmentToShape : {
    shape : t,
    box : Geom2d.box,
    insidePt : Geom2d.point,
    outsidePt : Geom2d.point
  } -> Geom2d.point

  (* `containsPoint (shape, box, pt)` returns `true` iff `pt` lies inside or on the boundary of `shape` in `box`.

     Example: `containsPoint (Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, Geom2d.pt (10.0, 10.0)) andalso not (containsPoint (Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, Geom2d.pt (1.0, 1.0)))` *)
  val containsPoint : t * Geom2d.box * Geom2d.point -> bool
end
