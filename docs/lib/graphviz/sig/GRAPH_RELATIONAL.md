# signature GRAPH_RELATIONAL

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_RELATIONAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_relational\_sig.sml](../../../../lib/graphviz/graph_relational_sig.sml) |

## Synopsis

```sml
signature GRAPH_RELATIONAL
structure GraphRelational :> GRAPH_RELATIONAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphRelational`](../str/GraphRelational.md) | Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency matrices, and focus/ego/centrality concentric rings. | [lib/graphviz/graph\_relational.sml](../../../../lib/graphviz/graph_relational.sml) |

Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted
chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency
matrices, and focus/ego/centrality concentric rings.

## Contents

[Types](#types) &middot;
[Defaults and entry points](#defaults-and-entry-points)

## Interface

<pre>
signature GRAPH_RELATIONAL =
sig
  datatype <a href="#type-relational_mode">relational_mode</a> =
      <a href="#con-arclinear">ArcLinear</a>
    | <a href="#con-chorddiagram">ChordDiagram</a>
    | <a href="#con-hiveplot">HivePlot</a>
    | <a href="#con-adjmatrix">AdjMatrix</a>
    | <a href="#con-focusconcentric">FocusConcentric</a>
  datatype <a href="#type-node_order">node_order</a> =
      <a href="#con-orderinput">OrderInput</a>
    | <a href="#con-orderdegree">OrderDegree</a>
    | <a href="#con-ordercommunity">OrderCommunity</a>
    | <a href="#con-orderrcm">OrderRcm</a>
    | <a href="#con-orderspectral">OrderSpectral</a>
    | <a href="#con-ordercustom">OrderCustom</a> of Graph.node_id -&gt; real
  datatype <a href="#type-linear_axis">linear_axis</a> =
      <a href="#con-linearhorizontal">LinearHorizontal</a>
    | <a href="#con-linearvertical">LinearVertical</a>
  datatype <a href="#type-arc_side">arc_side</a> =
      <a href="#con-arcabove">ArcAbove</a>
    | <a href="#con-arcbelow">ArcBelow</a>
    | <a href="#con-arcalternate">ArcAlternate</a>
    | <a href="#con-arcbydirection">ArcByDirection</a>
  datatype <a href="#type-hive_partition">hive_partition</a> =
      <a href="#con-hivebydegreerole">HiveByDegreeRole</a>
    | <a href="#con-hivebycommunity">HiveByCommunity</a>
    | <a href="#con-hivecustom">HiveCustom</a> of Graph.node_id -&gt; int
  datatype <a href="#type-focus_mode">focus_mode</a> =
      <a href="#con-focusego">FocusEgo</a> of Graph.node_id
    | <a href="#con-focuspagerank">FocusPageRank</a>
    | <a href="#con-focusdegree">FocusDegree</a>
    | <a href="#con-focusbetweenness">FocusBetweenness</a>
  type <a href="#type-chord_sector">chord_sector</a> = {
    <a href="#fld-chord_sector.node">node</a> : Graph.node_id,
    <a href="#fld-chord_sector.center">center</a> : Geom2d.point,
    <a href="#fld-chord_sector.innerradius">innerRadius</a> : real,
    <a href="#fld-chord_sector.outerradius">outerRadius</a> : real,
    <a href="#fld-chord_sector.startanglerad">startAngleRad</a> : real,
    <a href="#fld-chord_sector.endanglerad">endAngleRad</a> : real,
    <a href="#fld-chord_sector.totalweight">totalWeight</a> : real
  }
  type <a href="#type-chord_ribbon">chord_ribbon</a> = {
    <a href="#fld-chord_ribbon.edge">edge</a> : Graph.edge_id,
    <a href="#fld-chord_ribbon.src">src</a> : Graph.node_id,
    <a href="#fld-chord_ribbon.dst">dst</a> : Graph.node_id,
    <a href="#fld-chord_ribbon.weight">weight</a> : real,
    <a href="#fld-chord_ribbon.contours">contours</a> : Geom2d.segment list list
  }
  type <a href="#type-matrix_cell">matrix_cell</a> = {
    <a href="#fld-matrix_cell.rownode">rowNode</a> : Graph.node_id,
    <a href="#fld-matrix_cell.colnode">colNode</a> : Graph.node_id,
    <a href="#fld-matrix_cell.edge">edge</a> : Graph.edge_id,
    <a href="#fld-matrix_cell.weight">weight</a> : real,
    <a href="#fld-matrix_cell.box">box</a> : Geom2d.box
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : relational_mode,
    <a href="#fld-options.nodeorder">nodeOrder</a> : node_order,
    <a href="#fld-options.linearaxis">linearAxis</a> : linear_axis,
    <a href="#fld-options.arcside">arcSide</a> : arc_side,
    <a href="#fld-options.hivepartition">hivePartition</a> : hive_partition,
    <a href="#fld-options.focusmode">focusMode</a> : focus_mode,
    <a href="#fld-options.edgeweight">edgeWeight</a> : Graph.edge_id -&gt; real,
    <a href="#fld-options.nodemetric">nodeMetric</a> : (Graph.node_id -&gt; real) option,
    <a href="#fld-options.nodeseppt">nodeSepPt</a> : real,
    <a href="#fld-options.ringseppt">ringSepPt</a> : real,
    <a href="#fld-options.innerradiuspt">innerRadiusPt</a> : real,
    <a href="#fld-options.outerradiuspt">outerRadiusPt</a> : real,
    <a href="#fld-options.chordradiuspt">chordRadiusPt</a> : real,
    <a href="#fld-options.chordthicknesspt">chordThicknessPt</a> : real,
    <a href="#fld-options.chordgapdeg">chordGapDeg</a> : real,
    <a href="#fld-options.proportionalsectors">proportionalSectors</a> : bool,
    <a href="#fld-options.archeightratio">arcHeightRatio</a> : real,
    <a href="#fld-options.cellsizept">cellSizePt</a> : real,
    <a href="#fld-options.axisanglesdeg">axisAnglesDeg</a> : real list,
    <a href="#fld-options.focusrings">focusRings</a> : int,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.order">order</a> : Graph.node_id list,
    <a href="#fld-result.chordsectors">chordSectors</a> : chord_sector list,
    <a href="#fld-result.chordribbons">chordRibbons</a> : chord_ribbon list,
    <a href="#fld-result.matrixcells">matrixCells</a> : matrix_cell list,
    <a href="#fld-result.ringassignments">ringAssignments</a> : (Graph.node_id * int) list
  }
  val <a href="#val-defaultarcoptions">defaultArcOptions</a> : options
  val <a href="#val-defaultchordoptions">defaultChordOptions</a> : options
  val <a href="#val-defaulthiveoptions">defaultHiveOptions</a> : options
  val <a href="#val-defaultmatrixoptions">defaultMatrixOptions</a> : options
  val <a href="#val-defaultfocusoptions">defaultFocusOptions</a> : options
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-seriate">seriate</a> : node_order -&gt; ('n, 'e) Graph.t -&gt; Graph.node_id list
end
</pre>

## Types

### <a name="type-relational_mode"></a>`relational_mode`

```sml
datatype relational_mode =
    ArcLinear
  | ChordDiagram
  | HivePlot
  | AdjMatrix
  | FocusConcentric
```

Relational diagram layout family.

![Side-by-side comparison of arc linear, weighted chord, hive plot, and focus centrality ring layouts.](../fig/GRAPH_RELATIONAL-type-relational_mode.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [
      (0, 1, 2.0), (0, 2, 1.5), (1, 2, 1.0), (2, 3, 2.5),
      (3, 4, 1.0), (4, 5, 2.0), (5, 6, 1.5), (6, 7, 1.0),
      (4, 7, 1.5), (0, 4, 1.0)
    ]
  }
  val pal = #palette VizTheme.publication
  fun renderMode (titleStr, modeVal, ordVal, xOff, yOff) =
    let
      val opts : options = {
        mode = modeVal,
        nodeOrder = ordVal,
        linearAxis = LinearHorizontal,
        arcSide = ArcByDirection,
        hivePartition = HiveByCommunity,
        focusMode = FocusPageRank,
        edgeWeight = fn eid =>
          (case Graph.findEdge (g, eid) of SOME info => #data info | NONE => 1.0),
        nodeMetric = NONE,
        nodeSepPt = 10.0,
        ringSepPt = 28.0,
        innerRadiusPt = 24.0,
        outerRadiusPt = 92.0,
        chordRadiusPt = 68.0,
        chordThicknessPt = 10.0,
        chordGapDeg = 4.0,
        proportionalSectors = true,
        arcHeightRatio = 0.52,
        cellSizePt = 18.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0],
        focusRings = 3,
        defaultNodeSize = {width = 14.0, height = 14.0},
        nodeSize = fn _ => {width = 14.0, height = 14.0},
        limits = GraphVizLimits.defaultLimits
      }
      val res = layoutWithResult opts g
      val lay = GraphGeom.fitToBox ({minX = xOff, minY = yOff + 20.0, maxX = xOff + 185.0, maxY = yOff + 150.0}, {marginPt = 8.0, preserveAspect = true}) (#layout res)
      val sty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val eNodes = Vector.foldri (fn (idx, eg : GraphGeom.edge_geom, acc) =>
        let val col = Vector.sub (pal, idx mod Vector.length pal)
        in
          Draw.Stroke {
            contours = [#segments eg],
            style = sty,
            paint = Draw.Solid (Color.withAlpha 0.72 col)
          } :: acc
        end) [] (#edges lay)
      val nNodes = Vector.foldri (fn (idx, ng : GraphGeom.node_geom, acc) =>
        let val col = Vector.sub (pal, idx mod Vector.length pal)
        in
          GraphShape.render {
            shape = #shape ng,
            box = #box ng,
            fill = SOME (Draw.Solid col),
            stroke = SOME (Draw.Solid (Color.fromRgb8 (40, 58, 86))),
            strokeStyle = sty
          } :: acc
        end) [] (#nodes lay)
      val para = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } titleStr
      val lbl = Draw.Paragraph {
        origin = Geom2d.pt (xOff + 0.5 * (185.0 - #widthPt para), yOff + 2.0),
        paragraph = para,
        paint = Draw.Solid Color.black
      }
    in
      Draw.Group (lbl :: (eNodes @ nNodes))
    end
in
  {
    widthPt = 400.0,
    heightPt = 330.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderMode ("Arc Diagram (Community)", ArcLinear, OrderCommunity, 10.0, 6.0),
      renderMode ("Weighted Chord Diagram", ChordDiagram, OrderDegree, 205.0, 6.0),
      renderMode ("Hive Plot (3 Axes)", HivePlot, OrderDegree, 10.0, 168.0),
      renderMode ("Focus Centrality Rings", FocusConcentric, OrderDegree, 205.0, 168.0)
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arclinear"></a>`ArcLinear` |  | Linear node alignment with semicircular/Bezier arc edges. |
| <a name="con-chorddiagram"></a>`ChordDiagram` |  | Circular weighted-degree sectors connected by ribbon Bezier arcs. |
| <a name="con-hiveplot"></a>`HivePlot` |  | Radial multi-axis plot partitioned by structural node roles. |
| <a name="con-adjmatrix"></a>`AdjMatrix` |  | Seriated adjacency matrix cell layout. |
| <a name="con-focusconcentric"></a>`FocusConcentric` |  | Ego or centrality-tiered concentric ring layout. |

### <a name="type-node_order"></a>`node_order`

```sml
datatype node_order =
    OrderInput
  | OrderDegree
  | OrderCommunity
  | OrderRcm
  | OrderSpectral
  | OrderCustom of Graph.node_id -> real
```

Vertex ordering and seriation strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orderinput"></a>`OrderInput` |  | Ascending graph node identifier order. |
| <a name="con-orderdegree"></a>`OrderDegree` |  | Descending vertex weighted degree/strength. |
| <a name="con-ordercommunity"></a>`OrderCommunity` |  | Louvain community grouping ordered by intra-cluster degree. |
| <a name="con-orderrcm"></a>`OrderRcm` |  | Reverse Cuthill-McKee bandwidth-reducing seriation (`SparseLinAlg.rcmOrder`). |
| <a name="con-orderspectral"></a>`OrderSpectral` |  | Spectral Fiedler vector seriation (`SparseLinAlg.symEigenSmallest`). |
| <a name="con-ordercustom"></a>`OrderCustom` | `Graph.node_id -> real` | Ascending custom numeric key. |

### <a name="type-linear_axis"></a>`linear_axis`

```sml
datatype linear_axis =
    LinearHorizontal
  | LinearVertical
```

Axis direction for [`ArcLinear`](#con-arclinear) node placement.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linearhorizontal"></a>`LinearHorizontal` |  | Place nodes left-to-right along X. |
| <a name="con-linearvertical"></a>`LinearVertical` |  | Place nodes top-to-bottom along Y. |

### <a name="type-arc_side"></a>`arc_side`

```sml
datatype arc_side =
    ArcAbove
  | ArcBelow
  | ArcAlternate
  | ArcByDirection
```

Side on which [`ArcLinear`](#con-arclinear) curves bulge relative to the linear axis.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arcabove"></a>`ArcAbove` |  | All arcs bulge above (or left of) the axis. |
| <a name="con-arcbelow"></a>`ArcBelow` |  | All arcs bulge below (or right of) the axis. |
| <a name="con-arcalternate"></a>`ArcAlternate` |  | Even-indexed edges bulge above; odd-indexed bulge below. |
| <a name="con-arcbydirection"></a>`ArcByDirection` |  | Forward edges (`pos(src) < pos(dst)`) above; backward edges below. |

### <a name="type-hive_partition"></a>`hive_partition`

```sml
datatype hive_partition =
    HiveByDegreeRole
  | HiveByCommunity
  | HiveCustom of Graph.node_id -> int
```

Partition rule assigning nodes to radial axes in [`HivePlot`](#con-hiveplot).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hivebydegreerole"></a>`HiveByDegreeRole` |  | Partition nodes by degree quantiles across axes. |
| <a name="con-hivebycommunity"></a>`HiveByCommunity` |  | Partition nodes by Louvain community modulo axis count. |
| <a name="con-hivecustom"></a>`HiveCustom` | `Graph.node_id -> int` | User-supplied axis assignment `(0 .. k-1)`. |

### <a name="type-focus_mode"></a>`focus_mode`

```sml
datatype focus_mode =
    FocusEgo of Graph.node_id
  | FocusPageRank
  | FocusDegree
  | FocusBetweenness
```

Ring assignment rule for [`FocusConcentric`](#con-focusconcentric).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-focusego"></a>`FocusEgo` | `Graph.node_id` | Concentric BFS hop shells centered at the given ego node. |
| <a name="con-focuspagerank"></a>`FocusPageRank` |  | Concentric shells ordered by descending PageRank score. |
| <a name="con-focusdegree"></a>`FocusDegree` |  | Concentric shells ordered by descending degree. |
| <a name="con-focusbetweenness"></a>`FocusBetweenness` |  | Concentric shells ordered by descending Brandes betweenness. |

### <a name="type-chord_sector"></a>`chord_sector`

```sml
type chord_sector = {
  node : Graph.node_id,
  center : Geom2d.point,
  innerRadius : real,
  outerRadius : real,
  startAngleRad : real,
  endAngleRad : real,
  totalWeight : real
}
```

Outer arc sector geometry for [`ChordDiagram`](#con-chorddiagram) nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chord_sector.node"></a>`node` | `Graph.node_id` |  |
| <a name="fld-chord_sector.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-chord_sector.innerradius"></a>`innerRadius` | `real` |  |
| <a name="fld-chord_sector.outerradius"></a>`outerRadius` | `real` |  |
| <a name="fld-chord_sector.startanglerad"></a>`startAngleRad` | `real` |  |
| <a name="fld-chord_sector.endanglerad"></a>`endAngleRad` | `real` |  |
| <a name="fld-chord_sector.totalweight"></a>`totalWeight` | `real` |  |

### <a name="type-chord_ribbon"></a>`chord_ribbon`

```sml
type chord_ribbon = {
  edge : Graph.edge_id,
  src : Graph.node_id,
  dst : Graph.node_id,
  weight : real,
  contours : Geom2d.segment list list
}
```

Weighted Bezier ribbon connecting two sector sub-arcs in [`ChordDiagram`](#con-chorddiagram).

![Weighted ChordDiagram rendering proportional outer chordSectors and translucent Bezier chordRibbons.](../fig/GRAPH_RELATIONAL-type-chord_ribbon.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [
      (0, 1, 3.0), (0, 2, 2.0), (1, 3, 2.5),
      (2, 4, 2.0), (3, 5, 3.0), (4, 5, 1.5),
      (0, 4, 1.5), (1, 5, 1.2)
    ]
  }
  val opts : options = {
    mode = ChordDiagram,
    nodeOrder = OrderDegree,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn eid => (case Graph.findEdge (g, eid) of SOME info => #data info | NONE => 1.0),
    nodeMetric = NONE,
    nodeSepPt = 12.0,
    ringSepPt = 36.0,
    innerRadiusPt = 30.0,
    outerRadiusPt = 110.0,
    chordRadiusPt = 84.0,
    chordThicknessPt = 12.0,
    chordGapDeg = 5.0,
    proportionalSectors = true,
    arcHeightRatio = 0.55,
    cellSizePt = 18.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 14.0, height = 14.0},
    nodeSize = fn _ => {width = 14.0, height = 14.0},
    limits = GraphVizLimits.defaultLimits
  }
  val res = layoutWithResult opts g
  val pal = #palette VizTheme.publication
  fun sectorContours (cs : chord_sector) =
    let
      val cx = #x (#center cs) + 170.0
      val cy = #y (#center cs) + 124.0
      val a0 = #startAngleRad cs
      val a1 = #endAngleRad cs
      val rIn = #innerRadius cs
      val rOut = #outerRadius cs
      val k = 12
      val outerPts = List.tabulate (k + 1, fn i =>
        let val a = a0 + Real.fromInt i / Real.fromInt k * (a1 - a0)
        in Geom2d.pt (cx + rOut * Math.cos a, cy + rOut * Math.sin a) end)
      val innerPts = List.tabulate (k + 1, fn i =>
        let val a = a1 - Real.fromInt i / Real.fromInt k * (a1 - a0)
        in Geom2d.pt (cx + rIn * Math.cos a, cy + rIn * Math.sin a) end)
    in
      DrawPath.polygon (Vector.fromList (outerPts @ innerPts))
    end
  val ribNodes = List.map (fn (cr : chord_ribbon) =>
    let
      val col = Vector.sub (pal, (#src cr) mod Vector.length pal)
      val shifted = Draw.translate (170.0, 124.0) (
        Draw.FillAndStroke {
          contours = #contours cr,
          rule = Draw.NonZero,
          fill = Draw.Solid (Color.withAlpha 0.36 col),
          style = {widthPt = 0.6, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
          stroke = Draw.Solid (Color.withAlpha 0.72 col)
        })
    in
      shifted
    end) (#chordRibbons res)
  val secNodes = List.map (fn (cs : chord_sector) =>
    let val col = Vector.sub (pal, (#node cs) mod Vector.length pal)
    in
      Draw.FillAndStroke {
        contours = sectorContours cs,
        rule = Draw.NonZero,
        fill = Draw.Solid col,
        style = {widthPt = 0.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid Color.white
      }
    end) (#chordSectors res)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "Weighted Chord Ribbon Diagram"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (170.0 - 0.5 * #widthPt p, 8.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 340.0,
    heightPt = 236.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (ribNodes @ secNodes))
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chord_ribbon.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-chord_ribbon.src"></a>`src` | `Graph.node_id` |  |
| <a name="fld-chord_ribbon.dst"></a>`dst` | `Graph.node_id` |  |
| <a name="fld-chord_ribbon.weight"></a>`weight` | `real` |  |
| <a name="fld-chord_ribbon.contours"></a>`contours` | `Geom2d.segment list list` |  |

### <a name="type-matrix_cell"></a>`matrix_cell`

```sml
type matrix_cell = {
  rowNode : Graph.node_id,
  colNode : Graph.node_id,
  edge : Graph.edge_id,
  weight : real,
  box : Geom2d.box
}
```

Single occupied cell in an [`AdjMatrix`](#con-adjmatrix) layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix_cell.rownode"></a>`rowNode` | `Graph.node_id` |  |
| <a name="fld-matrix_cell.colnode"></a>`colNode` | `Graph.node_id` |  |
| <a name="fld-matrix_cell.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-matrix_cell.weight"></a>`weight` | `real` |  |
| <a name="fld-matrix_cell.box"></a>`box` | `Geom2d.box` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : relational_mode,
  nodeOrder : node_order,
  linearAxis : linear_axis,
  arcSide : arc_side,
  hivePartition : hive_partition,
  focusMode : focus_mode,
  edgeWeight : Graph.edge_id -> real,
  nodeMetric : (Graph.node_id -> real) option,
  nodeSepPt : real,
  ringSepPt : real,
  innerRadiusPt : real,
  outerRadiusPt : real,
  chordRadiusPt : real,
  chordThicknessPt : real,
  chordGapDeg : real,
  proportionalSectors : bool,
  arcHeightRatio : real,
  cellSizePt : real,
  axisAnglesDeg : real list,
  focusRings : int,
  defaultNodeSize : Geom2d.size,
  nodeSize : Graph.node_id -> Geom2d.size,
  limits : GraphVizLimits.limits
}
```

Configuration record for statistical relational graph layouts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `relational_mode` |  |
| <a name="fld-options.nodeorder"></a>`nodeOrder` | `node_order` |  |
| <a name="fld-options.linearaxis"></a>`linearAxis` | `linear_axis` |  |
| <a name="fld-options.arcside"></a>`arcSide` | `arc_side` |  |
| <a name="fld-options.hivepartition"></a>`hivePartition` | `hive_partition` |  |
| <a name="fld-options.focusmode"></a>`focusMode` | `focus_mode` |  |
| <a name="fld-options.edgeweight"></a>`edgeWeight` | `Graph.edge_id -> real` |  |
| <a name="fld-options.nodemetric"></a>`nodeMetric` | `(Graph.node_id -> real) option` |  |
| <a name="fld-options.nodeseppt"></a>`nodeSepPt` | `real` |  |
| <a name="fld-options.ringseppt"></a>`ringSepPt` | `real` |  |
| <a name="fld-options.innerradiuspt"></a>`innerRadiusPt` | `real` |  |
| <a name="fld-options.outerradiuspt"></a>`outerRadiusPt` | `real` |  |
| <a name="fld-options.chordradiuspt"></a>`chordRadiusPt` | `real` |  |
| <a name="fld-options.chordthicknesspt"></a>`chordThicknessPt` | `real` |  |
| <a name="fld-options.chordgapdeg"></a>`chordGapDeg` | `real` |  |
| <a name="fld-options.proportionalsectors"></a>`proportionalSectors` | `bool` |  |
| <a name="fld-options.archeightratio"></a>`arcHeightRatio` | `real` |  |
| <a name="fld-options.cellsizept"></a>`cellSizePt` | `real` |  |
| <a name="fld-options.axisanglesdeg"></a>`axisAnglesDeg` | `real list` |  |
| <a name="fld-options.focusrings"></a>`focusRings` | `int` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  order : Graph.node_id list,
  chordSectors : chord_sector list,
  chordRibbons : chord_ribbon list,
  matrixCells : matrix_cell list,
  ringAssignments : (Graph.node_id * int) list
}
```

Detailed relational layout result including node order, chord geometry, and matrix cells.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.order"></a>`order` | `Graph.node_id list` |  |
| <a name="fld-result.chordsectors"></a>`chordSectors` | `chord_sector list` |  |
| <a name="fld-result.chordribbons"></a>`chordRibbons` | `chord_ribbon list` |  |
| <a name="fld-result.matrixcells"></a>`matrixCells` | `matrix_cell list` |  |
| <a name="fld-result.ringassignments"></a>`ringAssignments` | `(Graph.node_id * int) list` |  |

## Defaults and entry points

### <a name="val-defaultarcoptions"></a>`defaultArcOptions`

```sml
val defaultArcOptions : options
```

Default [`ArcLinear`](#con-arclinear) options with [`OrderCommunity`](#con-ordercommunity) and [`ArcByDirection`](#con-arcbydirection).

**Example** `#mode defaultArcOptions = ArcLinear andalso (case #nodeOrder defaultArcOptions of OrderCommunity => true | _ => false)`

### <a name="val-defaultchordoptions"></a>`defaultChordOptions`

```sml
val defaultChordOptions : options
```

Default [`ChordDiagram`](#con-chorddiagram) options with degree-ordered proportional sectors and Bezier ribbons.

**Example** `#mode defaultChordOptions = ChordDiagram andalso #proportionalSectors defaultChordOptions`

### <a name="val-defaulthiveoptions"></a>`defaultHiveOptions`

```sml
val defaultHiveOptions : options
```

Default 3-axis [`HivePlot`](#con-hiveplot) options partitioned by structural degree role.

**Example** `#mode defaultHiveOptions = HivePlot andalso List.length (#axisAnglesDeg defaultHiveOptions) = 3`

### <a name="val-defaultmatrixoptions"></a>`defaultMatrixOptions`

```sml
val defaultMatrixOptions : options
```

Default [`AdjMatrix`](#con-adjmatrix) options using [`OrderRcm`](#con-orderrcm) Reverse Cuthill-McKee seriation.

![Adjacency matrix seriation comparing unsorted OrderInput against Reverse Cuthill-McKee (OrderRcm).](../fig/GRAPH_RELATIONAL-val-defaultmatrixoptions.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [
      (0, 5, 1.0), (5, 2, 1.0), (2, 7, 1.0), (7, 1, 1.0),
      (1, 6, 1.0), (6, 3, 1.0), (3, 4, 1.0), (0, 2, 1.0), (5, 7, 1.0)
    ]
  }
  fun mkOpts ord : options = {
    mode = AdjMatrix,
    nodeOrder = ord,
    linearAxis = LinearHorizontal,
    arcSide = ArcByDirection,
    hivePartition = HiveByDegreeRole,
    focusMode = FocusPageRank,
    edgeWeight = fn _ => 1.0,
    nodeMetric = NONE,
    nodeSepPt = 10.0,
    ringSepPt = 24.0,
    innerRadiusPt = 20.0,
    outerRadiusPt = 80.0,
    chordRadiusPt = 60.0,
    chordThicknessPt = 10.0,
    chordGapDeg = 4.0,
    proportionalSectors = true,
    arcHeightRatio = 0.5,
    cellSizePt = 16.0,
    axisAnglesDeg = [~90.0, 30.0, 150.0],
    focusRings = 3,
    defaultNodeSize = {width = 14.0, height = 14.0},
    nodeSize = fn _ => {width = 14.0, height = 14.0},
    limits = GraphVizLimits.defaultLimits
  }
  val rIn = layoutWithResult (mkOpts OrderInput) g
  val rRcm = layoutWithResult (mkOpts OrderRcm) g
  fun drawMatrix (xOff, title, res : result, col) =
    let
      val gridBox = {minX = xOff, minY = 28.0, maxX = xOff + 128.0, maxY = 156.0}
      val bg = Draw.FillAndStroke {
        contours = DrawPath.rect gridBox, rule = Draw.NonZero,
        fill = Draw.Solid (Color.fromRgb8 (248, 250, 253)),
        style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (Color.fromRgb8 (190, 200, 215))
      }
      val cells = List.map (fn (mc : matrix_cell) =>
        let
          val b0 = #box mc
          val b = {minX = #minX b0 + xOff, minY = #minY b0 + 28.0, maxX = #maxX b0 + xOff, maxY = #maxY b0 + 28.0}
        in
          Draw.Fill {
            contours = DrawPath.roundedRect (b, 2.0, 2.0),
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }
        end) (#matrixCells res)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (xOff + 64.0 - 0.5 * #widthPt p, 8.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: bg :: cells)
    end
in
  {
    widthPt = 336.0,
    heightPt = 172.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawMatrix (24.0, "OrderInput (Scattered)", rIn, Color.fromRgb8 (145, 160, 180)),
      drawMatrix (184.0, "OrderRcm (Banded)", rRcm, Color.fromRgb8 (40, 110, 175))
    ]
  }
end
```

</details>

**Example** `#mode defaultMatrixOptions = AdjMatrix andalso (case #nodeOrder defaultMatrixOptions of OrderRcm => true | _ => false)`

### <a name="val-defaultfocusoptions"></a>`defaultFocusOptions`

```sml
val defaultFocusOptions : options
```

Default [`FocusConcentric`](#con-focusconcentric) options ordered by descending PageRank centrality.

**Example** `#mode defaultFocusOptions = FocusConcentric andalso #focusMode defaultFocusOptions = FocusPageRank`

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` computes a 2D relational layout for `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing focus node, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultArcOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` computes the 2D relational layout together with seriation order, chord ribbons, matrix cells, and ring indices.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing focus node, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (0, 2, ())]} val r = layoutWithResult defaultChordOptions g in List.length (#chordSectors r) = 3 andalso List.length (#chordRibbons r) = 3 end`

### <a name="val-seriate"></a>`seriate`

```sml
val seriate : node_order -> ('n, 'e) Graph.t -> Graph.node_id list
```

`seriate ord g` computes the vertex seriation order for `g` under strategy `ord`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `g` exceeds limits or weights are invalid.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (1, 2, ()), (2, 3, ())]} in List.length (seriate OrderRcm g) = 4 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_relational\_sig.sml; do not edit.</sub>
