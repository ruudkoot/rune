# signature GRAPH_LAYERED

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_LAYERED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_layered\_sig.sml](../../../../lib/graphviz/graph_layered_sig.sml) |

## Synopsis

```sml
signature GRAPH_LAYERED
structure GraphLayered :> GRAPH_LAYERED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphLayered`](../str/GraphLayered.md) | Modular 5-phase Sugiyama hierarchical and layered layout engine with Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports, compound hierarchies, hyperedges, and swimlanes. | [lib/graphviz/graph\_layered.sml](../../../../lib/graphviz/graph_layered.sml) |

Modular 5-phase Sugiyama hierarchical and layered layout engine with
Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports,
compound hierarchies, hyperedges, and swimlanes.

## Contents

[Configuration types](#configuration-types) &middot;
[Modular 5-phase Sugiyama types](#modular-5-phase-sugiyama-types) &middot;
[Defaults](#defaults) &middot;
[High-level layout entry points](#high-level-layout-entry-points) &middot;
[Modular Sugiyama phase functions](#modular-sugiyama-phase-functions)

## Interface

<pre>
signature GRAPH_LAYERED =
sig
  datatype <a href="#type-rankdir">rankdir</a> =
      <a href="#con-ranktb">RankTB</a>
    | <a href="#con-rankbt">RankBT</a>
    | <a href="#con-ranklr">RankLR</a>
    | <a href="#con-rankrl">RankRL</a>
  datatype <a href="#type-cycle_breaker">cycle_breaker</a> =
      <a href="#con-cyclegreedyfas">CycleGreedyFas</a>
    | <a href="#con-cycledfs">CycleDfs</a>
    | <a href="#con-cycleuserreversed">CycleUserReversed</a> of Graph.edge_id list
  datatype <a href="#type-rank_assigner">rank_assigner</a> =
      <a href="#con-ranknetworksimplex">RankNetworkSimplex</a>
    | <a href="#con-rankcoffmangraham">RankCoffmanGraham</a> of {<a href="#fld-rankcoffmangraham.maxwidth">maxWidth</a> : int}
    | <a href="#con-ranklongestpath">RankLongestPath</a>
  datatype <a href="#type-crossing_minimizer">crossing_minimizer</a> =
      <a href="#con-crossbarycenter">CrossBarycenter</a>
    | <a href="#con-crossmedian">CrossMedian</a>
    | <a href="#con-crosssifting">CrossSifting</a>
    | <a href="#con-crosstranspose">CrossTranspose</a>
  datatype <a href="#type-coord_assigner">coord_assigner</a> =
      <a href="#con-coordbrandeskopf">CoordBrandesKopf</a>
    | <a href="#con-coordnetworksimplex">CoordNetworkSimplex</a>
  datatype <a href="#type-edge_router">edge_router</a> =
      <a href="#con-routepolyline">RoutePolyline</a>
    | <a href="#con-routespline">RouteSpline</a>
    | <a href="#con-routeorthogonal">RouteOrthogonal</a>
  datatype <a href="#type-rank_constraint">rank_constraint</a> =
      <a href="#con-ranksame">RankSame</a> of Graph.node_id list
    | <a href="#con-rankmin">RankMin</a> of Graph.node_id list
    | <a href="#con-rankmax">RankMax</a> of Graph.node_id list
    | <a href="#con-ranksource">RankSource</a> of Graph.node_id list
    | <a href="#con-ranksink">RankSink</a> of Graph.node_id list
  datatype <a href="#type-swimlane_orientation">swimlane_orientation</a> =
      <a href="#con-lanenone">LaneNone</a>
    | <a href="#con-lanehorizontal">LaneHorizontal</a>
    | <a href="#con-lanevertical">LaneVertical</a>
  type <a href="#type-swimlane_spec">swimlane_spec</a> = {
    <a href="#fld-swimlane_spec.id">id</a> : int,
    <a href="#fld-swimlane_spec.label">label</a> : string,
    <a href="#fld-swimlane_spec.order">order</a> : int,
    <a href="#fld-swimlane_spec.nodes">nodes</a> : Graph.node_id list,
    <a href="#fld-swimlane_spec.minsizept">minSizePt</a> : real
  }
  type <a href="#type-hyperedge_spec">hyperedge_spec</a> = {
    <a href="#fld-hyperedge_spec.id">id</a> : int,
    <a href="#fld-hyperedge_spec.sources">sources</a> : Graph.node_id list,
    <a href="#fld-hyperedge_spec.targets">targets</a> : Graph.node_id list
  }
  type <a href="#type-node_port_config">node_port_config</a> = {
    <a href="#fld-node_port_config.constraint">constraint</a> : GraphPort.port_constraint,
    <a href="#fld-node_port_config.ports">ports</a> : GraphPort.port_spec list
  }
  type <a href="#type-edge_port_config">edge_port_config</a> = {
    <a href="#fld-edge_port_config.srcport">srcPort</a> : GraphPort.port_id option,
    <a href="#fld-edge_port_config.dstport">dstPort</a> : GraphPort.port_id option,
    <a href="#fld-edge_port_config.weight">weight</a> : real,
    <a href="#fld-edge_port_config.minlen">minLen</a> : int
  }
  type <a href="#type-topo_edge">topo_edge</a> = {
    <a href="#fld-topo_edge.edge">edge</a> : Graph.edge_id,
    <a href="#fld-topo_edge.src">src</a> : Graph.node_id,
    <a href="#fld-topo_edge.dst">dst</a> : Graph.node_id,
    <a href="#fld-topo_edge.directed">directed</a> : bool,
    <a href="#fld-topo_edge.minlen">minLen</a> : int,
    <a href="#fld-topo_edge.weight">weight</a> : real
  }
  type <a href="#type-topo_graph">topo_graph</a> = {
    <a href="#fld-topo_graph.nodes">nodes</a> : Graph.node_id list,
    <a href="#fld-topo_graph.edges">edges</a> : topo_edge list
  }
  type <a href="#type-cycle_result">cycle_result</a> = {
    <a href="#fld-cycle_result.reversededges">reversedEdges</a> : Graph.edge_id list,
    <a href="#fld-cycle_result.dagedges">dagEdges</a> : topo_edge list
  }
  type <a href="#type-rank_result">rank_result</a> = {
    <a href="#fld-rank_result.ranks">ranks</a> : (Graph.node_id * int) list,
    <a href="#fld-rank_result.maxrank">maxRank</a> : int
  }
  type <a href="#type-dummy_node">dummy_node</a> = {
    <a href="#fld-dummy_node.dummyid">dummyId</a> : int,
    <a href="#fld-dummy_node.edge">edge</a> : Graph.edge_id,
    <a href="#fld-dummy_node.rank">rank</a> : int,
    <a href="#fld-dummy_node.widthpt">widthPt</a> : real,
    <a href="#fld-dummy_node.heightpt">heightPt</a> : real
  }
  datatype <a href="#type-layer_item">layer_item</a> =
      <a href="#con-realnode">RealNode</a> of Graph.node_id
    | <a href="#con-dummynode">DummyNode</a> of int
  type <a href="#type-order_result">order_result</a> = {
    <a href="#fld-order_result.layers">layers</a> : layer_item list vector,
    <a href="#fld-order_result.dummies">dummies</a> : dummy_node vector,
    <a href="#fld-order_result.crossings">crossings</a> : int
  }
  type <a href="#type-coord_result">coord_result</a> = {
    <a href="#fld-coord_result.nodes">nodes</a> : GraphGeom.node_geom vector,
    <a href="#fld-coord_result.ports">ports</a> : GraphGeom.port_geom vector,
    <a href="#fld-coord_result.clusters">clusters</a> : GraphGeom.cluster_geom vector,
    <a href="#fld-coord_result.dummypositions">dummyPositions</a> : (int * Geom2d.point) list
  }
  type <a href="#type-phase_hooks">phase_hooks</a> = {
    <a href="#fld-phase_hooks.oncyclebreak">onCycleBreak</a> : (topo_graph -&gt; cycle_result) option,
    <a href="#fld-phase_hooks.onrankassign">onRankAssign</a> : (topo_graph * cycle_result -&gt; rank_result) option,
    <a href="#fld-phase_hooks.oncrossingmin">onCrossingMin</a> : (topo_graph * cycle_result * rank_result -&gt; order_result) option,
    <a href="#fld-phase_hooks.oncoordassign">onCoordAssign</a> : (topo_graph * cycle_result * rank_result * order_result -&gt; coord_result) option,
    <a href="#fld-phase_hooks.onedgeroute">onEdgeRoute</a> : (topo_graph * cycle_result * order_result * coord_result -&gt; GraphGeom.edge_geom vector) option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.rankdir">rankdir</a> : rankdir,
    <a href="#fld-options.cyclebreaker">cycleBreaker</a> : cycle_breaker,
    <a href="#fld-options.rankassigner">rankAssigner</a> : rank_assigner,
    <a href="#fld-options.crossingminimizer">crossingMinimizer</a> : crossing_minimizer,
    <a href="#fld-options.coordassigner">coordAssigner</a> : coord_assigner,
    <a href="#fld-options.edgerouter">edgeRouter</a> : edge_router,
    <a href="#fld-options.nodeseppt">nodesepPt</a> : real,
    <a href="#fld-options.rankseppt">ranksepPt</a> : real,
    <a href="#fld-options.clusterpaddingpt">clusterPaddingPt</a> : real,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.defaultnodeshape">defaultNodeShape</a> : GraphShape.t,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.nodeshape">nodeShape</a> : Graph.node_id -&gt; GraphShape.t,
    <a href="#fld-options.nodeports">nodePorts</a> : Graph.node_id -&gt; node_port_config option,
    <a href="#fld-options.edgeports">edgePorts</a> : Graph.edge_id -&gt; edge_port_config option,
    <a href="#fld-options.rankconstraints">rankConstraints</a> : rank_constraint list,
    <a href="#fld-options.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-options.hyperedges">hyperedges</a> : hyperedge_spec list,
    <a href="#fld-options.swimlaneorientation">swimlaneOrientation</a> : swimlane_orientation,
    <a href="#fld-options.swimlanes">swimlanes</a> : swimlane_spec list,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits,
    <a href="#fld-options.crossingpasses">crossingPasses</a> : int,
    <a href="#fld-options.phasehooks">phaseHooks</a> : phase_hooks
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.reversededges">reversedEdges</a> : Graph.edge_id list,
    <a href="#fld-result.noderanks">nodeRanks</a> : (Graph.node_id * int) list,
    <a href="#fld-result.layerorder">layerOrder</a> : layer_item list vector,
    <a href="#fld-result.dummycount">dummyCount</a> : int,
    <a href="#fld-result.crossingcount">crossingCount</a> : int,
    <a href="#fld-result.swimlanebounds">swimlaneBounds</a> : (int * Geom2d.box) list
  }
  val <a href="#val-defaulthooks">defaultHooks</a> : phase_hooks
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-totopograph">toTopoGraph</a> : options -&gt; ('n, 'e) Graph.t -&gt; topo_graph
  val <a href="#val-breakcycles">breakCycles</a> : cycle_breaker -&gt; topo_graph -&gt; cycle_result
  val <a href="#val-assignranks">assignRanks</a> : rank_assigner -&gt; rank_constraint list -&gt; topo_graph * cycle_result -&gt; rank_result
  val <a href="#val-minimizecrossings">minimizeCrossings</a> : crossing_minimizer -&gt; GraphVizLimits.limits -&gt; topo_graph * cycle_result * rank_result -&gt; order_result
  val <a href="#val-assigncoords">assignCoords</a> : coord_assigner -&gt; options -&gt; topo_graph * cycle_result * rank_result * order_result -&gt; coord_result
  val <a href="#val-routeedges">routeEdges</a> : edge_router -&gt; options -&gt; topo_graph * cycle_result * order_result * coord_result -&gt; GraphGeom.edge_geom vector
end
</pre>

## Configuration types

### <a name="type-rankdir"></a>`rankdir`

```sml
datatype rankdir =
    RankTB
  | RankBT
  | RankLR
  | RankRL
```

Primary rank flow direction for layered graph layout.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ranktb"></a>`RankTB` |  | Top-to-bottom rank progression. |
| <a name="con-rankbt"></a>`RankBT` |  | Bottom-to-top rank progression. |
| <a name="con-ranklr"></a>`RankLR` |  | Left-to-right rank progression. |
| <a name="con-rankrl"></a>`RankRL` |  | Right-to-left rank progression. |

### <a name="type-cycle_breaker"></a>`cycle_breaker`

```sml
datatype cycle_breaker =
    CycleGreedyFas
  | CycleDfs
  | CycleUserReversed of Graph.edge_id list
```

Phase 1 cycle-breaking strategy producing an acyclic orientation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cyclegreedyfas"></a>`CycleGreedyFas` |  | Eades-Lin-Smyth greedy feedback arc set heuristic. |
| <a name="con-cycledfs"></a>`CycleDfs` |  | Iterative DFS back-edge reversal. |
| <a name="con-cycleuserreversed"></a>`CycleUserReversed` | `Graph.edge_id list` | Reverse listed edges first, then break any residual cycles. |

### <a name="type-rank_assigner"></a>`rank_assigner`

```sml
datatype rank_assigner =
    RankNetworkSimplex
  | RankCoffmanGraham of {maxWidth : int}
  | RankLongestPath
```

Phase 2 rank/layer assignment strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ranknetworksimplex"></a>`RankNetworkSimplex` |  | Gansner-Koutsofios-North-Vo network simplex via GraphFlow. |
| <a name="con-rankcoffmangraham"></a>`RankCoffmanGraham` | `{maxWidth : int}` | Coffman-Graham layer-width-bounded rank assignment. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rankcoffmangraham.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="con-ranklongestpath"></a>`RankLongestPath` |  | Topological longest-path rank assignment. |

### <a name="type-crossing_minimizer"></a>`crossing_minimizer`

```sml
datatype crossing_minimizer =
    CrossBarycenter
  | CrossMedian
  | CrossSifting
  | CrossTranspose
```

Phase 3 layer crossing-minimization heuristic.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-crossbarycenter"></a>`CrossBarycenter` |  | Weighted barycenter sweeps with transpose polish. |
| <a name="con-crossmedian"></a>`CrossMedian` |  | Weighted median sweeps with transpose polish. |
| <a name="con-crosssifting"></a>`CrossSifting` |  | Global per-node sifting across intra-layer positions. |
| <a name="con-crosstranspose"></a>`CrossTranspose` |  | Adjacent-exchange transpose passes until local optimum. |

### <a name="type-coord_assigner"></a>`coord_assigner`

```sml
datatype coord_assigner =
    CoordBrandesKopf
  | CoordNetworkSimplex
```

Phase 4 horizontal coordinate assignment strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coordbrandeskopf"></a>`CoordBrandesKopf` |  | Balanced 4-pass Brandes-Kopf linear-time coordinate assignment. |
| <a name="con-coordnetworksimplex"></a>`CoordNetworkSimplex` |  | Minimum weighted edge-length compaction via GraphFlow.networkSimplex. |

### <a name="type-edge_router"></a>`edge_router`

```sml
datatype edge_router =
    RoutePolyline
  | RouteSpline
  | RouteOrthogonal
```

Phase 5 edge routing style across layered ranks and dummy chains.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-routepolyline"></a>`RoutePolyline` |  | Piecewise-linear polylines through dummy bend points. |
| <a name="con-routespline"></a>`RouteSpline` |  | Smooth cubic Bezier splines through layer anchors. |
| <a name="con-routeorthogonal"></a>`RouteOrthogonal` |  | Manhattan orthogonal channel routing with bend points. |

### <a name="type-rank_constraint"></a>`rank_constraint`

```sml
datatype rank_constraint =
    RankSame of Graph.node_id list
  | RankMin of Graph.node_id list
  | RankMax of Graph.node_id list
  | RankSource of Graph.node_id list
  | RankSink of Graph.node_id list
```

Explicit Graphviz-style node rank constraint.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ranksame"></a>`RankSame` | `Graph.node_id list` | Force all listed nodes onto the same rank. |
| <a name="con-rankmin"></a>`RankMin` | `Graph.node_id list` | Constrain listed nodes to the minimum rank. |
| <a name="con-rankmax"></a>`RankMax` | `Graph.node_id list` | Constrain listed nodes to the maximum rank. |
| <a name="con-ranksource"></a>`RankSource` | `Graph.node_id list` | Place listed nodes at rank 0 ahead of non-sources. |
| <a name="con-ranksink"></a>`RankSink` | `Graph.node_id list` | Place listed nodes at maximum rank below non-sinks. |

### <a name="type-swimlane_orientation"></a>`swimlane_orientation`

```sml
datatype swimlane_orientation =
    LaneNone
  | LaneHorizontal
  | LaneVertical
```

Orientation of yFiles-style contiguous swimlane bands.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lanenone"></a>`LaneNone` |  | Disable swimlane partitioning. |
| <a name="con-lanehorizontal"></a>`LaneHorizontal` |  | Horizontal bands (rank bands in TB/BT, transverse bands in LR/RL). |
| <a name="con-lanevertical"></a>`LaneVertical` |  | Vertical bands (transverse bands in TB/BT, rank bands in LR/RL). |

### <a name="type-swimlane_spec"></a>`swimlane_spec`

```sml
type swimlane_spec = {
  id : int,
  label : string,
  order : int,
  nodes : Graph.node_id list,
  minSizePt : real
}
```

single swimlane band partitioning nodes into a contiguous ordered region.

![yFiles-style horizontal swimlane partitioning with labeled lanes and cross-lane DAG edges.](../fig/GRAPH_LAYERED-type-swimlane_spec.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (3, 4, ()), (2, 5, ()), (4, 5, ())]
  }
  val lanes = [
    {id = 0, label = "Client", order = 0, nodes = [0, 3], minSizePt = 44.0},
    {id = 1, label = "Service", order = 1, nodes = [1, 4], minSizePt = 44.0},
    {id = 2, label = "Store", order = 2, nodes = [2, 5], minSizePt = 44.0}
  ]
  val opts : options = {
    rankdir = RankLR,
    cycleBreaker = #cycleBreaker defaultOptions,
    rankAssigner = #rankAssigner defaultOptions,
    crossingMinimizer = #crossingMinimizer defaultOptions,
    coordAssigner = #coordAssigner defaultOptions,
    edgeRouter = RoutePolyline,
    nodesepPt = 18.0,
    ranksepPt = 36.0,
    clusterPaddingPt = 12.0,
    defaultNodeSize = {width = 36.0, height = 22.0},
    defaultNodeShape = GraphShape.RoundedBox,
    nodeSize = fn _ => {width = 36.0, height = 22.0},
    nodeShape = fn _ => GraphShape.RoundedBox,
    nodePorts = fn _ => NONE,
    edgePorts = fn _ => NONE,
    rankConstraints = [],
    hierarchy = NONE,
    hyperedges = [],
    swimlaneOrientation = LaneHorizontal,
    swimlanes = lanes,
    limits = GraphVizLimits.defaultLimits,
    crossingPasses = #crossingPasses defaultOptions,
    phaseHooks = defaultHooks
  }
  val res = layoutWithResult opts g
  val lay = GraphGeom.translateLayout (18.0, 26.0) (#layout res)
  val laneCols = [Color.fromRgb8 (242, 246, 253), Color.fromRgb8 (242, 250, 245), Color.fromRgb8 (252, 247, 238)]
  val laneNodes = List.map (fn (lid, b0 : Geom2d.box) =>
    let
      val b = {minX = #minX b0 + 18.0, minY = #minY b0 + 26.0, maxX = #maxX b0 + 18.0, maxY = #maxY b0 + 26.0}
      val col = List.nth (laneCols, lid mod 3)
      val rect = Draw.FillAndStroke {
        contours = DrawPath.rect b, rule = Draw.NonZero,
        fill = Draw.Solid col,
        style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (Color.fromRgb8 (175, 185, 200))
      }
      val title = #label (List.nth (lanes, lid))
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.0, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (#minX b + 6.0, #minY b + 4.0), paragraph = p, paint = Draw.Solid (Color.fromRgb8 (55, 70, 95))}
    in
      Draw.Group [rect, lbl]
    end) (#swimlaneBounds res)
  val eSty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (65, 92, 130))} :: acc) [] (#edges lay)
  val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = #shape ng, box = #box ng,
      fill = SOME (Draw.Solid Color.white),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = nSty
    } :: acc) [] (#nodes lay)
  val hdr = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
  } "Swimlane Layered Layout"
in
  {
    widthPt = #widthPt (#layout res) + 36.0,
    heightPt = #heightPt (#layout res) + 42.0,
    background = SOME Color.white,
    root = Draw.Group (
      [Draw.Paragraph {origin = Geom2d.pt (18.0, 7.0), paragraph = hdr, paint = Draw.Solid Color.black}]
      @ laneNodes @ edgeNodes @ nodeNodes)
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swimlane_spec.id"></a>`id` | `int` |  |
| <a name="fld-swimlane_spec.label"></a>`label` | `string` |  |
| <a name="fld-swimlane_spec.order"></a>`order` | `int` |  |
| <a name="fld-swimlane_spec.nodes"></a>`nodes` | `Graph.node_id list` |  |
| <a name="fld-swimlane_spec.minsizept"></a>`minSizePt` | `real` |  |

### <a name="type-hyperedge_spec"></a>`hyperedge_spec`

```sml
type hyperedge_spec = {
  id : int,
  sources : Graph.node_id list,
  targets : Graph.node_id list
}
```

Multi-terminal hyperedge routed through a shared orthogonal bus junction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperedge_spec.id"></a>`id` | `int` |  |
| <a name="fld-hyperedge_spec.sources"></a>`sources` | `Graph.node_id list` |  |
| <a name="fld-hyperedge_spec.targets"></a>`targets` | `Graph.node_id list` |  |

### <a name="type-node_port_config"></a>`node_port_config`

```sml
type node_port_config = {
  constraint : GraphPort.port_constraint,
  ports : GraphPort.port_spec list
}
```

Per-node ELK port constraint mode and declared port specifications.

![Left-to-right ELK port-constrained compound hierarchy with fixed-order ports and nested clusters.](../fig/GRAPH_LAYERED-type-node_port_config.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ())]
  }
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1] | _ => [],
    nodeCluster = fn 1 => 1 | 2 => 1 | _ => 0,
    clusterCount = 2,
    nodeCount = 4
  }
  fun mkPort (pid, side, ord) : GraphPort.port_spec = {
    id = pid, side = side, order = ord, ratio = NONE,
    borderOffsetPt = 0.0, localOffset = NONE, size = {width = 5.0, height = 5.0}
  }
  val opts : options = {
    rankdir = RankLR,
    cycleBreaker = #cycleBreaker defaultOptions,
    rankAssigner = #rankAssigner defaultOptions,
    crossingMinimizer = #crossingMinimizer defaultOptions,
    coordAssigner = #coordAssigner defaultOptions,
    edgeRouter = RouteOrthogonal,
    nodesepPt = 20.0,
    ranksepPt = 38.0,
    clusterPaddingPt = 12.0,
    defaultNodeSize = {width = 36.0, height = 28.0},
    defaultNodeShape = GraphShape.RoundedBox,
    nodeSize = fn _ => {width = 36.0, height = 28.0},
    nodeShape = fn _ => GraphShape.RoundedBox,
    nodePorts = fn
      0 => SOME {constraint = GraphPort.PortsFixedOrder, ports = [mkPort ("o1", GraphPort.PortEast, 0), mkPort ("o2", GraphPort.PortEast, 1)]}
    | 3 => SOME {constraint = GraphPort.PortsFixedOrder, ports = [mkPort ("i1", GraphPort.PortWest, 0), mkPort ("i2", GraphPort.PortWest, 1)]}
    | _ => SOME {constraint = GraphPort.PortsFixedSide, ports = [mkPort ("in", GraphPort.PortWest, 0), mkPort ("out", GraphPort.PortEast, 0)]},
    edgePorts = fn
      0 => SOME {srcPort = SOME "o1", dstPort = SOME "in", weight = 1.0, minLen = 1}
    | 1 => SOME {srcPort = SOME "o2", dstPort = SOME "in", weight = 1.0, minLen = 1}
    | 2 => SOME {srcPort = SOME "out", dstPort = SOME "i1", weight = 1.0, minLen = 1}
    | _ => SOME {srcPort = SOME "out", dstPort = SOME "i2", weight = 1.0, minLen = 1},
    rankConstraints = [],
    hierarchy = SOME h,
    hyperedges = [],
    swimlaneOrientation = LaneNone,
    swimlanes = [],
    limits = GraphVizLimits.defaultLimits,
    crossingPasses = #crossingPasses defaultOptions,
    phaseHooks = defaultHooks
  }
  val lay0 = layout opts g
  val lay = GraphGeom.translateLayout (18.0, 24.0) lay0
  val clusNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
    Draw.FillAndStroke {
      contours = DrawPath.roundedRect (#box cg, 5.0, 5.0),
      rule = Draw.NonZero,
      fill = Draw.Solid (Color.fromRgb8 (242, 247, 254)),
      style = {widthPt = 0.9, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [4.0, 3.0], dashOffset = 0.0},
      stroke = Draw.Solid (Color.fromRgb8 (120, 150, 195))
    } :: acc) [] (#clusters lay)
  val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (60, 88, 130))} :: acc) [] (#edges lay)
  val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = #shape ng, box = #box ng,
      fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = nSty
    } :: acc) [] (#nodes lay)
  val portNodes = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
    Draw.FillAndStroke {
      contours = DrawPath.rect {minX = #x (#pos pg) - 2.5, minY = #y (#pos pg) - 2.5, maxX = #x (#pos pg) + 2.5, maxY = #y (#pos pg) + 2.5},
      rule = Draw.NonZero,
      fill = Draw.Solid (Color.fromRgb8 (225, 110, 50)),
      style = {widthPt = 0.6, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
      stroke = Draw.Solid Color.white
    } :: acc) [] (#ports lay)
  val hdr = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
  } "ELK Port-Constrained Compound Hierarchy"
in
  {
    widthPt = #widthPt lay0 + 36.0,
    heightPt = #heightPt lay0 + 38.0,
    background = SOME Color.white,
    root = Draw.Group (
      [Draw.Paragraph {origin = Geom2d.pt (18.0, 6.0), paragraph = hdr, paint = Draw.Solid Color.black}]
      @ clusNodes @ edgeNodes @ nodeNodes @ portNodes)
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_port_config.constraint"></a>`constraint` | `GraphPort.port_constraint` |  |
| <a name="fld-node_port_config.ports"></a>`ports` | `GraphPort.port_spec list` |  |

### <a name="type-edge_port_config"></a>`edge_port_config`

```sml
type edge_port_config = {
  srcPort : GraphPort.port_id option,
  dstPort : GraphPort.port_id option,
  weight : real,
  minLen : int
}
```

Per-edge port attachments, rank weight, and minimum rank span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_port_config.srcport"></a>`srcPort` | `GraphPort.port_id option` |  |
| <a name="fld-edge_port_config.dstport"></a>`dstPort` | `GraphPort.port_id option` |  |
| <a name="fld-edge_port_config.weight"></a>`weight` | `real` |  |
| <a name="fld-edge_port_config.minlen"></a>`minLen` | `int` |  |

## Modular 5-phase Sugiyama types

### <a name="type-topo_edge"></a>`topo_edge`

```sml
type topo_edge = {
  edge : Graph.edge_id,
  src : Graph.node_id,
  dst : Graph.node_id,
  directed : bool,
  minLen : int,
  weight : real
}
```

Normalized directed edge record passed between modular Sugiyama phases.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topo_edge.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-topo_edge.src"></a>`src` | `Graph.node_id` |  |
| <a name="fld-topo_edge.dst"></a>`dst` | `Graph.node_id` |  |
| <a name="fld-topo_edge.directed"></a>`directed` | `bool` |  |
| <a name="fld-topo_edge.minlen"></a>`minLen` | `int` |  |
| <a name="fld-topo_edge.weight"></a>`weight` | `real` |  |

### <a name="type-topo_graph"></a>`topo_graph`

```sml
type topo_graph = {
  nodes : Graph.node_id list,
  edges : topo_edge list
}
```

Normalized topology graph input for modular phase functions and hooks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topo_graph.nodes"></a>`nodes` | `Graph.node_id list` |  |
| <a name="fld-topo_graph.edges"></a>`edges` | `topo_edge list` |  |

### <a name="type-cycle_result"></a>`cycle_result`

```sml
type cycle_result = {
  reversedEdges : Graph.edge_id list,
  dagEdges : topo_edge list
}
```

Phase 1 output recording reversed edge ids and acyclic DAG edges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cycle_result.reversededges"></a>`reversedEdges` | `Graph.edge_id list` |  |
| <a name="fld-cycle_result.dagedges"></a>`dagEdges` | `topo_edge list` |  |

### <a name="type-rank_result"></a>`rank_result`

```sml
type rank_result = {
  ranks : (Graph.node_id * int) list,
  maxRank : int
}
```

Phase 2 output mapping each vertex to its non-negative integer rank.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rank_result.ranks"></a>`ranks` | `(Graph.node_id * int) list` |  |
| <a name="fld-rank_result.maxrank"></a>`maxRank` | `int` |  |

### <a name="type-dummy_node"></a>`dummy_node`

```sml
type dummy_node = {
  dummyId : int,
  edge : Graph.edge_id,
  rank : int,
  widthPt : real,
  heightPt : real
}
```

Intermediate dummy vertex splitting a multi-rank edge segment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dummy_node.dummyid"></a>`dummyId` | `int` |  |
| <a name="fld-dummy_node.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-dummy_node.rank"></a>`rank` | `int` |  |
| <a name="fld-dummy_node.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-dummy_node.heightpt"></a>`heightPt` | `real` |  |

### <a name="type-layer_item"></a>`layer_item`

```sml
datatype layer_item =
    RealNode of Graph.node_id
  | DummyNode of int
```

Entry inside a layer ordered left-to-right in canonical orientation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-realnode"></a>`RealNode` | `Graph.node_id` | Original graph vertex. |
| <a name="con-dummynode"></a>`DummyNode` | `int` | Dummy bend vertex indexed into `#dummies`. |

### <a name="type-order_result"></a>`order_result`

```sml
type order_result = {
  layers : layer_item list vector,
  dummies : dummy_node vector,
  crossings : int
}
```

Phase 3 output containing ordered layer lists, dummy nodes, and crossing count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-order_result.layers"></a>`layers` | `layer_item list vector` |  |
| <a name="fld-order_result.dummies"></a>`dummies` | `dummy_node vector` |  |
| <a name="fld-order_result.crossings"></a>`crossings` | `int` |  |

### <a name="type-coord_result"></a>`coord_result`

```sml
type coord_result = {
  nodes : GraphGeom.node_geom vector,
  ports : GraphGeom.port_geom vector,
  clusters : GraphGeom.cluster_geom vector,
  dummyPositions : (int * Geom2d.point) list
}
```

Phase 4 output containing resolved node, port, cluster, and dummy coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coord_result.nodes"></a>`nodes` | `GraphGeom.node_geom vector` |  |
| <a name="fld-coord_result.ports"></a>`ports` | `GraphGeom.port_geom vector` |  |
| <a name="fld-coord_result.clusters"></a>`clusters` | `GraphGeom.cluster_geom vector` |  |
| <a name="fld-coord_result.dummypositions"></a>`dummyPositions` | `(int * Geom2d.point) list` |  |

### <a name="type-phase_hooks"></a>`phase_hooks`

```sml
type phase_hooks = {
  onCycleBreak : (topo_graph -> cycle_result) option,
  onRankAssign : (topo_graph * cycle_result -> rank_result) option,
  onCrossingMin : (topo_graph * cycle_result * rank_result -> order_result) option,
  onCoordAssign : (topo_graph * cycle_result * rank_result * order_result -> coord_result) option,
  onEdgeRoute : (topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector) option
}
```

Swappable OGDF/TikZ-style phase overrides; `NONE` invokes the built-in phase.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phase_hooks.oncyclebreak"></a>`onCycleBreak` | `(topo_graph -> cycle_result) option` |  |
| <a name="fld-phase_hooks.onrankassign"></a>`onRankAssign` | `(topo_graph * cycle_result -> rank_result) option` |  |
| <a name="fld-phase_hooks.oncrossingmin"></a>`onCrossingMin` | `(topo_graph * cycle_result * rank_result -> order_result) option` |  |
| <a name="fld-phase_hooks.oncoordassign"></a>`onCoordAssign` | `(topo_graph * cycle_result * rank_result * order_result -> coord_result) option` |  |
| <a name="fld-phase_hooks.onedgeroute"></a>`onEdgeRoute` | `(topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector) option` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  rankdir : rankdir,
  cycleBreaker : cycle_breaker,
  rankAssigner : rank_assigner,
  crossingMinimizer : crossing_minimizer,
  coordAssigner : coord_assigner,
  edgeRouter : edge_router,
  nodesepPt : real,
  ranksepPt : real,
  clusterPaddingPt : real,
  defaultNodeSize : Geom2d.size,
  defaultNodeShape : GraphShape.t,
  nodeSize : Graph.node_id -> Geom2d.size,
  nodeShape : Graph.node_id -> GraphShape.t,
  nodePorts : Graph.node_id -> node_port_config option,
  edgePorts : Graph.edge_id -> edge_port_config option,
  rankConstraints : rank_constraint list,
  hierarchy : GraphHierarchy.t option,
  hyperedges : hyperedge_spec list,
  swimlaneOrientation : swimlane_orientation,
  swimlanes : swimlane_spec list,
  limits : GraphVizLimits.limits,
  crossingPasses : int,
  phaseHooks : phase_hooks
}
```

Complete configuration record for hierarchical and layered layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.rankdir"></a>`rankdir` | `rankdir` |  |
| <a name="fld-options.cyclebreaker"></a>`cycleBreaker` | `cycle_breaker` |  |
| <a name="fld-options.rankassigner"></a>`rankAssigner` | `rank_assigner` |  |
| <a name="fld-options.crossingminimizer"></a>`crossingMinimizer` | `crossing_minimizer` |  |
| <a name="fld-options.coordassigner"></a>`coordAssigner` | `coord_assigner` |  |
| <a name="fld-options.edgerouter"></a>`edgeRouter` | `edge_router` |  |
| <a name="fld-options.nodeseppt"></a>`nodesepPt` | `real` |  |
| <a name="fld-options.rankseppt"></a>`ranksepPt` | `real` |  |
| <a name="fld-options.clusterpaddingpt"></a>`clusterPaddingPt` | `real` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.defaultnodeshape"></a>`defaultNodeShape` | `GraphShape.t` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.nodeshape"></a>`nodeShape` | `Graph.node_id -> GraphShape.t` |  |
| <a name="fld-options.nodeports"></a>`nodePorts` | `Graph.node_id -> node_port_config option` |  |
| <a name="fld-options.edgeports"></a>`edgePorts` | `Graph.edge_id -> edge_port_config option` |  |
| <a name="fld-options.rankconstraints"></a>`rankConstraints` | `rank_constraint list` |  |
| <a name="fld-options.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-options.hyperedges"></a>`hyperedges` | `hyperedge_spec list` |  |
| <a name="fld-options.swimlaneorientation"></a>`swimlaneOrientation` | `swimlane_orientation` |  |
| <a name="fld-options.swimlanes"></a>`swimlanes` | `swimlane_spec list` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |
| <a name="fld-options.crossingpasses"></a>`crossingPasses` | `int` |  |
| <a name="fld-options.phasehooks"></a>`phaseHooks` | `phase_hooks` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  reversedEdges : Graph.edge_id list,
  nodeRanks : (Graph.node_id * int) list,
  layerOrder : layer_item list vector,
  dummyCount : int,
  crossingCount : int,
  swimlaneBounds : (int * Geom2d.box) list
}
```

Detailed layered layout result including intermediate structural metadata.

![Layered Sugiyama DAG layout with Network Simplex ranking, Brandes-Kopf coordinates, and cubic spline routing.](../fig/GRAPH_LAYERED-type-result.svg)

<details><summary>Code</summary>

```sml
let
  val _ = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (2, 4, ()), (3, 5, ()), (4, 5, ()), (0, 5, ())]
  }
  val res = layoutWithResult defaultOptions g
  val lay = #layout res
  val margin = 20.0
  val shifted = GraphGeom.translateLayout (margin, margin) lay
  val w = #widthPt lay + 2.0 * margin
  val h = #heightPt lay + 2.0 * margin
  val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {
      contours = [#segments eg],
      style = {widthPt = 1.4, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
      paint = Draw.Solid (Color.fromRgb8 (70, 95, 130))
    } :: acc) [] (#edges shifted)
  val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = #shape ng,
      box = #box ng,
      fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
    } :: acc) [] (#nodes shifted)
in
  {
    widthPt = w,
    heightPt = h,
    background = SOME Color.white,
    root = Draw.Group (edgeNodes @ nodeNodes)
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.reversededges"></a>`reversedEdges` | `Graph.edge_id list` |  |
| <a name="fld-result.noderanks"></a>`nodeRanks` | `(Graph.node_id * int) list` |  |
| <a name="fld-result.layerorder"></a>`layerOrder` | `layer_item list vector` |  |
| <a name="fld-result.dummycount"></a>`dummyCount` | `int` |  |
| <a name="fld-result.crossingcount"></a>`crossingCount` | `int` |  |
| <a name="fld-result.swimlanebounds"></a>`swimlaneBounds` | `(int * Geom2d.box) list` |  |

## Defaults

### <a name="val-defaulthooks"></a>`defaultHooks`

```sml
val defaultHooks : phase_hooks
```

Empty [`phase_hooks`](#type-phase_hooks) selecting all built-in Sugiyama phases.

**Example** `not (Option.isSome (#onCycleBreak defaultHooks))`

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options: [`RankTB`](#con-ranktb), [`CycleGreedyFas`](#con-cyclegreedyfas), [`RankNetworkSimplex`](#con-ranknetworksimplex), [`CrossBarycenter`](#con-crossbarycenter), [`CoordBrandesKopf`](#con-coordbrandeskopf), and [`RouteSpline`](#con-routespline).

**Example** `#rankdir defaultOptions = RankTB andalso Real.== (#nodesepPt defaultOptions, 24.0)`

## High-level layout entry points

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` computes a complete 2D layered layout for graph `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, negative sizes, or exceeded limits (`maxNodes`, `maxEdges`, `maxDummyNodes`).

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` computes the 2D layered layout plus reversed edges, ranks, layer orders, dummy counts, crossings, and swimlane bounds.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, negative sizes, or exceeded limits (`maxNodes`, `maxEdges`, `maxDummyNodes`).

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (2, 0, ())]} val r = layoutWithResult defaultOptions g in List.length (#reversedEdges r) >= 1 andalso Vector.length (#nodes (#layout r)) = 3 end`

## Modular Sugiyama phase functions

### <a name="val-totopograph"></a>`toTopoGraph`

```sml
val toTopoGraph : options -> ('n, 'e) Graph.t -> topo_graph
```

`toTopoGraph opts g` extracts a normalized topology graph from `g` using edge weights and minimum lengths from `opts`.

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]} val tg = toTopoGraph defaultOptions g in List.length (#nodes tg) = 2 andalso List.length (#edges tg) = 1 end`

### <a name="val-breakcycles"></a>`breakCycles`

```sml
val breakCycles : cycle_breaker -> topo_graph -> cycle_result
```

`breakCycles strategy tg` executes Sugiyama Phase 1 to produce an acyclic `dagEdges` orientation.

**Example** `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}, {edge = 2, src = 2, dst = 0, directed = true, minLen = 1, weight = 1.0}]} in List.length (#reversedEdges (breakCycles CycleGreedyFas tg)) = 1 end`

### <a name="val-assignranks"></a>`assignRanks`

```sml
val assignRanks : rank_assigner -> rank_constraint list -> topo_graph * cycle_result -> rank_result
```

`assignRanks strategy constraints (tg, cyc)` executes Sugiyama Phase 2 to assign non-negative integer node ranks.

**Example** `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) in #maxRank rr = 2 end`

### <a name="val-minimizecrossings"></a>`minimizeCrossings`

```sml
val minimizeCrossings : crossing_minimizer -> GraphVizLimits.limits -> topo_graph * cycle_result * rank_result -> order_result
```

`minimizeCrossings strategy lim (tg, cyc, rr)` inserts dummy chains up to `#maxDummyNodes lim` and minimizes layer crossings.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if dummy count exceeds `#maxDummyNodes lim`.

**Example** `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}, {edge = 2, src = 0, dst = 2, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) in Vector.length (#dummies ord) >= 1 end`

### <a name="val-assigncoords"></a>`assignCoords`

```sml
val assignCoords : coord_assigner -> options -> topo_graph * cycle_result * rank_result * order_result -> coord_result
```

`assignCoords strategy opts (tg, cyc, rr, ord)` executes Sugiyama Phase 4 to compute 2D node, port, cluster, and dummy coordinates.

**Example** `let val tg = {nodes = [0, 1], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) val cr = assignCoords CoordBrandesKopf defaultOptions (tg, cyc, rr, ord) in Vector.length (#nodes cr) = 2 end`

### <a name="val-routeedges"></a>`routeEdges`

```sml
val routeEdges : edge_router -> options -> topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector
```

`routeEdges strategy opts (tg, cyc, ord, cr)` executes Sugiyama Phase 5 to route polyline, spline, or orthogonal edges and ports.

**Example** `let val tg = {nodes = [0, 1], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) val cr = assignCoords CoordBrandesKopf defaultOptions (tg, cyc, rr, ord) val es = routeEdges RouteSpline defaultOptions (tg, cyc, ord, cr) in Vector.length es = 1 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_layered\_sig.sml; do not edit.</sub>
