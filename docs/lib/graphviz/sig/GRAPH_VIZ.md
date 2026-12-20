# signature GRAPH_VIZ

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_VIZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graphviz\_sig.sml](../../../../lib/graphviz/graphviz_sig.sml) |

## Synopsis

```sml
signature GRAPH_VIZ
structure GraphViz :> GRAPH_VIZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphViz`](../str/GraphViz.md) | Tier-1 fluent graph visualization builder over Graph.t, TikZ-inspired topology combinators, cluster collapse, warm-start/pinned layout hooks, interactive compile/hitTestGraph/regionQuery, and VizFigure.panel bridge (M19). | [lib/graphviz/graphviz.sml](../../../../lib/graphviz/graphviz.sml) |

Tier-1 fluent graph visualization builder over [`Graph.t`](../../graph/sig/GRAPH.md#type-t), TikZ-inspired
topology combinators, cluster collapse, warm-start/pinned layout hooks,
interactive [`compile`](#val-compile) / [`hitTestGraph`](#val-hittestgraph) / [`regionQuery`](#val-regionquery), and [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) bridge.

## Contents

[Types](#types) &middot;
[Diagram constructors](#diagram-constructors) &middot;
[TikZ-inspired topology combinators](#tikz-inspired-topology-combinators) &middot;
[Layout, routing, overlap, and labeling modifiers](#layout-routing-overlap-and-labeling-modifiers) &middot;
[Visual themes, titles, legends, and viewport](#visual-themes-titles-legends-and-viewport) &middot;
[Ports, hierarchy, swimlanes, constraints, collapse, and incremental state](#ports-hierarchy-swimlanes-constraints-collapse-and-incremental-state) &middot;
[Per-element aesthetic and label callbacks](#per-element-aesthetic-and-label-callbacks) &middot;
[Inspection](#inspection) &middot;
[Compilation, picking, VizFigure bridge, and rendering](#compilation-picking-vizfigure-bridge-and-rendering)

## Interface

<pre>
signature GRAPH_VIZ =
sig
  datatype <a href="#type-layout_engine">layout_engine</a> =
      <a href="#con-layoutauto">LayoutAuto</a>
    | <a href="#con-layoutlayered">LayoutLayered</a> of GraphLayered.options
    | <a href="#con-layoutortho">LayoutOrtho</a> of GraphOrtho.options
    | <a href="#con-layoutforce">LayoutForce</a> of GraphForce.options
    | <a href="#con-layouttree">LayoutTree</a> of GraphTree.options
    | <a href="#con-layoutcircular">LayoutCircular</a> of GraphCircular.options
    | <a href="#con-layouthierarchy">LayoutHierarchy</a> of GraphHierarchyLayout.options
    | <a href="#con-layoutrelational">LayoutRelational</a> of GraphRelational.options
    | <a href="#con-layoutfixed">LayoutFixed</a> of GraphGeom.layout
  datatype <a href="#type-legend_pos">legend_pos</a> =
      <a href="#con-legendauto">LegendAuto</a>
    | <a href="#con-legendtopright">LegendTopRight</a>
    | <a href="#con-legendtopleft">LegendTopLeft</a>
    | <a href="#con-legendbottomright">LegendBottomRight</a>
    | <a href="#con-legendbottomleft">LegendBottomLeft</a>
    | <a href="#con-legendoutsideright">LegendOutsideRight</a>
    | <a href="#con-legendnone">LegendNone</a>
  datatype 'n <a href="#type-tikz_tree">tikz_tree</a> =
      <a href="#con-leaf">Leaf</a> of 'n
    | <a href="#con-branch">Branch</a> of 'n * 'n tikz_tree list
  datatype <a href="#type-hit_target">hit_target</a> =
      <a href="#con-hitnode">HitNode</a> of Graph.node_id
    | <a href="#con-hitedge">HitEdge</a> of Graph.edge_id
    | <a href="#con-hitport">HitPort</a> of {<a href="#fld-hitport.node">node</a> : Graph.node_id, <a href="#fld-hitport.port">port</a> : GraphPort.port_id}
    | <a href="#con-hitcluster">HitCluster</a> of GraphHierarchy.cluster_id
    | <a href="#con-hitnodelabel">HitNodeLabel</a> of Graph.node_id
    | <a href="#con-hitedgelabel">HitEdgeLabel</a> of Graph.edge_id
    | <a href="#con-hitlegenditem">HitLegendItem</a> of string
  type <a href="#type-graph_view">graph_view</a> = {
    <a href="#fld-graph_view.screenrectpt">screenRectPt</a> : Geom2d.box,
    <a href="#fld-graph_view.worldbox">worldBox</a> : Geom2d.box,
    <a href="#fld-graph_view.worldtoscreen">worldToScreen</a> : Geom2d.point -&gt; Geom2d.point,
    <a href="#fld-graph_view.screentoworld">screenToWorld</a> : Geom2d.point -&gt; Geom2d.point
  }
  type <a href="#type-compiled_graph">compiled_graph</a> = {
    <a href="#fld-compiled_graph.scene">scene</a> : Draw.scene,
    <a href="#fld-compiled_graph.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-compiled_graph.metrics">metrics</a> : LayoutMetrics.t,
    <a href="#fld-compiled_graph.view">view</a> : graph_view,
    <a href="#fld-compiled_graph.hits">hits</a> : (int * hit_target) vector,
    <a href="#fld-compiled_graph.spatialindex">spatialIndex</a> : Geom2dSpatial.rtree
  }
  type ('n, 'e) <a href="#type-diagram">diagram</a>
  val <a href="#val-diagram">diagram</a> : ('n, 'e) Graph.t -&gt; ('n, 'e) diagram
  val <a href="#val-fromedges">fromEdges</a> : Graph.direction -&gt; {<a href="#fld-fromedges.nodes">nodes</a> : 'n list, <a href="#fld-fromedges.edges">edges</a> : (int * int * 'e) list} -&gt; ('n, 'e) diagram
  val <a href="#val-chain">chain</a> : 'e -&gt; 'n list -&gt; ('n, 'e) diagram
  val <a href="#val-cycle">cycle</a> : 'e -&gt; 'n list -&gt; ('n, 'e) diagram
  val <a href="#val-tree">tree</a> : 'e -&gt; 'n tikz_tree -&gt; ('n, 'e) diagram
  val <a href="#val-grid">grid</a> : {<a href="#fld-grid.rows">rows</a> : int, <a href="#fld-grid.cols">cols</a> : int, <a href="#fld-grid.edgedata">edgeData</a> : 'e} -&gt; (int * int -&gt; 'n) -&gt; ('n, 'e) diagram
  val <a href="#val-cluster">cluster</a> : string -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-connect">connect</a> : ('n, 'e) diagram * ('n, 'e) diagram -&gt; (Graph.node_id * Graph.node_id * 'e) list -&gt; ('n, 'e) diagram
  val <a href="#val-withlayout">withLayout</a> : layout_engine -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withrouting">withRouting</a> : GraphRoute.options -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withbundling">withBundling</a> : GraphRoute.holten_options -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withoverlap">withOverlap</a> : GraphOverlap.options -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withlabels">withLabels</a> : GraphLabel.options -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withtheme">withTheme</a> : GraphTheme.t -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withtitle">withTitle</a> : string -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withsubtitle">withSubtitle</a> : string -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withlegend">withLegend</a> : VizLegend.entry list -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withcolorbar">withColorbar</a> : VizLegend.colorbar_spec -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withsizelegend">withSizeLegend</a> : VizLegend.size_legend_spec -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withlegendposition">withLegendPosition</a> : legend_pos -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withsizept">withSizePt</a> : real * real -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withlimits">withLimits</a> : GraphVizLimits.limits -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withports">withPorts</a> : {
    <a href="#fld-withports.nodeports">nodePorts</a> : Graph.node_id -&gt; GraphLayered.node_port_config option,
    <a href="#fld-withports.edgeports">edgePorts</a> : Graph.edge_id -&gt; GraphLayered.edge_port_config option
  } -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withclusters">withClusters</a> : GraphHierarchy.t -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withswimlanes">withSwimlanes</a> : GraphLayered.swimlane_orientation * GraphLayered.swimlane_spec list -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withconstraints">withConstraints</a> : {
    <a href="#fld-withconstraints.rankconstraints">rankConstraints</a> : GraphLayered.rank_constraint list,
    <a href="#fld-withconstraints.forceconstraints">forceConstraints</a> : GraphForce.constraint list
  } -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withcollapsedclusters">withCollapsedClusters</a> : GraphHierarchy.cluster_id list -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withwarmstart">withWarmStart</a> : GraphGeom.layout -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withpinned">withPinned</a> : (Graph.node_id * Geom2d.point) list -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodeshape">withNodeShape</a> : (Graph.node_id * 'n -&gt; GraphShape.t) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodesize">withNodeSize</a> : (Graph.node_id * 'n -&gt; Geom2d.size) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodefill">withNodeFill</a> : (Graph.node_id * 'n -&gt; Color.t) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodestroke">withNodeStroke</a> : (Graph.node_id * 'n -&gt; Color.t) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodelabel">withNodeLabel</a> : (Graph.node_id * 'n -&gt; string option) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withnodelabelmode">withNodeLabelMode</a> : (Graph.node_id * 'n -&gt; GraphLabel.node_label_mode) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withedgecolor">withEdgeColor</a> : (Graph.edge_id * 'e -&gt; Color.t) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withedgewidth">withEdgeWidth</a> : (Graph.edge_id * 'e -&gt; real) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withedgedash">withEdgeDash</a> : (Graph.edge_id * 'e -&gt; real list) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withedgelabel">withEdgeLabel</a> : (Graph.edge_id * 'e -&gt; string option) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withedgelabelpos">withEdgeLabelPos</a> : (Graph.edge_id * 'e -&gt; GraphLabel.edge_label_pos) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-witharrowhead">withArrowHead</a> : (Graph.edge_id * 'e -&gt; DrawArrow.spec) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-witharrowtail">withArrowTail</a> : (Graph.edge_id * 'e -&gt; DrawArrow.spec) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withclusterlabel">withClusterLabel</a> : (GraphHierarchy.cluster_id -&gt; string option) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-withclusterfill">withClusterFill</a> : (GraphHierarchy.cluster_id -&gt; Color.t) -&gt; ('n, 'e) diagram -&gt; ('n, 'e) diagram
  val <a href="#val-graphof">graphOf</a> : ('n, 'e) diagram -&gt; ('n, 'e) Graph.t
  val <a href="#val-themeof">themeOf</a> : ('n, 'e) diagram -&gt; GraphTheme.t
  val <a href="#val-layoutengineof">layoutEngineOf</a> : ('n, 'e) diagram -&gt; layout_engine
  val <a href="#val-compile">compile</a> : FontBook.t -&gt; ('n, 'e) diagram -&gt; compiled_graph
  val <a href="#val-hittestgraph">hitTestGraph</a> : compiled_graph * Geom2d.point * real -&gt; hit_target list
  val <a href="#val-regionquery">regionQuery</a> : compiled_graph * Geom2d.box -&gt; hit_target list
  val <a href="#val-topanel">toPanel</a> : ('n, 'e) diagram -&gt; VizFigure.panel
  val <a href="#val-extractpanels">extractPanels</a> : VizFigure.compiled -&gt; compiled_graph list
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; ('n, 'e) diagram -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * {<a href="#fld-toimage.dpi">dpi</a> : real} -&gt; ('n, 'e) diagram -&gt; Image.t
end
</pre>

## Types

### <a name="type-layout_engine"></a>`layout_engine`

```sml
datatype layout_engine =
    LayoutAuto
  | LayoutLayered of GraphLayered.options
  | LayoutOrtho of GraphOrtho.options
  | LayoutForce of GraphForce.options
  | LayoutTree of GraphTree.options
  | LayoutCircular of GraphCircular.options
  | LayoutHierarchy of GraphHierarchyLayout.options
  | LayoutRelational of GraphRelational.options
  | LayoutFixed of GraphGeom.layout
```

Layout engine selector unifying all 2D `lib/graphviz` layout families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-layoutauto"></a>`LayoutAuto` |  | Chooses layered, tree, or force/multilevel automatically. |
| <a name="con-layoutlayered"></a>`LayoutLayered` | `GraphLayered.options` | 5-phase Sugiyama / dot / elk.layered / swimlane layout. |
| <a name="con-layoutortho"></a>`LayoutOrtho` | `GraphOrtho.options` | Planarization, Tamassia/Kandinsky orthogonal, or metro layout. |
| <a name="con-layoutforce"></a>`LayoutForce` | `GraphForce.options` | Stress majorization, ForceAtlas2, sfdp, FMMM, or IPSep-CoLa. |
| <a name="con-layouttree"></a>`LayoutTree` | `GraphTree.options` | Tidy Reingold-Tilford, dendrogram, radial twopi, or balloon tree. |
| <a name="con-layoutcircular"></a>`LayoutCircular` | `GraphCircular.options` | Single-cycle sifting or circo biconnected ring layout. |
| <a name="con-layouthierarchy"></a>`LayoutHierarchy` | `GraphHierarchyLayout.options` | Treemap, sunburst, icicle, circle pack, osage, or elk.disco. |
| <a name="con-layoutrelational"></a>`LayoutRelational` | `GraphRelational.options` | Arc, chord ribbon, hive plot, adjacency matrix, or focus rings. |
| <a name="con-layoutfixed"></a>`LayoutFixed` | `GraphGeom.layout` | Uses caller-supplied precomputed [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout) directly. |

### <a name="type-legend_pos"></a>`legend_pos`

```sml
datatype legend_pos =
    LegendAuto
  | LegendTopRight
  | LegendTopLeft
  | LegendBottomRight
  | LegendBottomLeft
  | LegendOutsideRight
  | LegendNone
```

Legend placement relative to the graph viewport.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-legendauto"></a>`LegendAuto` |  | Places legend outside right when space permits or top-right otherwise. |
| <a name="con-legendtopright"></a>`LegendTopRight` |  | Inside upper-right corner of the scene. |
| <a name="con-legendtopleft"></a>`LegendTopLeft` |  | Inside upper-left corner of the scene. |
| <a name="con-legendbottomright"></a>`LegendBottomRight` |  | Inside lower-right corner of the scene. |
| <a name="con-legendbottomleft"></a>`LegendBottomLeft` |  | Inside lower-left corner of the scene. |
| <a name="con-legendoutsideright"></a>`LegendOutsideRight` |  | Reserved column to the right of the graph viewport. |
| <a name="con-legendnone"></a>`LegendNone` |  | Suppresses legend rendering. |

### <a name="type-tikz_tree"></a>`tikz_tree`

```sml
datatype 'n tikz_tree =
    Leaf of 'n
  | Branch of 'n * 'n tikz_tree list
```

Recursive tree specification for the TikZ-inspired [`tree`](#val-tree) combinator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leaf"></a>`Leaf` | `'n` | Terminal leaf vertex labeled `'n`. |
| <a name="con-branch"></a>`Branch` | `'n * 'n tikz_tree list` | Internal vertex labeled `'n` with ordered child subtrees. |

### <a name="type-hit_target"></a>`hit_target`

```sml
datatype hit_target =
    HitNode of Graph.node_id
  | HitEdge of Graph.edge_id
  | HitPort of {node : Graph.node_id, port : GraphPort.port_id}
  | HitCluster of GraphHierarchy.cluster_id
  | HitNodeLabel of Graph.node_id
  | HitEdgeLabel of Graph.edge_id
  | HitLegendItem of string
```

Semantic picking target returned by [`hitTestGraph`](#val-hittestgraph) and [`regionQuery`](#val-regionquery).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hitnode"></a>`HitNode` | `Graph.node_id` |  |
| <a name="con-hitedge"></a>`HitEdge` | `Graph.edge_id` |  |
| <a name="con-hitport"></a>`HitPort` | `{node : Graph.node_id, port : GraphPort.port_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitport.node"></a>`node` | `Graph.node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hitport.port"></a>`port` | `GraphPort.port_id` |  |
| <a name="con-hitcluster"></a>`HitCluster` | `GraphHierarchy.cluster_id` |  |
| <a name="con-hitnodelabel"></a>`HitNodeLabel` | `Graph.node_id` |  |
| <a name="con-hitedgelabel"></a>`HitEdgeLabel` | `Graph.edge_id` |  |
| <a name="con-hitlegenditem"></a>`HitLegendItem` | `string` |  |

### <a name="type-graph_view"></a>`graph_view`

```sml
type graph_view = {
  screenRectPt : Geom2d.box,
  worldBox : Geom2d.box,
  worldToScreen : Geom2d.point -> Geom2d.point,
  screenToWorld : Geom2d.point -> Geom2d.point
}
```

Invertible affine coordinate mapping between layout world coordinates and screen points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph_view.screenrectpt"></a>`screenRectPt` | `Geom2d.box` |  |
| <a name="fld-graph_view.worldbox"></a>`worldBox` | `Geom2d.box` |  |
| <a name="fld-graph_view.worldtoscreen"></a>`worldToScreen` | `Geom2d.point -> Geom2d.point` |  |
| <a name="fld-graph_view.screentoworld"></a>`screenToWorld` | `Geom2d.point -> Geom2d.point` |  |

### <a name="type-compiled_graph"></a>`compiled_graph`

```sml
type compiled_graph = {
  scene : Draw.scene,
  layout : GraphGeom.layout,
  metrics : LayoutMetrics.t,
  view : graph_view,
  hits : (int * hit_target) vector,
  spatialIndex : Geom2dSpatial.rtree
}
```

Interaction-ready compiled graph diagram with scene, layout, metrics, hits, and R-tree index.

![Compiled Sugiyama layered architecture diagram with clusters, shapes, and mathematical labels.](../fig/GRAPH_VIZ-type-compiled_graph.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = ["$\\mathcal{G}_0$", "Parse", "Infer", "Lower", "Emit"],
    edges = [(0, 1, "raw"), (1, 2, "AST"), (2, 3, "IR"), (3, 4, "RBC"), (1, 3, "fast")]
  }
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2] | _ => [],
    nodeCluster = fn u => if u <= 2 then 1 else 2,
    clusterCount = 3,
    nodeCount = 5
  }
  val d =
    withTitle "Compiler Pipeline ($\\lambda$-IR)" (
      withClusters h (
        withClusterLabel (fn 1 => SOME "Frontend" | 2 => SOME "Backend" | _ => NONE) (
          withNodeLabel (fn (_, s) => SOME s) (
            withEdgeLabel (fn (_, s) => SOME s) (
              withSizePt (360.0, 230.0) (diagram g))))))
in
  toDraw book d
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled_graph.scene"></a>`scene` | `Draw.scene` |  |
| <a name="fld-compiled_graph.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-compiled_graph.metrics"></a>`metrics` | `LayoutMetrics.t` |  |
| <a name="fld-compiled_graph.view"></a>`view` | `graph_view` |  |
| <a name="fld-compiled_graph.hits"></a>`hits` | `(int * hit_target) vector` |  |
| <a name="fld-compiled_graph.spatialindex"></a>`spatialIndex` | `Geom2dSpatial.rtree` |  |

### <a name="type-diagram"></a>`diagram`

```sml
type ('n, 'e) diagram
```

Immutable fluent diagram builder over `('n, 'e) Graph.t`.

## Diagram constructors

### <a name="val-diagram"></a>`diagram`

```sml
val diagram : ('n, 'e) Graph.t -> ('n, 'e) diagram
```

`diagram g` wraps immutable graph `g` in a default [`GraphViz`](../str/GraphViz.md) diagram builder.

**Example** `Graph.nodeCount (graphOf (diagram (Graph.empty Graph.Directed))) = 0`

### <a name="val-fromedges"></a>`fromEdges`

```sml
val fromEdges : Graph.direction -> {nodes : 'n list, edges : (int * int * 'e) list} -> ('n, 'e) diagram
```

`fromEdges dir spec` constructs a graph via [`Graph.fromEdges`](../../graph/sig/GRAPH.md#val-fromedges) and wraps it in a diagram.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid node indices or exceeded limits.

**Example** `Graph.edgeCount (graphOf (fromEdges Graph.Directed {nodes = ["a", "b"], edges = [(0, 1, ())]})) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedges.nodes"></a>`nodes` | `'n list` |  |
| <a name="fld-fromedges.edges"></a>`edges` | `(int * int * 'e) list` |  |

## TikZ-inspired topology combinators

### <a name="val-chain"></a>`chain`

```sml
val chain : 'e -> 'n list -> ('n, 'e) diagram
```

`chain edgeData nodes` builds a directed linear chain `n0 -> n1 -> ... -> nk`.

**Example** `Graph.edgeCount (graphOf (chain () ["A", "B", "C"])) = 2`

### <a name="val-cycle"></a>`cycle`

```sml
val cycle : 'e -> 'n list -> ('n, 'e) diagram
```

`cycle edgeData nodes` builds an undirected cycle `n0 - n1 - ... - nk - n0`.

**Example** `Graph.edgeCount (graphOf (cycle () [0, 1, 2, 3])) = 4`

### <a name="val-tree"></a>`tree`

```sml
val tree : 'e -> 'n tikz_tree -> ('n, 'e) diagram
```

`tree edgeData t` builds a directed tree diagram from recursive specification `t`.

**Example** `Graph.nodeCount (graphOf (tree () (Branch ("r", [Leaf "a", Leaf "b"])))) = 3`

### <a name="val-grid"></a>`grid`

```sml
val grid : {rows : int, cols : int, edgeData : 'e} -> (int * int -> 'n) -> ('n, 'e) diagram
```

`grid cfg mkNode` builds an undirected `rows x cols` 4-connected lattice diagram.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `rows < 0` or `cols < 0`, or `LimitExceeded`.

![Gallery of TikZ-inspired topology combinators (chain, cycle, tree, and grid) composed in a 2 x 2 VizFigure.grid.](../fig/GRAPH_VIZ-val-grid.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val dChain =
    withSizePt (175.0, 125.0) (
      withTitle "chain" (
        withNodeLabel (fn (_, s) => SOME s) (
          chain () ["$x_0$", "$x_1$", "$x_2$", "$x_3$"])))
  val dCycle =
    withSizePt (175.0, 125.0) (
      withTitle "cycle" (
        withTheme GraphTheme.tikz (
          withNodeLabel (fn (_, i) => SOME (Int.toString i)) (
            cycle () [0, 1, 2, 3, 4]))))
  val dTree =
    withSizePt (175.0, 125.0) (
      withTitle "tree" (
        withNodeLabel (fn (_, s) => SOME s) (
          tree () (Branch ("R", [Branch ("L", [Leaf "a", Leaf "b"]), Leaf "c"])))))
  val dGrid =
    withSizePt (175.0, 125.0) (
      withTitle "grid 2x3" (
        withTheme GraphTheme.gephi (
          grid {rows = 2, cols = 3, edgeData = ()} (fn (r, c) => (r, c)))))
in
  VizFigure.toDraw book
    (VizFigure.withTitle "TikZ Topology Combinators"
      (VizFigure.grid {rows = 2, cols = 2, gapPt = 10.0} [
        VizFigure.single (toPanel dChain),
        VizFigure.single (toPanel dCycle),
        VizFigure.single (toPanel dTree),
        VizFigure.single (toPanel dGrid)
      ]))
end
```

</details>

**Example** `Graph.nodeCount (graphOf (grid {rows = 2, cols = 3, edgeData = ()} (fn (r, c) => (r, c)))) = 6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid.rows"></a>`rows` | `int` |  |
| <a name="fld-grid.cols"></a>`cols` | `int` |  |
| <a name="fld-grid.edgedata"></a>`edgeData` | `'e` |  |

### <a name="val-cluster"></a>`cluster`

```sml
val cluster : string -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`cluster name d` wraps all nodes of `d` in a named compound cluster hierarchy.

**Example** `let val sc = toDraw (FontBook.default ()) (cluster "Group" (chain () ["a", "b"])) in #widthPt sc > 0.0 end`

### <a name="val-connect"></a>`connect`

```sml
val connect : ('n, 'e) diagram * ('n, 'e) diagram -> (Graph.node_id * Graph.node_id * 'e) list -> ('n, 'e) diagram
```

`connect (d1, d2) bridges` forms the disjoint union of `d1` and `d2` plus `(uInD1, vInD2, data)` bridge edges.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if any bridge endpoint does not exist in its diagram.

**Example** `Graph.edgeCount (graphOf (connect (chain () [0, 1], chain () [2, 3]) [(1, 0, ())])) = 3`

## Layout, routing, overlap, and labeling modifiers

### <a name="val-withlayout"></a>`withLayout`

```sml
val withLayout : layout_engine -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withLayout eng d` selects layout engine `eng` for diagram `d`.

**Example** `case layoutEngineOf (withLayout (LayoutCircular GraphCircular.defaultOptions) (chain () [0, 1])) of LayoutCircular _ => true | _ => false`

### <a name="val-withrouting"></a>`withRouting`

```sml
val withRouting : GraphRoute.options -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withRouting opts d` enables explicit edge routing pass `GraphRoute.routeEdges opts` after layout.

**Example** `let val cg = compile (FontBook.default ()) (withRouting (GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions) (chain () [0, 1])) in Vector.length (#edges (#layout cg)) = 1 end`

### <a name="val-withbundling"></a>`withBundling`

```sml
val withBundling : GraphRoute.holten_options -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withBundling opts d` enables Holten hierarchical edge bundling over the diagram's [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

**Example** `let val cg = compile (FontBook.default ()) (withBundling GraphRoute.defaultHolten (cluster "C" (chain () [0, 1]))) in Vector.length (#edges (#layout cg)) = 1 end`

### <a name="val-withoverlap"></a>`withOverlap`

```sml
val withOverlap : GraphOverlap.options -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withOverlap opts d` applies node overlap removal or compaction `GraphOverlap.removeOverlaps opts` after layout.

**Example** `let val cg = compile (FontBook.default ()) (withOverlap GraphOverlap.defaultOptions (cycle () [0, 1, 2])) in Real.== (LayoutMetrics.nodeOverlapArea (#layout cg), 0.0) end`

### <a name="val-withlabels"></a>`withLabels`

```sml
val withLabels : GraphLabel.options -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withLabels opts d` configures [`GraphLabel.options`](../sig/GRAPH_LABEL.md#type-options) for label placement and overlap elimination.

**Example** `let val opts = GraphLabel.defaultOptions (FontBook.default ()) val cg = compile (FontBook.default ()) (withLabels opts (chain () [0, 1])) in Vector.length (#nodes (#layout cg)) = 2 end`

## Visual themes, titles, legends, and viewport

### <a name="val-withtheme"></a>`withTheme`

```sml
val withTheme : GraphTheme.t -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withTheme th d` applies [`GraphTheme.t`](../sig/GRAPH_THEME.md#type-t) `th` for colors, shapes, typography, and shadows.

**Example** `#name (#base (themeOf (withTheme GraphTheme.dark (chain () [0])))) = "dark"`

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : string -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withTitle title d` sets the diagram header title rendered with inline LaTeX math support.

**Example** `let val sc = toDraw (FontBook.default ()) (withTitle "Graph $G$" (chain () [0, 1])) in #heightPt sc > 0.0 end`

### <a name="val-withsubtitle"></a>`withSubtitle`

```sml
val withSubtitle : string -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withSubtitle sub d` sets an optional secondary subtitle below the diagram title.

**Example** `let val sc = toDraw (FontBook.default ()) (withSubtitle "Sub" (withTitle "Top" (chain () [0, 1]))) in #heightPt sc > 0.0 end`

### <a name="val-withlegend"></a>`withLegend`

```sml
val withLegend : VizLegend.entry list -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withLegend entries d` attaches discrete [`VizLegend`](../../viz/str/VizLegend.md) swatch/shape/line entries to `d`.

**Example** `let val cg = compile (FontBook.default ()) (withLegend [{label = "A", color = Color.black, dash = [], isPatch = true, marker = VizLegend.MarkerNone, tagId = 0}] (chain () [0, 1])) in List.length (hitTestGraph (cg, Geom2d.pt (0.0, 0.0), 1.0)) >= 0 end`

### <a name="val-withcolorbar"></a>`withColorbar`

```sml
val withColorbar : VizLegend.colorbar_spec -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withColorbar spec d` attaches a continuous perceptual Oklab colorbar legend to `d`.

### <a name="val-withsizelegend"></a>`withSizeLegend`

```sml
val withSizeLegend : VizLegend.size_legend_spec -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withSizeLegend spec d` attaches a nested bubble/node-size legend to `d`.

### <a name="val-withlegendposition"></a>`withLegendPosition`

```sml
val withLegendPosition : legend_pos -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withLegendPosition pos d` sets legend placement `pos` on `d`.

### <a name="val-withsizept"></a>`withSizePt`

```sml
val withSizePt : real * real -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withSizePt (w, h) d` sets explicit output scene dimensions `(w, h)` in points.

**Example** `let val sc = toDraw (FontBook.default ()) (withSizePt (240.0, 160.0) (chain () [0, 1])) in Real.== (#widthPt sc, 240.0) andalso Real.== (#heightPt sc, 160.0) end`

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : GraphVizLimits.limits -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withLimits lim d` enforces [`GraphVizLimits.limits`](../sig/GRAPHVIZ_LIMITS.md#type-limits) across layout, routing, and label stages.

## Ports, hierarchy, swimlanes, constraints, collapse, and incremental state

### <a name="val-withports"></a>`withPorts`

```sml
val withPorts : {
  nodePorts : Graph.node_id -> GraphLayered.node_port_config option,
  edgePorts : Graph.edge_id -> GraphLayered.edge_port_config option
} -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withPorts cfg d` attaches per-node and per-edge ELK/Graphviz port specifications to `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withports.nodeports"></a>`nodePorts` | `Graph.node_id -> GraphLayered.node_port_config option` |  |
| <a name="fld-withports.edgeports"></a>`edgePorts` | `Graph.edge_id -> GraphLayered.edge_port_config option` |  |

### <a name="val-withclusters"></a>`withClusters`

```sml
val withClusters : GraphHierarchy.t -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withClusters h d` attaches nested compound cluster hierarchy `h` to `d`.

### <a name="val-withswimlanes"></a>`withSwimlanes`

```sml
val withSwimlanes : GraphLayered.swimlane_orientation * GraphLayered.swimlane_spec list -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withSwimlanes (orient, lanes) d` partitions nodes into contiguous yFiles-style swimlanes.

### <a name="val-withconstraints"></a>`withConstraints`

```sml
val withConstraints : {
  rankConstraints : GraphLayered.rank_constraint list,
  forceConstraints : GraphForce.constraint list
} -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withConstraints cfg d` attaches layered rank constraints and IPSep-CoLa force constraints to `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withconstraints.rankconstraints"></a>`rankConstraints` | `GraphLayered.rank_constraint list` |  |
| <a name="fld-withconstraints.forceconstraints"></a>`forceConstraints` | `GraphForce.constraint list` |  |

### <a name="val-withcollapsedclusters"></a>`withCollapsedClusters`

```sml
val withCollapsedClusters : GraphHierarchy.cluster_id list -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withCollapsedClusters cids d` collapses each listed cluster in `d`'s hierarchy into a proxy super-node.

![Expanded nested cluster hierarchy compared against withCollapsedClusters contracting cluster 1 into a proxy super-node.](../fig/GRAPH_VIZ-val-withcollapsedclusters.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = ["a", "b", "c", "d", "e"],
    edges = [(0, 1, ()), (1, 2, ()), (0, 2, ()), (2, 3, ()), (3, 4, ()), (1, 4, ())]
  }
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2] | _ => [],
    nodeCluster = fn u => if u < 3 then 1 else 2,
    clusterCount = 3,
    nodeCount = 5
  }
  val base =
    withSizePt (180.0, 150.0) (
      withClusters h (
        withClusterLabel (fn 1 => SOME "Subsys A" | 2 => SOME "Subsys B" | _ => NONE) (
          withNodeLabel (fn (_, s) => SOME s) (
            diagram g))))
  val dExp = withTitle "Expanded Clusters" base
  val dCol = withTitle "Collapsed (Cluster 1)" (withCollapsedClusters [1] base)
in
  VizFigure.toDraw book
    (VizFigure.row 10.0 [VizFigure.single (toPanel dExp), VizFigure.single (toPanel dCol)])
end
```

</details>

**Example** `let val h = GraphHierarchy.fromTree {root = 0, children = fn 0 => [1, 2] | _ => [], nodeCluster = fn u => if u < 2 then 1 else 2, clusterCount = 3, nodeCount = 4} val d = withCollapsedClusters [1] (withClusters h (chain () [0, 1, 2, 3])) val cg = compile (FontBook.default ()) d in Vector.length (#nodes (#layout cg)) = 3 end`

### <a name="val-withwarmstart"></a>`withWarmStart`

```sml
val withWarmStart : GraphGeom.layout -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withWarmStart lay d` seeds iterative force/stress or ortho layouts from prior [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout) `lay`.

### <a name="val-withpinned"></a>`withPinned`

```sml
val withPinned : (Graph.node_id * Geom2d.point) list -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withPinned pins d` fixes the listed `(node_id, point)` positions during force/stress layout.

## Per-element aesthetic and label callbacks

### <a name="val-withnodeshape"></a>`withNodeShape`

```sml
val withNodeShape : (Graph.node_id * 'n -> GraphShape.t) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeShape f d` sets node shape callback `f (nodeId, nodeData)`.

### <a name="val-withnodesize"></a>`withNodeSize`

```sml
val withNodeSize : (Graph.node_id * 'n -> Geom2d.size) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeSize f d` sets node size callback `f (nodeId, nodeData)`.

### <a name="val-withnodefill"></a>`withNodeFill`

```sml
val withNodeFill : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeFill f d` sets node fill color callback `f (nodeId, nodeData)`.

### <a name="val-withnodestroke"></a>`withNodeStroke`

```sml
val withNodeStroke : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeStroke f d` sets node border stroke color callback `f (nodeId, nodeData)`.

### <a name="val-withnodelabel"></a>`withNodeLabel`

```sml
val withNodeLabel : (Graph.node_id * 'n -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeLabel f d` sets node label callback `f (nodeId, nodeData)`.

### <a name="val-withnodelabelmode"></a>`withNodeLabelMode`

```sml
val withNodeLabelMode : (Graph.node_id * 'n -> GraphLabel.node_label_mode) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withNodeLabelMode f d` sets internal/external placement mode per node.

### <a name="val-withedgecolor"></a>`withEdgeColor`

```sml
val withEdgeColor : (Graph.edge_id * 'e -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withEdgeColor f d` sets edge stroke color callback `f (edgeId, edgeData)`.

### <a name="val-withedgewidth"></a>`withEdgeWidth`

```sml
val withEdgeWidth : (Graph.edge_id * 'e -> real) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withEdgeWidth f d` sets edge stroke width callback `f (edgeId, edgeData)` in points.

### <a name="val-withedgedash"></a>`withEdgeDash`

```sml
val withEdgeDash : (Graph.edge_id * 'e -> real list) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withEdgeDash f d` sets edge dash pattern callback `f (edgeId, edgeData)`.

### <a name="val-withedgelabel"></a>`withEdgeLabel`

```sml
val withEdgeLabel : (Graph.edge_id * 'e -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withEdgeLabel f d` sets edge label callback `f (edgeId, edgeData)`.

### <a name="val-withedgelabelpos"></a>`withEdgeLabelPos`

```sml
val withEdgeLabelPos : (Graph.edge_id * 'e -> GraphLabel.edge_label_pos) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withEdgeLabelPos f d` sets edge label anchor position mode per edge.

### <a name="val-witharrowhead"></a>`withArrowHead`

```sml
val withArrowHead : (Graph.edge_id * 'e -> DrawArrow.spec) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withArrowHead f d` sets arrowhead specification callback `f (edgeId, edgeData)`.

### <a name="val-witharrowtail"></a>`withArrowTail`

```sml
val withArrowTail : (Graph.edge_id * 'e -> DrawArrow.spec) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withArrowTail f d` sets arrowtail specification callback `f (edgeId, edgeData)`.

### <a name="val-withclusterlabel"></a>`withClusterLabel`

```sml
val withClusterLabel : (GraphHierarchy.cluster_id -> string option) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withClusterLabel f d` sets cluster title callback `f clusterId`.

### <a name="val-withclusterfill"></a>`withClusterFill`

```sml
val withClusterFill : (GraphHierarchy.cluster_id -> Color.t) -> ('n, 'e) diagram -> ('n, 'e) diagram
```

`withClusterFill f d` sets cluster background fill callback `f clusterId`.

## Inspection

### <a name="val-graphof"></a>`graphOf`

```sml
val graphOf : ('n, 'e) diagram -> ('n, 'e) Graph.t
```

`graphOf d` returns the underlying [`Graph.t`](../../graph/sig/GRAPH.md#type-t) stored in diagram `d`.

### <a name="val-themeof"></a>`themeOf`

```sml
val themeOf : ('n, 'e) diagram -> GraphTheme.t
```

`themeOf d` returns the [`GraphTheme.t`](../sig/GRAPH_THEME.md#type-t) currently configured on `d`.

### <a name="val-layoutengineof"></a>`layoutEngineOf`

```sml
val layoutEngineOf : ('n, 'e) diagram -> layout_engine
```

`layoutEngineOf d` returns the [`layout_engine`](#type-layout_engine) currently configured on `d`.

## Compilation, picking, VizFigure bridge, and rendering

### <a name="val-compile"></a>`compile`

```sml
val compile : FontBook.t -> ('n, 'e) diagram -> compiled_graph
```

`compile book d` lays out, routes, places labels, builds the [`Draw.scene`](../../draw/sig/DRAW.md#type-scene), and populates hit/R-tree indices.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, invalid collapsed clusters, or exceeded limits.

**Example** `let val cg = compile (FontBook.default ()) (withNodeLabel (fn (u, _) => SOME (Int.toString u)) (chain () [0, 1, 2])) val ng = valOf (GraphGeom.findNode (#layout cg, 0)) in case hitTestGraph (cg, #center ng, 2.0) of HitNode 0 :: _ => true | HitNodeLabel 0 :: _ => true | _ => false end`

### <a name="val-hittestgraph"></a>`hitTestGraph`

```sml
val hitTestGraph : compiled_graph * Geom2d.point * real -> hit_target list
```

`hitTestGraph (cg, pt, tolPt)` returns semantic [`hit_target`](#type-hit_target)s under screen point `pt` within `tolPt`, topmost first.

**Example** `let val cg = compile (FontBook.default ()) (chain () [0, 1]) in List.length (hitTestGraph (cg, Geom2d.pt (~999.0, ~999.0), 1.0)) = 0 end`

### <a name="val-regionquery"></a>`regionQuery`

```sml
val regionQuery : compiled_graph * Geom2d.box -> hit_target list
```

`regionQuery (cg, box)` returns all semantic [`hit_target`](#type-hit_target)s whose screen boxes intersect `box` via [`Geom2dSpatial`](../../geom2d/str/Geom2dSpatial.md).

**Example** `let val cg = compile (FontBook.default ()) (chain () [0, 1]) in List.length (regionQuery (cg, #screenRectPt (#view cg))) >= 2 end`

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : ('n, 'e) diagram -> VizFigure.panel
```

`toPanel d` wraps diagram `d` as a heterogeneous [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) carrying a shifted [`compiled_graph`](#type-compiled_graph) payload.

**Example** `let val fig = VizFigure.single (toPanel (chain () [0, 1])) val comp = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels comp) = 1 end`

### <a name="val-extractpanels"></a>`extractPanels`

```sml
val extractPanels : VizFigure.compiled -> compiled_graph list
```

`extractPanels comp` extracts all [`GraphViz`](../str/GraphViz.md) [`compiled_graph`](#type-compiled_graph)s from a [`VizFigure.compiled`](../../viz/sig/VIZ_FIGURE.md#type-compiled), shifted to final panel coordinates.

**Example** `let val fig = VizFigure.row 10.0 [VizFigure.single (toPanel (chain () [0, 1])), VizFigure.single (toPanel (cycle () [0, 1, 2]))] val comp = VizFigure.compile (FontBook.default ()) fig in List.length (extractPanels comp) = 2 end`

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> ('n, 'e) diagram -> Draw.scene
```

`toDraw book d` compiles `d` and returns its pure [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val sc = toDraw (FontBook.default ()) (chain () [0, 1]) in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * {dpi : real} -> ('n, 'e) diagram -> Image.t
```

`toImage (book, cfg) d` compiles `d` and rasterizes it at `#dpi cfg` into an [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) on invalid dimensions/DPI.

**Example** `let val img = toImage (FontBook.default (), {dpi = 72.0}) (withSizePt (80.0, 60.0) (chain () [0, 1])) in Image.width img = 80 andalso Image.height img = 60 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.dpi"></a>`dpi` | `real` |  |

---

<sub>Generated by runedoc from lib/graphviz/graphviz\_sig.sml; do not edit.</sub>
