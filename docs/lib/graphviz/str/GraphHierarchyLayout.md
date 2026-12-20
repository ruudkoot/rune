# structure GraphHierarchyLayout

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphHierarchyLayout**

|  |  |
| --- | --- |
| Signature | [`GRAPH_HIERARCHY_LAYOUT`](../sig/GRAPH_HIERARCHY_LAYOUT.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/graphviz/graph\_hierarchy\_layout.sml](../../../../lib/graphviz/graph_hierarchy_layout.sml) |

## Synopsis

```sml
structure GraphHierarchyLayout :> GRAPH_HIERARCHY_LAYOUT
```

Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice
treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle
packing, osage clustered arrays, and elk.disco component rectangle packing.

## Members

What each means is on [`GRAPH_HIERARCHY_LAYOUT`](../sig/GRAPH_HIERARCHY_LAYOUT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`circle_geom`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-circle_geom) | `{center : {x : real, y : real}, cluster : int option, depth : int, node : int option, radius : real}` |
| datatype | [`hierarchy_mode`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-hierarchy_mode) | `TreemapSquarified` &#124; `TreemapStrip` &#124; `TreemapSliceAndDice` &#124; `PartitionSunburst` &#124; `PartitionIcicle` &#124; `CirclePack` &#124; `OsageCluster` &#124; `DiscoPacking` |
| datatype | [`icicle_orientation`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-icicle_orientation) | `TopDown` &#124; `BottomUp` &#124; `LeftRight` &#124; `RightLeft` |
| type | [`options`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-options) | `{bounds : {maxX : real, maxY : real, minX : real, minY : real}, clusterWeight : (int -> real) option, defaultNodeSize : {height : real, width : real}, gapPt : real, innerRadiusPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, mode : hierarchy_mode, nodeSize : int -> {height : real, width : real}, nodeWeight : int -> real, orientation : icicle_orientation, packStrategy : pack_strategy, paddingPt : real, ringWidthPt : real, startAngleDeg : real, sweepDeg : real, targetAspect : real}` |
| datatype | [`pack_strategy`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-pack_strategy) | `PackSkyline` &#124; `PackGuillotine` &#124; `PackAspectOptimal` |
| type | [`result`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-result) | `{circles : circle_geom list, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, maxDepth : int, sectors : sector_geom list}` |
| type | [`sector_geom`](../sig/GRAPH_HIERARCHY_LAYOUT.md#type-sector_geom) | `{center : {x : real, y : real}, cluster : int option, depth : int, endAngleRad : real, innerRadius : real, node : int option, outerRadius : real, startAngleRad : real}` |
| val | [`defaultCirclePackOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaultcirclepackoptions) | `options` |
| val | [`defaultDiscoOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaultdiscooptions) | `options` |
| val | [`defaultIcicleOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaulticicleoptions) | `options` |
| val | [`defaultOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaultoptions) | `options` |
| val | [`defaultOsageOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaultosageoptions) | `options` |
| val | [`defaultSunburstOptions`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-defaultsunburstoptions) | `options` |
| val | [`layout`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-layout) | `options -> ('a, 'b) Graph.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutHierarchy`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-layouthierarchy) | `options -> GraphHierarchy.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutHierarchyWithResult`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-layouthierarchywithresult) | `options -> GraphHierarchy.t -> result` |
| val | [`layoutWithHierarchy`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-layoutwithhierarchy) | `options -> ('a, 'b) Graph.t * GraphHierarchy.t -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`layoutWithResult`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-layoutwithresult) | `options -> ('a, 'b) Graph.t -> result` |
| val | [`packLayouts`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-packlayouts) | `pack_strategy -> {gapPt : real, targetAspect : real} -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} list -> {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}` |
| val | [`packRects`](../sig/GRAPH_HIERARCHY_LAYOUT.md#val-packrects) | `pack_strategy -> {gapPt : real, targetAspect : real} -> (int * {height : real, width : real}) list -> (int * {maxX : real, maxY : real, minX : real, minY : real}) list * {height : real, width : real}` |

---

<sub>Generated by runedoc from lib/graphviz/graph\_hierarchy\_layout.sml; do not edit.</sub>
