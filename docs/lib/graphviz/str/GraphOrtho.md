# structure GraphOrtho

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphOrtho**

|  |  |
| --- | --- |
| Signature | [`GRAPH_ORTHO`](../sig/GRAPH_ORTHO.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_ortho.sml](../../../../lib/graphviz/graph_ortho.sml) |

## Synopsis

```sml
structure GraphOrtho :> GRAPH_ORTHO
```

Orthogonal, planar straight-line, upward planar, visibility, series-parallel,
and octilinear metro-map graph layout engines.

## Members

What each means is on [`GRAPH_ORTHO`](../sig/GRAPH_ORTHO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`algorithm`](../sig/GRAPH_ORTHO.md#type-algorithm) | `OrthoTamassia` &#124; `OrthoKandinsky` &#124; `StraightSchnyder` &#124; `StraightFpp` &#124; `StraightTutte` &#124; `UpwardPlanar` &#124; `VisibilityRep` &#124; `SeriesParallel` &#124; `OctilinearMetro` |
| datatype | [`compactor`](../sig/GRAPH_ORTHO.md#type-compactor) | `CompactFlow` &#124; `CompactVpsc` |
| type | [`options`](../sig/GRAPH_ORTHO.md#type-options) | `{algorithm : algorithm, compactor : compactor, defaultNodeShape : GraphShape.t, defaultNodeSize : {height : real, width : real}, gridStepPt : real, initialPos : (int -> {x : real, y : real}) option, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, nodeShape : int -> GraphShape.t, nodeSize : int -> {height : real, width : real}, nodesepPt : real, ranksepPt : real}` |
| type | [`result`](../sig/GRAPH_ORTHO.md#type-result) | `{bendCount : int, componentCount : int, crossingCount : int, crossingDummyNodes : int list, crossingPoints : {x : real, y : real} list, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, usedPlanar : bool}` |
| val | [`defaultOptions`](../sig/GRAPH_ORTHO.md#val-defaultoptions) | `options` |
| val | [`isStrictlyOctilinear`](../sig/GRAPH_ORTHO.md#val-isstrictlyoctilinear) | `{bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> bool` |
| val | [`isStrictlyOrthogonal`](../sig/GRAPH_ORTHO.md#val-isstrictlyorthogonal) | `{bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> bool` |
| val | [`layout`](../sig/GRAPH_ORTHO.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutWithResult`](../sig/GRAPH_ORTHO.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |
| val | [`withAlgorithm`](../sig/GRAPH_ORTHO.md#val-withalgorithm) | `algorithm -> options -> options` |
| val | [`withCompactor`](../sig/GRAPH_ORTHO.md#val-withcompactor) | `compactor -> options -> options` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_ortho.sml; do not edit.</sub>
