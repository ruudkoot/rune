# structure GraphLabel

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphLabel**

|  |  |
| --- | --- |
| Signature | [`GRAPH_LABEL`](../sig/GRAPH_LABEL.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_label.sml](../../../../lib/graphviz/graph_label.sml) |

## Synopsis

```sml
structure GraphLabel :> GRAPH_LABEL
```

Conflict-free label placement for internal/external node labels (including
LaTeX math and DrawTable records), port labels, edge midpoint/head/tail/curved
labels, and greedy/LabelAdjust/annealing overlap elimination.

## Members

What each means is on [`GRAPH_LABEL`](../sig/GRAPH_LABEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edge_label_pos`](../sig/GRAPH_LABEL.md#type-edge_label_pos) | `EdgeLabelMidpoint` &#124; `EdgeLabelHead` &#124; `EdgeLabelTail` &#124; `EdgeLabelExternal` &#124; `EdgeLabelCurved` |
| type | [`edge_label_spec`](../sig/GRAPH_LABEL.md#type-edge_label_spec) | `{pos : edge_label_pos, text : string}` |
| datatype | [`node_label_mode`](../sig/GRAPH_LABEL.md#type-node_label_mode) | `NodeLabelInternal` &#124; `NodeLabelExternal` |
| type | [`node_label_spec`](../sig/GRAPH_LABEL.md#type-node_label_spec) | `{mode : node_label_mode, text : string}` |
| type | [`options`](../sig/GRAPH_LABEL.md#type-options) | `{book : FontBook.t, clusterFontSizePt : real, clusterLabel : int -> string option, edgeFontSizePt : real, edgeLabel : int -> edge_label_spec option, edgeOffsetPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, maxIterations : int, maxWidthPt : real option, nodeFontSizePt : real, nodeLabel : int -> node_label_spec option, paddingPt : real, portFontSizePt : real, portLabel : int * string -> string option, portOffsetPt : real, seed : Word64.word, solver : solver, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}` |
| type | [`result`](../sig/GRAPH_LABEL.md#type-result) | `{layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, movedCount : int, overlapCount : int, placedCount : int}` |
| datatype | [`solver`](../sig/GRAPH_LABEL.md#type-solver) | `LabelGreedyProfit` &#124; `LabelAdjust` &#124; `LabelAnnealing` |
| val | [`defaultOptions`](../sig/GRAPH_LABEL.md#val-defaultoptions) | `FontBook.t -> options` |
| val | [`measureText`](../sig/GRAPH_LABEL.md#val-measuretext) | `{book : FontBook.t, fontSizePt : real, maxWidthPt : real option, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}} -> string -> {height : real, width : real}` |
| val | [`placeLabels`](../sig/GRAPH_LABEL.md#val-placelabels) | `options -> ('a, 'b) Graph.t * {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`placeLabelsWithResult`](../sig/GRAPH_LABEL.md#val-placelabelswithresult) | `options -> ('a, 'b) Graph.t * {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> result` |
| val | [`renderLabel`](../sig/GRAPH_LABEL.md#val-renderlabel) | `{book : FontBook.t, fontSizePt : real, haloColor : Color.t option, haloWidthPt : real, label : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string}, paint : Draw.paint, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}} -> Draw.node` |
| val | [`resolveOverlaps`](../sig/GRAPH_LABEL.md#val-resolveoverlaps) | `options -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`withSolver`](../sig/GRAPH_LABEL.md#val-withsolver) | `solver -> options -> options` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_label.sml; do not edit.</sub>
