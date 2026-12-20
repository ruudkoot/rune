# signature GRAPH_CIRCULAR

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_CIRCULAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_circular\_sig.sml](../../../../lib/graphviz/graph_circular_sig.sml) |

## Synopsis

```sml
signature GRAPH_CIRCULAR
structure GraphCircular :> GRAPH_CIRCULAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphCircular`](../str/GraphCircular.md) | Circular graph layout engine: Baur-Brandes and circular-sifting crossing minimization for single cycles, plus circo-style biconnected block-cut ring placement. | [lib/graphviz/graph\_circular.sml](../../../../lib/graphviz/graph_circular.sml) |

Circular graph layout engine: Baur-Brandes and circular-sifting crossing
minimization for single cycles, plus circo-style biconnected block-cut
ring placement.

## Contents

[Types](#types) &middot;
[Defaults and helpers](#defaults-and-helpers) &middot;
[Layout entry points](#layout-entry-points)

## Interface

<pre>
signature GRAPH_CIRCULAR =
sig
  datatype <a href="#type-circular_mode">circular_mode</a> =
      <a href="#con-singlecycle">SingleCycle</a>
    | <a href="#con-biconnectedcirco">BiconnectedCirco</a>
    | <a href="#con-auto">Auto</a>
  datatype <a href="#type-order_method">order_method</a> =
      <a href="#con-orderbaurbrandessifting">OrderBaurBrandesSifting</a>
    | <a href="#con-orderbaurbrandes">OrderBaurBrandes</a>
    | <a href="#con-ordersifting">OrderSifting</a>
    | <a href="#con-orderrcm">OrderRcm</a>
    | <a href="#con-orderdegree">OrderDegree</a>
    | <a href="#con-orderbfs">OrderBfs</a>
    | <a href="#con-orderinput">OrderInput</a>
  datatype <a href="#type-edge_routing">edge_routing</a> =
      <a href="#con-routestraight">RouteStraight</a>
    | <a href="#con-routecurvedarc">RouteCurvedArc</a>
    | <a href="#con-routeradialbundle">RouteRadialBundle</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : circular_mode,
    <a href="#fld-options.ordermethod">orderMethod</a> : order_method,
    <a href="#fld-options.edgerouting">edgeRouting</a> : edge_routing,
    <a href="#fld-options.root">root</a> : Graph.node_id option,
    <a href="#fld-options.nodeseppt">nodeSepPt</a> : real,
    <a href="#fld-options.blockseppt">blockSepPt</a> : real,
    <a href="#fld-options.componentgappt">componentGapPt</a> : real,
    <a href="#fld-options.minradiuspt">minRadiusPt</a> : real,
    <a href="#fld-options.startangledeg">startAngleDeg</a> : real,
    <a href="#fld-options.clockwise">clockwise</a> : bool,
    <a href="#fld-options.siftrounds">siftRounds</a> : int,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.defaultnodeshape">defaultNodeShape</a> : GraphShape.t,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.nodeshape">nodeShape</a> : Graph.node_id -&gt; GraphShape.t,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.rings">rings</a> : Graph.node_id list list,
    <a href="#fld-result.blockcount">blockCount</a> : int,
    <a href="#fld-result.componentcount">componentCount</a> : int,
    <a href="#fld-result.crossings">crossings</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-defaultsinglecycleoptions">defaultSingleCycleOptions</a> : options
  val <a href="#val-defaultcircooptions">defaultCircoOptions</a> : options
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-circularcrossings">circularCrossings</a> : Graph.node_id list * (Graph.node_id * Graph.node_id) list -&gt; int
end
</pre>

## Types

### <a name="type-circular_mode"></a>`circular_mode`

```sml
datatype circular_mode =
    SingleCycle
  | BiconnectedCirco
  | Auto
```

Circular layout mode selection.

![Comparison of single-cycle sifting and circo biconnected block-cut circular layouts.](../fig/GRAPH_CIRCULAR-type-circular_mode.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g1 = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 3, ()), (1, 4, ()), (2, 5, ()),
             (0, 2, ()), (2, 4, ()), (4, 0, ())]
  }
  val g2 = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
             (2, 4, ()), (4, 5, ()), (5, 2, ()),
             (0, 6, ()), (6, 7, ()), (7, 0, ())]
  }
  fun renderOne (titleStr, g, modeVal, xOff) =
    let
      val opts : options = {
        mode = modeVal,
        orderMethod = OrderBaurBrandesSifting,
        edgeRouting = RouteCurvedArc,
        root = NONE,
        nodeSepPt = 16.0,
        blockSepPt = 28.0,
        componentGapPt = 30.0,
        minRadiusPt = 40.0,
        startAngleDeg = ~90.0,
        clockwise = true,
        siftRounds = 4,
        defaultNodeSize = {width = 18.0, height = 18.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        nodeShape = fn _ => GraphShape.Circle,
        limits = GraphVizLimits.defaultLimits
      }
      val rawLay = layout opts g
      val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 185.0, maxY = 190.0}, {marginPt = 10.0, preserveAspect = true}) rawLay
      val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (76, 98, 132))} :: acc) [] (#edges lay)
      val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng,
          box = #box ng,
          fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
          strokeStyle = sty
        } :: acc) [] (#nodes lay)
      val para = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } titleStr
      val lbl = Draw.Paragraph {
        origin = Geom2d.pt (xOff + 0.5 * (185.0 - #widthPt para), 6.0),
        paragraph = para,
        paint = Draw.Solid Color.black
      }
    in
      Draw.Group (lbl :: eNodes @ nNodes)
    end
in
  {
    widthPt = 400.0,
    heightPt = 200.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderOne ("Single-Cycle (Baur-Brandes + Sifting)", g1, SingleCycle, 10.0),
      renderOne ("Biconnected BC-Tree (circo)", g2, BiconnectedCirco, 205.0)
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlecycle"></a>`SingleCycle` |  | Place each connected component on one crossing-minimized circle. |
| <a name="con-biconnectedcirco"></a>`BiconnectedCirco` |  | Decompose via `GraphTraverse.bcTree` and arrange block rings radially. |
| <a name="con-auto"></a>`Auto` |  | Use [`BiconnectedCirco`](#con-biconnectedcirco) when cut vertices exist, else [`SingleCycle`](#con-singlecycle). |

### <a name="type-order_method"></a>`order_method`

```sml
datatype order_method =
    OrderBaurBrandesSifting
  | OrderBaurBrandes
  | OrderSifting
  | OrderRcm
  | OrderDegree
  | OrderBfs
  | OrderInput
```

Vertex ordering heuristic around each circular ring.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orderbaurbrandessifting"></a>`OrderBaurBrandesSifting` |  | Baur-Brandes greedy circular placement followed by circular sifting. |
| <a name="con-orderbaurbrandes"></a>`OrderBaurBrandes` |  | Baur-Brandes greedy two-ended placement only. |
| <a name="con-ordersifting"></a>`OrderSifting` |  | Circular adjacent sifting from BFS/input order. |
| <a name="con-orderrcm"></a>`OrderRcm` |  | Reverse Cuthill-McKee ordering via `SparseLinAlg.rcmOrder`. |
| <a name="con-orderdegree"></a>`OrderDegree` |  | Descending vertex degree ordering. |
| <a name="con-orderbfs"></a>`OrderBfs` |  | Breadth-first traversal ordering. |
| <a name="con-orderinput"></a>`OrderInput` |  | Ascending graph node identifier order. |

### <a name="type-edge_routing"></a>`edge_routing`

```sml
datatype edge_routing =
    RouteStraight
  | RouteCurvedArc
  | RouteRadialBundle
```

Edge routing style across circular chords and inter-block links.

![Comparison of RouteStraight, RouteCurvedArc, and RouteRadialBundle chord routing on an 8-node graph.](../fig/GRAPH_CIRCULAR-type-edge_routing.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [
      (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()),
      (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 0, ()),
      (0, 4, ()), (1, 5, ()), (2, 6, ()), (0, 3, ()), (4, 7, ())
    ]
  }
  fun renderRoute (titleStr, rMode, xOff, col) =
    let
      val opts : options = {
        mode = SingleCycle,
        orderMethod = OrderBaurBrandesSifting,
        edgeRouting = rMode,
        root = NONE,
        nodeSepPt = 14.0,
        blockSepPt = 24.0,
        componentGapPt = 24.0,
        minRadiusPt = 38.0,
        startAngleDeg = ~90.0,
        clockwise = true,
        siftRounds = 4,
        defaultNodeSize = {width = 14.0, height = 14.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 14.0, height = 14.0},
        nodeShape = fn _ => GraphShape.Circle,
        limits = GraphVizLimits.defaultLimits
      }
      val rawLay = layout opts g
      val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 124.0, maxY = 152.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
      val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.withAlpha 0.78 col)} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle, box = #box ng,
          fill = SOME (Draw.Solid Color.white), stroke = SOME (Draw.Solid col), strokeStyle = sty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.5, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } titleStr
      val lbl = Draw.Paragraph {origin = Geom2d.pt (xOff + 62.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 400.0,
    heightPt = 162.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderRoute ("RouteStraight", RouteStraight, 8.0, Color.fromRgb8 (45, 95, 160)),
      renderRoute ("RouteCurvedArc", RouteCurvedArc, 138.0, Color.fromRgb8 (40, 130, 85)),
      renderRoute ("RouteRadialBundle", RouteRadialBundle, 268.0, Color.fromRgb8 (155, 70, 120))
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-routestraight"></a>`RouteStraight` |  | Straight clipped chords between node boundaries. |
| <a name="con-routecurvedarc"></a>`RouteCurvedArc` |  | Smooth inward-bowed quadratic arcs for intra-ring chords. |
| <a name="con-routeradialbundle"></a>`RouteRadialBundle` |  | Chords bundled gently toward their ring center. |

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : circular_mode,
  orderMethod : order_method,
  edgeRouting : edge_routing,
  root : Graph.node_id option,
  nodeSepPt : real,
  blockSepPt : real,
  componentGapPt : real,
  minRadiusPt : real,
  startAngleDeg : real,
  clockwise : bool,
  siftRounds : int,
  defaultNodeSize : Geom2d.size,
  defaultNodeShape : GraphShape.t,
  nodeSize : Graph.node_id -> Geom2d.size,
  nodeShape : Graph.node_id -> GraphShape.t,
  limits : GraphVizLimits.limits
}
```

Configuration record controlling circular layout mode, ordering, and ring spacing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `circular_mode` |  |
| <a name="fld-options.ordermethod"></a>`orderMethod` | `order_method` |  |
| <a name="fld-options.edgerouting"></a>`edgeRouting` | `edge_routing` |  |
| <a name="fld-options.root"></a>`root` | `Graph.node_id option` |  |
| <a name="fld-options.nodeseppt"></a>`nodeSepPt` | `real` |  |
| <a name="fld-options.blockseppt"></a>`blockSepPt` | `real` |  |
| <a name="fld-options.componentgappt"></a>`componentGapPt` | `real` |  |
| <a name="fld-options.minradiuspt"></a>`minRadiusPt` | `real` |  |
| <a name="fld-options.startangledeg"></a>`startAngleDeg` | `real` |  |
| <a name="fld-options.clockwise"></a>`clockwise` | `bool` |  |
| <a name="fld-options.siftrounds"></a>`siftRounds` | `int` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.defaultnodeshape"></a>`defaultNodeShape` | `GraphShape.t` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.nodeshape"></a>`nodeShape` | `Graph.node_id -> GraphShape.t` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  rings : Graph.node_id list list,
  blockCount : int,
  componentCount : int,
  crossings : int
}
```

Detailed circular layout result including per-ring vertex orders, block count, and crossings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.rings"></a>`rings` | `Graph.node_id list list` |  |
| <a name="fld-result.blockcount"></a>`blockCount` | `int` |  |
| <a name="fld-result.componentcount"></a>`componentCount` | `int` |  |
| <a name="fld-result.crossings"></a>`crossings` | `int` |  |

## Defaults and helpers

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default circular options ([`Auto`](#con-auto), [`OrderBaurBrandesSifting`](#con-orderbaurbrandessifting), [`RouteStraight`](#con-routestraight)).

**Example** `#mode defaultOptions = Auto andalso #orderMethod defaultOptions = OrderBaurBrandesSifting`

### <a name="val-defaultsinglecycleoptions"></a>`defaultSingleCycleOptions`

```sml
val defaultSingleCycleOptions : options
```

Default single-cycle options enforcing [`SingleCycle`](#con-singlecycle) with [`OrderBaurBrandesSifting`](#con-orderbaurbrandessifting).

**Example** `#mode defaultSingleCycleOptions = SingleCycle`

### <a name="val-defaultcircooptions"></a>`defaultCircoOptions`

```sml
val defaultCircoOptions : options
```

Default `circo`\-style biconnected ring options using [`BiconnectedCirco`](#con-biconnectedcirco).

**Example** `#mode defaultCircoOptions = BiconnectedCirco`

## Layout entry points

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` computes a 2D circular or biconnected ring layout for `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing `root`, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 4 andalso Vector.length (#edges lay) = 4 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` computes the 2D circular layout plus ring vertex orders, block count, and crossings.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing `root`, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val r = layoutWithResult defaultSingleCycleOptions g in #crossings r = 0 andalso List.length (#rings r) = 1 end`

### <a name="val-circularcrossings"></a>`circularCrossings`

```sml
val circularCrossings : Graph.node_id list * (Graph.node_id * Graph.node_id) list -> int
```

`circularCrossings (order, edges)` counts exact pairwise chord crossings for vertex order `order`.

**Example** `circularCrossings ([0, 1, 2, 3], [(0, 2), (1, 3)]) = 1 andalso circularCrossings ([0, 2, 1, 3], [(0, 2), (1, 3)]) = 0`

---

<sub>Generated by runedoc from lib/graphviz/graph\_circular\_sig.sml; do not edit.</sub>
