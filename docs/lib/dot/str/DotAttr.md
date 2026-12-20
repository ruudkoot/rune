# structure DotAttr

[DOT](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **DotAttr**

|  |  |
| --- | --- |
| Signature | [`DOT_ATTR`](../sig/DOT_ATTR.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/dot/dot\_attr.sml](../../../../lib/dot/dot_attr.sml) |

## Synopsis

```sml
structure DotAttr :> DOT_ATTR
```

Typed Graphviz DOT attribute catalog and X11 / ColorBrewer resolution.

## Members

What each means is on [`DOT_ATTR`](../sig/DOT_ATTR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cluster_attrs`](../sig/DOT_ATTR.md#type-cluster_attrs) | `{bb : rect option, bgcolor : Color.t option, color : Color.t option, colorscheme : string option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, label : label_text option, lp : point2 option, pencolor : Color.t option, penwidth : real option, raw : {name : DotAst.id, value : DotAst.id} list, style : style_item list}` |
| datatype | [`dir_type`](../sig/DOT_ATTR.md#type-dir_type) | `DirForward` &#124; `DirBack` &#124; `DirBoth` &#124; `DirNone` |
| type | [`edge_attrs`](../sig/DOT_ATTR.md#type-edge_attrs) | `{arrowhead : string option, arrowsize : real option, arrowtail : string option, color : Color.t option, colorscheme : string option, constraint : bool option, dir : dir_type option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, headlabel : label_text option, headport : string option, label : label_text option, lhead : string option, lp : point2 option, ltail : string option, minlen : int option, penwidth : real option, pos : spline_pos option, raw : {name : DotAst.id, value : DotAst.id} list, samehead : string option, sametail : string option, style : style_item list, taillabel : label_text option, tailport : string option, weight : real option, xlabel : label_text option}` |
| type | [`graph_attrs`](../sig/DOT_ATTR.md#type-graph_attrs) | `{bb : rect option, bgcolor : Color.t option, colorscheme : string option, compound : bool option, concentrate : bool option, fontcolor : Color.t option, fontname : string option, fontsize : real option, label : label_text option, layout : string option, lp : point2 option, margin : (real * real) option, nodesep : real option, overlap : overlap_mode option, pad : (real * real) option, rankdir : rankdir option, ranksep : real option, raw : {name : DotAst.id, value : DotAst.id} list, sep : (real * real) option, splines : splines_mode option}` |
| datatype | [`label_text`](../sig/DOT_ATTR.md#type-label_text) | `TextLabel` &#124; `HtmlLabel` |
| type | [`node_attrs`](../sig/DOT_ATTR.md#type-node_attrs) | `{color : Color.t option, colorscheme : string option, fillcolor : Color.t option, fontcolor : Color.t option, fontname : string option, fontsize : real option, group : string option, height : real option, label : label_text option, margin : (real * real) option, penwidth : real option, pos : point2 option, raw : {name : DotAst.id, value : DotAst.id} list, rects : rect list, shape : shape_kind option, style : style_item list, width : real option}` |
| datatype | [`overlap_mode`](../sig/DOT_ATTR.md#type-overlap_mode) | `OverlapTrue` &#124; `OverlapFalse` &#124; `OverlapScale` &#124; `OverlapPrism` &#124; `OverlapVoronoi` &#124; `OverlapCompress` &#124; `OverlapCustom` |
| type | [`point2`](../sig/DOT_ATTR.md#type-point2) | `{x : real, y : real}` |
| datatype | [`rankdir`](../sig/DOT_ATTR.md#type-rankdir) | `RankTB` &#124; `RankBT` &#124; `RankLR` &#124; `RankRL` |
| type | [`rect`](../sig/DOT_ATTR.md#type-rect) | `{llx : real, lly : real, urx : real, ury : real}` |
| datatype | [`shape_kind`](../sig/DOT_ATTR.md#type-shape_kind) | `ShapeBox` &#124; `ShapePolygon` &#124; `ShapeEllipse` &#124; `ShapeOval` &#124; `ShapeCircle` &#124; `ShapePoint` &#124; `ShapeEgg` &#124; `ShapeTriangle` &#124; `ShapePlaintext` &#124; `ShapePlain` &#124; `ShapeDiamond` &#124; `ShapeTrapezium` &#124; `ShapeParallelogram` &#124; `ShapeHouse` &#124; `ShapePentagon` &#124; `ShapeHexagon` &#124; `ShapeSeptagon` &#124; `ShapeOctagon` &#124; `ShapeDoublecircle` &#124; `ShapeDoubleoctagon` &#124; `ShapeTripleoctagon` &#124; `ShapeInvtriangle` &#124; `ShapeInvtrapezium` &#124; `ShapeInvhouse` &#124; `ShapeMdiamond` &#124; `ShapeMsquare` &#124; `ShapeMcircle` &#124; `ShapeRect` &#124; `ShapeRectangle` &#124; `ShapeSquare` &#124; `ShapeStar` &#124; `ShapeNone` &#124; `ShapeUnderline` &#124; `ShapeCylinder` &#124; `ShapeNote` &#124; `ShapeTab` &#124; `ShapeFolder` &#124; `ShapeBox3d` &#124; `ShapeComponent` &#124; `ShapeRecord` &#124; `ShapeMrecord` &#124; `ShapeCustom` |
| type | [`spline_pos`](../sig/DOT_ATTR.md#type-spline_pos) | `{endPt : point2 option, points : point2 list, startPt : point2 option}` |
| datatype | [`splines_mode`](../sig/DOT_ATTR.md#type-splines_mode) | `SplinesNone` &#124; `SplinesLine` &#124; `SplinesPolyline` &#124; `SplinesCurved` &#124; `SplinesOrtho` &#124; `SplinesSpline` &#124; `SplinesCompound` |
| datatype | [`style_item`](../sig/DOT_ATTR.md#type-style_item) | `StyleSolid` &#124; `StyleDashed` &#124; `StyleDotted` &#124; `StyleBold` &#124; `StyleInvis` &#124; `StyleFilled` &#124; `StyleStriped` &#124; `StyleWedged` &#124; `StyleDiagonals` &#124; `StyleRounded` &#124; `StyleRadial` &#124; `StyleTapered` &#124; `StyleCustom` |
| val | [`clusterAttrsToAst`](../sig/DOT_ATTR.md#val-clusterattrstoast) | `cluster_attrs -> {name : DotAst.id, value : DotAst.id} list` |
| val | [`defaultClusterAttrs`](../sig/DOT_ATTR.md#val-defaultclusterattrs) | `cluster_attrs` |
| val | [`defaultEdgeAttrs`](../sig/DOT_ATTR.md#val-defaultedgeattrs) | `edge_attrs` |
| val | [`defaultGraphAttrs`](../sig/DOT_ATTR.md#val-defaultgraphattrs) | `graph_attrs` |
| val | [`defaultNodeAttrs`](../sig/DOT_ATTR.md#val-defaultnodeattrs) | `node_attrs` |
| val | [`edgeAttrsToAst`](../sig/DOT_ATTR.md#val-edgeattrstoast) | `edge_attrs -> {name : DotAst.id, value : DotAst.id} list` |
| val | [`expandLabel`](../sig/DOT_ATTR.md#val-expandlabel) | `{edgeName : string, graphName : string, headName : string, label : string, nodeName : string, tailName : string} -> string` |
| val | [`graphAttrsToAst`](../sig/DOT_ATTR.md#val-graphattrstoast) | `graph_attrs -> {name : DotAst.id, value : DotAst.id} list` |
| val | [`mergeEdgeAttrs`](../sig/DOT_ATTR.md#val-mergeedgeattrs) | `edge_attrs * {name : DotAst.id, value : DotAst.id} list -> edge_attrs` |
| val | [`mergeGraphAttrs`](../sig/DOT_ATTR.md#val-mergegraphattrs) | `graph_attrs * {name : DotAst.id, value : DotAst.id} list -> graph_attrs` |
| val | [`mergeNodeAttrs`](../sig/DOT_ATTR.md#val-mergenodeattrs) | `node_attrs * {name : DotAst.id, value : DotAst.id} list -> node_attrs` |
| val | [`nodeAttrsToAst`](../sig/DOT_ATTR.md#val-nodeattrstoast) | `node_attrs -> {name : DotAst.id, value : DotAst.id} list` |
| val | [`parseClusterAttrs`](../sig/DOT_ATTR.md#val-parseclusterattrs) | `{name : DotAst.id, value : DotAst.id} list -> cluster_attrs` |
| val | [`parseEdgeAttrs`](../sig/DOT_ATTR.md#val-parseedgeattrs) | `{name : DotAst.id, value : DotAst.id} list -> edge_attrs` |
| val | [`parseGraphAttrs`](../sig/DOT_ATTR.md#val-parsegraphattrs) | `{name : DotAst.id, value : DotAst.id} list -> graph_attrs` |
| val | [`parseMargin`](../sig/DOT_ATTR.md#val-parsemargin) | `string -> (real * real) option` |
| val | [`parseNodeAttrs`](../sig/DOT_ATTR.md#val-parsenodeattrs) | `{name : DotAst.id, value : DotAst.id} list -> node_attrs` |
| val | [`parsePos`](../sig/DOT_ATTR.md#val-parsepos) | `string -> point2 option` |
| val | [`parseRect`](../sig/DOT_ATTR.md#val-parserect) | `string -> rect option` |
| val | [`parseSplinePos`](../sig/DOT_ATTR.md#val-parsesplinepos) | `string -> spline_pos option` |
| val | [`resolveColor`](../sig/DOT_ATTR.md#val-resolvecolor) | `string option -> string -> Color.t option` |
| val | [`resolveColorScheme`](../sig/DOT_ATTR.md#val-resolvecolorscheme) | `string -> int -> Color.t option` |

---

<sub>Generated by runedoc from lib/dot/dot\_attr.sml; do not edit.</sub>
