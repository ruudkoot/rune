# signature GRAPH_OVERLAP

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_OVERLAP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_overlap\_sig.sml](../../../../lib/graphviz/graph_overlap_sig.sml) |

## Synopsis

```sml
signature GRAPH_OVERLAP
structure GraphOverlap :> GRAPH_OVERLAP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphOverlap`](../str/GraphOverlap.md) | Node overlap removal and topology-preserving compaction: VPSC, FTA, Graphviz PRISM over Delaunay and `SparseKrylov.cg`, Gephi Noverlap, and Spore compaction. | [lib/graphviz/graph\_overlap.sml](../../../../lib/graphviz/graph_overlap.sml) |

Node overlap removal and topology-preserving compaction: VPSC, FTA,
Graphviz PRISM over Delaunay and [`SparseKrylov.cg`](../../sparse/sig/SPARSE_KRYLOV.md#val-cg), Gephi Noverlap, and Spore compaction.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Entry points](#entry-points)

## Interface

<pre>
signature GRAPH_OVERLAP =
sig
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-overlapvpsc">OverlapVpsc</a>
    | <a href="#con-overlapfta">OverlapFta</a>
    | <a href="#con-overlapprism">OverlapPrism</a>
    | <a href="#con-overlapnoverlap">OverlapNoverlap</a>
    | <a href="#con-compactionspore">CompactionSpore</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-options.paddingpt">paddingPt</a> : real,
    <a href="#fld-options.maxiterations">maxIterations</a> : int,
    <a href="#fld-options.preserveorder">preserveOrder</a> : bool,
    <a href="#fld-options.stepscale">stepScale</a> : real,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.iterations">iterations</a> : int,
    <a href="#fld-result.initialoverlaparea">initialOverlapArea</a> : real,
    <a href="#fld-result.finaloverlaparea">finalOverlapArea</a> : real,
    <a href="#fld-result.arearatio">areaRatio</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-withalgorithm">withAlgorithm</a> : algorithm -&gt; options -&gt; options
  val <a href="#val-removeoverlaps">removeOverlaps</a> : options -&gt; GraphGeom.layout -&gt; GraphGeom.layout
  val <a href="#val-removeoverlapswithresult">removeOverlapsWithResult</a> : options -&gt; GraphGeom.layout -&gt; result
end
</pre>

## Types

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    OverlapVpsc
  | OverlapFta
  | OverlapPrism
  | OverlapNoverlap
  | CompactionSpore
```

Node overlap removal and compaction algorithm.

![Overlapping input boxes resolved via Graphviz PRISM and tightened via Spore compaction.](../fig/GRAPH_OVERLAP-type-algorithm-overlap.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val tf = FontBook.latinModernPair
  fun mkNode (id, cx, cy, w, h) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = Geom2d.pt (cx, cy),
    shape = GraphShape.RoundedBox
  }
  val lay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkNode (0, 60.0, 56.0, 38.0, 22.0),
      mkNode (1, 74.0, 64.0, 34.0, 20.0),
      mkNode (2, 48.0, 68.0, 32.0, 22.0),
      mkNode (3, 66.0, 44.0, 30.0, 18.0),
      mkNode (4, 82.0, 54.0, 30.0, 20.0),
      mkNode (5, 58.0, 82.0, 36.0, 18.0)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [
      {edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (60.0, 56.0), Geom2d.pt (74.0, 64.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 1, segments = [Geom2d.SegLine (Geom2d.pt (60.0, 56.0), Geom2d.pt (48.0, 68.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 2, segments = [Geom2d.SegLine (Geom2d.pt (74.0, 64.0), Geom2d.pt (82.0, 54.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
    ],
    labels = Vector.fromList []
  }
  val prismLay = removeOverlaps (withAlgorithm OverlapPrism defaultOptions) lay0
  val sporeLay = removeOverlaps (withAlgorithm CompactionSpore defaultOptions) prismLay
  fun drawPanel (titleStr, lay : GraphGeom.layout, boxTarget : Geom2d.box, col) =
    let
      val fitted = GraphGeom.fitToBox (boxTarget, {marginPt = 8.0, preserveAspect = true}) lay
      val eSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val nSty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (100, 115, 135))} :: acc) [] (#edges fitted)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng, box = #box ng,
          fill = SOME (Draw.Solid (Color.withAlpha 0.78 col)),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (35, 65, 110))),
          strokeStyle = nSty
        } :: acc) [] (#nodes fitted)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = tf, sizePt = 8.5, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } titleStr
      val tx = #minX boxTarget + 0.5 * ((#maxX boxTarget - #minX boxTarget) - #widthPt p)
      val lbl = Draw.Paragraph {origin = Geom2d.pt (tx, 8.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 396.0,
    heightPt = 152.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawPanel ("Overlapping Input", lay0, {minX = 6.0, minY = 24.0, maxX = 128.0, maxY = 144.0}, Color.fromRgb8 (245, 185, 175)),
      drawPanel ("PRISM Overlap Removal", prismLay, {minX = 136.0, minY = 24.0, maxX = 258.0, maxY = 144.0}, Color.fromRgb8 (195, 225, 250)),
      drawPanel ("Spore Compaction", sporeLay, {minX = 266.0, minY = 24.0, maxX = 388.0, maxY = 144.0}, Color.fromRgb8 (195, 240, 210))
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-overlapvpsc"></a>`OverlapVpsc` |  | Dwyer-Marriott-Stuckey active-set VPSC separation constraints. |
| <a name="con-overlapfta"></a>`OverlapFta` |  | Force-Transfer Algorithm preserving X/Y relative ordering. |
| <a name="con-overlapprism"></a>`OverlapPrism` |  | Graphviz PRISM proximity stress model over Delaunay + `SparseKrylov.cg`. |
| <a name="con-overlapnoverlap"></a>`OverlapNoverlap` |  | Gephi iterative R-tree overlap-force repulsion. |
| <a name="con-compactionspore"></a>`CompactionSpore` |  | Eclipse `elk.sporeCompaction` topology-preserving area reduction. |

### <a name="type-options"></a>`options`

```sml
type options = {
  algorithm : algorithm,
  paddingPt : real,
  maxIterations : int,
  preserveOrder : bool,
  stepScale : real,
  limits : GraphVizLimits.limits
}
```

Configuration record for overlap removal and compaction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.algorithm"></a>`algorithm` | `algorithm` |  |
| <a name="fld-options.paddingpt"></a>`paddingPt` | `real` |  |
| <a name="fld-options.maxiterations"></a>`maxIterations` | `int` |  |
| <a name="fld-options.preserveorder"></a>`preserveOrder` | `bool` |  |
| <a name="fld-options.stepscale"></a>`stepScale` | `real` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  iterations : int,
  initialOverlapArea : real,
  finalOverlapArea : real,
  areaRatio : real
}
```

Detailed overlap removal and compaction summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-result.initialoverlaparea"></a>`initialOverlapArea` | `real` |  |
| <a name="fld-result.finaloverlaparea"></a>`finalOverlapArea` | `real` |  |
| <a name="fld-result.arearatio"></a>`areaRatio` | `real` |  |

## Defaults

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default overlap-removal options selecting [`OverlapVpsc`](#con-overlapvpsc) with `6.0` pt padding.

**Example** `#algorithm defaultOptions = OverlapVpsc andalso Real.== (#paddingPt defaultOptions, 6.0)`

### <a name="val-withalgorithm"></a>`withAlgorithm`

```sml
val withAlgorithm : algorithm -> options -> options
```

`withAlgorithm alg opts` returns `opts` with `#algorithm` set to `alg`.

**Example** `#algorithm (withAlgorithm OverlapPrism defaultOptions) = OverlapPrism`

## Entry points

### <a name="val-removeoverlaps"></a>`removeOverlaps`

```sml
val removeOverlaps : options -> GraphGeom.layout -> GraphGeom.layout
```

`removeOverlaps opts lay` resolves node overlaps (or compacts under [`CompactionSpore`](#con-compactionspore)) in `lay`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

![Comparison of OverlapVpsc active-set separation constraints and OverlapNoverlap R-tree repulsion.](../fig/GRAPH_OVERLAP-val-removeoverlaps.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  fun mkN (id, cx, cy, w, h) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = Geom2d.pt (cx, cy),
    shape = GraphShape.RoundedBox
  }
  val lay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkN (0, 60.0, 56.0, 44.0, 22.0),
      mkN (1, 70.0, 64.0, 38.0, 24.0),
      mkN (2, 52.0, 72.0, 36.0, 20.0),
      mkN (3, 76.0, 48.0, 32.0, 20.0),
      mkN (4, 44.0, 50.0, 34.0, 22.0)
    ],
    ports = Vector.fromList [], clusters = Vector.fromList [],
    edges = Vector.fromList [], labels = Vector.fromList []
  }
  val lVpsc = removeOverlaps (withAlgorithm OverlapVpsc defaultOptions) lay0
  val lNov = removeOverlaps (withAlgorithm OverlapNoverlap defaultOptions) lay0
  fun drawOne (title, target : Geom2d.box, lay : GraphGeom.layout, fillCol, strokeCol) =
    let
      val fitted = GraphGeom.fitToBox (target, {marginPt = 8.0, preserveAspect = true}) lay
      val sty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng, box = #box ng,
          fill = SOME (Draw.Solid (Color.withAlpha 0.72 fillCol)),
          stroke = SOME (Draw.Solid strokeCol), strokeStyle = sty
        } :: acc) [] (#nodes fitted)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val tx = #minX target + 0.5 * ((#maxX target - #minX target) - #widthPt p)
      val lbl = Draw.Paragraph {origin = Geom2d.pt (tx, 8.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: ns)
    end
in
  {
    widthPt = 396.0,
    heightPt = 152.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawOne ("VPSC Constraints", {minX = 12.0, minY = 26.0, maxX = 190.0, maxY = 144.0}, lVpsc, Color.fromRgb8 (190, 224, 250), Color.fromRgb8 (40, 80, 145)),
      drawOne ("Noverlap R-Tree Repulsion", {minX = 206.0, minY = 26.0, maxX = 384.0, maxY = 144.0}, lNov, Color.fromRgb8 (212, 242, 218), Color.fromRgb8 (40, 125, 75))
    ]
  }
end
```

</details>

**Example** `let val n0 : GraphGeom.node_geom = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box} val n1 : GraphGeom.node_geom = {node = 1, box = {minX = 5.0, minY = 5.0, maxX = 25.0, maxY = 25.0}, center = Geom2d.pt (15.0, 15.0), shape = GraphShape.Box} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [n0, n1], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val lay1 = removeOverlaps defaultOptions lay0 in Real.== (LayoutMetrics.nodeOverlapArea lay1, 0.0) end`

### <a name="val-removeoverlapswithresult"></a>`removeOverlapsWithResult`

```sml
val removeOverlapsWithResult : options -> GraphGeom.layout -> result
```

`removeOverlapsWithResult opts lay` removes node overlaps and reports iteration count and overlap/area metrics.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val n0 : GraphGeom.node_geom = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box} val n1 : GraphGeom.node_geom = {node = 1, box = {minX = 4.0, minY = 4.0, maxX = 24.0, maxY = 24.0}, center = Geom2d.pt (14.0, 14.0), shape = GraphShape.Box} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [n0, n1], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val r = removeOverlapsWithResult (withAlgorithm OverlapPrism defaultOptions) lay0 in Real.== (#finalOverlapArea r, 0.0) end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_overlap\_sig.sml; do not edit.</sub>
