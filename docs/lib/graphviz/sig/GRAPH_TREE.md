# signature GRAPH_TREE

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_TREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_tree\_sig.sml](../../../../lib/graphviz/graph_tree_sig.sml) |

## Synopsis

```sml
signature GRAPH_TREE
structure GraphTree :> GRAPH_TREE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphTree`](../str/GraphTree.md) | Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon, and cactus layouts handling forests and cyclic graphs via spanning-tree extraction without call-stack recursion. | [lib/graphviz/graph\_tree.sml](../../../../lib/graphviz/graph_tree.sml) |

Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon,
and cactus layouts handling forests and cyclic graphs via spanning-tree
extraction without call-stack recursion.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Layout entry points](#layout-entry-points)

## Interface

<pre>
signature GRAPH_TREE =
sig
  datatype <a href="#type-tree_mode">tree_mode</a> =
      <a href="#con-tidyreingoldtilford">TidyReingoldTilford</a>
    | <a href="#con-dendrogram">Dendrogram</a>
    | <a href="#con-radialtwopi">RadialTwopi</a>
    | <a href="#con-radialtidy">RadialTidy</a>
    | <a href="#con-phylogramrectangular">PhylogramRectangular</a>
    | <a href="#con-phylogramcircular">PhylogramCircular</a>
    | <a href="#con-balloon">Balloon</a>
    | <a href="#con-cactusgroup">CactusGroup</a>
  datatype <a href="#type-orientation">orientation</a> =
      <a href="#con-topdown">TopDown</a>
    | <a href="#con-bottomup">BottomUp</a>
    | <a href="#con-leftright">LeftRight</a>
    | <a href="#con-rightleft">RightLeft</a>
  datatype <a href="#type-edge_routing">edge_routing</a> =
      <a href="#con-routestraight">RouteStraight</a>
    | <a href="#con-routeorthogonalelbow">RouteOrthogonalElbow</a>
    | <a href="#con-routecurved">RouteCurved</a>
    | <a href="#con-routeradialarc">RouteRadialArc</a>
  datatype <a href="#type-non_tree_policy">non_tree_policy</a> =
      <a href="#con-spanningbfs">SpanningBfs</a>
    | <a href="#con-spanningdfs">SpanningDfs</a>
    | <a href="#con-stricttree">StrictTree</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : tree_mode,
    <a href="#fld-options.orientation">orientation</a> : orientation,
    <a href="#fld-options.edgerouting">edgeRouting</a> : edge_routing,
    <a href="#fld-options.nontreepolicy">nonTreePolicy</a> : non_tree_policy,
    <a href="#fld-options.root">root</a> : Graph.node_id option,
    <a href="#fld-options.compact">compact</a> : bool,
    <a href="#fld-options.alignleaves">alignLeaves</a> : bool,
    <a href="#fld-options.siblingseppt">siblingSepPt</a> : real,
    <a href="#fld-options.subtreeseppt">subtreeSepPt</a> : real,
    <a href="#fld-options.levelseppt">levelSepPt</a> : real,
    <a href="#fld-options.ringseppt">ringSepPt</a> : real,
    <a href="#fld-options.componentgappt">componentGapPt</a> : real,
    <a href="#fld-options.startangledeg">startAngleDeg</a> : real,
    <a href="#fld-options.sweepdeg">sweepDeg</a> : real,
    <a href="#fld-options.defaultnodesize">defaultNodeSize</a> : Geom2d.size,
    <a href="#fld-options.defaultnodeshape">defaultNodeShape</a> : GraphShape.t,
    <a href="#fld-options.nodesize">nodeSize</a> : Graph.node_id -&gt; Geom2d.size,
    <a href="#fld-options.nodeshape">nodeShape</a> : Graph.node_id -&gt; GraphShape.t,
    <a href="#fld-options.edgelength">edgeLength</a> : Graph.edge_id -&gt; real,
    <a href="#fld-options.nodeheight">nodeHeight</a> : Graph.node_id -&gt; real option,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-result">result</a> = {
    <a href="#fld-result.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-result.roots">roots</a> : Graph.node_id list,
    <a href="#fld-result.treeedges">treeEdges</a> : Graph.edge_id list,
    <a href="#fld-result.nontreeedges">nonTreeEdges</a> : Graph.edge_id list,
    <a href="#fld-result.maxdepth">maxDepth</a> : int,
    <a href="#fld-result.componentcount">componentCount</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-defaultdendrogramoptions">defaultDendrogramOptions</a> : options
  val <a href="#val-defaultradialoptions">defaultRadialOptions</a> : options
  val <a href="#val-defaultballoonoptions">defaultBalloonOptions</a> : options
  val <a href="#val-defaultcactusoptions">defaultCactusOptions</a> : options
  val <a href="#val-layout">layout</a> : options -&gt; ('n, 'e) Graph.t -&gt; GraphGeom.layout
  val <a href="#val-layoutwithresult">layoutWithResult</a> : options -&gt; ('n, 'e) Graph.t -&gt; result
  val <a href="#val-layouthierarchy">layoutHierarchy</a> : options -&gt; GraphHierarchy.t -&gt; GraphGeom.layout
  val <a href="#val-layouthierarchywithresult">layoutHierarchyWithResult</a> : options -&gt; GraphHierarchy.t -&gt; result
end
</pre>

## Types

### <a name="type-tree_mode"></a>`tree_mode`

```sml
datatype tree_mode =
    TidyReingoldTilford
  | Dendrogram
  | RadialTwopi
  | RadialTidy
  | PhylogramRectangular
  | PhylogramCircular
  | Balloon
  | CactusGroup
```

Tree layout family covering tidy trees, dendrograms, radial, phylograms, balloon, and cactus.

![Side-by-side comparison of Reingold-Tilford tidy, radial twopi, and balloon tree layouts.](../fig/GRAPH_TREE-type-tree_mode.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ()),
             (2, 5, ()), (2, 6, ()), (5, 7, ()), (5, 8, ())]
  }
  fun renderMode (titleStr, modeVal, xOff) =
    let
      val opts : options = {
        mode = modeVal,
        orientation = TopDown,
        edgeRouting = RouteStraight,
        nonTreePolicy = SpanningBfs,
        root = SOME 0,
        compact = false,
        alignLeaves = true,
        siblingSepPt = 14.0,
        subtreeSepPt = 18.0,
        levelSepPt = 28.0,
        ringSepPt = 34.0,
        componentGapPt = 24.0,
        startAngleDeg = ~90.0,
        sweepDeg = 360.0,
        defaultNodeSize = {width = 18.0, height = 14.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 18.0, height = 14.0},
        nodeShape = fn _ => GraphShape.Circle,
        edgeLength = fn _ => 1.0,
        nodeHeight = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val rawLay = layout opts g
      val lay = GraphGeom.fitToBox ({minX = xOff, minY = 26.0, maxX = xOff + 145.0, maxY = 176.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
      val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val eNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (80, 102, 134))} :: acc) [] (#edges lay)
      val nNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng,
          box = #box ng,
          fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
          strokeStyle = sty
        } :: acc) [] (#nodes lay)
      val para = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } titleStr
      val lbl = Draw.Paragraph {
        origin = Geom2d.pt (xOff + 0.5 * (145.0 - #widthPt para), 6.0),
        paragraph = para,
        paint = Draw.Solid Color.black
      }
    in
      Draw.Group (lbl :: eNodes @ nNodes)
    end
in
  {
    widthPt = 470.0,
    heightPt = 190.0,
    background = SOME Color.white,
    root = Draw.Group [
      renderMode ("Tidy (Reingold-Tilford)", TidyReingoldTilford, 8.0),
      renderMode ("Radial (twopi)", RadialTwopi, 162.0),
      renderMode ("Balloon", Balloon, 316.0)
    ]
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tidyreingoldtilford"></a>`TidyReingoldTilford` |  | Buchheim-Juenger-Leipert O(n) tidy tree with variable node sizes. |
| <a name="con-dendrogram"></a>`Dendrogram` |  | Hierarchical dendrogram with aligned leaves and branch heights. |
| <a name="con-radialtwopi"></a>`RadialTwopi` |  | Graphviz twopi concentric distance shells with sector allocation. |
| <a name="con-radialtidy"></a>`RadialTidy` |  | Size-aware radial Reingold-Tilford tree layout. |
| <a name="con-phylogramrectangular"></a>`PhylogramRectangular` |  | Rectangular cladogram or phylogram with accumulated branch lengths. |
| <a name="con-phylogramcircular"></a>`PhylogramCircular` |  | Circular phylogram with radial branches and concentric arcs. |
| <a name="con-balloon"></a>`Balloon` |  | Subtree-enclosing tangent orbit balloon layout. |
| <a name="con-cactusgroup"></a>`CactusGroup` |  | Non-overlapping external-tangent circular cactus tree. |

### <a name="type-orientation"></a>`orientation`

```sml
datatype orientation =
    TopDown
  | BottomUp
  | LeftRight
  | RightLeft
```

Primary growth direction for rectangular tree and dendrogram layouts.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-topdown"></a>`TopDown` |  | Root at top (`minY`), children downward. |
| <a name="con-bottomup"></a>`BottomUp` |  | Root at bottom (`maxY`), children upward. |
| <a name="con-leftright"></a>`LeftRight` |  | Root at left (`minX`), children rightward. |
| <a name="con-rightleft"></a>`RightLeft` |  | Root at right (`maxX`), children leftward. |

### <a name="type-edge_routing"></a>`edge_routing`

```sml
datatype edge_routing =
    RouteStraight
  | RouteOrthogonalElbow
  | RouteCurved
  | RouteRadialArc
```

Edge geometry style emitted for tree and non-tree edges.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-routestraight"></a>`RouteStraight` |  | Straight clipped segments between parent and child boundaries. |
| <a name="con-routeorthogonalelbow"></a>`RouteOrthogonalElbow` |  | Axis-aligned elbow connectors typical of dendrograms and phylograms. |
| <a name="con-routecurved"></a>`RouteCurved` |  | Smooth cubic Bezier tree branches along the primary growth axis. |
| <a name="con-routeradialarc"></a>`RouteRadialArc` |  | Radial spokes paired with concentric circular arcs where applicable. |

### <a name="type-non_tree_policy"></a>`non_tree_policy`

```sml
datatype non_tree_policy =
    SpanningBfs
  | SpanningDfs
  | StrictTree
```

Policy when the input graph contains cycles or multi-parent DAG edges.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-spanningbfs"></a>`SpanningBfs` |  | Extract a breadth-first spanning forest and route non-tree chords directly. |
| <a name="con-spanningdfs"></a>`SpanningDfs` |  | Extract a depth-first spanning forest and route non-tree chords directly. |
| <a name="con-stricttree"></a>`StrictTree` |  | Require an acyclic tree/forest and raise `InvalidArgument` on cycles. |

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : tree_mode,
  orientation : orientation,
  edgeRouting : edge_routing,
  nonTreePolicy : non_tree_policy,
  root : Graph.node_id option,
  compact : bool,
  alignLeaves : bool,
  siblingSepPt : real,
  subtreeSepPt : real,
  levelSepPt : real,
  ringSepPt : real,
  componentGapPt : real,
  startAngleDeg : real,
  sweepDeg : real,
  defaultNodeSize : Geom2d.size,
  defaultNodeShape : GraphShape.t,
  nodeSize : Graph.node_id -> Geom2d.size,
  nodeShape : Graph.node_id -> GraphShape.t,
  edgeLength : Graph.edge_id -> real,
  nodeHeight : Graph.node_id -> real option,
  limits : GraphVizLimits.limits
}
```

Configuration record controlling tree layout algorithm, spacing, and sizing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `tree_mode` |  |
| <a name="fld-options.orientation"></a>`orientation` | `orientation` |  |
| <a name="fld-options.edgerouting"></a>`edgeRouting` | `edge_routing` |  |
| <a name="fld-options.nontreepolicy"></a>`nonTreePolicy` | `non_tree_policy` |  |
| <a name="fld-options.root"></a>`root` | `Graph.node_id option` |  |
| <a name="fld-options.compact"></a>`compact` | `bool` |  |
| <a name="fld-options.alignleaves"></a>`alignLeaves` | `bool` |  |
| <a name="fld-options.siblingseppt"></a>`siblingSepPt` | `real` |  |
| <a name="fld-options.subtreeseppt"></a>`subtreeSepPt` | `real` |  |
| <a name="fld-options.levelseppt"></a>`levelSepPt` | `real` |  |
| <a name="fld-options.ringseppt"></a>`ringSepPt` | `real` |  |
| <a name="fld-options.componentgappt"></a>`componentGapPt` | `real` |  |
| <a name="fld-options.startangledeg"></a>`startAngleDeg` | `real` |  |
| <a name="fld-options.sweepdeg"></a>`sweepDeg` | `real` |  |
| <a name="fld-options.defaultnodesize"></a>`defaultNodeSize` | `Geom2d.size` |  |
| <a name="fld-options.defaultnodeshape"></a>`defaultNodeShape` | `GraphShape.t` |  |
| <a name="fld-options.nodesize"></a>`nodeSize` | `Graph.node_id -> Geom2d.size` |  |
| <a name="fld-options.nodeshape"></a>`nodeShape` | `Graph.node_id -> GraphShape.t` |  |
| <a name="fld-options.edgelength"></a>`edgeLength` | `Graph.edge_id -> real` |  |
| <a name="fld-options.nodeheight"></a>`nodeHeight` | `Graph.node_id -> real option` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-result"></a>`result`

```sml
type result = {
  layout : GraphGeom.layout,
  roots : Graph.node_id list,
  treeEdges : Graph.edge_id list,
  nonTreeEdges : Graph.edge_id list,
  maxDepth : int,
  componentCount : int
}
```

Detailed tree layout result including selected roots, spanning edges, and depth.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-result.roots"></a>`roots` | `Graph.node_id list` |  |
| <a name="fld-result.treeedges"></a>`treeEdges` | `Graph.edge_id list` |  |
| <a name="fld-result.nontreeedges"></a>`nonTreeEdges` | `Graph.edge_id list` |  |
| <a name="fld-result.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-result.componentcount"></a>`componentCount` | `int` |  |

## Defaults

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default tidy tree options: [`TidyReingoldTilford`](#con-tidyreingoldtilford), [`TopDown`](#con-topdown), [`SpanningBfs`](#con-spanningbfs).

**Example** `#mode defaultOptions = TidyReingoldTilford andalso #orientation defaultOptions = TopDown`

### <a name="val-defaultdendrogramoptions"></a>`defaultDendrogramOptions`

```sml
val defaultDendrogramOptions : options
```

Default dendrogram options with [`Dendrogram`](#con-dendrogram), [`RouteOrthogonalElbow`](#con-routeorthogonalelbow), and `alignLeaves = true`.

![Hierarchical Dendrogram of a weighted merge tree with aligned leaves and orthogonal elbow connectors.](../fig/GRAPH_TREE-val-defaultdendrogramoptions.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val h = GraphHierarchy.fromDendrogram {
    leafCount = 6,
    merges = [
      {left = 0, right = 1, height = 1.0},
      {left = 2, right = 3, height = 1.6},
      {left = 4, right = 5, height = 2.2},
      {left = 6, right = 7, height = 3.2},
      {left = 9, right = 8, height = 4.6}
    ]
  }
  val rawLay = layoutHierarchy defaultDendrogramOptions h
  val lay = GraphGeom.fitToBox ({minX = 24.0, minY = 26.0, maxX = 336.0, maxY = 172.0}, {marginPt = 8.0, preserveAspect = true}) rawLay
  val sty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (65, 95, 140))} :: acc) [] (#edges lay)
  val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
    GraphShape.render {
      shape = GraphShape.Circle, box = #box ng,
      fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = sty
    } :: acc) [] (#nodes lay)
  val p = FontLayout.layoutParagraph {
    book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
    lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
    wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
  } "Hierarchical Dendrogram (Elbow Routing)"
  val lbl = Draw.Paragraph {origin = Geom2d.pt (180.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
in
  {
    widthPt = 360.0,
    heightPt = 182.0,
    background = SOME Color.white,
    root = Draw.Group (lbl :: (es @ ns))
  }
end
```

</details>

**Example** `#mode defaultDendrogramOptions = Dendrogram andalso #alignLeaves defaultDendrogramOptions`

### <a name="val-defaultradialoptions"></a>`defaultRadialOptions`

```sml
val defaultRadialOptions : options
```

Default radial `twopi` options with full 360-degree sweep and concentric shells.

**Example** `#mode defaultRadialOptions = RadialTwopi andalso Real.== (#sweepDeg defaultRadialOptions, 360.0)`

### <a name="val-defaultballoonoptions"></a>`defaultBalloonOptions`

```sml
val defaultBalloonOptions : options
```

Default balloon tree options with circular nodes and straight clipped branches.

**Example** `#mode defaultBalloonOptions = Balloon`

### <a name="val-defaultcactusoptions"></a>`defaultCactusOptions`

```sml
val defaultCactusOptions : options
```

Default cactus group tree options with non-overlapping tangent circular subtrees.

![Comparison of PhylogramCircular and CactusGroup external-tangent circular tree layouts.](../fig/GRAPH_TREE-val-defaultcactusoptions.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (1, 4, ()), (1, 5, ()), (2, 6, ()), (2, 7, ()), (3, 8, ()), (3, 9, ())]
  }
  val phyloOpts : options = {
    mode = PhylogramCircular,
    orientation = TopDown,
    edgeRouting = RouteRadialArc,
    nonTreePolicy = SpanningBfs,
    root = SOME 0,
    compact = false,
    alignLeaves = true,
    siblingSepPt = 14.0,
    subtreeSepPt = 18.0,
    levelSepPt = 28.0,
    ringSepPt = 32.0,
    componentGapPt = 24.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    defaultNodeSize = {width = 14.0, height = 14.0},
    defaultNodeShape = GraphShape.Circle,
    nodeSize = fn _ => {width = 14.0, height = 14.0},
    nodeShape = fn _ => GraphShape.Circle,
    edgeLength = fn eid => 1.0 + 0.35 * Real.fromInt (eid mod 3),
    nodeHeight = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }
  val lPhylo = layout phyloOpts g
  val lCactus = layout defaultCactusOptions g
  fun drawOne (px, title, lay0 : GraphGeom.layout, fillCol, strokeCol) =
    let
      val lay = GraphGeom.fitToBox ({minX = px, minY = 26.0, maxX = px + 184.0, maxY = 178.0}, {marginPt = 8.0, preserveAspect = true}) lay0
      val sty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = sty, paint = Draw.Solid (Color.fromRgb8 (85, 105, 135))} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle, box = #box ng,
          fill = SOME (Draw.Solid fillCol), stroke = SOME (Draw.Solid strokeCol), strokeStyle = sty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (px + 92.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 398.0,
    heightPt = 188.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawOne (10.0, "Circular Phylogram", lPhylo, Color.fromRgb8 (230, 240, 255), Color.fromRgb8 (40, 80, 145)),
      drawOne (204.0, "Cactus Tangent Tree", lCactus, Color.fromRgb8 (230, 248, 236), Color.fromRgb8 (35, 125, 70))
    ]
  }
end
```

</details>

**Example** `#mode defaultCactusOptions = CactusGroup`

## Layout entry points

### <a name="val-layout"></a>`layout`

```sml
val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout
```

`layout opts g` computes a 2D tree or forest layout for `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing `root`, exceeded limits, or cycles under [`StrictTree`](#con-stricttree).

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (0, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end`

### <a name="val-layoutwithresult"></a>`layoutWithResult`

```sml
val layoutWithResult : options -> ('n, 'e) Graph.t -> result
```

`layoutWithResult opts g` computes a 2D tree layout together with roots, spanning edges, and depth.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options, missing `root`, exceeded limits, or cycles under [`StrictTree`](#con-stricttree).

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (2, 3, ())]} val r = layoutWithResult defaultOptions g in #componentCount r = 2 andalso List.length (#roots r) = 2 end`

### <a name="val-layouthierarchy"></a>`layoutHierarchy`

```sml
val layoutHierarchy : options -> GraphHierarchy.t -> GraphGeom.layout
```

`layoutHierarchy opts h` lays out a [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t) cluster or dendrogram tree directly.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val h = GraphHierarchy.fromDendrogram {leafCount = 3, merges = [{left = 0, right = 1, height = 1.0}, {left = 3, right = 2, height = 2.0}]} val lay = layoutHierarchy defaultDendrogramOptions h in Vector.length (#nodes lay) = 5 end`

### <a name="val-layouthierarchywithresult"></a>`layoutHierarchyWithResult`

```sml
val layoutHierarchyWithResult : options -> GraphHierarchy.t -> result
```

`layoutHierarchyWithResult opts h` lays out `h` and returns structural root, edge, and depth metadata.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val h = GraphHierarchy.flat 3 val r = layoutHierarchyWithResult defaultOptions h in #componentCount r = 1 andalso #maxDepth r = 1 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_tree\_sig.sml; do not edit.</sub>
