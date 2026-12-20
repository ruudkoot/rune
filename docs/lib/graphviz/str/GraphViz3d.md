# structure GraphViz3d

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphViz3d**

|  |  |
| --- | --- |
| Signature | [`GRAPH_VIZ_3D`](../sig/GRAPH_VIZ_3D.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/graphviz/graphviz\_3d.sml](../../../../lib/graphviz/graphviz_3d.sml) |

## Synopsis

```sml
structure GraphViz3d :> GRAPH_VIZ_3D
```

3D graph visualization supporting 3D Fruchterman-Reingold, 3D Stress
Majorization, 3D Multilevel, and Spherical layouts lowered to Draw3d.scene3d
with BspExactVector / DepthSortPainter / rasterizeZBuffer, Billboard3d
labels, Tagged3d picking, and VizFigure.panel bridging (M19).

## Members

What each means is on [`GRAPH_VIZ_3D`](../sig/GRAPH_VIZ_3D.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`algorithm`](../sig/GRAPH_VIZ_3D.md#type-algorithm) | `ForceFr3d` &#124; `StressMajorization3d` &#124; `Multilevel3d` &#124; `Spherical3d` |
| type | [`camera_config`](../sig/GRAPH_VIZ_3D.md#type-camera_config) | `{azimuthDeg : real, distance : real, elevationDeg : real, fovYDeg : real}` |
| type | [`compiled3d`](../sig/GRAPH_VIZ_3D.md#type-compiled3d) | `{hits : (int * hit_target3d) vector, layout : {bounds : Geom3d.bbox3, edges : {edge : int, points : {x : real, y : real, z : real} list} vector, labels : {owner : GraphGeom.label_owner, pos : {x : real, y : real, z : real}, text : string} vector, nodes : {node : int, pos : {x : real, y : real, z : real}, radius : real, shape : GraphShape.t} vector}, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}, scene3d : {ambient : real, background : Color.t option, camera : {eye : {x : real, y : real, z : real}, projection : Geom3d.projection, target : {x : real, y : real, z : real}, up : {dx : real, dy : real, dz : real}}, heightPt : real, lightDir : {dx : real, dy : real, dz : real}, root : Draw3d.node3d, widthPt : real}, viewBoxPt : {maxX : real, maxY : real, minX : real, minY : real}}` |
| type | [`diagram3d`](../sig/GRAPH_VIZ_3D.md#type-diagram3d) | *a type of its own* |
| datatype | [`hit_target3d`](../sig/GRAPH_VIZ_3D.md#type-hit_target3d) | `HitNode3d` &#124; `HitEdge3d` |
| val | [`compile`](../sig/GRAPH_VIZ_3D.md#val-compile) | `FontBook.t -> ('a, 'b) diagram3d -> compiled3d` |
| val | [`defaultCamera`](../sig/GRAPH_VIZ_3D.md#val-defaultcamera) | `camera_config` |
| val | [`diagram3d`](../sig/GRAPH_VIZ_3D.md#val-diagram3d) | `('a, 'b) Graph.t -> ('a, 'b) diagram3d` |
| val | [`extractPanels3d`](../sig/GRAPH_VIZ_3D.md#val-extractpanels3d) | `{panels : {panelId : int, payload : exn option, screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}} vector, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}} -> compiled3d list` |
| val | [`hitTest3d`](../sig/GRAPH_VIZ_3D.md#val-hittest3d) | `compiled3d * {x : real, y : real} * real -> hit_target3d list` |
| val | [`layout3d`](../sig/GRAPH_VIZ_3D.md#val-layout3d) | `('a, 'b) diagram3d -> {bounds : Geom3d.bbox3, edges : {edge : int, points : {x : real, y : real, z : real} list} vector, labels : {owner : GraphGeom.label_owner, pos : {x : real, y : real, z : real}, text : string} vector, nodes : {node : int, pos : {x : real, y : real, z : real}, radius : real, shape : GraphShape.t} vector}` |
| val | [`toDraw`](../sig/GRAPH_VIZ_3D.md#val-todraw) | `FontBook.t -> ('a, 'b) diagram3d -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toImage`](../sig/GRAPH_VIZ_3D.md#val-toimage) | `FontBook.t * {dpi : real, supersample : int} -> ('a, 'b) diagram3d -> Image.t` |
| val | [`toPanel3d`](../sig/GRAPH_VIZ_3D.md#val-topanel3d) | `('a, 'b) diagram3d -> VizFigure.panel` |
| val | [`toScene3d`](../sig/GRAPH_VIZ_3D.md#val-toscene3d) | `FontBook.t -> ('a, 'b) diagram3d -> {ambient : real, background : Color.t option, camera : {eye : {x : real, y : real, z : real}, projection : Geom3d.projection, target : {x : real, y : real, z : real}, up : {dx : real, dy : real, dz : real}}, heightPt : real, lightDir : {dx : real, dy : real, dz : real}, root : Draw3d.node3d, widthPt : real}` |
| val | [`withAlgorithm`](../sig/GRAPH_VIZ_3D.md#val-withalgorithm) | `algorithm -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withCamera`](../sig/GRAPH_VIZ_3D.md#val-withcamera) | `camera_config -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withEdgeColor`](../sig/GRAPH_VIZ_3D.md#val-withedgecolor) | `(int * 'a -> Color.t) -> ('b, 'a) diagram3d -> ('b, 'a) diagram3d` |
| val | [`withEdgeWidth`](../sig/GRAPH_VIZ_3D.md#val-withedgewidth) | `(int * 'a -> real) -> ('b, 'a) diagram3d -> ('b, 'a) diagram3d` |
| val | [`withHsr`](../sig/GRAPH_VIZ_3D.md#val-withhsr) | `Draw3d.hsr_mode -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withIterations`](../sig/GRAPH_VIZ_3D.md#val-withiterations) | `int -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withLimits`](../sig/GRAPH_VIZ_3D.md#val-withlimits) | `{maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real} -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withNodeColor`](../sig/GRAPH_VIZ_3D.md#val-withnodecolor) | `(int * 'a -> Color.t) -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withNodeLabel`](../sig/GRAPH_VIZ_3D.md#val-withnodelabel) | `(int * 'a -> string option) -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withNodeRadius`](../sig/GRAPH_VIZ_3D.md#val-withnoderadius) | `(int * 'a -> real) -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withSeed`](../sig/GRAPH_VIZ_3D.md#val-withseed) | `Word64.word -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withSizePt`](../sig/GRAPH_VIZ_3D.md#val-withsizept) | `real * real -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withTheme`](../sig/GRAPH_VIZ_3D.md#val-withtheme) | `{arrowSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, clusterCornerRadiusPt : real, clusterDash : real list, clusterFill : Color.t, clusterStroke : Color.t, clusterStrokeWidthPt : real, edgeDash : real list, edgeLabelColor : Color.t, edgeLabelSizePt : real, edgeStroke : Color.t, edgeWidthPt : real, labelColor : Color.t, labelHaloColor : Color.t option, labelSizePt : real, nodeCornerRadiusPt : real, nodeFill : Color.t, nodePaddingPt : real, nodeShadow : bool, nodeShape : GraphShape.t, nodeStroke : Color.t, nodeStrokeWidthPt : real, portFill : Color.t, portSizePt : real, portStroke : Color.t} -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |
| val | [`withTitle`](../sig/GRAPH_VIZ_3D.md#val-withtitle) | `string -> ('a, 'b) diagram3d -> ('a, 'b) diagram3d` |

---

<sub>Generated by runedoc from lib/graphviz/graphviz\_3d.sml; do not edit.</sub>
