# signature GRAPH_ORTHO

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_ORTHO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_ortho\_sig.sml](../../../../lib/graphviz/graph_ortho_sig.sml) |

## Synopsis

```sml
signature GRAPH_ORTHO
structure GraphOrtho :> GRAPH_ORTHO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphOrtho`](../str/GraphOrtho.md) | Orthogonal, planar straight-line, upward planar, visibility, series-parallel, and octilinear metro-map graph layout engines. | [lib/graphviz/graph\_ortho.sml](../../../../lib/graphviz/graph_ortho.sml) |

Orthogonal, planar straight-line, upward planar, visibility, series-parallel,
and octilinear metro-map graph layout engines.

## Contents

[Configuration types](#configuration-types) &middot;
[Defaults and modifiers](#defaults-and-modifiers) &middot;
[Layout entry points](#layout-entry-points) &middot;
[Geometric validators](#geometric-validators)

## Interface

<pre>
signature GRAPH_ORTHO =
sig
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-orthotamassia">OrthoTamassia</a>
    | <a href="#con-orthokandinsky">OrthoKandinsky</a>
    | <a href="#con-straightschnyder">StraightSchnyder</a>
    | <a href="#con-straightfpp">StraightFpp</a>
    | <a href="#con-straighttutte">StraightTutte</a>
    | <a href="#con-upwardplanar">UpwardPlanar</a>
    | <a href="#con-visibilityrep">VisibilityRep</a>
    | <a href="#con-seriesparallel">SeriesParallel</a>
    | <a href="#con-octilinearmetro">OctilinearMetro</a>
  datatype <a href="#type-compactor">compactor</a> =
      <a href="#con-compactflow">CompactFlow</a>
    | <a href="#con-compactvpsc">CompactVpsc</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-options.compactor">compactor</a> : compactor,
    <a href="#fld-options.gridsteppt">gridStepPt</a> : real,
    <a href="#fld-options.nodeseppt">nodesepPt</a> : real,
    <a href="#fld-options.rankseppt">ranksepPt</a> : real,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.defaultnodeshape">defaultNodeShape</a> : GraphShape.t,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.nodeshape">nodeShape</a> : Graph.node_id -&gt; GraphShape.t,
    <a href="#fld-options.initialpos">initialPos</a> : (Graph.node_id -&gt; Geom2d.point) option,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.crossingdummynodes">crossingDummyNodes</a> : Graph.node_id list,
    <a href="#fld-result.crossingpoints">crossingPoints</a> : Geom2d.point list,
    <a href="#fld-result.crossingcount">crossingCount</a> : int,
    <a href="#fld-result.bendcount">bendCount</a> : int,
    <a href="#fld-result.componentcount">componentCount</a> : int,
    <a href="#fld-result.usedplanar">usedPlanar</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-withalgorithm">withAlgorithm</a> : algorithm -&gt; options -&gt; options
  val <a href="#val-withcompactor">withCompactor</a> : compactor -&gt; options -&gt; options
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-isstrictlyorthogonal">isStrictlyOrthogonal</a> : GraphGeom.layout -&gt; bool
  val <a href="#val-isstrictlyoctilinear">isStrictlyOctilinear</a> : GraphGeom.layout -&gt; bool
end
</pre>

## Configuration types

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    OrthoTamassia
  | OrthoKandinsky
  | StraightSchnyder
  | StraightFpp
  | StraightTutte
  | UpwardPlanar
  | VisibilityRep
  | SeriesParallel
  | OctilinearMetro
```

Orthogonal, planar straight-line, visibility, series-parallel, or metro algorithm.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orthotamassia"></a>`OrthoTamassia` |  | OGDF planarization plus Tamassia min-cost-flow orthogonalization. |
| <a name="con-orthokandinsky"></a>`OrthoKandinsky` |  | Arbitrary-degree Kandinsky cage/grid min-cost-flow orthogonalization. |
| <a name="con-straightschnyder"></a>`StraightSchnyder` |  | Schnyder grid wood straight-line drawing for planar graphs. |
| <a name="con-straightfpp"></a>`StraightFpp` |  | Fraysseix-Pach-Pollack canonical-ordering straight-line grid drawing. |
| <a name="con-straighttutte"></a>`StraightTutte` |  | Tutte barycentric convex-polygon drawing via `SparseKrylov.cg`. |
| <a name="con-upwardplanar"></a>`UpwardPlanar` |  | Upward planar drawing for planar st-DAGs. |
| <a name="con-visibilityrep"></a>`VisibilityRep` |  | Tamassia-Tollis horizontal-bar and vertical-segment visibility layout. |
| <a name="con-seriesparallel"></a>`SeriesParallel` |  | Recursive SP-tree layout via GraphStruct.seriesParallel. |
| <a name="con-octilinearmetro"></a>`OctilinearMetro` |  | Schematic 45-degree-multiple octilinear metro-map layout. |

### <a name="type-compactor"></a>`compactor`

```sml
datatype compactor =
    CompactFlow
  | CompactVpsc
```

Compaction solver applied after orthogonalization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-compactflow"></a>`CompactFlow` |  | Minimum-length 1D compaction via GraphFlow.networkSimplex. |
| <a name="con-compactvpsc"></a>`CompactVpsc` |  | Minimum quadratic deviation compaction via Geom2dMesh.vpscSolve. |

### <a name="type-options"></a>`options`

```sml
type options = {
  algorithm : algorithm,
  compactor : compactor,
  gridStepPt : real,
  nodesepPt : real,
  ranksepPt : real,
  defaultNodeSize : Geom2d.size,
  defaultNodeShape : GraphShape.t,
  nodeSize : Graph.node_id -> Geom2d.size,
  nodeShape : Graph.node_id -> GraphShape.t,
  initialPos : (Graph.node_id -> Geom2d.point) option,
  limits : GraphVizLimits.limits
}
```

Configuration record for orthogonal, planar, and schematic graph layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.algorithm"></a>`algorithm` | `algorithm` |  |
| <a name="fld-options.compactor"></a>`compactor` | `compactor` |  |
| <a name="fld-options.gridsteppt"></a>`gridStepPt` | `real` |  |
| <a name="fld-options.nodeseppt"></a>`nodesepPt` | `real` |  |
| <a name="fld-options.rankseppt"></a>`ranksepPt` | `real` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.defaultnodeshape"></a>`defaultNodeShape` | `GraphShape.t` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.nodeshape"></a>`nodeShape` | `Graph.node_id -> GraphShape.t` |  |
| <a name="fld-options.initialpos"></a>`initialPos` | `(Graph.node_id -> Geom2d.point) option` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  crossingDummyNodes : Graph.node_id list,
  crossingPoints : Geom2d.point list,
  crossingCount : int,
  bendCount : int,
  componentCount : int,
  usedPlanar : bool
}
```

Detailed layout result reporting planarization crossings, bends, and components.

![Comparison of Tamassia orthogonal, Schnyder straight-line, Tamassia-Tollis visibility, and octilinear metro layouts.](../fig/GRAPH_ORTHO-type-result.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val tf = FontBook.latinModernPair
  val k4 = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3],
    edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()), (0, 2, ()), (1, 3, ())]
  }
  val st = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4],
    edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (0, 3, ()), (1, 3, ()), (2, 3, ()), (0, 4, ()), (1, 4, ()), (3, 4, ())]
  }
  val gVis = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (0, 3, ())]
  }
  val gMetro = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 5, ()), (1, 4, ()), (0, 3, ())]
  }
  val baseOpts = {
    algorithm = OrthoTamassia,
    compactor = CompactFlow,
    gridStepPt = 18.0,
    nodesepPt = 14.0,
    ranksepPt = 20.0,
    defaultNodeSize = {width = 14.0, height = 14.0},
    defaultNodeShape = GraphShape.RoundedBox,
    nodeSize = fn _ => {width = 14.0, height = 14.0},
    nodeShape = fn _ => GraphShape.RoundedBox,
    initialPos = NONE,
    limits = GraphVizLimits.defaultLimits
  }
  val l1 = layout (withAlgorithm OrthoTamassia baseOpts) k4
  val l2 = layout (withAlgorithm StraightSchnyder baseOpts) st
  val l3 = layout (withAlgorithm VisibilityRep baseOpts) gVis
  val l4 = layout (withAlgorithm OctilinearMetro baseOpts) gMetro
  val panelW = 195.0
  val panelH = 145.0
  val gap = 12.0
  val w = 2.0 * panelW + 3.0 * gap
  val h = 2.0 * panelH + 3.0 * gap
  fun drawPanel (col, row, title, lay : GraphGeom.layout, edgeCol) =
    let
      val px = gap + Real.fromInt col * (panelW + gap)
      val py = gap + Real.fromInt row * (panelH + gap)
      val frame = Draw.FillAndStroke {
        contours = DrawPath.roundedRect ({minX = px, minY = py, maxX = px + panelW, maxY = py + panelH}, 4.0, 4.0),
        rule = Draw.NonZero,
        fill = Draw.Solid (Color.fromRgb8 (250, 251, 253)),
        style = {widthPt = 0.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (Color.fromRgb8 (200, 210, 224))
      }
      val para = FontLayout.layoutParagraph {
        book = book, typeface = tf, sizePt = 8.5, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } title
      val titleN = Draw.Paragraph {origin = Geom2d.pt (px + 8.0, py + 6.0), paragraph = para, paint = Draw.Solid Color.black}
      val innerBox = {minX = px + 10.0, minY = py + 22.0, maxX = px + panelW - 10.0, maxY = py + panelH - 8.0}
      val fitted = GraphGeom.fitToBox (innerBox, {marginPt = 4.0, preserveAspect = true}) lay
      val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid edgeCol} :: acc) [] (#edges fitted)
      val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng, box = #box ng,
          fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
          strokeStyle = nSty
        } :: acc) [] (#nodes fitted)
    in
      Draw.Group (frame :: titleN :: (eNodes @ nNodes))
    end
in
  {
    widthPt = w,
    heightPt = h,
    background = SOME Color.white,
    root = Draw.Group [
      drawPanel (0, 0, "Tamassia Orthogonal (K4)", l1, Color.fromRgb8 (55, 95, 150)),
      drawPanel (1, 0, "Schnyder Straight-Line", l2, Color.fromRgb8 (45, 130, 95)),
      drawPanel (0, 1, "Tamassia-Tollis Visibility", l3, Color.fromRgb8 (145, 75, 55)),
      drawPanel (1, 1, "Octilinear Metro-Map", l4, Color.fromRgb8 (125, 65, 155))
    ]
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.crossingdummynodes"></a>`crossingDummyNodes` | `Graph.node_id list` |  |
| <a name="fld-result.crossingpoints"></a>`crossingPoints` | `Geom2d.point list` |  |
| <a name="fld-result.crossingcount"></a>`crossingCount` | `int` |  |
| <a name="fld-result.bendcount"></a>`bendCount` | `int` |  |
| <a name="fld-result.componentcount"></a>`componentCount` | `int` |  |
| <a name="fld-result.usedplanar"></a>`usedPlanar` | `bool` |  |

## Defaults and modifiers

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options using [`OrthoTamassia`](#con-orthotamassia) and [`CompactFlow`](#con-compactflow).

**Example** `#algorithm defaultOptions = OrthoTamassia andalso #compactor defaultOptions = CompactFlow`

### <a name="val-withalgorithm"></a>`withAlgorithm`

```sml
val withAlgorithm : algorithm -> options -> options
```

`withAlgorithm alg opts` returns `opts` with `#algorithm` set to `alg`.

**Example** `#algorithm (withAlgorithm OctilinearMetro defaultOptions) = OctilinearMetro`

### <a name="val-withcompactor"></a>`withCompactor`

```sml
val withCompactor : compactor -> options -> options
```

`withCompactor cmp opts` returns `opts` with `#compactor` set to `cmp`.

**Example** `#compactor (withCompactor CompactVpsc defaultOptions) = CompactVpsc`

## Layout entry points

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` computes a 2D orthogonal, planar, visibility, or metro layout for `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, `NotDag` for cyclic input under [`UpwardPlanar`](#con-upwardplanar), or exceeded limits.

![Side-by-side comparison of Kandinsky orthogonal (OrthoKandinsky) and Tutte barycentric (StraightTutte) layouts.](../fig/GRAPH_ORTHO-val-layout.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val gHub = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6],
    edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (0, 5, ()), (0, 6, ()), (1, 2, ()), (3, 4, ()), (5, 6, ())]
  }
  val gPlanar = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (0, 3, ()), (1, 3, ()), (1, 4, ()), (2, 4, ()), (2, 5, ()), (0, 5, ()), (3, 4, ()), (4, 5, ()), (5, 3, ())]
  }
  val lKand = layout (withAlgorithm OrthoKandinsky defaultOptions) gHub
  val lTutte = layout (withAlgorithm StraightTutte defaultOptions) gPlanar
  fun drawPanel (px, title, lay0 : GraphGeom.layout, edgeCol) =
    let
      val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
      val eSty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid edgeCol} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.RoundedBox, box = #box ng,
          fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
          strokeStyle = nSty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 398.0,
    heightPt = 188.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawPanel (10.0, "Kandinsky Orthogonal (Hub)", lKand, Color.fromRgb8 (50, 95, 155)),
      drawPanel (204.0, "Tutte Barycentric Planar", lTutte, Color.fromRgb8 (45, 130, 95))
    ]
  }
end
```

</details>

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 4 andalso isStrictlyOrthogonal lay end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` computes the 2D layout and reports crossings, bends, and component count.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, `NotDag` for cyclic input under [`UpwardPlanar`](#con-upwardplanar), or exceeded limits.

**Example** `let val k5 = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3, 4], edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (1, 2, ()), (1, 3, ()), (1, 4, ()), (2, 3, ()), (2, 4, ()), (3, 4, ())]} val r = layoutWithResult defaultOptions k5 in #crossingCount r = 1 andalso isStrictlyOrthogonal (#layout r) end`

## Geometric validators

### <a name="val-isstrictlyorthogonal"></a>`isStrictlyOrthogonal`

```sml
val isStrictlyOrthogonal : GraphGeom.layout -> bool
```

`isStrictlyOrthogonal lay` returns `true` iff every edge segment in `lay` is strictly horizontal or vertical.

**Example** `isStrictlyOrthogonal GraphGeom.emptyLayout`

### <a name="val-isstrictlyoctilinear"></a>`isStrictlyOctilinear`

```sml
val isStrictlyOctilinear : GraphGeom.layout -> bool
```

`isStrictlyOctilinear lay` returns `true` iff every edge segment in `lay` lies on a 45-degree multiple.

![Series-parallel SP-tree decomposition (SeriesParallel) beside an octilinear schematic transit network (OctilinearMetro).](../fig/GRAPH_ORTHO-val-isstrictlyoctilinear.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val gSp = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (1, 3, ()), (0, 2, ()), (2, 3, ()), (3, 4, ()), (3, 5, ()), (4, 5, ())]
  }
  val gMetro = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (4, 2, ()), (2, 5, ()), (5, 6, ()), (1, 7, ()), (7, 5, ())]
  }
  val lSp = layout (withAlgorithm SeriesParallel defaultOptions) gSp
  val lMet = layout (withAlgorithm OctilinearMetro defaultOptions) gMetro
  fun drawOne (px, title, lay0 : GraphGeom.layout, col) =
    let
      val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) lay0
      val eSty = {widthPt = 1.5, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid col} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle, box = #box ng,
          fill = SOME (Draw.Solid Color.white),
          stroke = SOME (Draw.Solid col),
          strokeStyle = nSty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 398.0,
    heightPt = 182.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawOne (10.0, "Series-Parallel SP-Tree", lSp, Color.fromRgb8 (45, 115, 175)),
      drawOne (204.0, "Octilinear Metro Schematic", lMet, Color.fromRgb8 (175, 70, 50))
    ]
  }
end
```

</details>

**Example** `isStrictlyOctilinear GraphGeom.emptyLayout`

---

<sub>Generated by runedoc from lib/graphviz/graph\_ortho\_sig.sml; do not edit.</sub>
