# structure GraphLayered

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphLayered**

|  |  |
| --- | --- |
| Signature | [`GRAPH_LAYERED`](../sig/GRAPH_LAYERED.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_layered.sml](../../../../lib/graphviz/graph_layered.sml) |

## Synopsis

```sml
structure GraphLayered :> GRAPH_LAYERED
```

Modular 5-phase Sugiyama hierarchical and layered layout engine with
Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports,
compound hierarchies, hyperedges, and swimlanes.

## Members

What each means is on [`GRAPH_LAYERED`](../sig/GRAPH_LAYERED.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`coord_assigner`](../sig/GRAPH_LAYERED.md#type-coord_assigner) | `CoordBrandesKopf` &#124; `CoordNetworkSimplex` |
| type | [`coord_result`](../sig/GRAPH_LAYERED.md#type-coord_result) | `{clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, dummyPositions : (int * {x : real, y : real}) list, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector}` |
| datatype | [`crossing_minimizer`](../sig/GRAPH_LAYERED.md#type-crossing_minimizer) | `CrossBarycenter` &#124; `CrossMedian` &#124; `CrossSifting` &#124; `CrossTranspose` |
| datatype | [`cycle_breaker`](../sig/GRAPH_LAYERED.md#type-cycle_breaker) | `CycleGreedyFas` &#124; `CycleDfs` &#124; `CycleUserReversed` |
| type | [`cycle_result`](../sig/GRAPH_LAYERED.md#type-cycle_result) | `{dagEdges : topo_edge list, reversedEdges : int list}` |
| type | [`dummy_node`](../sig/GRAPH_LAYERED.md#type-dummy_node) | `{dummyId : int, edge : int, heightPt : real, rank : int, widthPt : real}` |
| type | [`edge_port_config`](../sig/GRAPH_LAYERED.md#type-edge_port_config) | `{dstPort : string option, minLen : int, srcPort : string option, weight : real}` |
| datatype | [`edge_router`](../sig/GRAPH_LAYERED.md#type-edge_router) | `RoutePolyline` &#124; `RouteSpline` &#124; `RouteOrthogonal` |
| type | [`hyperedge_spec`](../sig/GRAPH_LAYERED.md#type-hyperedge_spec) | `{id : int, sources : int list, targets : int list}` |
| datatype | [`layer_item`](../sig/GRAPH_LAYERED.md#type-layer_item) | `RealNode` &#124; `DummyNode` |
| type | [`node_port_config`](../sig/GRAPH_LAYERED.md#type-node_port_config) | `{constraint : GraphPort.port_constraint, ports : {borderOffsetPt : real, id : string, localOffset : {dx : real, dy : real} option, order : int, ratio : real option, side : GraphPort.port_side, size : {height : real, width : real}} list}` |
| type | [`options`](../sig/GRAPH_LAYERED.md#type-options) | `{clusterPaddingPt : real, coordAssigner : coord_assigner, crossingMinimizer : crossing_minimizer, crossingPasses : int, cycleBreaker : cycle_breaker, defaultNodeShape : GraphShape.t, defaultNodeSize : {height : real, width : real}, edgePorts : int -> edge_port_config option, edgeRouter : edge_router, hierarchy : GraphHierarchy.t option, hyperedges : hyperedge_spec list, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, nodePorts : int -> node_port_config option, nodeShape : int -> GraphShape.t, nodeSize : int -> {height : real, width : real}, nodesepPt : real, phaseHooks : phase_hooks, rankAssigner : rank_assigner, rankConstraints : rank_constraint list, rankdir : rankdir, ranksepPt : real, swimlaneOrientation : swimlane_orientation, swimlanes : swimlane_spec list}` |
| type | [`order_result`](../sig/GRAPH_LAYERED.md#type-order_result) | `{crossings : int, dummies : dummy_node vector, layers : layer_item list vector}` |
| type | [`phase_hooks`](../sig/GRAPH_LAYERED.md#type-phase_hooks) | `{onCoordAssign : (topo_graph * cycle_result * rank_result * order_result -> coord_result) option, onCrossingMin : (topo_graph * cycle_result * rank_result -> order_result) option, onCycleBreak : (topo_graph -> cycle_result) option, onEdgeRoute : (topo_graph * cycle_result * order_result * coord_result -> {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector) option, onRankAssign : (topo_graph * cycle_result -> rank_result) option}` |
| datatype | [`rank_assigner`](../sig/GRAPH_LAYERED.md#type-rank_assigner) | `RankNetworkSimplex` &#124; `RankCoffmanGraham` &#124; `RankLongestPath` |
| datatype | [`rank_constraint`](../sig/GRAPH_LAYERED.md#type-rank_constraint) | `RankSame` &#124; `RankMin` &#124; `RankMax` &#124; `RankSource` &#124; `RankSink` |
| type | [`rank_result`](../sig/GRAPH_LAYERED.md#type-rank_result) | `{maxRank : int, ranks : (int * int) list}` |
| datatype | [`rankdir`](../sig/GRAPH_LAYERED.md#type-rankdir) | `RankTB` &#124; `RankBT` &#124; `RankLR` &#124; `RankRL` |
| type | [`result`](../sig/GRAPH_LAYERED.md#type-result) | `{crossingCount : int, dummyCount : int, layerOrder : layer_item list vector, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, nodeRanks : (int * int) list, reversedEdges : int list, swimlaneBounds : (int * {maxX : real, maxY : real, minX : real, minY : real}) list}` |
| datatype | [`swimlane_orientation`](../sig/GRAPH_LAYERED.md#type-swimlane_orientation) | `LaneNone` &#124; `LaneHorizontal` &#124; `LaneVertical` |
| type | [`swimlane_spec`](../sig/GRAPH_LAYERED.md#type-swimlane_spec) | `{id : int, label : string, minSizePt : real, nodes : int list, order : int}` |
| type | [`topo_edge`](../sig/GRAPH_LAYERED.md#type-topo_edge) | `{directed : bool, dst : int, edge : int, minLen : int, src : int, weight : real}` |
| type | [`topo_graph`](../sig/GRAPH_LAYERED.md#type-topo_graph) | `{edges : topo_edge list, nodes : int list}` |
| val | [`assignCoords`](../sig/GRAPH_LAYERED.md#val-assigncoords) | `coord_assigner -> options -> topo_graph * cycle_result * rank_result * order_result -> coord_result` |
| val | [`assignRanks`](../sig/GRAPH_LAYERED.md#val-assignranks) | `rank_assigner -> rank_constraint list -> topo_graph * cycle_result -> rank_result` |
| val | [`breakCycles`](../sig/GRAPH_LAYERED.md#val-breakcycles) | `cycle_breaker -> topo_graph -> cycle_result` |
| val | [`defaultHooks`](../sig/GRAPH_LAYERED.md#val-defaulthooks) | `phase_hooks` |
| val | [`defaultOptions`](../sig/GRAPH_LAYERED.md#val-defaultoptions) | `options` |
| val | [`layout`](../sig/GRAPH_LAYERED.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutWithResult`](../sig/GRAPH_LAYERED.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |
| val | [`minimizeCrossings`](../sig/GRAPH_LAYERED.md#val-minimizecrossings) | `crossing_minimizer -> {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real} -> topo_graph * cycle_result * rank_result -> order_result` |
| val | [`routeEdges`](../sig/GRAPH_LAYERED.md#val-routeedges) | `edge_router -> options -> topo_graph * cycle_result * order_result * coord_result -> {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector` |
| val | [`toTopoGraph`](../sig/GRAPH_LAYERED.md#val-totopograph) | `options -> ('a, 'b) Graph.t -> topo_graph` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_layered.sml; do not edit.</sub>
