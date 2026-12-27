# structure GraphViz

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphViz**

|  |  |
| --- | --- |
| Signature | [`GRAPH_VIZ`](../sig/GRAPH_VIZ.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/graphviz/graphviz.sml](../../../../lib/graphviz/graphviz.sml) |

## Synopsis

```sml
structure GraphViz :> GRAPH_VIZ
```

Tier-1 fluent graph visualization builder over Graph.t, TikZ-inspired
topology combinators, cluster collapse, warm-start/pinned layout hooks,
interactive compile/hitTestGraph/regionQuery, and VizFigure.panel bridge (M19).

## Members

What each means is on [`GRAPH_VIZ`](../sig/GRAPH_VIZ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`compiled_graph`](../sig/GRAPH_VIZ.md#type-compiled_graph) | `{hits : (int * hit_target) vector, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, metrics : {aspectRatio : real, bboxArea : real, bendCount : int, crossings : int, edgeLengthCv : real, edgeLengthVariance : real, edgeNodeOverlaps : int, labelOverlaps : int, meanEdgeLength : real, minAngularResolutionDeg : real, nodeOverlapArea : real, normalizedStress : real, symmetryScore : real, totalEdgeLength : real}, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}, spatialIndex : Geom2dSpatial.rtree, view : graph_view}` |
| type | [`diagram`](../sig/GRAPH_VIZ.md#type-diagram) | *a type of its own* |
| type | [`graph_view`](../sig/GRAPH_VIZ.md#type-graph_view) | `{screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}, screenToWorld : {x : real, y : real} -> {x : real, y : real}, worldBox : {maxX : real, maxY : real, minX : real, minY : real}, worldToScreen : {x : real, y : real} -> {x : real, y : real}}` |
| datatype | [`hit_target`](../sig/GRAPH_VIZ.md#type-hit_target) | `HitNode` &#124; `HitEdge` &#124; `HitPort` &#124; `HitCluster` &#124; `HitNodeLabel` &#124; `HitEdgeLabel` &#124; `HitLegendItem` |
| datatype | [`layout_engine`](../sig/GRAPH_VIZ.md#type-layout_engine) | `LayoutAuto` &#124; `LayoutLayered` &#124; `LayoutOrtho` &#124; `LayoutForce` &#124; `LayoutTree` &#124; `LayoutCircular` &#124; `LayoutHierarchy` &#124; `LayoutRelational` &#124; `LayoutFixed` |
| datatype | [`legend_pos`](../sig/GRAPH_VIZ.md#type-legend_pos) | `LegendAuto` &#124; `LegendNone` &#124; `LegendTopRight` &#124; `LegendTopLeft` &#124; `LegendBottomRight` &#124; `LegendBottomLeft` &#124; `LegendOutsideRight` &#124; `LegendOutsideBottom` |
| datatype | [`tikz_tree`](../sig/GRAPH_VIZ.md#type-tikz_tree) | `Leaf` &#124; `Branch` |
| val | [`chain`](../sig/GRAPH_VIZ.md#val-chain) | `'a -> 'b list -> ('b, 'a) diagram` |
| val | [`cluster`](../sig/GRAPH_VIZ.md#val-cluster) | `string -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`compile`](../sig/GRAPH_VIZ.md#val-compile) | `FontBook.t -> ('a, 'b) diagram -> compiled_graph` |
| val | [`connect`](../sig/GRAPH_VIZ.md#val-connect) | `('a, 'b) diagram * ('a, 'b) diagram -> (int * int * 'b) list -> ('a, 'b) diagram` |
| val | [`cycle`](../sig/GRAPH_VIZ.md#val-cycle) | `'a -> 'b list -> ('b, 'a) diagram` |
| val | [`diagram`](../sig/GRAPH_VIZ.md#val-diagram) | `('a, 'b) Graph.t -> ('a, 'b) diagram` |
| val | [`extractPanels`](../sig/GRAPH_VIZ.md#val-extractpanels) | `{panels : {panelId : int, payload : exn option, screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}} vector, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}} -> compiled_graph list` |
| val | [`fromEdges`](../sig/GRAPH_VIZ.md#val-fromedges) | `Graph.direction -> {edges : (int * int * 'a) list, nodes : 'b list} -> ('b, 'a) diagram` |
| val | [`graphOf`](../sig/GRAPH_VIZ.md#val-graphof) | `('a, 'b) diagram -> ('a, 'b) Graph.t` |
| val | [`grid`](../sig/GRAPH_VIZ.md#val-grid) | `{cols : int, edgeData : 'a, rows : int} -> (int * int -> 'b) -> ('b, 'a) diagram` |
| val | [`hitTestGraph`](../sig/GRAPH_VIZ.md#val-hittestgraph) | `compiled_graph * {x : real, y : real} * real -> hit_target list` |
| val | [`layoutEngineOf`](../sig/GRAPH_VIZ.md#val-layoutengineof) | `('a, 'b) diagram -> layout_engine` |
| val | [`regionQuery`](../sig/GRAPH_VIZ.md#val-regionquery) | `compiled_graph * {maxX : real, maxY : real, minX : real, minY : real} -> hit_target list` |
| val | [`themeOf`](../sig/GRAPH_VIZ.md#val-themeof) | `('a, 'b) diagram -> {arrowSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, clusterCornerRadiusPt : real, clusterDash : real list, clusterFill : Color.t, clusterStroke : Color.t, clusterStrokeWidthPt : real, edgeDash : real list, edgeLabelColor : Color.t, edgeLabelSizePt : real, edgeStroke : Color.t, edgeWidthPt : real, labelColor : Color.t, labelHaloColor : Color.t option, labelSizePt : real, nodeCornerRadiusPt : real, nodeFill : Color.t, nodePaddingPt : real, nodeShadow : bool, nodeShape : GraphShape.t, nodeStroke : Color.t, nodeStrokeWidthPt : real, portFill : Color.t, portSizePt : real, portStroke : Color.t}` |
| val | [`toDraw`](../sig/GRAPH_VIZ.md#val-todraw) | `FontBook.t -> ('a, 'b) diagram -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toImage`](../sig/GRAPH_VIZ.md#val-toimage) | `FontBook.t * {dpi : real, supersample : int} -> ('a, 'b) diagram -> Image.t` |
| val | [`toPanel`](../sig/GRAPH_VIZ.md#val-topanel) | `('a, 'b) diagram -> VizFigure.panel` |
| val | [`tree`](../sig/GRAPH_VIZ.md#val-tree) | `'a -> 'b tikz_tree -> ('b, 'a) diagram` |
| val | [`withArrowHead`](../sig/GRAPH_VIZ.md#val-witharrowhead) | `(int * 'a -> {fill : DrawArrow.fill_mode, prim : DrawArrow.primitive, side : DrawArrow.side} list) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withArrowTail`](../sig/GRAPH_VIZ.md#val-witharrowtail) | `(int * 'a -> {fill : DrawArrow.fill_mode, prim : DrawArrow.primitive, side : DrawArrow.side} list) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withBundling`](../sig/GRAPH_VIZ.md#val-withbundling) | `{beta : real, clusterCenterOverride : (int * {x : real, y : real}) list, samples : int} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withClusterFill`](../sig/GRAPH_VIZ.md#val-withclusterfill) | `(int -> Color.t) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withClusterLabel`](../sig/GRAPH_VIZ.md#val-withclusterlabel) | `(int -> string option) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withClusters`](../sig/GRAPH_VIZ.md#val-withclusters) | `GraphHierarchy.t -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withCollapsedClusters`](../sig/GRAPH_VIZ.md#val-withcollapsedclusters) | `int list -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withColorbar`](../sig/GRAPH_VIZ.md#val-withcolorbar) | `{colorScale : VizScale.color_scale, label : string option, maxVal : real, minVal : real, orientation : VizLegend.orientation} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withConstraints`](../sig/GRAPH_VIZ.md#val-withconstraints) | `{forceConstraints : GraphForce.constraint list, rankConstraints : GraphLayered.rank_constraint list} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withEdgeColor`](../sig/GRAPH_VIZ.md#val-withedgecolor) | `(int * 'a -> Color.t) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withEdgeDash`](../sig/GRAPH_VIZ.md#val-withedgedash) | `(int * 'a -> real list) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withEdgeLabel`](../sig/GRAPH_VIZ.md#val-withedgelabel) | `(int * 'a -> string option) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withEdgeLabelPos`](../sig/GRAPH_VIZ.md#val-withedgelabelpos) | `(int * 'a -> GraphLabel.edge_label_pos) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withEdgeWidth`](../sig/GRAPH_VIZ.md#val-withedgewidth) | `(int * 'a -> real) -> ('b, 'a) diagram -> ('b, 'a) diagram` |
| val | [`withLabels`](../sig/GRAPH_VIZ.md#val-withlabels) | `{book : FontBook.t, clusterFontSizePt : real, clusterLabel : int -> string option, edgeFontSizePt : real, edgeLabel : int -> {pos : GraphLabel.edge_label_pos, text : string} option, edgeOffsetPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, maxIterations : int, maxWidthPt : real option, nodeFontSizePt : real, nodeLabel : int -> {mode : GraphLabel.node_label_mode, text : string} option, paddingPt : real, portFontSizePt : real, portLabel : int * string -> string option, portOffsetPt : real, seed : Word64.word, solver : GraphLabel.solver, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withLayout`](../sig/GRAPH_VIZ.md#val-withlayout) | `layout_engine -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withLegend`](../sig/GRAPH_VIZ.md#val-withlegend) | `{color : Color.t, dash : real list, isPatch : bool, label : string, marker : VizLegend.marker_shape, tagId : int} list -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withLegendPosition`](../sig/GRAPH_VIZ.md#val-withlegendposition) | `VizText.legend_pos -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withLimits`](../sig/GRAPH_VIZ.md#val-withlimits) | `{maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeFill`](../sig/GRAPH_VIZ.md#val-withnodefill) | `(int * 'a -> Color.t) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeLabel`](../sig/GRAPH_VIZ.md#val-withnodelabel) | `(int * 'a -> string option) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeLabelMode`](../sig/GRAPH_VIZ.md#val-withnodelabelmode) | `(int * 'a -> GraphLabel.node_label_mode) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeShape`](../sig/GRAPH_VIZ.md#val-withnodeshape) | `(int * 'a -> GraphShape.t) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeSize`](../sig/GRAPH_VIZ.md#val-withnodesize) | `(int * 'a -> {height : real, width : real}) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withNodeStroke`](../sig/GRAPH_VIZ.md#val-withnodestroke) | `(int * 'a -> Color.t) -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withOverlap`](../sig/GRAPH_VIZ.md#val-withoverlap) | `{algorithm : GraphOverlap.algorithm, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, maxIterations : int, paddingPt : real, preserveOrder : bool, stepScale : real} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withPinned`](../sig/GRAPH_VIZ.md#val-withpinned) | `(int * {x : real, y : real}) list -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withPorts`](../sig/GRAPH_VIZ.md#val-withports) | `{edgePorts : int -> {dstPort : string option, minLen : int, srcPort : string option, weight : real} option, nodePorts : int -> {constraint : GraphPort.port_constraint, ports : {borderOffsetPt : real, id : string, localOffset : {dx : real, dy : real} option, order : int, ratio : real option, side : GraphPort.port_side, size : {height : real, width : real}} list} option} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withRouting`](../sig/GRAPH_VIZ.md#val-withrouting) | `{bendPenaltyPt : real, clipEndpoints : bool, crossingPenaltyPt : real, curved : {bendLeftDeg : real option, bendRightDeg : real option, inAngleDeg : real option, looseness : real, outAngleDeg : real option}, edgeCurve : int -> {bendLeftDeg : real option, bendRightDeg : real option, inAngleDeg : real option, looseness : real, outAngleDeg : real option} option, edgePorts : int -> (string option * string option) option, edgeSelfLoop : int -> {angleDeg : real option, compass : GraphPort.compass option, radiusPt : real, spreadDeg : real} option, fanSpacingPt : real, limits : {maxCrossings : int, maxDummyNodes : int, maxEdges : int, maxIterations : int, maxNodes : int, maxQuadtreeDepth : int, minSoftening : real}, mode : GraphRoute.mode, obstaclePaddingPt : real, portStubPt : real, selfLoop : {angleDeg : real option, compass : GraphPort.compass option, radiusPt : real, spreadDeg : real}, splineTension : real} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withSizeLegend`](../sig/GRAPH_VIZ.md#val-withsizelegend) | `{domain : real * real, fillColor : Color.t, radiusRangePt : real * real, sizeScale : VizScale.size_scale, strokeColor : Color.t, title : string option, values : real list} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withSizePt`](../sig/GRAPH_VIZ.md#val-withsizept) | `real * real -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withSubtitle`](../sig/GRAPH_VIZ.md#val-withsubtitle) | `string -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withSwimlanes`](../sig/GRAPH_VIZ.md#val-withswimlanes) | `GraphLayered.swimlane_orientation * {id : int, label : string, minSizePt : real, nodes : int list, order : int} list -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withTheme`](../sig/GRAPH_VIZ.md#val-withtheme) | `{arrowSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, clusterCornerRadiusPt : real, clusterDash : real list, clusterFill : Color.t, clusterStroke : Color.t, clusterStrokeWidthPt : real, edgeDash : real list, edgeLabelColor : Color.t, edgeLabelSizePt : real, edgeStroke : Color.t, edgeWidthPt : real, labelColor : Color.t, labelHaloColor : Color.t option, labelSizePt : real, nodeCornerRadiusPt : real, nodeFill : Color.t, nodePaddingPt : real, nodeShadow : bool, nodeShape : GraphShape.t, nodeStroke : Color.t, nodeStrokeWidthPt : real, portFill : Color.t, portSizePt : real, portStroke : Color.t} -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withTitle`](../sig/GRAPH_VIZ.md#val-withtitle) | `string -> ('a, 'b) diagram -> ('a, 'b) diagram` |
| val | [`withWarmStart`](../sig/GRAPH_VIZ.md#val-withwarmstart) | `{bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real} -> ('a, 'b) diagram -> ('a, 'b) diagram` |

---

<sub>Generated by runedoc from lib/graphviz/graphviz.sml; do not edit.</sub>
