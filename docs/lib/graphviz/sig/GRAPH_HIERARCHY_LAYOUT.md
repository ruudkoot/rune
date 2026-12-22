# signature GRAPH_HIERARCHY_LAYOUT

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_HIERARCHY_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_hierarchy\_layout\_sig.sml](../../../../lib/graphviz/graph_hierarchy_layout_sig.sml) |

## Synopsis

```sml
signature GRAPH_HIERARCHY_LAYOUT
structure GraphHierarchyLayout :> GRAPH_HIERARCHY_LAYOUT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphHierarchyLayout`](../str/GraphHierarchyLayout.md) | Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle packing, osage clustered arrays, and elk.disco component rectangle packing. | [lib/graphviz/graph\_hierarchy\_layout.sml](../../../../lib/graphviz/graph_hierarchy_layout.sml) |

Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice
treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle
packing, osage clustered arrays, and elk.disco component rectangle packing.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Layout entry points](#layout-entry-points) &middot;
[Standalone rectangle and component packing](#standalone-rectangle-and-component-packing)

## Interface

<pre>
signature GRAPH_HIERARCHY_LAYOUT =
sig
  datatype <a href="#type-hierarchy_mode">hierarchy_mode</a> =
      <a href="#con-treemapsquarified">TreemapSquarified</a>
    | <a href="#con-treemapstrip">TreemapStrip</a>
    | <a href="#con-treemapsliceanddice">TreemapSliceAndDice</a>
    | <a href="#con-partitionsunburst">PartitionSunburst</a>
    | <a href="#con-partitionicicle">PartitionIcicle</a>
    | <a href="#con-circlepack">CirclePack</a>
    | <a href="#con-osagecluster">OsageCluster</a>
    | <a href="#con-discopacking">DiscoPacking</a>
  datatype <a href="#type-icicle_orientation">icicle_orientation</a> =
      <a href="#con-topdown">TopDown</a>
    | <a href="#con-bottomup">BottomUp</a>
    | <a href="#con-leftright">LeftRight</a>
    | <a href="#con-rightleft">RightLeft</a>
  datatype <a href="#type-pack_strategy">pack_strategy</a> =
      <a href="#con-packskyline">PackSkyline</a>
    | <a href="#con-packguillotine">PackGuillotine</a>
    | <a href="#con-packaspectoptimal">PackAspectOptimal</a>
  type <a href="#type-sector_geom">sector_geom</a> = {
    <a href="#fld-sector_geom.cluster">cluster</a> : GraphHierarchy.cluster_id option,
    <a href="#fld-sector_geom.node">node</a> : Graph.node_id option,
    <a href="#fld-sector_geom.center">center</a> : Geom2d.point,
    <a href="#fld-sector_geom.innerradius">innerRadius</a> : real,
    <a href="#fld-sector_geom.outerradius">outerRadius</a> : real,
    <a href="#fld-sector_geom.startanglerad">startAngleRad</a> : real,
    <a href="#fld-sector_geom.endanglerad">endAngleRad</a> : real,
    <a href="#fld-sector_geom.depth">depth</a> : int
  }
  type <a href="#type-circle_geom">circle_geom</a> = {
    <a href="#fld-circle_geom.cluster">cluster</a> : GraphHierarchy.cluster_id option,
    <a href="#fld-circle_geom.node">node</a> : Graph.node_id option,
    <a href="#fld-circle_geom.center">center</a> : Geom2d.point,
    <a href="#fld-circle_geom.radius">radius</a> : real,
    <a href="#fld-circle_geom.depth">depth</a> : int
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : hierarchy_mode,
    <a href="#fld-options.orientation">orientation</a> : icicle_orientation,
    <a href="#fld-options.packstrategy">packStrategy</a> : pack_strategy,
    <a href="#fld-options.bounds">bounds</a> : Geom2d.box,
    <a href="#fld-options.paddingpt">paddingPt</a> : real,
    <a href="#fld-options.gappt">gapPt</a> : real,
    <a href="#fld-options.innerradiuspt">innerRadiusPt</a> : real,
    <a href="#fld-options.ringwidthpt">ringWidthPt</a> : real,
    <a href="#fld-options.startangledeg">startAngleDeg</a> : real,
    <a href="#fld-options.sweepdeg">sweepDeg</a> : real,
    <a href="#fld-options.targetaspect">targetAspect</a> : real,
    <a href="#fld-options.clusterweight">clusterWeight</a> : (GraphHierarchy.cluster_id -&gt; real) option,
    <a href="#fld-options.nodeweight">nodeWeight</a> : Graph.node_id -&gt; real,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.sectors">sectors</a> : sector_geom list,
    <a href="#fld-result.circles">circles</a> : circle_geom list,
    <a href="#fld-result.maxdepth">maxDepth</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-defaultsunburstoptions">defaultSunburstOptions</a> : options
  val <a href="#val-defaulticicleoptions">defaultIcicleOptions</a> : options
  val <a href="#val-defaultcirclepackoptions">defaultCirclePackOptions</a> : options
  val <a href="#val-defaultosageoptions">defaultOsageOptions</a> : options
  val <a href="#val-defaultdiscooptions">defaultDiscoOptions</a> : options
  val <a href="#val-layouthierarchy">layoutHierarchy</a> : options -&gt; GraphHierarchy.t -&gt; GraphGeom.layout
  val <a href="#val-layouthierarchywithresult">layoutHierarchyWithResult</a> : options -&gt; GraphHierarchy.t -&gt; result
  val <a href="#val-layoutwithhierarchy">layoutWithHierarchy</a> : options -&gt; ('n, 'e) Graph.t * GraphHierarchy.t -&gt; GraphGeom.layout
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-packrects">packRects</a> : pack_strategy -&gt; {<a href="#fld-packrects.gappt">gapPt</a> : real, <a href="#fld-packrects.targetaspect">targetAspect</a> : real} -&gt; (int * Geom2d.size) list -&gt; (int * Geom2d.box) list * Geom2d.size
  val <a href="#val-packlayouts">packLayouts</a> : pack_strategy -&gt; {<a href="#fld-packlayouts.gappt">gapPt</a> : real, <a href="#fld-packlayouts.targetaspect">targetAspect</a> : real} -&gt; GraphGeom.layout list -&gt; GraphGeom.layout
end
</pre>

## Types

### <a name="type-hierarchy_mode"></a>`hierarchy_mode`

```sml
datatype hierarchy_mode =
    TreemapSquarified
  | TreemapStrip
  | TreemapSliceAndDice
  | PartitionSunburst
  | PartitionIcicle
  | CirclePack
  | OsageCluster
  | DiscoPacking
```

Space-filling or hierarchical packing algorithm.

![Comparison of squarified treemap, radial sunburst, linear icicle, and Wang-Collins circle packing.](../fig/GRAPH_HIERARCHY_LAYOUT-type-hierarchy_mode.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2] | 1 => [3, 4] | 2 => [5, 6] | _ => [],
    nodeCluster = fn u => 3 + (u mod 4),
    clusterCount = 7,
    nodeCount = 8
  }
  fun wt (cid : GraphHierarchy.cluster_id) =
    case cid of 3 => 4.0 | 4 => 2.0 | 5 => 3.0 | 6 => 1.0 | _ => 1.0
  fun renderOne (titleStr, modeVal, xOff, yOff) =
    let
      val opts : options = {
        mode = modeVal,
        orientation = TopDown,
        packStrategy = PackSkyline,
        bounds = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0},
        paddingPt = 4.0,
        gapPt = 3.0,
        innerRadiusPt = 16.0,
        ringWidthPt = 22.0,
        startAngleDeg = ~90.0,
        sweepDeg = 360.0,
        targetAspect = 1.25,
        clusterWeight = SOME wt,
        nodeWeight = fn _ => 1.0,
        defaultNodeSize = {width = 20.0, height = 20.0},
        nodeSize = fn _ => {width = 20.0, height = 20.0},
        limits = GraphVizLimits.defaultLimits
      }
      val res = layoutHierarchyWithResult opts h
      val lay = GraphGeom.fitToBox ({minX = xOff, minY = yOff + 20.0, maxX = xOff + 185.0, maxY = yOff + 150.0}, {marginPt = 8.0, preserveAspect = true}) (#layout res)
      val sty = {widthPt = 1.0, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val pal = #palette VizTheme.publication
      val cNodes = Vector.foldri (fn (idx, cg : GraphGeom.cluster_geom, acc) =>
        let
          val col = Vector.sub (pal, idx mod Vector.length pal)
          val fill = Color.withAlpha 0.16 col
          val rectN = Draw.FillAndStroke {
            contours = DrawPath.rect (#box cg), rule = Draw.NonZero,
            fill = Draw.Solid fill, style = sty, stroke = Draw.Solid col
          }
        in
          rectN :: acc
        end) [] (#clusters lay)
      val nNodes = Vector.foldri (fn (idx, ng : GraphGeom.node_geom, acc) =>
        let
          val col = Vector.sub (pal, idx mod Vector.length pal)
        in
          GraphShape.render {
            shape = #shape ng,
            box = #box ng,
            fill = SOME (Draw.Solid (Color.withAlpha 0.65 col)),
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
      Draw.Group (lbl :: (cNodes @ nNodes))
    end
in
  {
    widthPt = 400.0,
    heightPt = 330.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderOne ("Squarified Treemap", TreemapSquarified, 10.0, 6.0),
      renderOne ("Radial Sunburst", PartitionSunburst, 205.0, 6.0),
      renderOne ("Linear Icicle", PartitionIcicle, 10.0, 168.0),
      renderOne ("Circle Packing", CirclePack, 205.0, 168.0)
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-treemapsquarified"></a>`TreemapSquarified` |  | Bruls-Huizing-van Wijk squarified treemap (`patchwork`). |
| <a name="con-treemapstrip"></a>`TreemapStrip` |  | Strip treemap optimizing mean row aspect ratio. |
| <a name="con-treemapsliceanddice"></a>`TreemapSliceAndDice` |  | Alternating horizontal/vertical slice-and-dice treemap. |
| <a name="con-partitionsunburst"></a>`PartitionSunburst` |  | Radial concentric ring partition (`ggraph` sunburst). |
| <a name="con-partitionicicle"></a>`PartitionIcicle` |  | Linear band partition (`ggraph` icicle). |
| <a name="con-circlepack"></a>`CirclePack` |  | Wang-Collins front-chain hierarchical circle packing. |
| <a name="con-osagecluster"></a>`OsageCluster` |  | Graphviz `osage` clustered grid array packing. |
| <a name="con-discopacking"></a>`DiscoPacking` |  | Eclipse elk.disco connected-component rectangle packing. |

### <a name="type-icicle_orientation"></a>`icicle_orientation`

```sml
datatype icicle_orientation =
    TopDown
  | BottomUp
  | LeftRight
  | RightLeft
```

Growth direction for [`PartitionIcicle`](#con-partitionicicle) layouts.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-topdown"></a>`TopDown` |  |  |
| <a name="con-bottomup"></a>`BottomUp` |  |  |
| <a name="con-leftright"></a>`LeftRight` |  |  |
| <a name="con-rightleft"></a>`RightLeft` |  |  |

### <a name="type-pack_strategy"></a>`pack_strategy`

```sml
datatype pack_strategy =
    PackSkyline
  | PackGuillotine
  | PackAspectOptimal
```

Rectangle bin-packing heuristic for [`DiscoPacking`](#con-discopacking) and [`packRects`](#val-packrects).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-packskyline"></a>`PackSkyline` |  | Skyline bottom-left strip packing. |
| <a name="con-packguillotine"></a>`PackGuillotine` |  | Guillotine best-short-side-fit free-rectangle splitting. |
| <a name="con-packaspectoptimal"></a>`PackAspectOptimal` |  | Width-searched strip packing minimizing deviation from `targetAspect`. |

### <a name="type-sector_geom"></a>`sector_geom`

```sml
type sector_geom = {
  cluster : GraphHierarchy.cluster_id option,
  node : Graph.node_id option,
  center : Geom2d.point,
  innerRadius : real,
  outerRadius : real,
  startAngleRad : real,
  endAngleRad : real,
  depth : int
}
```

Radial sector geometry emitted for [`PartitionSunburst`](#con-partitionsunburst) nodes and clusters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sector_geom.cluster"></a>`cluster` | `GraphHierarchy.cluster_id option` |  |
| <a name="fld-sector_geom.node"></a>`node` | `Graph.node_id option` |  |
| <a name="fld-sector_geom.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-sector_geom.innerradius"></a>`innerRadius` | `real` |  |
| <a name="fld-sector_geom.outerradius"></a>`outerRadius` | `real` |  |
| <a name="fld-sector_geom.startanglerad"></a>`startAngleRad` | `real` |  |
| <a name="fld-sector_geom.endanglerad"></a>`endAngleRad` | `real` |  |
| <a name="fld-sector_geom.depth"></a>`depth` | `int` |  |

### <a name="type-circle_geom"></a>`circle_geom`

```sml
type circle_geom = {
  cluster : GraphHierarchy.cluster_id option,
  node : Graph.node_id option,
  center : Geom2d.point,
  radius : real,
  depth : int
}
```

Circle geometry emitted for [`CirclePack`](#con-circlepack) nodes and clusters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-circle_geom.cluster"></a>`cluster` | `GraphHierarchy.cluster_id option` |  |
| <a name="fld-circle_geom.node"></a>`node` | `Graph.node_id option` |  |
| <a name="fld-circle_geom.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-circle_geom.radius"></a>`radius` | `real` |  |
| <a name="fld-circle_geom.depth"></a>`depth` | `int` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : hierarchy_mode,
  orientation : icicle_orientation,
  packStrategy : pack_strategy,
  bounds : Geom2d.box,
  paddingPt : real,
  gapPt : real,
  innerRadiusPt : real,
  ringWidthPt : real,
  startAngleDeg : real,
  sweepDeg : real,
  targetAspect : real,
  clusterWeight : (GraphHierarchy.cluster_id -> real) option,
  nodeWeight : Graph.node_id -> real,
  defaultNodeSize : Geom2d.size,
  nodeSize : Graph.node_id -> Geom2d.size,
  limits : GraphVizLimits.limits
}
```

Configuration record controlling space-filling, partition, and packing layouts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `hierarchy_mode` |  |
| <a name="fld-options.orientation"></a>`orientation` | `icicle_orientation` |  |
| <a name="fld-options.packstrategy"></a>`packStrategy` | `pack_strategy` |  |
| <a name="fld-options.bounds"></a>`bounds` | `Geom2d.box` |  |
| <a name="fld-options.paddingpt"></a>`paddingPt` | `real` |  |
| <a name="fld-options.gappt"></a>`gapPt` | `real` |  |
| <a name="fld-options.innerradiuspt"></a>`innerRadiusPt` | `real` |  |
| <a name="fld-options.ringwidthpt"></a>`ringWidthPt` | `real` |  |
| <a name="fld-options.startangledeg"></a>`startAngleDeg` | `real` |  |
| <a name="fld-options.sweepdeg"></a>`sweepDeg` | `real` |  |
| <a name="fld-options.targetaspect"></a>`targetAspect` | `real` |  |
| <a name="fld-options.clusterweight"></a>`clusterWeight` | `(GraphHierarchy.cluster_id -> real) option` |  |
| <a name="fld-options.nodeweight"></a>`nodeWeight` | `Graph.node_id -> real` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  sectors : sector_geom list,
  circles : circle_geom list,
  maxDepth : int
}
```

Detailed hierarchy layout result including radial sectors and packed circles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.sectors"></a>`sectors` | `sector_geom list` |  |
| <a name="fld-result.circles"></a>`circles` | `circle_geom list` |  |
| <a name="fld-result.maxdepth"></a>`maxDepth` | `int` |  |

## Defaults

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default squarified treemap options inside a 400 x 300 pt canvas.

**Example** `#mode defaultOptions = TreemapSquarified`

### <a name="val-defaultsunburstoptions"></a>`defaultSunburstOptions`

```sml
val defaultSunburstOptions : options
```

Default sunburst radial partition options with 360-degree sweep.

**Example** `#mode defaultSunburstOptions = PartitionSunburst`

### <a name="val-defaulticicleoptions"></a>`defaultIcicleOptions`

```sml
val defaultIcicleOptions : options
```

Default linear icicle partition options in [`TopDown`](#con-topdown) orientation.

**Example** `#mode defaultIcicleOptions = PartitionIcicle`

### <a name="val-defaultcirclepackoptions"></a>`defaultCirclePackOptions`

```sml
val defaultCirclePackOptions : options
```

Default Wang-Collins circle packing options.

**Example** `#mode defaultCirclePackOptions = CirclePack`

### <a name="val-defaultosageoptions"></a>`defaultOsageOptions`

```sml
val defaultOsageOptions : options
```

Default `osage` clustered array packing options.

![Graphviz osage clustered array packing (OsageCluster) with nested clusters and routed edges.](../fig/GRAPH_HIERARCHY_LAYOUT-val-defaultosageoptions.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (4, 5, ()), (6, 7, ()), (2, 3, ()), (5, 6, ())]
  }
  val h = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2, 3] | _ => [],
    nodeCluster = fn u => if u < 3 then 1 else if u < 6 then 2 else 3,
    clusterCount = 4,
    nodeCount = 8
  }
  val rawLay = layoutWithHierarchy defaultOsageOptions (g, h)
  val lay = GraphGeom.fitToBox ({minX = 16.0, minY = 26.0, maxX = 344.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
  val pal = #palette VizTheme.publication
  val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val cNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
    if #cluster cg = 0 then acc
    else
      let val col = Vector.sub (pal, (#cluster cg) mod Vector.length pal)
      in
        Draw.FillAndStroke {
          contours = DrawPath.roundedRect (#box cg, 5.0, 5.0),
          rule = Draw.NonZero,
          fill = Draw.Solid (Color.withAlpha 0.14 col),
          style = sty,
          stroke = Draw.Solid col
        } :: acc
      end) [] (#clusters lay)
  val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 100, 125))} :: acc) [] (#edges lay)
  val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = GraphShape.RoundedBox, box = #box ng,
      fill = SOME (Draw.Solid Color.white),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = sty
    } :: acc) [] (#nodes lay)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "Osage Clustered Array Packing"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 360.0,
    heightPt = 186.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (cNodes @ eNodes @ nNodes))
  }
end
```

</details>

**Example** `#mode defaultOsageOptions = OsageCluster`

### <a name="val-defaultdiscooptions"></a>`defaultDiscoOptions`

```sml
val defaultDiscoOptions : options
```

Default elk.disco connected-component rectangle packing options.

![DiscoPacking packing multiple disconnected components of varying sizes into a compact aspect-balanced frame.](../fig/GRAPH_HIERARCHY_LAYOUT-val-defaultdiscooptions.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = List.tabulate (12, fn i => i),
    edges = [
      (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()), (0, 2, ()),
      (4, 5, ()), (5, 6, ()), (6, 4, ()),
      (7, 8, ()), (8, 9, ()),
      (10, 11, ())
    ]
  }
  val rawLay = layout defaultDiscoOptions g
  val lay = GraphGeom.fitToBox ({minX = 16.0, minY = 26.0, maxX = 344.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
  val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val pal = #palette VizTheme.publication
  val cNodes = Vector.foldri (fn (idx, cg : GraphGeom.cluster_geom, acc) =>
    let val col = Vector.sub (pal, idx mod Vector.length pal)
    in
      Draw.FillAndStroke {
        contours = DrawPath.roundedRect (#box cg, 4.0, 4.0),
        rule = Draw.NonZero,
        fill = Draw.Solid (Color.withAlpha 0.12 col),
        style = sty,
        stroke = Draw.Solid col
      } :: acc
    end) [] (#clusters lay)
  val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (70, 95, 130))} :: acc) [] (#edges lay)
  val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = GraphShape.Circle, box = #box ng,
      fill = SOME (Draw.Solid Color.white),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = sty
    } :: acc) [] (#nodes lay)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "elk.disco Component Rectangle Packing"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 360.0,
    heightPt = 182.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (cNodes @ eNodes @ nNodes))
  }
end
```

</details>

**Example** `#mode defaultDiscoOptions = DiscoPacking`

## Layout entry points

### <a name="val-layouthierarchy"></a>`layoutHierarchy`

```sml
val layoutHierarchy : options -> GraphHierarchy.t -> GraphGeom.layout
```

`layoutHierarchy opts h` lays out hierarchy `h` without graph edges.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val h = GraphHierarchy.flat 4 val lay = layoutHierarchy defaultOptions h in Vector.length (#nodes lay) = 4 end`

### <a name="val-layouthierarchywithresult"></a>`layoutHierarchyWithResult`

```sml
val layoutHierarchyWithResult : options -> GraphHierarchy.t -> result
```

`layoutHierarchyWithResult opts h` lays out `h` and returns sectors, circles, and max depth.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val h = GraphHierarchy.flat 3 val r = layoutHierarchyWithResult defaultCirclePackOptions h in List.length (#circles r) >= 3 end`

### <a name="val-layoutwithhierarchy"></a>`layoutWithHierarchy`

```sml
val layoutWithHierarchy : options -> ('n, 'e) Graph.t * GraphHierarchy.t -> GraphGeom.layout
```

`layoutWithHierarchy opts (g, h)` lays out graph `g` using cluster tree `h` and routes all edges of `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, node mismatch, or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val h = GraphHierarchy.flat 3 val lay = layoutWithHierarchy defaultOptions (g, h) in Vector.length (#edges lay) = 2 end`

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` derives a cluster/community hierarchy from `g` automatically and computes the layout.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (2, 3, ())]} val lay = layout defaultDiscoOptions g in Vector.length (#nodes lay) = 4 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` derives a hierarchy from `g` and returns the detailed [`result`](#type-result).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val r = layoutWithResult defaultSunburstOptions g in not (List.null (#sectors r)) end`

## Standalone rectangle and component packing

### <a name="val-packrects"></a>`packRects`

```sml
val packRects : pack_strategy -> {gapPt : real, targetAspect : real} -> (int * Geom2d.size) list -> (int * Geom2d.box) list * Geom2d.size
```

`packRects strategy cfg rects` packs `(id, size)` rectangles with zero overlap and returns placed boxes and total size.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative sizes, negative `gapPt`, or non-positive `targetAspect`.

**Example** `let val (placed, tot) = packRects PackSkyline {gapPt = 4.0, targetAspect = 1.0} [(0, {width = 30.0, height = 20.0}), (1, {width = 25.0, height = 20.0})] in List.length placed = 2 andalso #width tot >= 30.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packrects.gappt"></a>`gapPt` | `real` |  |
| <a name="fld-packrects.targetaspect"></a>`targetAspect` | `real` |  |

### <a name="val-packlayouts"></a>`packLayouts`

```sml
val packLayouts : pack_strategy -> {gapPt : real, targetAspect : real} -> GraphGeom.layout list -> GraphGeom.layout
```

`packLayouts strategy cfg lays` translates and packs a list of component [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout)s into one combined layout.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative `gapPt` or non-positive `targetAspect`.

**Example** `let val l0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val l1 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 1, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val comb = packLayouts PackAspectOptimal {gapPt = 6.0, targetAspect = 1.0} [l0, l1] in Vector.length (#nodes comb) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packlayouts.gappt"></a>`gapPt` | `real` |  |
| <a name="fld-packlayouts.targetaspect"></a>`targetAspect` | `real` |  |

---

<sub>Generated by runedoc from lib/graphviz/graph\_hierarchy\_layout\_sig.sml; do not edit.</sub>
