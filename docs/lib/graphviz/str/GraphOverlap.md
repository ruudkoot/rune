# structure GraphOverlap

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphOverlap**

|  |  |
| --- | --- |
| Signature | [`GRAPH_OVERLAP`](../sig/GRAPH_OVERLAP.md) |
| Status | required |
| Members | 7 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_overlap.sml](../../../../lib/graphviz/graph_overlap.sml) |

## Synopsis

```sml
structure GraphOverlap :> GRAPH_OVERLAP
```

Node overlap removal and topology-preserving compaction: VPSC, FTA,
Graphviz PRISM over Delaunay and [`SparseKrylov.cg`](../../sparse/sig/SPARSE_KRYLOV.md#val-cg), Gephi Noverlap, and Spore compaction.

## Members

What each means is on [`GRAPH_OVERLAP`](../sig/GRAPH_OVERLAP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`algorithm`](../sig/GRAPH_OVERLAP.md#type-algorithm) | `OverlapVpsc` &#124; `OverlapFta` &#124; `OverlapPrism` &#124; `OverlapNoverlap` &#124; `CompactionSpore` |
| type | [`options`](../sig/GRAPH_OVERLAP.md#type-options) | `{algorithm : algorithm, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, maxIterations : int, paddingPt : real, preserveOrder : bool, stepScale : real}` |
| type | [`result`](../sig/GRAPH_OVERLAP.md#type-result) | `{areaRatio : real, finalOverlapArea : real, initialOverlapArea : real, iterations : int, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}}` |
| val | [`defaultOptions`](../sig/GRAPH_OVERLAP.md#val-defaultoptions) | `options` |
| val | [`removeOverlaps`](../sig/GRAPH_OVERLAP.md#val-removeoverlaps) | `options -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`removeOverlapsWithResult`](../sig/GRAPH_OVERLAP.md#val-removeoverlapswithresult) | `options -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> result` |
| val | [`withAlgorithm`](../sig/GRAPH_OVERLAP.md#val-withalgorithm) | `algorithm -> options -> options` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_overlap.sml; do not edit.</sub>
