# signature DOT_ATTR

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_ATTR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_attr\_sig.sml](../../../../lib/dot/dot_attr_sig.sml) |

## Synopsis

```sml
signature DOT_ATTR
structure DotAttr :> DOT_ATTR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotAttr`](../str/DotAttr.md) | Typed Graphviz DOT attribute catalog and X11 / ColorBrewer resolution. | [lib/dot/dot\_attr.sml](../../../../lib/dot/dot_attr.sml) |

Typed Graphviz DOT attribute catalog, geometry parsers, label macro
expansion, and X11 / ColorBrewer colorscheme resolution.

## Interface

<pre>
signature DOT_ATTR =
sig
  datatype <a href="#type-rankdir">rankdir</a> = <a href="#con-ranktb">RankTB</a> | <a href="#con-rankbt">RankBT</a> | <a href="#con-ranklr">RankLR</a> | <a href="#con-rankrl">RankRL</a>
  datatype <a href="#type-splines_mode">splines_mode</a> =
      <a href="#con-splinesnone">SplinesNone</a>
    | <a href="#con-splinesline">SplinesLine</a>
    | <a href="#con-splinespolyline">SplinesPolyline</a>
    | <a href="#con-splinescurved">SplinesCurved</a>
    | <a href="#con-splinesortho">SplinesOrtho</a>
    | <a href="#con-splinesspline">SplinesSpline</a>
    | <a href="#con-splinescompound">SplinesCompound</a>
  datatype <a href="#type-overlap_mode">overlap_mode</a> =
      <a href="#con-overlaptrue">OverlapTrue</a>
    | <a href="#con-overlapfalse">OverlapFalse</a>
    | <a href="#con-overlapscale">OverlapScale</a>
    | <a href="#con-overlapprism">OverlapPrism</a>
    | <a href="#con-overlapvoronoi">OverlapVoronoi</a>
    | <a href="#con-overlapcompress">OverlapCompress</a>
    | <a href="#con-overlapcustom">OverlapCustom</a> of string
  datatype <a href="#type-dir_type">dir_type</a> = <a href="#con-dirforward">DirForward</a> | <a href="#con-dirback">DirBack</a> | <a href="#con-dirboth">DirBoth</a> | <a href="#con-dirnone">DirNone</a>
  datatype <a href="#type-shape_kind">shape_kind</a> =
      <a href="#con-shapebox">ShapeBox</a> | <a href="#con-shapepolygon">ShapePolygon</a> | <a href="#con-shapeellipse">ShapeEllipse</a> | <a href="#con-shapeoval">ShapeOval</a> | <a href="#con-shapecircle">ShapeCircle</a>
    | <a href="#con-shapepoint">ShapePoint</a> | <a href="#con-shapeegg">ShapeEgg</a> | <a href="#con-shapetriangle">ShapeTriangle</a> | <a href="#con-shapeplaintext">ShapePlaintext</a> | <a href="#con-shapeplain">ShapePlain</a>
    | <a href="#con-shapediamond">ShapeDiamond</a> | <a href="#con-shapetrapezium">ShapeTrapezium</a> | <a href="#con-shapeparallelogram">ShapeParallelogram</a> | <a href="#con-shapehouse">ShapeHouse</a>
    | <a href="#con-shapepentagon">ShapePentagon</a> | <a href="#con-shapehexagon">ShapeHexagon</a> | <a href="#con-shapeseptagon">ShapeSeptagon</a> | <a href="#con-shapeoctagon">ShapeOctagon</a>
    | <a href="#con-shapedoublecircle">ShapeDoublecircle</a> | <a href="#con-shapedoubleoctagon">ShapeDoubleoctagon</a> | <a href="#con-shapetripleoctagon">ShapeTripleoctagon</a>
    | <a href="#con-shapeinvtriangle">ShapeInvtriangle</a> | <a href="#con-shapeinvtrapezium">ShapeInvtrapezium</a> | <a href="#con-shapeinvhouse">ShapeInvhouse</a>
    | <a href="#con-shapemdiamond">ShapeMdiamond</a> | <a href="#con-shapemsquare">ShapeMsquare</a> | <a href="#con-shapemcircle">ShapeMcircle</a>
    | <a href="#con-shaperect">ShapeRect</a> | <a href="#con-shaperectangle">ShapeRectangle</a> | <a href="#con-shapesquare">ShapeSquare</a> | <a href="#con-shapestar">ShapeStar</a> | <a href="#con-shapenone">ShapeNone</a>
    | <a href="#con-shapeunderline">ShapeUnderline</a> | <a href="#con-shapecylinder">ShapeCylinder</a> | <a href="#con-shapenote">ShapeNote</a> | <a href="#con-shapetab">ShapeTab</a> | <a href="#con-shapefolder">ShapeFolder</a>
    | <a href="#con-shapebox3d">ShapeBox3d</a> | <a href="#con-shapecomponent">ShapeComponent</a>
    | <a href="#con-shaperecord">ShapeRecord</a> | <a href="#con-shapemrecord">ShapeMrecord</a>
    | <a href="#con-shapecustom">ShapeCustom</a> of string
  datatype <a href="#type-style_item">style_item</a> =
      <a href="#con-stylesolid">StyleSolid</a> | <a href="#con-styledashed">StyleDashed</a> | <a href="#con-styledotted">StyleDotted</a> | <a href="#con-stylebold">StyleBold</a> | <a href="#con-styleinvis">StyleInvis</a>
    | <a href="#con-stylefilled">StyleFilled</a> | <a href="#con-stylestriped">StyleStriped</a> | <a href="#con-stylewedged">StyleWedged</a> | <a href="#con-stylediagonals">StyleDiagonals</a>
    | <a href="#con-stylerounded">StyleRounded</a> | <a href="#con-styleradial">StyleRadial</a> | <a href="#con-styletapered">StyleTapered</a>
    | <a href="#con-stylecustom">StyleCustom</a> of string
  type <a href="#type-point2">point2</a> = {<a href="#fld-point2.x">x</a> : real, <a href="#fld-point2.y">y</a> : real}
  type <a href="#type-rect">rect</a> = {<a href="#fld-rect.llx">llx</a> : real, <a href="#fld-rect.lly">lly</a> : real, <a href="#fld-rect.urx">urx</a> : real, <a href="#fld-rect.ury">ury</a> : real}
  type <a href="#type-spline_pos">spline_pos</a> = {
    <a href="#fld-spline_pos.startpt">startPt</a> : point2 option,
    <a href="#fld-spline_pos.endpt">endPt</a> : point2 option,
    <a href="#fld-spline_pos.points">points</a> : point2 list
  }
  datatype <a href="#type-label_text">label_text</a> =
      <a href="#con-textlabel">TextLabel</a> of string
    | <a href="#con-htmllabel">HtmlLabel</a> of DotHtml.html_label
  type <a href="#type-graph_attrs">graph_attrs</a> = {
    <a href="#fld-graph_attrs.layout">layout</a> : string option,
    <a href="#fld-graph_attrs.rankdir">rankdir</a> : rankdir option,
    <a href="#fld-graph_attrs.splines">splines</a> : splines_mode option,
    <a href="#fld-graph_attrs.overlap">overlap</a> : overlap_mode option,
    <a href="#fld-graph_attrs.nodesep">nodesep</a> : real option,
    <a href="#fld-graph_attrs.ranksep">ranksep</a> : real option,
    <a href="#fld-graph_attrs.sep">sep</a> : (real * real) option,
    <a href="#fld-graph_attrs.pad">pad</a> : (real * real) option,
    <a href="#fld-graph_attrs.margin">margin</a> : (real * real) option,
    <a href="#fld-graph_attrs.bgcolor">bgcolor</a> : Color.t option,
    <a href="#fld-graph_attrs.colorscheme">colorscheme</a> : string option,
    <a href="#fld-graph_attrs.fontname">fontname</a> : string option,
    <a href="#fld-graph_attrs.fontsize">fontsize</a> : real option,
    <a href="#fld-graph_attrs.fontcolor">fontcolor</a> : Color.t option,
    <a href="#fld-graph_attrs.label">label</a> : label_text option,
    <a href="#fld-graph_attrs.bb">bb</a> : rect option,
    <a href="#fld-graph_attrs.lp">lp</a> : point2 option,
    <a href="#fld-graph_attrs.compound">compound</a> : bool option,
    <a href="#fld-graph_attrs.concentrate">concentrate</a> : bool option,
    <a href="#fld-graph_attrs.raw">raw</a> : DotAst.attr list
  }
  type <a href="#type-node_attrs">node_attrs</a> = {
    <a href="#fld-node_attrs.shape">shape</a> : shape_kind option,
    <a href="#fld-node_attrs.style">style</a> : style_item list,
    <a href="#fld-node_attrs.color">color</a> : Color.t option,
    <a href="#fld-node_attrs.fillcolor">fillcolor</a> : Color.t option,
    <a href="#fld-node_attrs.fontcolor">fontcolor</a> : Color.t option,
    <a href="#fld-node_attrs.colorscheme">colorscheme</a> : string option,
    <a href="#fld-node_attrs.fontname">fontname</a> : string option,
    <a href="#fld-node_attrs.fontsize">fontsize</a> : real option,
    <a href="#fld-node_attrs.label">label</a> : label_text option,
    <a href="#fld-node_attrs.pos">pos</a> : point2 option,
    <a href="#fld-node_attrs.width">width</a> : real option,
    <a href="#fld-node_attrs.height">height</a> : real option,
    <a href="#fld-node_attrs.margin">margin</a> : (real * real) option,
    <a href="#fld-node_attrs.penwidth">penwidth</a> : real option,
    <a href="#fld-node_attrs.group">group</a> : string option,
    <a href="#fld-node_attrs.rects">rects</a> : rect list,
    <a href="#fld-node_attrs.raw">raw</a> : DotAst.attr list
  }
  type <a href="#type-edge_attrs">edge_attrs</a> = {
    <a href="#fld-edge_attrs.style">style</a> : style_item list,
    <a href="#fld-edge_attrs.color">color</a> : Color.t option,
    <a href="#fld-edge_attrs.fillcolor">fillcolor</a> : Color.t option,
    <a href="#fld-edge_attrs.fontcolor">fontcolor</a> : Color.t option,
    <a href="#fld-edge_attrs.colorscheme">colorscheme</a> : string option,
    <a href="#fld-edge_attrs.fontname">fontname</a> : string option,
    <a href="#fld-edge_attrs.fontsize">fontsize</a> : real option,
    <a href="#fld-edge_attrs.label">label</a> : label_text option,
    <a href="#fld-edge_attrs.headlabel">headlabel</a> : label_text option,
    <a href="#fld-edge_attrs.taillabel">taillabel</a> : label_text option,
    <a href="#fld-edge_attrs.xlabel">xlabel</a> : label_text option,
    <a href="#fld-edge_attrs.arrowhead">arrowhead</a> : string option,
    <a href="#fld-edge_attrs.arrowtail">arrowtail</a> : string option,
    <a href="#fld-edge_attrs.arrowsize">arrowsize</a> : real option,
    <a href="#fld-edge_attrs.dir">dir</a> : dir_type option,
    <a href="#fld-edge_attrs.penwidth">penwidth</a> : real option,
    <a href="#fld-edge_attrs.constraint">constraint</a> : bool option,
    <a href="#fld-edge_attrs.minlen">minlen</a> : int option,
    <a href="#fld-edge_attrs.weight">weight</a> : real option,
    <a href="#fld-edge_attrs.lhead">lhead</a> : string option,
    <a href="#fld-edge_attrs.ltail">ltail</a> : string option,
    <a href="#fld-edge_attrs.samehead">samehead</a> : string option,
    <a href="#fld-edge_attrs.sametail">sametail</a> : string option,
    <a href="#fld-edge_attrs.tailport">tailport</a> : string option,
    <a href="#fld-edge_attrs.headport">headport</a> : string option,
    <a href="#fld-edge_attrs.pos">pos</a> : spline_pos option,
    <a href="#fld-edge_attrs.lp">lp</a> : point2 option,
    <a href="#fld-edge_attrs.raw">raw</a> : DotAst.attr list
  }
  type <a href="#type-cluster_attrs">cluster_attrs</a> = {
    <a href="#fld-cluster_attrs.style">style</a> : style_item list,
    <a href="#fld-cluster_attrs.color">color</a> : Color.t option,
    <a href="#fld-cluster_attrs.fillcolor">fillcolor</a> : Color.t option,
    <a href="#fld-cluster_attrs.bgcolor">bgcolor</a> : Color.t option,
    <a href="#fld-cluster_attrs.fontcolor">fontcolor</a> : Color.t option,
    <a href="#fld-cluster_attrs.colorscheme">colorscheme</a> : string option,
    <a href="#fld-cluster_attrs.fontname">fontname</a> : string option,
    <a href="#fld-cluster_attrs.fontsize">fontsize</a> : real option,
    <a href="#fld-cluster_attrs.label">label</a> : label_text option,
    <a href="#fld-cluster_attrs.bb">bb</a> : rect option,
    <a href="#fld-cluster_attrs.lp">lp</a> : point2 option,
    <a href="#fld-cluster_attrs.pencolor">pencolor</a> : Color.t option,
    <a href="#fld-cluster_attrs.penwidth">penwidth</a> : real option,
    <a href="#fld-cluster_attrs.raw">raw</a> : DotAst.attr list
  }
  val <a href="#val-defaultgraphattrs">defaultGraphAttrs</a> : graph_attrs
  val <a href="#val-defaultnodeattrs">defaultNodeAttrs</a> : node_attrs
  val <a href="#val-defaultedgeattrs">defaultEdgeAttrs</a> : edge_attrs
  val <a href="#val-defaultclusterattrs">defaultClusterAttrs</a> : cluster_attrs
  val <a href="#val-parsegraphattrs">parseGraphAttrs</a> : DotAst.attr list -&gt; graph_attrs
  val <a href="#val-parsenodeattrs">parseNodeAttrs</a> : DotAst.attr list -&gt; node_attrs
  val <a href="#val-parseedgeattrs">parseEdgeAttrs</a> : DotAst.attr list -&gt; edge_attrs
  val <a href="#val-parseclusterattrs">parseClusterAttrs</a> : DotAst.attr list -&gt; cluster_attrs
  val <a href="#val-mergegraphattrs">mergeGraphAttrs</a> : graph_attrs * DotAst.attr list -&gt; graph_attrs
  val <a href="#val-mergenodeattrs">mergeNodeAttrs</a> : node_attrs * DotAst.attr list -&gt; node_attrs
  val <a href="#val-mergeedgeattrs">mergeEdgeAttrs</a> : edge_attrs * DotAst.attr list -&gt; edge_attrs
  val <a href="#val-graphattrstoast">graphAttrsToAst</a> : graph_attrs -&gt; DotAst.attr list
  val <a href="#val-nodeattrstoast">nodeAttrsToAst</a> : node_attrs -&gt; DotAst.attr list
  val <a href="#val-edgeattrstoast">edgeAttrsToAst</a> : edge_attrs -&gt; DotAst.attr list
  val <a href="#val-clusterattrstoast">clusterAttrsToAst</a> : cluster_attrs -&gt; DotAst.attr list
  val <a href="#val-resolvecolor">resolveColor</a> : string option -&gt; string -&gt; Color.t option
  val <a href="#val-resolvecolorscheme">resolveColorScheme</a> : string -&gt; int -&gt; Color.t option
  val <a href="#val-parsepos">parsePos</a> : string -&gt; point2 option
  val <a href="#val-parserect">parseRect</a> : string -&gt; rect option
  val <a href="#val-parsesplinepos">parseSplinePos</a> : string -&gt; spline_pos option
  val <a href="#val-parsemargin">parseMargin</a> : string -&gt; (real * real) option
  val <a href="#val-expandlabel">expandLabel</a> : {
    <a href="#fld-expandlabel.label">label</a> : string,
    <a href="#fld-expandlabel.nodename">nodeName</a> : string,
    <a href="#fld-expandlabel.edgename">edgeName</a> : string,
    <a href="#fld-expandlabel.graphname">graphName</a> : string,
    <a href="#fld-expandlabel.tailname">tailName</a> : string,
    <a href="#fld-expandlabel.headname">headName</a> : string
  } -&gt; string
end
</pre>

### <a name="type-rankdir"></a>`rankdir`

```sml
datatype rankdir = RankTB | RankBT | RankLR | RankRL
```

Graph layout direction ([`rankdir`](#type-rankdir)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ranktb"></a>`RankTB` |  |  |
| <a name="con-rankbt"></a>`RankBT` |  |  |
| <a name="con-ranklr"></a>`RankLR` |  |  |
| <a name="con-rankrl"></a>`RankRL` |  |  |

### <a name="type-splines_mode"></a>`splines_mode`

```sml
datatype splines_mode =
    SplinesNone
  | SplinesLine
  | SplinesPolyline
  | SplinesCurved
  | SplinesOrtho
  | SplinesSpline
  | SplinesCompound
```

Edge spline routing mode (`splines`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-splinesnone"></a>`SplinesNone` |  |  |
| <a name="con-splinesline"></a>`SplinesLine` |  |  |
| <a name="con-splinespolyline"></a>`SplinesPolyline` |  |  |
| <a name="con-splinescurved"></a>`SplinesCurved` |  |  |
| <a name="con-splinesortho"></a>`SplinesOrtho` |  |  |
| <a name="con-splinesspline"></a>`SplinesSpline` |  |  |
| <a name="con-splinescompound"></a>`SplinesCompound` |  |  |

### <a name="type-overlap_mode"></a>`overlap_mode`

```sml
datatype overlap_mode =
    OverlapTrue
  | OverlapFalse
  | OverlapScale
  | OverlapPrism
  | OverlapVoronoi
  | OverlapCompress
  | OverlapCustom of string
```

Node overlap removal mode (`overlap`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-overlaptrue"></a>`OverlapTrue` |  |  |
| <a name="con-overlapfalse"></a>`OverlapFalse` |  |  |
| <a name="con-overlapscale"></a>`OverlapScale` |  |  |
| <a name="con-overlapprism"></a>`OverlapPrism` |  |  |
| <a name="con-overlapvoronoi"></a>`OverlapVoronoi` |  |  |
| <a name="con-overlapcompress"></a>`OverlapCompress` |  |  |
| <a name="con-overlapcustom"></a>`OverlapCustom` | `string` |  |

### <a name="type-dir_type"></a>`dir_type`

```sml
datatype dir_type = DirForward | DirBack | DirBoth | DirNone
```

Edge arrow direction (`dir`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirforward"></a>`DirForward` |  |  |
| <a name="con-dirback"></a>`DirBack` |  |  |
| <a name="con-dirboth"></a>`DirBoth` |  |  |
| <a name="con-dirnone"></a>`DirNone` |  |  |

### <a name="type-shape_kind"></a>`shape_kind`

```sml
datatype shape_kind =
    ShapeBox | ShapePolygon | ShapeEllipse | ShapeOval | ShapeCircle
  | ShapePoint | ShapeEgg | ShapeTriangle | ShapePlaintext | ShapePlain
  | ShapeDiamond | ShapeTrapezium | ShapeParallelogram | ShapeHouse
  | ShapePentagon | ShapeHexagon | ShapeSeptagon | ShapeOctagon
  | ShapeDoublecircle | ShapeDoubleoctagon | ShapeTripleoctagon
  | ShapeInvtriangle | ShapeInvtrapezium | ShapeInvhouse
  | ShapeMdiamond | ShapeMsquare | ShapeMcircle
  | ShapeRect | ShapeRectangle | ShapeSquare | ShapeStar | ShapeNone
  | ShapeUnderline | ShapeCylinder | ShapeNote | ShapeTab | ShapeFolder
  | ShapeBox3d | ShapeComponent
  | ShapeRecord | ShapeMrecord
  | ShapeCustom of string
```

Graphviz node shape (`shape`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shapebox"></a>`ShapeBox` |  |  |
| <a name="con-shapepolygon"></a>`ShapePolygon` |  |  |
| <a name="con-shapeellipse"></a>`ShapeEllipse` |  |  |
| <a name="con-shapeoval"></a>`ShapeOval` |  |  |
| <a name="con-shapecircle"></a>`ShapeCircle` |  |  |
| <a name="con-shapepoint"></a>`ShapePoint` |  |  |
| <a name="con-shapeegg"></a>`ShapeEgg` |  |  |
| <a name="con-shapetriangle"></a>`ShapeTriangle` |  |  |
| <a name="con-shapeplaintext"></a>`ShapePlaintext` |  |  |
| <a name="con-shapeplain"></a>`ShapePlain` |  |  |
| <a name="con-shapediamond"></a>`ShapeDiamond` |  |  |
| <a name="con-shapetrapezium"></a>`ShapeTrapezium` |  |  |
| <a name="con-shapeparallelogram"></a>`ShapeParallelogram` |  |  |
| <a name="con-shapehouse"></a>`ShapeHouse` |  |  |
| <a name="con-shapepentagon"></a>`ShapePentagon` |  |  |
| <a name="con-shapehexagon"></a>`ShapeHexagon` |  |  |
| <a name="con-shapeseptagon"></a>`ShapeSeptagon` |  |  |
| <a name="con-shapeoctagon"></a>`ShapeOctagon` |  |  |
| <a name="con-shapedoublecircle"></a>`ShapeDoublecircle` |  |  |
| <a name="con-shapedoubleoctagon"></a>`ShapeDoubleoctagon` |  |  |
| <a name="con-shapetripleoctagon"></a>`ShapeTripleoctagon` |  |  |
| <a name="con-shapeinvtriangle"></a>`ShapeInvtriangle` |  |  |
| <a name="con-shapeinvtrapezium"></a>`ShapeInvtrapezium` |  |  |
| <a name="con-shapeinvhouse"></a>`ShapeInvhouse` |  |  |
| <a name="con-shapemdiamond"></a>`ShapeMdiamond` |  |  |
| <a name="con-shapemsquare"></a>`ShapeMsquare` |  |  |
| <a name="con-shapemcircle"></a>`ShapeMcircle` |  |  |
| <a name="con-shaperect"></a>`ShapeRect` |  |  |
| <a name="con-shaperectangle"></a>`ShapeRectangle` |  |  |
| <a name="con-shapesquare"></a>`ShapeSquare` |  |  |
| <a name="con-shapestar"></a>`ShapeStar` |  |  |
| <a name="con-shapenone"></a>`ShapeNone` |  |  |
| <a name="con-shapeunderline"></a>`ShapeUnderline` |  |  |
| <a name="con-shapecylinder"></a>`ShapeCylinder` |  |  |
| <a name="con-shapenote"></a>`ShapeNote` |  |  |
| <a name="con-shapetab"></a>`ShapeTab` |  |  |
| <a name="con-shapefolder"></a>`ShapeFolder` |  |  |
| <a name="con-shapebox3d"></a>`ShapeBox3d` |  |  |
| <a name="con-shapecomponent"></a>`ShapeComponent` |  |  |
| <a name="con-shaperecord"></a>`ShapeRecord` |  |  |
| <a name="con-shapemrecord"></a>`ShapeMrecord` |  |  |
| <a name="con-shapecustom"></a>`ShapeCustom` | `string` |  |

### <a name="type-style_item"></a>`style_item`

```sml
datatype style_item =
    StyleSolid | StyleDashed | StyleDotted | StyleBold | StyleInvis
  | StyleFilled | StyleStriped | StyleWedged | StyleDiagonals
  | StyleRounded | StyleRadial | StyleTapered
  | StyleCustom of string
```

Graphviz `style` keyword tokens.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stylesolid"></a>`StyleSolid` |  |  |
| <a name="con-styledashed"></a>`StyleDashed` |  |  |
| <a name="con-styledotted"></a>`StyleDotted` |  |  |
| <a name="con-stylebold"></a>`StyleBold` |  |  |
| <a name="con-styleinvis"></a>`StyleInvis` |  |  |
| <a name="con-stylefilled"></a>`StyleFilled` |  |  |
| <a name="con-stylestriped"></a>`StyleStriped` |  |  |
| <a name="con-stylewedged"></a>`StyleWedged` |  |  |
| <a name="con-stylediagonals"></a>`StyleDiagonals` |  |  |
| <a name="con-stylerounded"></a>`StyleRounded` |  |  |
| <a name="con-styleradial"></a>`StyleRadial` |  |  |
| <a name="con-styletapered"></a>`StyleTapered` |  |  |
| <a name="con-stylecustom"></a>`StyleCustom` | `string` |  |

### <a name="type-point2"></a>`point2`

```sml
type point2 = {x : real, y : real}
```

2D point in Graphviz points (`72 pt = 1 inch`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point2.x"></a>`x` | `real` |  |
| <a name="fld-point2.y"></a>`y` | `real` |  |

### <a name="type-rect"></a>`rect`

```sml
type rect = {llx : real, lly : real, urx : real, ury : real}
```

Bounding box `(llx, lly, urx, ury)` in points.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect.llx"></a>`llx` | `real` |  |
| <a name="fld-rect.lly"></a>`lly` | `real` |  |
| <a name="fld-rect.urx"></a>`urx` | `real` |  |
| <a name="fld-rect.ury"></a>`ury` | `real` |  |

### <a name="type-spline_pos"></a>`spline_pos`

```sml
type spline_pos = {
  startPt : point2 option,
  endPt : point2 option,
  points : point2 list
}
```

Parsed `pos` spline control sequence with optional start (`s,`) and end (`e,`) arrowheads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spline_pos.startpt"></a>`startPt` | `point2 option` |  |
| <a name="fld-spline_pos.endpt"></a>`endPt` | `point2 option` |  |
| <a name="fld-spline_pos.points"></a>`points` | `point2 list` |  |

### <a name="type-label_text"></a>`label_text`

```sml
datatype label_text =
    TextLabel of string
  | HtmlLabel of DotHtml.html_label
```

Parsed node/edge/graph label: plain/escaped text or HTML-like label AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textlabel"></a>`TextLabel` | `string` |  |
| <a name="con-htmllabel"></a>`HtmlLabel` | `DotHtml.html_label` |  |

### <a name="type-graph_attrs"></a>`graph_attrs`

```sml
type graph_attrs = {
  layout : string option,
  rankdir : rankdir option,
  splines : splines_mode option,
  overlap : overlap_mode option,
  nodesep : real option,
  ranksep : real option,
  sep : (real * real) option,
  pad : (real * real) option,
  margin : (real * real) option,
  bgcolor : Color.t option,
  colorscheme : string option,
  fontname : string option,
  fontsize : real option,
  fontcolor : Color.t option,
  label : label_text option,
  bb : rect option,
  lp : point2 option,
  compound : bool option,
  concentrate : bool option,
  raw : DotAst.attr list
}
```

Typed graph-level attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph_attrs.layout"></a>`layout` | `string option` |  |
| <a name="fld-graph_attrs.rankdir"></a>`rankdir` | `rankdir option` |  |
| <a name="fld-graph_attrs.splines"></a>`splines` | `splines_mode option` |  |
| <a name="fld-graph_attrs.overlap"></a>`overlap` | `overlap_mode option` |  |
| <a name="fld-graph_attrs.nodesep"></a>`nodesep` | `real option` |  |
| <a name="fld-graph_attrs.ranksep"></a>`ranksep` | `real option` |  |
| <a name="fld-graph_attrs.sep"></a>`sep` | `(real * real) option` |  |
| <a name="fld-graph_attrs.pad"></a>`pad` | `(real * real) option` |  |
| <a name="fld-graph_attrs.margin"></a>`margin` | `(real * real) option` |  |
| <a name="fld-graph_attrs.bgcolor"></a>`bgcolor` | `Color.t option` |  |
| <a name="fld-graph_attrs.colorscheme"></a>`colorscheme` | `string option` |  |
| <a name="fld-graph_attrs.fontname"></a>`fontname` | `string option` |  |
| <a name="fld-graph_attrs.fontsize"></a>`fontsize` | `real option` |  |
| <a name="fld-graph_attrs.fontcolor"></a>`fontcolor` | `Color.t option` |  |
| <a name="fld-graph_attrs.label"></a>`label` | `label_text option` |  |
| <a name="fld-graph_attrs.bb"></a>`bb` | `rect option` |  |
| <a name="fld-graph_attrs.lp"></a>`lp` | `point2 option` |  |
| <a name="fld-graph_attrs.compound"></a>`compound` | `bool option` |  |
| <a name="fld-graph_attrs.concentrate"></a>`concentrate` | `bool option` |  |
| <a name="fld-graph_attrs.raw"></a>`raw` | `DotAst.attr list` |  |

### <a name="type-node_attrs"></a>`node_attrs`

```sml
type node_attrs = {
  shape : shape_kind option,
  style : style_item list,
  color : Color.t option,
  fillcolor : Color.t option,
  fontcolor : Color.t option,
  colorscheme : string option,
  fontname : string option,
  fontsize : real option,
  label : label_text option,
  pos : point2 option,
  width : real option,
  height : real option,
  margin : (real * real) option,
  penwidth : real option,
  group : string option,
  rects : rect list,
  raw : DotAst.attr list
}
```

Typed node-level attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_attrs.shape"></a>`shape` | `shape_kind option` |  |
| <a name="fld-node_attrs.style"></a>`style` | `style_item list` |  |
| <a name="fld-node_attrs.color"></a>`color` | `Color.t option` |  |
| <a name="fld-node_attrs.fillcolor"></a>`fillcolor` | `Color.t option` |  |
| <a name="fld-node_attrs.fontcolor"></a>`fontcolor` | `Color.t option` |  |
| <a name="fld-node_attrs.colorscheme"></a>`colorscheme` | `string option` |  |
| <a name="fld-node_attrs.fontname"></a>`fontname` | `string option` |  |
| <a name="fld-node_attrs.fontsize"></a>`fontsize` | `real option` |  |
| <a name="fld-node_attrs.label"></a>`label` | `label_text option` |  |
| <a name="fld-node_attrs.pos"></a>`pos` | `point2 option` |  |
| <a name="fld-node_attrs.width"></a>`width` | `real option` |  |
| <a name="fld-node_attrs.height"></a>`height` | `real option` |  |
| <a name="fld-node_attrs.margin"></a>`margin` | `(real * real) option` |  |
| <a name="fld-node_attrs.penwidth"></a>`penwidth` | `real option` |  |
| <a name="fld-node_attrs.group"></a>`group` | `string option` |  |
| <a name="fld-node_attrs.rects"></a>`rects` | `rect list` |  |
| <a name="fld-node_attrs.raw"></a>`raw` | `DotAst.attr list` |  |

### <a name="type-edge_attrs"></a>`edge_attrs`

```sml
type edge_attrs = {
  style : style_item list,
  color : Color.t option,
  fillcolor : Color.t option,
  fontcolor : Color.t option,
  colorscheme : string option,
  fontname : string option,
  fontsize : real option,
  label : label_text option,
  headlabel : label_text option,
  taillabel : label_text option,
  xlabel : label_text option,
  arrowhead : string option,
  arrowtail : string option,
  arrowsize : real option,
  dir : dir_type option,
  penwidth : real option,
  constraint : bool option,
  minlen : int option,
  weight : real option,
  lhead : string option,
  ltail : string option,
  samehead : string option,
  sametail : string option,
  tailport : string option,
  headport : string option,
  pos : spline_pos option,
  lp : point2 option,
  raw : DotAst.attr list
}
```

Typed edge-level attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_attrs.style"></a>`style` | `style_item list` |  |
| <a name="fld-edge_attrs.color"></a>`color` | `Color.t option` |  |
| <a name="fld-edge_attrs.fillcolor"></a>`fillcolor` | `Color.t option` |  |
| <a name="fld-edge_attrs.fontcolor"></a>`fontcolor` | `Color.t option` |  |
| <a name="fld-edge_attrs.colorscheme"></a>`colorscheme` | `string option` |  |
| <a name="fld-edge_attrs.fontname"></a>`fontname` | `string option` |  |
| <a name="fld-edge_attrs.fontsize"></a>`fontsize` | `real option` |  |
| <a name="fld-edge_attrs.label"></a>`label` | `label_text option` |  |
| <a name="fld-edge_attrs.headlabel"></a>`headlabel` | `label_text option` |  |
| <a name="fld-edge_attrs.taillabel"></a>`taillabel` | `label_text option` |  |
| <a name="fld-edge_attrs.xlabel"></a>`xlabel` | `label_text option` |  |
| <a name="fld-edge_attrs.arrowhead"></a>`arrowhead` | `string option` |  |
| <a name="fld-edge_attrs.arrowtail"></a>`arrowtail` | `string option` |  |
| <a name="fld-edge_attrs.arrowsize"></a>`arrowsize` | `real option` |  |
| <a name="fld-edge_attrs.dir"></a>`dir` | `dir_type option` |  |
| <a name="fld-edge_attrs.penwidth"></a>`penwidth` | `real option` |  |
| <a name="fld-edge_attrs.constraint"></a>`constraint` | `bool option` |  |
| <a name="fld-edge_attrs.minlen"></a>`minlen` | `int option` |  |
| <a name="fld-edge_attrs.weight"></a>`weight` | `real option` |  |
| <a name="fld-edge_attrs.lhead"></a>`lhead` | `string option` |  |
| <a name="fld-edge_attrs.ltail"></a>`ltail` | `string option` |  |
| <a name="fld-edge_attrs.samehead"></a>`samehead` | `string option` |  |
| <a name="fld-edge_attrs.sametail"></a>`sametail` | `string option` |  |
| <a name="fld-edge_attrs.tailport"></a>`tailport` | `string option` |  |
| <a name="fld-edge_attrs.headport"></a>`headport` | `string option` |  |
| <a name="fld-edge_attrs.pos"></a>`pos` | `spline_pos option` |  |
| <a name="fld-edge_attrs.lp"></a>`lp` | `point2 option` |  |
| <a name="fld-edge_attrs.raw"></a>`raw` | `DotAst.attr list` |  |

### <a name="type-cluster_attrs"></a>`cluster_attrs`

```sml
type cluster_attrs = {
  style : style_item list,
  color : Color.t option,
  fillcolor : Color.t option,
  bgcolor : Color.t option,
  fontcolor : Color.t option,
  colorscheme : string option,
  fontname : string option,
  fontsize : real option,
  label : label_text option,
  bb : rect option,
  lp : point2 option,
  pencolor : Color.t option,
  penwidth : real option,
  raw : DotAst.attr list
}
```

Typed cluster subgraph attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cluster_attrs.style"></a>`style` | `style_item list` |  |
| <a name="fld-cluster_attrs.color"></a>`color` | `Color.t option` |  |
| <a name="fld-cluster_attrs.fillcolor"></a>`fillcolor` | `Color.t option` |  |
| <a name="fld-cluster_attrs.bgcolor"></a>`bgcolor` | `Color.t option` |  |
| <a name="fld-cluster_attrs.fontcolor"></a>`fontcolor` | `Color.t option` |  |
| <a name="fld-cluster_attrs.colorscheme"></a>`colorscheme` | `string option` |  |
| <a name="fld-cluster_attrs.fontname"></a>`fontname` | `string option` |  |
| <a name="fld-cluster_attrs.fontsize"></a>`fontsize` | `real option` |  |
| <a name="fld-cluster_attrs.label"></a>`label` | `label_text option` |  |
| <a name="fld-cluster_attrs.bb"></a>`bb` | `rect option` |  |
| <a name="fld-cluster_attrs.lp"></a>`lp` | `point2 option` |  |
| <a name="fld-cluster_attrs.pencolor"></a>`pencolor` | `Color.t option` |  |
| <a name="fld-cluster_attrs.penwidth"></a>`penwidth` | `real option` |  |
| <a name="fld-cluster_attrs.raw"></a>`raw` | `DotAst.attr list` |  |

### <a name="val-defaultgraphattrs"></a>`defaultGraphAttrs`

```sml
val defaultGraphAttrs : graph_attrs
```

Empty default graph attributes.

### <a name="val-defaultnodeattrs"></a>`defaultNodeAttrs`

```sml
val defaultNodeAttrs : node_attrs
```

Empty default node attributes.

### <a name="val-defaultedgeattrs"></a>`defaultEdgeAttrs`

```sml
val defaultEdgeAttrs : edge_attrs
```

Empty default edge attributes.

### <a name="val-defaultclusterattrs"></a>`defaultClusterAttrs`

```sml
val defaultClusterAttrs : cluster_attrs
```

Empty default cluster attributes.

### <a name="val-parsegraphattrs"></a>`parseGraphAttrs`

```sml
val parseGraphAttrs : DotAst.attr list -> graph_attrs
```

`parseGraphAttrs attrs` parses `attrs` into [`graph_attrs`](#type-graph_attrs).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `AttrError` on malformed typed values.

### <a name="val-parsenodeattrs"></a>`parseNodeAttrs`

```sml
val parseNodeAttrs : DotAst.attr list -> node_attrs
```

`parseNodeAttrs attrs` parses `attrs` into [`node_attrs`](#type-node_attrs).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `AttrError` on malformed typed values.

### <a name="val-parseedgeattrs"></a>`parseEdgeAttrs`

```sml
val parseEdgeAttrs : DotAst.attr list -> edge_attrs
```

`parseEdgeAttrs attrs` parses `attrs` into [`edge_attrs`](#type-edge_attrs).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `AttrError` on malformed typed values.

### <a name="val-parseclusterattrs"></a>`parseClusterAttrs`

```sml
val parseClusterAttrs : DotAst.attr list -> cluster_attrs
```

`parseClusterAttrs attrs` parses `attrs` into [`cluster_attrs`](#type-cluster_attrs).

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `AttrError` on malformed typed values.

### <a name="val-mergegraphattrs"></a>`mergeGraphAttrs`

```sml
val mergeGraphAttrs : graph_attrs * DotAst.attr list -> graph_attrs
```

`mergeGraphAttrs (base, delta)` applies raw attributes `delta` onto `base`.

### <a name="val-mergenodeattrs"></a>`mergeNodeAttrs`

```sml
val mergeNodeAttrs : node_attrs * DotAst.attr list -> node_attrs
```

`mergeNodeAttrs (base, delta)` applies raw attributes `delta` onto `base`.

### <a name="val-mergeedgeattrs"></a>`mergeEdgeAttrs`

```sml
val mergeEdgeAttrs : edge_attrs * DotAst.attr list -> edge_attrs
```

`mergeEdgeAttrs (base, delta)` applies raw attributes `delta` onto `base`.

### <a name="val-graphattrstoast"></a>`graphAttrsToAst`

```sml
val graphAttrsToAst : graph_attrs -> DotAst.attr list
```

`graphAttrsToAst ga` encodes `ga` back into a `DotAst.attr list`.

### <a name="val-nodeattrstoast"></a>`nodeAttrsToAst`

```sml
val nodeAttrsToAst : node_attrs -> DotAst.attr list
```

`nodeAttrsToAst na` encodes `na` back into a `DotAst.attr list`.

### <a name="val-edgeattrstoast"></a>`edgeAttrsToAst`

```sml
val edgeAttrsToAst : edge_attrs -> DotAst.attr list
```

`edgeAttrsToAst ea` encodes `ea` back into a `DotAst.attr list`.

### <a name="val-clusterattrstoast"></a>`clusterAttrsToAst`

```sml
val clusterAttrsToAst : cluster_attrs -> DotAst.attr list
```

`clusterAttrsToAst ca` encodes `ca` back into a `DotAst.attr list`.

### <a name="val-resolvecolor"></a>`resolveColor`

```sml
val resolveColor : string option -> string -> Color.t option
```

`resolveColor schemeOpt spec` resolves a Graphviz color specification.

Supports `#RGB`, `#RRGGBB`, `#RRGGBBAA`, HSV `"h s v"` / `"h,s,v"`,
inline `/scheme/name`, ColorBrewer scheme indices (`"blues5"` \+ `"3"`),
X11 color names (including `gray0`..`gray100` and `1`..`4` shades),
CSS/SVG names, and `"transparent"` / `"none"`.

**Example** `Option.isSome (DotAttr.resolveColor (SOME "blues5") "3")`

### <a name="val-resolvecolorscheme"></a>`resolveColorScheme`

```sml
val resolveColorScheme : string -> int -> Color.t option
```

`resolveColorScheme scheme index` resolves 1-based color `index` in a ColorBrewer `scheme`.

**Example** `Option.isSome (DotAttr.resolveColorScheme "set19" 1)`

### <a name="val-parsepos"></a>`parsePos`

```sml
val parsePos : string -> point2 option
```

`parsePos s` parses a `"x,y"` or `"x,y!"` point string.

**Example** `case DotAttr.parsePos "12.5,34.0!" of SOME {x, y} => Real.== (x, 12.5) andalso Real.== (y, 34.0) | NONE => false`

### <a name="val-parserect"></a>`parseRect`

```sml
val parseRect : string -> rect option
```

`parseRect s` parses a `"llx,lly,urx,ury"` bounding box string.

**Example** `case DotAttr.parseRect "0,0,100,50" of SOME r => Real.== (#urx r, 100.0) | NONE => false`

### <a name="val-parsesplinepos"></a>`parseSplinePos`

```sml
val parseSplinePos : string -> spline_pos option
```

`parseSplinePos s` parses a Graphviz edge `pos` spline control string.

**Example** `case DotAttr.parseSplinePos "e,10,20 0,0 5,10" of SOME sp => Option.isSome (#endPt sp) andalso length (#points sp) = 2 | NONE => false`

### <a name="val-parsemargin"></a>`parseMargin`

```sml
val parseMargin : string -> (real * real) option
```

`parseMargin s` parses a `"x"` or `"x,y"` real pair.

**Example** `case DotAttr.parseMargin "0.11,0.055" of SOME (x, y) => Real.abs (x - 0.11) < 1e~9 andalso Real.abs (y - 0.055) < 1e~9 | NONE => false`

### <a name="val-expandlabel"></a>`expandLabel`

```sml
val expandLabel : {
  label : string,
  nodeName : string,
  edgeName : string,
  graphName : string,
  tailName : string,
  headName : string
} -> string
```

`expandLabel spec` expands Graphviz placeholders (`\N`, `\E`, `\G`, `\T`, `\H`, `\L`)
and `\"` / `\\` escapes in `label`.

**Example** `DotAttr.expandLabel {label = "\\N->\\G", nodeName = "a", edgeName = "", graphName = "G", tailName = "", headName = ""} = "a->G"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expandlabel.label"></a>`label` | `string` |  |
| <a name="fld-expandlabel.nodename"></a>`nodeName` | `string` |  |
| <a name="fld-expandlabel.edgename"></a>`edgeName` | `string` |  |
| <a name="fld-expandlabel.graphname"></a>`graphName` | `string` |  |
| <a name="fld-expandlabel.tailname"></a>`tailName` | `string` |  |
| <a name="fld-expandlabel.headname"></a>`headName` | `string` |  |

---

<sub>Generated by runedoc from lib/dot/dot\_attr\_sig.sml; do not edit.</sub>
