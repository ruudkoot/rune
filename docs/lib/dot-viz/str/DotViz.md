# structure DotViz

[DOT Visualization](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **DotViz**

|  |  |
| --- | --- |
| Signature | [`DOT_VIZ`](../sig/DOT_VIZ.md) |
| Status | required |
| Members | 9 |
| Tests | not listed |
| Source | [lib/dot/viz/dot\_viz.sml](../../../../lib/dot/viz/dot_viz.sml) |

## Synopsis

```sml
structure DotViz :> DOT_VIZ
```

Visual bridge between Graphviz DOT, HTML-like labels, and xdot streams
and pure-native GraphViz diagrams, DrawTable layouts, and Draw.scene.

## Members

What each means is on [`DOT_VIZ`](../sig/DOT_VIZ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`fromDot`](../sig/DOT_VIZ.md#val-fromdot) | `{id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool} -> ({color : Color.t option, colorscheme : string option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, group : string option, height : real option, label : DotAttr.label_text option, margin : (real * real) option, penwidth : real option, pos : {x : real, y : real} option, raw : {name : DotAst.id, value : DotAst.id} list, rects : {llx : real, lly : real, urx : real, ury : real} list, shape : DotAttr.shape_kind option, style : DotAttr.style_item list, width : real option}, {arrowhead : string option, arrowsize : real option, arrowtail : string option, color : Color.t option, colorscheme : string option, constraint : bool option, dir : DotAttr.dir_type option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, headlabel : DotAttr.label_text option, headport : string option, label : DotAttr.label_text option, lhead : string option, lp : {x : real, y : real} option, ltail : string option, minlen : int option, penwidth : real option, pos : {endPt : {x : real, y : real} option, points : {x : real, y : real} list, startPt : {x : real, y : real} option} option, raw : {name : DotAst.id, value : DotAst.id} list, samehead : string option, sametail : string option, style : DotAttr.style_item list, taillabel : DotAttr.label_text option, tailport : string option, weight : real option, xlabel : DotAttr.label_text option}) GraphViz.diagram` |
| val | [`fromDotWithBook`](../sig/DOT_VIZ.md#val-fromdotwithbook) | `FontBook.t -> {id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool} -> ({color : Color.t option, colorscheme : string option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, group : string option, height : real option, label : DotAttr.label_text option, margin : (real * real) option, penwidth : real option, pos : {x : real, y : real} option, raw : {name : DotAst.id, value : DotAst.id} list, rects : {llx : real, lly : real, urx : real, ury : real} list, shape : DotAttr.shape_kind option, style : DotAttr.style_item list, width : real option}, {arrowhead : string option, arrowsize : real option, arrowtail : string option, color : Color.t option, colorscheme : string option, constraint : bool option, dir : DotAttr.dir_type option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, headlabel : DotAttr.label_text option, headport : string option, label : DotAttr.label_text option, lhead : string option, lp : {x : real, y : real} option, ltail : string option, minlen : int option, penwidth : real option, pos : {endPt : {x : real, y : real} option, points : {x : real, y : real} list, startPt : {x : real, y : real} option} option, raw : {name : DotAst.id, value : DotAst.id} list, samehead : string option, sametail : string option, style : DotAttr.style_item list, taillabel : DotAttr.label_text option, tailport : string option, weight : real option, xlabel : DotAttr.label_text option}) GraphViz.diagram` |
| val | [`htmlToDrawTable`](../sig/DOT_VIZ.md#val-htmltodrawtable) | `{colorscheme : string option, defaultColor : Color.t, defaultFill : Color.t option, defaultFontSizePt : real, table : DotHtml.table} -> {borderColor : Color.t, borderWidthPt : real, cellSpacingPt : real, cells : {borderColor : Color.t option, borderWidthPt : real option, col : int, colspan : int, cornerRadiusPt : real, fill : Color.t option, fontSizePt : real option, hAlign : DrawTable.h_align, minHeightPt : real, minWidthPt : real, paddingPt : real option, port : string option, row : int, rowspan : int, sides : {bottom : bool, left : bool, right : bool, top : bool} option, text : string, textColor : Color.t option, vAlign : DrawTable.v_align} list, cornerRadiusPt : real, defaultTextColor : Color.t, fill : Color.t option, maxCellWidthPt : real option, paddingPt : real, sides : {bottom : bool, left : bool, right : bool, top : bool}}` |
| val | [`renderDot`](../sig/DOT_VIZ.md#val-renderdot) | `FontBook.t -> string -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`renderDotAst`](../sig/DOT_VIZ.md#val-renderdotast) | `FontBook.t -> {id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`renderXdot`](../sig/DOT_VIZ.md#val-renderxdot) | `FontBook.t -> {id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`renderXdotString`](../sig/DOT_VIZ.md#val-renderxdotstring) | `FontBook.t -> string -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`toDotWithLayout`](../sig/DOT_VIZ.md#val-todotwithlayout) | `{hits : (int * GraphViz.hit_target) vector, layout : {bounds : Geom2d.bbox, clusters : {box : {maxX : real, maxY : real, minX : real, minY : real}, cluster : int, labelPos : {x : real, y : real} option} vector, edges : {bendPoints : {x : real, y : real} list, dstPort : string option, edge : int, junctionPoints : {x : real, y : real} list, segments : Geom2d.segment list, srcPort : string option} vector, heightPt : real, labels : {anchor : {x : real, y : real}, angleRad : real, box : {maxX : real, maxY : real, minX : real, minY : real}, followPath : Geom2d.segment list option, owner : GraphGeom.label_owner, text : string} vector, nodes : {box : {maxX : real, maxY : real, minX : real, minY : real}, center : {x : real, y : real}, node : int, shape : GraphShape.t} vector, ports : {node : int, port : string, pos : {x : real, y : real}, side : GraphPort.port_side} vector, widthPt : real}, metrics : {aspectRatio : real, bboxArea : real, bendCount : int, crossings : int, edgeLengthCv : real, edgeLengthVariance : real, edgeNodeOverlaps : int, labelOverlaps : int, meanEdgeLength : real, minAngularResolutionDeg : real, nodeOverlapArea : real, normalizedStress : real, symmetryScore : real, totalEdgeLength : real}, scene : {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}, spatialIndex : Geom2dSpatial.rtree, view : {screenRectPt : {maxX : real, maxY : real, minX : real, minY : real}, screenToWorld : {x : real, y : real} -> {x : real, y : real}, worldBox : {maxX : real, maxY : real, minX : real, minY : real}, worldToScreen : {x : real, y : real} -> {x : real, y : real}}} -> {id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool}` |
| val | [`toPanel`](../sig/DOT_VIZ.md#val-topanel) | `{id : DotAst.id option, kind : DotAst.graph_kind, stmts : DotAst.stmt list, strict : bool} -> VizFigure.panel` |

---

<sub>Generated by runedoc from lib/dot/viz/dot\_viz.sml; do not edit.</sub>
