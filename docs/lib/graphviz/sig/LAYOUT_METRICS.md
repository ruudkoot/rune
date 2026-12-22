# signature LAYOUT_METRICS

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **LAYOUT_METRICS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/layout\_metrics\_sig.sml](../../../../lib/graphviz/layout_metrics_sig.sml) |

## Synopsis

```sml
signature LAYOUT_METRICS
structure LayoutMetrics :> LAYOUT_METRICS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LayoutMetrics`](../str/LayoutMetrics.md) | Quantitative aesthetic quality evaluator over resolved GraphGeom.layout instances: crossings, overlaps, edge length stats, stress, bends, angular resolution, area, aspect ratio, and symmetry. | [lib/graphviz/layout\_metrics.sml](../../../../lib/graphviz/layout_metrics.sml) |

Quantitative aesthetic quality evaluator over resolved [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout)
instances: crossings, overlaps, edge length stats, stress, bends, angular
resolution, area, aspect ratio, and symmetry.

## Contents

[Types](#types) &middot;
[Evaluators](#evaluators)

## Interface

<pre>
signature LAYOUT_METRICS =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.crossings">crossings</a> : int,
    <a href="#fld-t.edgenodeoverlaps">edgeNodeOverlaps</a> : int,
    <a href="#fld-t.nodeoverlaparea">nodeOverlapArea</a> : real,
    <a href="#fld-t.labeloverlaps">labelOverlaps</a> : int,
    <a href="#fld-t.totaledgelength">totalEdgeLength</a> : real,
    <a href="#fld-t.meanedgelength">meanEdgeLength</a> : real,
    <a href="#fld-t.edgelengthvariance">edgeLengthVariance</a> : real,
    <a href="#fld-t.edgelengthcv">edgeLengthCv</a> : real,
    <a href="#fld-t.normalizedstress">normalizedStress</a> : real,
    <a href="#fld-t.bendcount">bendCount</a> : int,
    <a href="#fld-t.minangularresolutiondeg">minAngularResolutionDeg</a> : real,
    <a href="#fld-t.bboxarea">bboxArea</a> : real,
    <a href="#fld-t.aspectratio">aspectRatio</a> : real,
    <a href="#fld-t.symmetryscore">symmetryScore</a> : real
  }
  val <a href="#val-evaluate">evaluate</a> : ('n, 'e) Graph.t * GraphGeom.layout -&gt; t
  val <a href="#val-evaluatelayout">evaluateLayout</a> : GraphGeom.layout -&gt; t
  val <a href="#val-crossings">crossings</a> : GraphGeom.layout -&gt; int
  val <a href="#val-edgenodeoverlaps">edgeNodeOverlaps</a> : ('n, 'e) Graph.t * GraphGeom.layout -&gt; int
  val <a href="#val-nodeoverlaparea">nodeOverlapArea</a> : GraphGeom.layout -&gt; real
  val <a href="#val-labeloverlaps">labelOverlaps</a> : GraphGeom.layout -&gt; int
  val <a href="#val-normalizedstress">normalizedStress</a> : ('n, 'e) Graph.t * GraphGeom.layout -&gt; real
  val <a href="#val-minangularresolutiondeg">minAngularResolutionDeg</a> : ('n, 'e) Graph.t * GraphGeom.layout -&gt; real
  val <a href="#val-symmetryscore">symmetryScore</a> : GraphGeom.layout -&gt; real
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  crossings : int,
  edgeNodeOverlaps : int,
  nodeOverlapArea : real,
  labelOverlaps : int,
  totalEdgeLength : real,
  meanEdgeLength : real,
  edgeLengthVariance : real,
  edgeLengthCv : real,
  normalizedStress : real,
  bendCount : int,
  minAngularResolutionDeg : real,
  bboxArea : real,
  aspectRatio : real,
  symmetryScore : real
}
```

Quantitative aesthetic summary for a resolved 2D graph layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.crossings"></a>`crossings` | `int` |  |
| <a name="fld-t.edgenodeoverlaps"></a>`edgeNodeOverlaps` | `int` |  |
| <a name="fld-t.nodeoverlaparea"></a>`nodeOverlapArea` | `real` |  |
| <a name="fld-t.labeloverlaps"></a>`labelOverlaps` | `int` |  |
| <a name="fld-t.totaledgelength"></a>`totalEdgeLength` | `real` |  |
| <a name="fld-t.meanedgelength"></a>`meanEdgeLength` | `real` |  |
| <a name="fld-t.edgelengthvariance"></a>`edgeLengthVariance` | `real` |  |
| <a name="fld-t.edgelengthcv"></a>`edgeLengthCv` | `real` |  |
| <a name="fld-t.normalizedstress"></a>`normalizedStress` | `real` |  |
| <a name="fld-t.bendcount"></a>`bendCount` | `int` |  |
| <a name="fld-t.minangularresolutiondeg"></a>`minAngularResolutionDeg` | `real` |  |
| <a name="fld-t.bboxarea"></a>`bboxArea` | `real` |  |
| <a name="fld-t.aspectratio"></a>`aspectRatio` | `real` |  |
| <a name="fld-t.symmetryscore"></a>`symmetryScore` | `real` |  |

## Evaluators

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : ('n, 'e) Graph.t * GraphGeom.layout -> t
```

`evaluate (g, lay)` computes all quantitative aesthetic metrics for `lay` with topology from `g`.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val n0 = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val n1 = {node = 1, box = {minX = 30.0, minY = 0.0, maxX = 40.0, maxY = 10.0}, center = Geom2d.pt (35.0, 5.0), shape = GraphShape.Box} val e0 = {edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (10.0, 5.0), Geom2d.pt (30.0, 5.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE} val lay = GraphGeom.makeLayout {nodes = Vector.fromList [n0, n1], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [e0], labels = Vector.fromList []} val m = evaluate (g, lay) in #crossings m = 0 andalso Real.abs (#totalEdgeLength m - 20.0) < 1.0e~9 end`

### <a name="val-evaluatelayout"></a>`evaluateLayout`

```sml
val evaluateLayout : GraphGeom.layout -> t
```

`evaluateLayout lay` computes purely geometric metrics over `lay` without graph topology (`normalizedStress = 0.0`).

**Example** `#crossings (evaluateLayout GraphGeom.emptyLayout) = 0 andalso Real.== (#symmetryScore (evaluateLayout GraphGeom.emptyLayout), 1.0)`

### <a name="val-crossings"></a>`crossings`

```sml
val crossings : GraphGeom.layout -> int
```

`crossings lay` counts pairwise edge-edge intersections across all routed edges in `lay`.

**Example** `crossings GraphGeom.emptyLayout = 0`

### <a name="val-edgenodeoverlaps"></a>`edgeNodeOverlaps`

```sml
val edgeNodeOverlaps : ('n, 'e) Graph.t * GraphGeom.layout -> int
```

`edgeNodeOverlaps (g, lay)` counts `(edge, non-incident node)` pairs where an edge enters a node box interior.

**Example** `edgeNodeOverlaps (Graph.empty Graph.Undirected, GraphGeom.emptyLayout) = 0`

### <a name="val-nodeoverlaparea"></a>`nodeOverlapArea`

```sml
val nodeOverlapArea : GraphGeom.layout -> real
```

`nodeOverlapArea lay` computes total pairwise overlap area across all node boxes in `lay`.

**Example** `Real.== (nodeOverlapArea GraphGeom.emptyLayout, 0.0)`

### <a name="val-labeloverlaps"></a>`labelOverlaps`

```sml
val labelOverlaps : GraphGeom.layout -> int
```

`labelOverlaps lay` counts pairwise overlapping label bounding boxes in `lay`.

**Example** `labelOverlaps GraphGeom.emptyLayout = 0`

### <a name="val-normalizedstress"></a>`normalizedStress`

```sml
val normalizedStress : ('n, 'e) Graph.t * GraphGeom.layout -> real
```

`normalizedStress (g, lay)` computes scale-normalized Kruskal stress energy between `g` and `lay`.

**Example** `Real.== (normalizedStress (Graph.empty Graph.Undirected, GraphGeom.emptyLayout), 0.0)`

### <a name="val-minangularresolutiondeg"></a>`minAngularResolutionDeg`

```sml
val minAngularResolutionDeg : ('n, 'e) Graph.t * GraphGeom.layout -> real
```

`minAngularResolutionDeg (g, lay)` returns the smallest angle in degrees between adjacent incident edges at any node.

**Example** `Real.== (minAngularResolutionDeg (Graph.empty Graph.Undirected, GraphGeom.emptyLayout), 180.0)`

### <a name="val-symmetryscore"></a>`symmetryScore`

```sml
val symmetryScore : GraphGeom.layout -> real
```

`symmetryScore lay` estimates reflective and central point symmetry of node centers in `[0.0, 1.0]`.

**Example** `Real.== (symmetryScore GraphGeom.emptyLayout, 1.0)`

---

<sub>Generated by runedoc from lib/graphviz/layout\_metrics\_sig.sml; do not edit.</sub>
