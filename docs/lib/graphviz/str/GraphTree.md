# structure GraphTree

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphTree**

|  |  |
| --- | --- |
| Signature | [`GRAPH_TREE`](../sig/GRAPH_TREE.md) |
| Status | required |
| Members | 15 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_tree.sml](../../../../lib/graphviz/graph_tree.sml) |

## Synopsis

```sml
structure GraphTree :> GRAPH_TREE
```

Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon,
and cactus layouts handling forests and cyclic graphs via spanning-tree
extraction without call-stack recursion.

## Members

What each means is on [`GRAPH_TREE`](../sig/GRAPH_TREE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edge_routing`](../sig/GRAPH_TREE.md#type-edge_routing) | `RouteStraight` &#124; `RouteOrthogonalElbow` &#124; `RouteCurved` &#124; `RouteRadialArc` |
| datatype | [`non_tree_policy`](../sig/GRAPH_TREE.md#type-non_tree_policy) | `SpanningBfs` &#124; `SpanningDfs` &#124; `StrictTree` |
| type | [`options`](../sig/GRAPH_TREE.md#type-options) | `{alignLeaves : bool, compact : bool, componentGapPt : real, defaultNodeShape : GraphShape.t, defaultNodeSize : {height : real, width : real}, edgeLength : int -> real, edgeRouting : edge_routing, levelSepPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, mode : tree_mode, nodeHeight : int -> real option, nodeShape : int -> GraphShape.t, nodeSize : int -> {height : real, width : real}, nonTreePolicy : non_tree_policy, orientation : orientation, ringSepPt : real, root : int option, siblingSepPt : real, startAngleDeg : real, subtreeSepPt : real, sweepDeg : real}` |
| datatype | [`orientation`](../sig/GRAPH_TREE.md#type-orientation) | `TopDown` &#124; `BottomUp` &#124; `LeftRight` &#124; `RightLeft` |
| type | [`result`](../sig/GRAPH_TREE.md#type-result) | `{componentCount : int, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, maxDepth : int, nonTreeEdges : int list, roots : int list, treeEdges : int list}` |
| datatype | [`tree_mode`](../sig/GRAPH_TREE.md#type-tree_mode) | `TidyReingoldTilford` &#124; `Dendrogram` &#124; `RadialTwopi` &#124; `RadialTidy` &#124; `PhylogramRectangular` &#124; `PhylogramCircular` &#124; `Balloon` &#124; `CactusGroup` |
| val | [`defaultBalloonOptions`](../sig/GRAPH_TREE.md#val-defaultballoonoptions) | `options` |
| val | [`defaultCactusOptions`](../sig/GRAPH_TREE.md#val-defaultcactusoptions) | `options` |
| val | [`defaultDendrogramOptions`](../sig/GRAPH_TREE.md#val-defaultdendrogramoptions) | `options` |
| val | [`defaultOptions`](../sig/GRAPH_TREE.md#val-defaultoptions) | `options` |
| val | [`defaultRadialOptions`](../sig/GRAPH_TREE.md#val-defaultradialoptions) | `options` |
| val | [`layout`](../sig/GRAPH_TREE.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutHierarchy`](../sig/GRAPH_TREE.md#val-layouthierarchy) | `options -> GraphHierarchy.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutHierarchyWithResult`](../sig/GRAPH_TREE.md#val-layouthierarchywithresult) | `options -> GraphHierarchy.t -> result` |
| val | [`layoutWithResult`](../sig/GRAPH_TREE.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_tree.sml; do not edit.</sub>
