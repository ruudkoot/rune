# signature GRAPH_SHAPE

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_SHAPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_shape\_sig.sml](../../../../lib/graphviz/graph_shape_sig.sml) |

## Synopsis

```sml
signature GRAPH_SHAPE
structure GraphShape :> GRAPH_SHAPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphShape`](../str/GraphShape.md) | Complete vector node-shape catalog supporting Graphviz polygons, synthetic-biology glyphs, flowchart and UML symbols, DrawTable-backed records, custom DrawPath/Draw.node shapes, and exact ray clipping. | [lib/graphviz/graph\_shape.sml](../../../../lib/graphviz/graph_shape.sml) |

Complete vector node-shape catalog supporting Graphviz polygons,
synthetic-biology glyphs, flowchart and UML symbols, [`DrawTable`](../../draw/str/DrawTable.md)\-backed
records, custom [`DrawPath`](../../draw/str/DrawPath.md)/[`Draw.node`](../../draw/sig/DRAW.md#type-node) shapes, and exact ray clipping.

## Contents

[Types](#types) &middot;
[Catalog and lookup](#catalog-and-lookup) &middot;
[Contours, rendering, and tables](#contours-rendering-and-tables) &middot;
[Boundary ray clipping and containment](#boundary-ray-clipping-and-containment)

## Interface

<pre>
signature GRAPH_SHAPE =
sig
  datatype <a href="#type-t">t</a> =
      <a href="#con-box">Box</a>
    | <a href="#con-ellipse">Ellipse</a>
    | <a href="#con-circle">Circle</a>
    | <a href="#con-diamond">Diamond</a>
    | <a href="#con-triangle">Triangle</a>
    | <a href="#con-pentagon">Pentagon</a>
    | <a href="#con-hexagon">Hexagon</a>
    | <a href="#con-septagon">Septagon</a>
    | <a href="#con-octagon">Octagon</a>
    | <a href="#con-parallelogram">Parallelogram</a>
    | <a href="#con-trapezium">Trapezium</a>
    | <a href="#con-house">House</a>
    | <a href="#con-invhouse">InvHouse</a>
    | <a href="#con-invtriangle">InvTriangle</a>
    | <a href="#con-star">Star</a>
    | <a href="#con-doublecircle">DoubleCircle</a>
    | <a href="#con-doubleoctagon">DoubleOctagon</a>
    | <a href="#con-tripleoctagon">TripleOctagon</a>
    | <a href="#con-mdiamond">MDiamond</a>
    | <a href="#con-msquare">MSquare</a>
    | <a href="#con-mcircle">MCircle</a>
    | <a href="#con-plaintext">Plaintext</a>
    | <a href="#con-plain">Plain</a>
    | <a href="#con-point">Point</a>
    | <a href="#con-egg">Egg</a>
    | <a href="#con-cylinder">Cylinder</a>
    | <a href="#con-note">Note</a>
    | <a href="#con-tab">Tab</a>
    | <a href="#con-folder">Folder</a>
    | <a href="#con-box3d">Box3d</a>
    | <a href="#con-component">Component</a>
    | <a href="#con-promoter">Promoter</a>
    | <a href="#con-cds">Cds</a>
    | <a href="#con-terminator">Terminator</a>
    | <a href="#con-utr">Utr</a>
    | <a href="#con-primersite">PrimerSite</a>
    | <a href="#con-restrictionsite">RestrictionSite</a>
    | <a href="#con-fivepoverhang">FivePOverhang</a>
    | <a href="#con-threepoverhang">ThreePOverhang</a>
    | <a href="#con-noverhang">NOverhang</a>
    | <a href="#con-assembly">Assembly</a>
    | <a href="#con-signature">Signature</a>
    | <a href="#con-insulator">Insulator</a>
    | <a href="#con-ribosite">RiboSite</a>
    | <a href="#con-rnastab">RnaStab</a>
    | <a href="#con-proteasesite">ProteaseSite</a>
    | <a href="#con-proteinstab">ProteinStab</a>
    | <a href="#con-rpromoter">RPromoter</a>
    | <a href="#con-rarrow">RArrow</a>
    | <a href="#con-larrow">LArrow</a>
    | <a href="#con-lpromoter">LPromoter</a>
    | <a href="#con-record">Record</a>
    | <a href="#con-mrecord">MRecord</a>
    | <a href="#con-umlclass">UmlClass</a>
    | <a href="#con-flowchartprocess">FlowchartProcess</a>
    | <a href="#con-flowchartdecision">FlowchartDecision</a>
    | <a href="#con-flowchartio">FlowchartIo</a>
    | <a href="#con-flowchartdb">FlowchartDb</a>
    | <a href="#con-roundedbox">RoundedBox</a>
    | <a href="#con-stadium">Stadium</a>
    | <a href="#con-pill">Pill</a>
    | <a href="#con-polygon">Polygon</a> of {
        <a href="#fld-polygon.sides">sides</a> : int,
        <a href="#fld-polygon.skew">skew</a> : real,
        <a href="#fld-polygon.distortion">distortion</a> : real,
        <a href="#fld-polygon.orientationdeg">orientationDeg</a> : real,
        <a href="#fld-polygon.peripheries">peripheries</a> : int
      }
    | <a href="#con-customcontours">CustomContours</a> of Geom2d.segment list list
    | <a href="#con-customdraw">CustomDraw</a> of {
        <a href="#fld-customdraw.bounds">bounds</a> : Geom2d.box,
        <a href="#fld-customdraw.node">node</a> : Draw.node,
        <a href="#fld-customdraw.contours">contours</a> : Geom2d.segment list list
      }
  val <a href="#val-allnamedshapes">allNamedShapes</a> : (string * t) list
  val <a href="#val-fromname">fromName</a> : string -&gt; t option
  val <a href="#val-toname">toName</a> : t -&gt; string
  val <a href="#val-custompath">customPath</a> : Geom2d.segment list list -&gt; t
  val <a href="#val-customnode">customNode</a> : {<a href="#fld-customnode.node">node</a> : Draw.node, <a href="#fld-customnode.contours">contours</a> : Geom2d.segment list list} -&gt; t
  val <a href="#val-outercontours">outerContours</a> : t * Geom2d.box -&gt; Geom2d.segment list list
  val <a href="#val-detailcontours">detailContours</a> : t * Geom2d.box -&gt; Geom2d.segment list list
  val <a href="#val-allcontours">allContours</a> : t * Geom2d.box -&gt; Geom2d.segment list list
  val <a href="#val-render">render</a> : {
    <a href="#fld-render.shape">shape</a> : t,
    <a href="#fld-render.box">box</a> : Geom2d.box,
    <a href="#fld-render.fill">fill</a> : Draw.paint option,
    <a href="#fld-render.stroke">stroke</a> : Draw.paint option,
    <a href="#fld-render.strokestyle">strokeStyle</a> : DrawPath.stroke_style
  } -&gt; Draw.node
  val <a href="#val-layouttableshape">layoutTableShape</a> : {
    <a href="#fld-layouttableshape.shape">shape</a> : t,
    <a href="#fld-layouttableshape.book">book</a> : FontBook.t,
    <a href="#fld-layouttableshape.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-layouttableshape.fontsizept">fontSizePt</a> : real,
    <a href="#fld-layouttableshape.label">label</a> : string,
    <a href="#fld-layouttableshape.fill">fill</a> : Color.t option,
    <a href="#fld-layouttableshape.stroke">stroke</a> : Color.t,
    <a href="#fld-layouttableshape.strokewidthpt">strokeWidthPt</a> : real,
    <a href="#fld-layouttableshape.textcolor">textColor</a> : Color.t
  } -&gt; {
    node : Draw.node,
    size : Geom2d.size,
    contours : Geom2d.segment list list,
    ports : (string * Geom2d.box) list
  }
  val <a href="#val-clipray">clipRay</a> : {
    <a href="#fld-clipray.shape">shape</a> : t,
    <a href="#fld-clipray.box">box</a> : Geom2d.box,
    <a href="#fld-clipray.origin">origin</a> : Geom2d.point,
    <a href="#fld-clipray.dir">dir</a> : Geom2d.vec
  } -&gt; Geom2d.point option
  val <a href="#val-clipedge">clipEdge</a> : {
    <a href="#fld-clipedge.srcshape">srcShape</a> : t,
    <a href="#fld-clipedge.srcbox">srcBox</a> : Geom2d.box,
    <a href="#fld-clipedge.dstshape">dstShape</a> : t,
    <a href="#fld-clipedge.dstbox">dstBox</a> : Geom2d.box
  } -&gt; Geom2d.point * Geom2d.point
  val <a href="#val-clipsegmenttoshape">clipSegmentToShape</a> : {
    <a href="#fld-clipsegmenttoshape.shape">shape</a> : t,
    <a href="#fld-clipsegmenttoshape.box">box</a> : Geom2d.box,
    <a href="#fld-clipsegmenttoshape.insidept">insidePt</a> : Geom2d.point,
    <a href="#fld-clipsegmenttoshape.outsidept">outsidePt</a> : Geom2d.point
  } -&gt; Geom2d.point
  val <a href="#val-containspoint">containsPoint</a> : t * Geom2d.box * Geom2d.point -&gt; bool
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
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
```

Node shape specification covering Graphviz, TikZ, yFiles, UML, SBOL, and custom geometry.

![Representative GraphShape catalog including geometric, 3D/container, synthetic-biology, and flowchart shapes.](../fig/GRAPH_SHAPE-type-t.svg)

<details><summary>Code</summary>

```sml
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
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-box"></a>`Box` |  |  |
| <a name="con-ellipse"></a>`Ellipse` |  |  |
| <a name="con-circle"></a>`Circle` |  |  |
| <a name="con-diamond"></a>`Diamond` |  |  |
| <a name="con-triangle"></a>`Triangle` |  |  |
| <a name="con-pentagon"></a>`Pentagon` |  |  |
| <a name="con-hexagon"></a>`Hexagon` |  |  |
| <a name="con-septagon"></a>`Septagon` |  |  |
| <a name="con-octagon"></a>`Octagon` |  |  |
| <a name="con-parallelogram"></a>`Parallelogram` |  |  |
| <a name="con-trapezium"></a>`Trapezium` |  |  |
| <a name="con-house"></a>`House` |  |  |
| <a name="con-invhouse"></a>`InvHouse` |  |  |
| <a name="con-invtriangle"></a>`InvTriangle` |  |  |
| <a name="con-star"></a>`Star` |  |  |
| <a name="con-doublecircle"></a>`DoubleCircle` |  |  |
| <a name="con-doubleoctagon"></a>`DoubleOctagon` |  |  |
| <a name="con-tripleoctagon"></a>`TripleOctagon` |  |  |
| <a name="con-mdiamond"></a>`MDiamond` |  |  |
| <a name="con-msquare"></a>`MSquare` |  |  |
| <a name="con-mcircle"></a>`MCircle` |  |  |
| <a name="con-plaintext"></a>`Plaintext` |  |  |
| <a name="con-plain"></a>`Plain` |  |  |
| <a name="con-point"></a>`Point` |  |  |
| <a name="con-egg"></a>`Egg` |  |  |
| <a name="con-cylinder"></a>`Cylinder` |  |  |
| <a name="con-note"></a>`Note` |  |  |
| <a name="con-tab"></a>`Tab` |  |  |
| <a name="con-folder"></a>`Folder` |  |  |
| <a name="con-box3d"></a>`Box3d` |  |  |
| <a name="con-component"></a>`Component` |  |  |
| <a name="con-promoter"></a>`Promoter` |  |  |
| <a name="con-cds"></a>`Cds` |  |  |
| <a name="con-terminator"></a>`Terminator` |  |  |
| <a name="con-utr"></a>`Utr` |  |  |
| <a name="con-primersite"></a>`PrimerSite` |  |  |
| <a name="con-restrictionsite"></a>`RestrictionSite` |  |  |
| <a name="con-fivepoverhang"></a>`FivePOverhang` |  |  |
| <a name="con-threepoverhang"></a>`ThreePOverhang` |  |  |
| <a name="con-noverhang"></a>`NOverhang` |  |  |
| <a name="con-assembly"></a>`Assembly` |  |  |
| <a name="con-signature"></a>`Signature` |  |  |
| <a name="con-insulator"></a>`Insulator` |  |  |
| <a name="con-ribosite"></a>`RiboSite` |  |  |
| <a name="con-rnastab"></a>`RnaStab` |  |  |
| <a name="con-proteasesite"></a>`ProteaseSite` |  |  |
| <a name="con-proteinstab"></a>`ProteinStab` |  |  |
| <a name="con-rpromoter"></a>`RPromoter` |  |  |
| <a name="con-rarrow"></a>`RArrow` |  |  |
| <a name="con-larrow"></a>`LArrow` |  |  |
| <a name="con-lpromoter"></a>`LPromoter` |  |  |
| <a name="con-record"></a>`Record` |  |  |
| <a name="con-mrecord"></a>`MRecord` |  |  |
| <a name="con-umlclass"></a>`UmlClass` |  |  |
| <a name="con-flowchartprocess"></a>`FlowchartProcess` |  |  |
| <a name="con-flowchartdecision"></a>`FlowchartDecision` |  |  |
| <a name="con-flowchartio"></a>`FlowchartIo` |  |  |
| <a name="con-flowchartdb"></a>`FlowchartDb` |  |  |
| <a name="con-roundedbox"></a>`RoundedBox` |  |  |
| <a name="con-stadium"></a>`Stadium` |  |  |
| <a name="con-pill"></a>`Pill` |  |  |
| <a name="con-polygon"></a>`Polygon` | `{ sides : int, skew : real, distortion : real, orientationDeg : real, peripheries : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon.sides"></a>`sides` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon.skew"></a>`skew` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon.distortion"></a>`distortion` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon.orientationdeg"></a>`orientationDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon.peripheries"></a>`peripheries` | `int` |  |
| <a name="con-customcontours"></a>`CustomContours` | `Geom2d.segment list list` |  |
| <a name="con-customdraw"></a>`CustomDraw` | `{ bounds : Geom2d.box, node : Draw.node, contours : Geom2d.segment list list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customdraw.bounds"></a>`bounds` | `Geom2d.box` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customdraw.node"></a>`node` | `Draw.node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customdraw.contours"></a>`contours` | `Geom2d.segment list list` |  |

## Catalog and lookup

### <a name="val-allnamedshapes"></a>`allNamedShapes`

```sml
val allNamedShapes : (string * t) list
```

Canonical `(name, shape)` catalog for all named shapes.

**Example** `List.length allNamedShapes >= 58`

### <a name="val-fromname"></a>`fromName`

```sml
val fromName : string -> t option
```

`fromName s` parses a Graphviz, UML, SBOL, or flowchart shape name into [`t`](#type-t).

Accepts canonical names as well as standard aliases (`rect`, `rectangle`, `square`, `oval`, `none`).

**Example** `(case fromName "Mdiamond" of SOME MDiamond => true | _ => false) andalso not (Option.isSome (fromName "unknown_shape"))`

### <a name="val-toname"></a>`toName`

```sml
val toName : t -> string
```

`toName s` returns the canonical string name of shape `s`.

**Example** `toName FlowchartDecision = "flowchartDecision"`

### <a name="val-custompath"></a>`customPath`

```sml
val customPath : Geom2d.segment list list -> t
```

`customPath contours` constructs a scalable vector shape from [`DrawPath`](../../draw/str/DrawPath.md) contours.

**Example** `toName (customPath (DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0})) = "custom"`

### <a name="val-customnode"></a>`customNode`

```sml
val customNode : {node : Draw.node, contours : Geom2d.segment list list} -> t
```

`customNode {node, contours}` constructs a custom [`Draw.node`](../../draw/sig/DRAW.md#type-node) shape with explicit boundary `contours`.

**Example** `let val c = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0} val s = customNode {node = Draw.Fill {contours = c, rule = Draw.NonZero, paint = Draw.Solid Color.black}, contours = c} in toName s = "custom" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customnode.node"></a>`node` | `Draw.node` |  |
| <a name="fld-customnode.contours"></a>`contours` | `Geom2d.segment list list` |  |

## Contours, rendering, and tables

### <a name="val-outercontours"></a>`outerContours`

```sml
val outerContours : t * Geom2d.box -> Geom2d.segment list list
```

`outerContours (shape, box)` extracts the outer closed boundary contours fitted inside `box`.

**Example** `not (List.null (outerContours (Diamond, {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0})))`

### <a name="val-detailcontours"></a>`detailContours`

```sml
val detailContours : t * Geom2d.box -> Geom2d.segment list list
```

`detailContours (shape, box)` extracts secondary interior stroke contours such as double rings or 3D creases.

**Example** `not (List.null (detailContours (DoubleCircle, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0})))`

### <a name="val-allcontours"></a>`allContours`

```sml
val allContours : t * Geom2d.box -> Geom2d.segment list list
```

`allContours (shape, box)` returns `outerContours (shape, box) @ detailContours (shape, box)`.

**Example** `List.length (allContours (Box, {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0})) = 1`

### <a name="val-render"></a>`render`

```sml
val render : {
  shape : t,
  box : Geom2d.box,
  fill : Draw.paint option,
  stroke : Draw.paint option,
  strokeStyle : DrawPath.stroke_style
} -> Draw.node
```

`render cfg` lowers `shape` inside `#box cfg` to a [`Draw.node`](../../draw/sig/DRAW.md#type-node) with optional fill and stroke paints.

**Example** `case Draw.bounds (render {shape = Hexagon, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, fill = SOME (Draw.Solid Color.white), stroke = SOME (Draw.Solid Color.black), strokeStyle = DrawPath.defaultStroke}) of Geom2d.Box _ => true | Geom2d.EmptyBox => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-render.shape"></a>`shape` | `t` |  |
| <a name="fld-render.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-render.fill"></a>`fill` | `Draw.paint option` |  |
| <a name="fld-render.stroke"></a>`stroke` | `Draw.paint option` |  |
| <a name="fld-render.strokestyle"></a>`strokeStyle` | `DrawPath.stroke_style` |  |

### <a name="val-layouttableshape"></a>`layoutTableShape`

```sml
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
```

`layoutTableShape cfg` builds and lays out [`Record`](#con-record), [`MRecord`](#con-mrecord), or [`UmlClass`](#con-umlclass) nodes via [`DrawTable`](../../draw/str/DrawTable.md).

Returns the rendered [`Draw.node`](../../draw/sig/DRAW.md#type-node), overall dimensions, outer box contours, and named cell port bounds.

![DrawTable-backed Record, MRecord, and UmlClass shapes with nested compartments and named ports.](../fig/GRAPH_SHAPE-val-layouttableshape.svg)

<details><summary>Code</summary>

```sml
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
```

</details>

**Example** `let val r = layoutTableShape {shape = Record, book = FontBook.default (), typeface = FontBook.latinModernPair, fontSizePt = 10.0, label = "{a|<p>b|c}", fill = SOME Color.white, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black} in List.length (#ports r) = 1 andalso #width (#size r) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layouttableshape.shape"></a>`shape` | `t` |  |
| <a name="fld-layouttableshape.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-layouttableshape.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-layouttableshape.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-layouttableshape.label"></a>`label` | `string` |  |
| <a name="fld-layouttableshape.fill"></a>`fill` | `Color.t option` |  |
| <a name="fld-layouttableshape.stroke"></a>`stroke` | `Color.t` |  |
| <a name="fld-layouttableshape.strokewidthpt"></a>`strokeWidthPt` | `real` |  |
| <a name="fld-layouttableshape.textcolor"></a>`textColor` | `Color.t` |  |

## Boundary ray clipping and containment

### <a name="val-clipray"></a>`clipRay`

```sml
val clipRay : {
  shape : t,
  box : Geom2d.box,
  origin : Geom2d.point,
  dir : Geom2d.vec
} -> Geom2d.point option
```

`clipRay {shape, box, origin, dir}` intersects ray `(origin, dir)` with `shape` fitted to `box` via [`Geom2dMesh.rayIntersectShape`](../../geom2d/sig/GEOM2D_MESH.md#val-rayintersectshape).

**Example** `case clipRay {shape = Diamond, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, origin = Geom2d.pt (10.0, 10.0), dir = Geom2d.vec (1.0, 0.0)} of SOME p => Real.abs (#x p - 20.0) < 1.0e~9 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipray.shape"></a>`shape` | `t` |  |
| <a name="fld-clipray.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-clipray.origin"></a>`origin` | `Geom2d.point` |  |
| <a name="fld-clipray.dir"></a>`dir` | `Geom2d.vec` |  |

### <a name="val-clipedge"></a>`clipEdge`

```sml
val clipEdge : {
  srcShape : t,
  srcBox : Geom2d.box,
  dstShape : t,
  dstBox : Geom2d.box
} -> Geom2d.point * Geom2d.point
```

`clipEdge {srcShape, srcBox, dstShape, dstBox}` clips the centerline segment between source and destination node shapes.

**Example** `let val (p, q) = clipEdge {srcShape = Box, srcBox = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, dstShape = Box, dstBox = {minX = 40.0, minY = 0.0, maxX = 60.0, maxY = 20.0}} in Real.abs (#x p - 20.0) < 1.0e~9 andalso Real.abs (#x q - 40.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipedge.srcshape"></a>`srcShape` | `t` |  |
| <a name="fld-clipedge.srcbox"></a>`srcBox` | `Geom2d.box` |  |
| <a name="fld-clipedge.dstshape"></a>`dstShape` | `t` |  |
| <a name="fld-clipedge.dstbox"></a>`dstBox` | `Geom2d.box` |  |

### <a name="val-clipsegmenttoshape"></a>`clipSegmentToShape`

```sml
val clipSegmentToShape : {
  shape : t,
  box : Geom2d.box,
  insidePt : Geom2d.point,
  outsidePt : Geom2d.point
} -> Geom2d.point
```

`clipSegmentToShape {shape, box, insidePt, outsidePt}` clips a segment leaving `insidePt` toward `outsidePt` at the boundary of `shape`.

**Example** `let val p = clipSegmentToShape {shape = Circle, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, insidePt = Geom2d.pt (10.0, 10.0), outsidePt = Geom2d.pt (40.0, 10.0)} in Real.abs (#x p - 20.0) < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipsegmenttoshape.shape"></a>`shape` | `t` |  |
| <a name="fld-clipsegmenttoshape.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-clipsegmenttoshape.insidept"></a>`insidePt` | `Geom2d.point` |  |
| <a name="fld-clipsegmenttoshape.outsidept"></a>`outsidePt` | `Geom2d.point` |  |

### <a name="val-containspoint"></a>`containsPoint`

```sml
val containsPoint : t * Geom2d.box * Geom2d.point -> bool
```

`containsPoint (shape, box, pt)` returns `true` iff `pt` lies inside or on the boundary of `shape` in `box`.

**Example** `containsPoint (Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, Geom2d.pt (10.0, 10.0)) andalso not (containsPoint (Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, Geom2d.pt (1.0, 1.0)))`

---

<sub>Generated by runedoc from lib/graphviz/graph\_shape\_sig.sml; do not edit.</sub>
