# signature GRAPH_VIZ_STAT

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_VIZ_STAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graphviz\_stat\_sig.sml](../../../../lib/graphviz/graphviz_stat_sig.sml) |

## Synopsis

```sml
signature GRAPH_VIZ_STAT
structure GraphVizStat :> GRAPH_VIZ_STAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphVizStat`](../str/GraphVizStat.md) | Tier-2 polymorphic typed ggraph and Gephi aesthetic projection layer over VizScale, VizLegend, VizFigure, and lib/graph analytics (M19). | [lib/graphviz/graphviz\_stat.sml](../../../../lib/graphviz/graphviz_stat.sml) |

Tier-2 polymorphic statistical graph aesthetic layer over [`VizScale`](../../viz/str/VizScale.md),
[`VizLegend`](../../viz/str/VizLegend.md), [`VizFigure`](../../viz/str/VizFigure.md), and `lib/graph` analytics.

Supports ggraph and Gephi node/edge mappings, community detection coloring,
centrality sizing, and small-multiple node/edge faceting.

## Contents

[Types](#types) &middot;
[Constructors and aesthetic mappings](#constructors-and-aesthetic-mappings) &middot;
[Direct lib/graph analytics bindings](#direct-libgraph-analytics-bindings) &middot;
[Small-multiple faceting](#small-multiple-faceting) &middot;
[Lowering and rendering](#lowering-and-rendering)

## Interface

<pre>
signature GRAPH_VIZ_STAT =
sig
  datatype <a href="#type-edge_geom_kind">edge_geom_kind</a> =
      <a href="#con-edgelink">EdgeLink</a>
    | <a href="#con-edgearc">EdgeArc</a>
    | <a href="#con-edgefan">EdgeFan</a>
    | <a href="#con-edgebend">EdgeBend</a>
    | <a href="#con-edgediagonal">EdgeDiagonal</a>
    | <a href="#con-edgeelbow">EdgeElbow</a>
    | <a href="#con-edgebundle">EdgeBundle</a>
    | <a href="#con-edgeloop">EdgeLoop</a>
  datatype <a href="#type-community_method">community_method</a> =
      <a href="#con-commlouvain">CommLouvain</a>
    | <a href="#con-commleiden">CommLeiden</a>
    | <a href="#con-commlabelprop">CommLabelProp</a>
  datatype <a href="#type-centrality_method">centrality_method</a> =
      <a href="#con-centdegree">CentDegree</a>
    | <a href="#con-centpagerank">CentPageRank</a>
    | <a href="#con-centbetweenness">CentBetweenness</a>
    | <a href="#con-centcloseness">CentCloseness</a>
    | <a href="#con-centeigenvector">CentEigenvector</a>
  type ('n, 'e) <a href="#type-t">t</a>
  val <a href="#val-fromgraph">fromGraph</a> : ('n, 'e) Graph.t -&gt; ('n, 'e) t
  val <a href="#val-fromdiagram">fromDiagram</a> : ('n, 'e) GraphViz.diagram -&gt; ('n, 'e) t
  val <a href="#val-visualizeby">visualizeBy</a> : {
    <a href="#fld-visualizeby.nodecolor">nodeColor</a> : ('n -&gt; string) option,
    <a href="#fld-visualizeby.nodesize">nodeSize</a> : ('n -&gt; real) option,
    <a href="#fld-visualizeby.nodeshape">nodeShape</a> : ('n -&gt; string) option,
    <a href="#fld-visualizeby.nodelabel">nodeLabel</a> : ('n -&gt; string) option,
    <a href="#fld-visualizeby.edgecolor">edgeColor</a> : ('e -&gt; string) option,
    <a href="#fld-visualizeby.edgewidth">edgeWidth</a> : ('e -&gt; real) option,
    <a href="#fld-visualizeby.edgedash">edgeDash</a> : ('e -&gt; string) option,
    <a href="#fld-visualizeby.edgegeom">edgeGeom</a> : edge_geom_kind option
  } -&gt; ('n, 'e) GraphViz.diagram -&gt; ('n, 'e) t
  val <a href="#val-nodecolorby">nodeColorBy</a> : ('n -&gt; string) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-nodecolorcontinuous">nodeColorContinuous</a> : {
    <a href="#fld-nodecolorcontinuous.colormap">colormap</a> : (real * Color.t) list,
    <a href="#fld-nodecolorcontinuous.label">label</a> : string option,
    <a href="#fld-nodecolorcontinuous.value">value</a> : 'n -&gt; real
  } -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-nodesizeby">nodeSizeBy</a> : ('n -&gt; real) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-nodeshapeby">nodeShapeBy</a> : ('n -&gt; string) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-nodelabelby">nodeLabelBy</a> : ('n -&gt; string) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-edgecolorby">edgeColorBy</a> : ('e -&gt; string) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-edgecolorcontinuous">edgeColorContinuous</a> : {
    <a href="#fld-edgecolorcontinuous.colormap">colormap</a> : (real * Color.t) list,
    <a href="#fld-edgecolorcontinuous.value">value</a> : 'e -&gt; real
  } -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-edgewidthby">edgeWidthBy</a> : ('e -&gt; real) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-edgedashby">edgeDashBy</a> : ('e -&gt; string) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-edgegeom">edgeGeom</a> : edge_geom_kind -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-colorbycommunity">colorByCommunity</a> : community_method -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-sizebycentrality">sizeByCentrality</a> : centrality_method -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-facetnodes">facetNodes</a> : {
    <a href="#fld-facetnodes.by">by</a> : 'n -&gt; string,
    <a href="#fld-facetnodes.cols">cols</a> : int,
    <a href="#fld-facetnodes.sharedlayout">sharedLayout</a> : bool
  } -&gt; ('n, 'e) t -&gt; VizFigure.t
  val <a href="#val-facetedges">facetEdges</a> : {
    <a href="#fld-facetedges.by">by</a> : 'e -&gt; string,
    <a href="#fld-facetedges.cols">cols</a> : int,
    <a href="#fld-facetedges.sharedlayout">sharedLayout</a> : bool
  } -&gt; ('n, 'e) t -&gt; VizFigure.t
  val <a href="#val-todiagram">toDiagram</a> : ('n, 'e) t -&gt; ('n, 'e) GraphViz.diagram
  val <a href="#val-topanel">toPanel</a> : ('n, 'e) t -&gt; VizFigure.panel
  val <a href="#val-tofigure">toFigure</a> : ('n, 'e) t -&gt; VizFigure.t
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; ('n, 'e) t -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * VizText.image_options -&gt; ('n, 'e) t -&gt; Image.t
end
</pre>

## Types

### <a name="type-edge_geom_kind"></a>`edge_geom_kind`

```sml
datatype edge_geom_kind =
    EdgeLink
  | EdgeArc
  | EdgeFan
  | EdgeBend
  | EdgeDiagonal
  | EdgeElbow
  | EdgeBundle
  | EdgeLoop
```

Aesthetic edge geometry family mirroring `ggraph` edge geoms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-edgelink"></a>`EdgeLink` |  | Straight boundary-clipped edge segments. |
| <a name="con-edgearc"></a>`EdgeArc` |  | Smooth curved arc edges. |
| <a name="con-edgefan"></a>`EdgeFan` |  | Separated parallel fan arcs for multi-edges. |
| <a name="con-edgebend"></a>`EdgeBend` |  | Pronounced curved bends. |
| <a name="con-edgediagonal"></a>`EdgeDiagonal` |  | Smooth funnel/cubic diagonal splines. |
| <a name="con-edgeelbow"></a>`EdgeElbow` |  | Manhattan orthogonal channel elbows. |
| <a name="con-edgebundle"></a>`EdgeBundle` |  | Hierarchical edge bundling over clusters when present. |
| <a name="con-edgeloop"></a>`EdgeLoop` |  | Self-loop teardrop curves. |

### <a name="type-community_method"></a>`community_method`

```sml
datatype community_method =
    CommLouvain
  | CommLeiden
  | CommLabelProp
```

Community detection backend for [`colorByCommunity`](#val-colorbycommunity).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-commlouvain"></a>`CommLouvain` |  | Multilevel Louvain modularity optimization. |
| <a name="con-commleiden"></a>`CommLeiden` |  | Connected-community Leiden modularity refinement. |
| <a name="con-commlabelprop"></a>`CommLabelProp` |  | Asynchronous label propagation. |

### <a name="type-centrality_method"></a>`centrality_method`

```sml
datatype centrality_method =
    CentDegree
  | CentPageRank
  | CentBetweenness
  | CentCloseness
  | CentEigenvector
```

Centrality measure backend for [`sizeByCentrality`](#val-sizebycentrality).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-centdegree"></a>`CentDegree` |  | Total vertex degree. |
| <a name="con-centpagerank"></a>`CentPageRank` |  | Damped PageRank eigenvector score. |
| <a name="con-centbetweenness"></a>`CentBetweenness` |  | Exact Brandes shortest-path betweenness. |
| <a name="con-centcloseness"></a>`CentCloseness` |  | Harmonic closeness centrality. |
| <a name="con-centeigenvector"></a>`CentEigenvector` |  | Dominant adjacency eigenvector centrality. |

### <a name="type-t"></a>`t`

```sml
type ('n, 'e) t
```

Polymorphic typed statistical graph visualization specification.

![Typed GraphVizStat aesthetic projection colored by Louvain community and sized by PageRank centrality.](../fig/GRAPH_VIZ_STAT-type-t.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = ["A0", "A1", "A2", "A3", "B0", "B1", "B2", "B3"],
    edges = [
      (0, 1, 1.0), (1, 2, 1.0), (2, 3, 1.0), (3, 0, 1.0), (0, 2, 1.0),
      (4, 5, 1.0), (5, 6, 1.0), (6, 7, 1.0), (7, 4, 1.0), (4, 6, 1.0),
      (2, 4, 0.5)
    ]
  }
  val d =
    GraphViz.withTitle "Community Color + PageRank Size" (
      GraphViz.withSizePt (360.0, 220.0) (
        GraphViz.diagram g))
  val st =
    sizeByCentrality CentPageRank (
      colorByCommunity CommLouvain (
        nodeLabelBy (fn s => s) (
          edgeWidthBy (fn w => w) (
            fromDiagram d))))
in
  toDraw book st
end
```

</details>

## Constructors and aesthetic mappings

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : ('n, 'e) Graph.t -> ('n, 'e) t
```

`fromGraph g` lifts [`Graph.t`](../../graph/sig/GRAPH.md#type-t) into a statistical aesthetic specification.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, 1.0)]} val sc = toDraw (FontBook.default ()) (fromGraph g) in #widthPt sc > 0.0 end`

### <a name="val-fromdiagram"></a>`fromDiagram`

```sml
val fromDiagram : ('n, 'e) GraphViz.diagram -> ('n, 'e) t
```

`fromDiagram d` lifts a configured [`GraphViz.diagram`](../sig/GRAPH_VIZ.md#val-diagram) into a statistical specification.

**Example** `let val sc = toDraw (FontBook.default ()) (fromDiagram (GraphViz.chain () [0, 1])) in #widthPt sc > 0.0 end`

### <a name="val-visualizeby"></a>`visualizeBy`

```sml
val visualizeBy : {
  nodeColor : ('n -> string) option,
  nodeSize : ('n -> real) option,
  nodeShape : ('n -> string) option,
  nodeLabel : ('n -> string) option,
  edgeColor : ('e -> string) option,
  edgeWidth : ('e -> real) option,
  edgeDash : ('e -> string) option,
  edgeGeom : edge_geom_kind option
} -> ('n, 'e) GraphViz.diagram -> ('n, 'e) t
```

`visualizeBy aes d` applies a record of typed node and edge aesthetic projections onto diagram `d`.

**Example** `let val d = GraphViz.chain 2.0 [("a", 1.0), ("b", 3.0)] val st = visualizeBy {nodeColor = SOME #1, nodeSize = SOME #2, nodeShape = NONE, nodeLabel = SOME #1, edgeColor = NONE, edgeWidth = SOME (fn w => w), edgeDash = NONE, edgeGeom = SOME EdgeArc} d val sc = toDraw (FontBook.default ()) st in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-visualizeby.nodecolor"></a>`nodeColor` | `('n -> string) option` |  |
| <a name="fld-visualizeby.nodesize"></a>`nodeSize` | `('n -> real) option` |  |
| <a name="fld-visualizeby.nodeshape"></a>`nodeShape` | `('n -> string) option` |  |
| <a name="fld-visualizeby.nodelabel"></a>`nodeLabel` | `('n -> string) option` |  |
| <a name="fld-visualizeby.edgecolor"></a>`edgeColor` | `('e -> string) option` |  |
| <a name="fld-visualizeby.edgewidth"></a>`edgeWidth` | `('e -> real) option` |  |
| <a name="fld-visualizeby.edgedash"></a>`edgeDash` | `('e -> string) option` |  |
| <a name="fld-visualizeby.edgegeom"></a>`edgeGeom` | `edge_geom_kind option` |  |

### <a name="val-nodecolorby"></a>`nodeColorBy`

```sml
val nodeColorBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t
```

`nodeColorBy f st` maps node attribute `f` categorically onto the theme palette with a discrete legend.

**Example** `let val st = nodeColorBy (fn s => s) (fromDiagram (GraphViz.chain () ["A", "B"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-nodecolorcontinuous"></a>`nodeColorContinuous`

```sml
val nodeColorContinuous : {
  colormap : (real * Color.t) list,
  label : string option,
  value : 'n -> real
} -> ('n, 'e) t -> ('n, 'e) t
```

`nodeColorContinuous cfg st` maps numeric node attribute `#value cfg` via perceptual `Oklab` colormap and colorbar.

**Example** `let val st = nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Score", value = fn x => x} (fromDiagram (GraphViz.chain () [1.0, 2.0])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nodecolorcontinuous.colormap"></a>`colormap` | `(real * Color.t) list` |  |
| <a name="fld-nodecolorcontinuous.label"></a>`label` | `string option` |  |
| <a name="fld-nodecolorcontinuous.value"></a>`value` | `'n -> real` |  |

### <a name="val-nodesizeby"></a>`nodeSizeBy`

```sml
val nodeSizeBy : ('n -> real) -> ('n, 'e) t -> ('n, 'e) t
```

`nodeSizeBy f st` maps numeric node attribute `f` onto node radii via [`VizScale.AreaLinear`](../../viz/sig/VIZ_SCALE.md#con-arealinear) with a size legend.

**Example** `let val st = nodeSizeBy (fn x => x) (fromDiagram (GraphViz.chain () [10.0, 40.0])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-nodeshapeby"></a>`nodeShapeBy`

```sml
val nodeShapeBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t
```

`nodeShapeBy f st` maps categorical node attribute `f` onto distinct [`GraphShape.t`](../sig/GRAPH_SHAPE.md#type-t) symbols.

**Example** `let val st = nodeShapeBy (fn s => s) (fromDiagram (GraphViz.chain () ["in", "out"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-nodelabelby"></a>`nodeLabelBy`

```sml
val nodeLabelBy : ('n -> string) -> ('n, 'e) t -> ('n, 'e) t
```

`nodeLabelBy f st` maps node attribute `f` to node label strings.

**Example** `let val st = nodeLabelBy (fn s => s) (fromDiagram (GraphViz.chain () ["x", "y"])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-edgecolorby"></a>`edgeColorBy`

```sml
val edgeColorBy : ('e -> string) -> ('n, 'e) t -> ('n, 'e) t
```

`edgeColorBy f st` maps categorical edge attribute `f` onto the theme palette.

**Example** `let val st = edgeColorBy (fn s => s) (fromDiagram (GraphViz.chain "rel" [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-edgecolorcontinuous"></a>`edgeColorContinuous`

```sml
val edgeColorContinuous : {
  colormap : (real * Color.t) list,
  value : 'e -> real
} -> ('n, 'e) t -> ('n, 'e) t
```

`edgeColorContinuous cfg st` maps numeric edge attribute `#value cfg` across `#colormap cfg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edgecolorcontinuous.colormap"></a>`colormap` | `(real * Color.t) list` |  |
| <a name="fld-edgecolorcontinuous.value"></a>`value` | `'e -> real` |  |

### <a name="val-edgewidthby"></a>`edgeWidthBy`

```sml
val edgeWidthBy : ('e -> real) -> ('n, 'e) t -> ('n, 'e) t
```

`edgeWidthBy f st` scales numeric edge attribute `f` to stroke widths in points.

**Example** `let val st = edgeWidthBy (fn w => w) (fromDiagram (GraphViz.chain 3.0 [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-edgedashby"></a>`edgeDashBy`

```sml
val edgeDashBy : ('e -> string) -> ('n, 'e) t -> ('n, 'e) t
```

`edgeDashBy f st` maps categorical edge attribute `f` to distinct dash patterns.

**Example** `let val st = edgeDashBy (fn s => s) (fromDiagram (GraphViz.chain "dashed" [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-edgegeom"></a>`edgeGeom`

```sml
val edgeGeom : edge_geom_kind -> ('n, 'e) t -> ('n, 'e) t
```

`edgeGeom kind st` selects edge geometry `kind` ([`EdgeLink`](#con-edgelink), [`EdgeArc`](#con-edgearc), [`EdgeFan`](#con-edgefan), [`EdgeElbow`](#con-edgeelbow), [`EdgeBundle`](#con-edgebundle), etc.).

**Example** `let val st = edgeGeom EdgeArc (fromDiagram (GraphViz.chain () [0, 1])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

## Direct lib/graph analytics bindings

### <a name="val-colorbycommunity"></a>`colorByCommunity`

```sml
val colorByCommunity : community_method -> ('n, 'e) t -> ('n, 'e) t
```

`colorByCommunity method st` partitions the graph via [`GraphCommunity`](../../graph/str/GraphCommunity.md) and colors nodes with a discrete legend.

**Example** `let val st = colorByCommunity CommLouvain (fromDiagram (GraphViz.cycle () [0, 1, 2, 3])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

### <a name="val-sizebycentrality"></a>`sizeByCentrality`

```sml
val sizeByCentrality : centrality_method -> ('n, 'e) t -> ('n, 'e) t
```

`sizeByCentrality method st` scores vertices via [`GraphCentrality`](../../graph/str/GraphCentrality.md) and area-scales nodes with a size legend.

**Example** `let val st = sizeByCentrality CentDegree (fromDiagram (GraphViz.cycle () [0, 1, 2])) in #widthPt (toDraw (FontBook.default ()) st) > 0.0 end`

## Small-multiple faceting

### <a name="val-facetnodes"></a>`facetNodes`

```sml
val facetNodes : {
  by : 'n -> string,
  cols : int,
  sharedLayout : bool
} -> ('n, 'e) t -> VizFigure.t
```

`facetNodes cfg st` splits nodes by `#by cfg` into a multi-panel [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t) grid, optionally sharing one global layout.

![Small-multiple facetNodes panels conditioning on node category with a shared layout.](../fig/GRAPH_VIZ_STAT-val-facetnodes-facet-nodes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [("A", "x"), ("A", "y"), ("A", "z"), ("B", "u"), ("B", "v"), ("B", "w")],
    edges = [(0, 1, ()), (1, 2, ()), (0, 2, ()), (3, 4, ()), (4, 5, ()), (2, 3, ())]
  }
  val st = nodeLabelBy #2 (nodeColorBy #1 (fromGraph g))
in
  VizFigure.toDraw book (facetNodes {by = #1, cols = 2, sharedLayout = true} st)
end
```

</details>

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = ["A", "B"], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (facetNodes {by = fn s => s, cols = 2, sharedLayout = false} (fromGraph g)) in Vector.length (#panels comp) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facetnodes.by"></a>`by` | `'n -> string` |  |
| <a name="fld-facetnodes.cols"></a>`cols` | `int` |  |
| <a name="fld-facetnodes.sharedlayout"></a>`sharedLayout` | `bool` |  |

### <a name="val-facetedges"></a>`facetEdges`

```sml
val facetEdges : {
  by : 'e -> string,
  cols : int,
  sharedLayout : bool
} -> ('n, 'e) t -> VizFigure.t
```

`facetEdges cfg st` splits edges by `#by cfg` into a multi-panel [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t) grid, optionally sharing one global layout.

![facetEdges small-multiple panels conditioning on edge kind (control vs data) with nodeColorContinuous and curved edges.](../fig/GRAPH_VIZ_STAT-val-facetedges.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [("n0", 0.1), ("n1", 0.4), ("n2", 0.7), ("n3", 0.9), ("n4", 0.5)],
    edges = [
      (0, 1, "control"), (1, 2, "control"), (2, 3, "control"),
      (0, 4, "data"), (4, 2, "data"), (4, 3, "data"), (1, 3, "data")
    ]
  }
  val st =
    edgeGeom EdgeArc (
      edgeColorBy (fn k => k) (
        nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Load", value = #2} (
          nodeLabelBy #1 (
            fromGraph g))))
in
  VizFigure.toDraw book (facetEdges {by = fn k => k, cols = 2, sharedLayout = true} st)
end
```

</details>

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, "a"), (1, 2, "b")]} val comp = VizFigure.compile (FontBook.default ()) (facetEdges {by = fn s => s, cols = 2, sharedLayout = true} (fromGraph g)) in Vector.length (#panels comp) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facetedges.by"></a>`by` | `'e -> string` |  |
| <a name="fld-facetedges.cols"></a>`cols` | `int` |  |
| <a name="fld-facetedges.sharedlayout"></a>`sharedLayout` | `bool` |  |

## Lowering and rendering

### <a name="val-todiagram"></a>`toDiagram`

```sml
val toDiagram : ('n, 'e) t -> ('n, 'e) GraphViz.diagram
```

`toDiagram st` materializes all aesthetic scales, legends, and analytics into a [`GraphViz.diagram`](../sig/GRAPH_VIZ.md#val-diagram).

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : ('n, 'e) t -> VizFigure.panel
```

`toPanel st` lowers `st` into a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) composable inside heterogeneous [`VizFigure`](../../viz/str/VizFigure.md) layouts.

### <a name="val-tofigure"></a>`toFigure`

```sml
val toFigure : ('n, 'e) t -> VizFigure.t
```

`toFigure st` wraps `st` as a single-panel [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t).

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> ('n, 'e) t -> Draw.scene
```

`toDraw book st` compiles and renders `st` to a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * VizText.image_options -> ('n, 'e) t -> Image.t
```

`toImage (book, opts) st` compiles and rasterizes `st` via [`VizFigure.toImage`](../../viz/sig/VIZ_FIGURE.md#val-toimage).

---

<sub>Generated by runedoc from lib/graphviz/graphviz\_stat\_sig.sml; do not edit.</sub>
