# structure GraphRelational

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphRelational**

|  |  |
| --- | --- |
| Signature | [`GRAPH_RELATIONAL`](../sig/GRAPH_RELATIONAL.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_relational.sml](../../../../lib/graphviz/graph_relational.sml) |

## Synopsis

```sml
structure GraphRelational :> GRAPH_RELATIONAL
```

Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted
chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency
matrices, and focus/ego/centrality concentric rings.

## Members

What each means is on [`GRAPH_RELATIONAL`](../sig/GRAPH_RELATIONAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`arc_side`](../sig/GRAPH_RELATIONAL.md#type-arc_side) | `ArcAbove` &#124; `ArcBelow` &#124; `ArcAlternate` &#124; `ArcByDirection` |
| type | [`chord_ribbon`](../sig/GRAPH_RELATIONAL.md#type-chord_ribbon) | `{contours : Geom2d.segment list list, dst : int, edge : int, src : int, weight : real}` |
| type | [`chord_sector`](../sig/GRAPH_RELATIONAL.md#type-chord_sector) | `{center : {x : real, y : real}, endAngleRad : real, innerRadius : real, node : int, outerRadius : real, startAngleRad : real, totalWeight : real}` |
| datatype | [`focus_mode`](../sig/GRAPH_RELATIONAL.md#type-focus_mode) | `FocusEgo` &#124; `FocusPageRank` &#124; `FocusDegree` &#124; `FocusBetweenness` |
| datatype | [`hive_partition`](../sig/GRAPH_RELATIONAL.md#type-hive_partition) | `HiveByDegreeRole` &#124; `HiveByCommunity` &#124; `HiveCustom` |
| datatype | [`linear_axis`](../sig/GRAPH_RELATIONAL.md#type-linear_axis) | `LinearHorizontal` &#124; `LinearVertical` |
| type | [`matrix_cell`](../sig/GRAPH_RELATIONAL.md#type-matrix_cell) | `{box : {maxX : real, maxY : real, minX : real, minY : real}, colNode : int, edge : int, rowNode : int, weight : real}` |
| datatype | [`node_order`](../sig/GRAPH_RELATIONAL.md#type-node_order) | `OrderInput` &#124; `OrderDegree` &#124; `OrderCommunity` &#124; `OrderRcm` &#124; `OrderSpectral` &#124; `OrderCustom` |
| type | [`options`](../sig/GRAPH_RELATIONAL.md#type-options) | `{arcHeightRatio : real, arcSide : arc_side, axisAnglesDeg : real list, cellSizePt : real, chordGapDeg : real, chordRadiusPt : real, chordThicknessPt : real, defaultNodeSize : {height : real, width : real}, edgeWeight : int -> real, focusMode : focus_mode, focusRings : int, hivePartition : hive_partition, innerRadiusPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, linearAxis : linear_axis, mode : relational_mode, nodeMetric : (int -> real) option, nodeOrder : node_order, nodeSepPt : real, nodeSize : int -> {height : real, width : real}, outerRadiusPt : real, proportionalSectors : bool, ringSepPt : real}` |
| datatype | [`relational_mode`](../sig/GRAPH_RELATIONAL.md#type-relational_mode) | `ArcLinear` &#124; `ChordDiagram` &#124; `HivePlot` &#124; `AdjMatrix` &#124; `FocusConcentric` |
| type | [`result`](../sig/GRAPH_RELATIONAL.md#type-result) | `{chordRibbons : chord_ribbon list, chordSectors : chord_sector list, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, matrixCells : matrix_cell list, order : int list, ringAssignments : (int * int) list}` |
| val | [`defaultArcOptions`](../sig/GRAPH_RELATIONAL.md#val-defaultarcoptions) | `options` |
| val | [`defaultChordOptions`](../sig/GRAPH_RELATIONAL.md#val-defaultchordoptions) | `options` |
| val | [`defaultFocusOptions`](../sig/GRAPH_RELATIONAL.md#val-defaultfocusoptions) | `options` |
| val | [`defaultHiveOptions`](../sig/GRAPH_RELATIONAL.md#val-defaulthiveoptions) | `options` |
| val | [`defaultMatrixOptions`](../sig/GRAPH_RELATIONAL.md#val-defaultmatrixoptions) | `options` |
| val | [`layout`](../sig/GRAPH_RELATIONAL.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutWithResult`](../sig/GRAPH_RELATIONAL.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |
| val | [`seriate`](../sig/GRAPH_RELATIONAL.md#val-seriate) | `node_order -> ('a, 'b) Graph.t -> int list` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_relational.sml; do not edit.</sub>
