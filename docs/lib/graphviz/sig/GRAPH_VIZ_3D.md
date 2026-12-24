# signature GRAPH_VIZ_3D

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_VIZ_3D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graphviz\_3d\_sig.sml](../../../../lib/graphviz/graphviz_3d_sig.sml) |

## Synopsis

```sml
signature GRAPH_VIZ_3D
structure GraphViz3d :> GRAPH_VIZ_3D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphViz3d`](../str/GraphViz3d.md) | 3D graph visualization supporting 3D Fruchterman-Reingold, 3D Stress Majorization, 3D Multilevel, and Spherical layouts lowered to Draw3d.scene3d with BspExactVector / DepthSortPainter / rasterizeZBuffer, Billboard3d labels, Tagged3d picking, and VizFigure.panel bridging (M19). | [lib/graphviz/graphviz\_3d.sml](../../../../lib/graphviz/graphviz_3d.sml) |

3D graph visualization supporting 3D Fruchterman-Reingold, 3D Stress
Majorization, 3D Multilevel, and Spherical layouts lowered to Draw3d.scene3d
with BspExactVector / DepthSortPainter / rasterizeZBuffer, Billboard3d
labels, Tagged3d picking, and VizFigure.panel bridging.

## Contents

[Types](#types) &middot;
[Defaults and constructors](#defaults-and-constructors) &middot;
[Modifiers](#modifiers) &middot;
[Layout, compilation, picking, and rendering](#layout-compilation-picking-and-rendering)

## Interface

<pre>
signature GRAPH_VIZ_3D =
sig
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-forcefr3d">ForceFr3d</a>
    | <a href="#con-stressmajorization3d">StressMajorization3d</a>
    | <a href="#con-multilevel3d">Multilevel3d</a>
    | <a href="#con-spherical3d">Spherical3d</a>
  type <a href="#type-camera_config">camera_config</a> = {
    <a href="#fld-camera_config.azimuthdeg">azimuthDeg</a> : real,
    <a href="#fld-camera_config.elevationdeg">elevationDeg</a> : real,
    <a href="#fld-camera_config.distance">distance</a> : real,
    <a href="#fld-camera_config.fovydeg">fovYDeg</a> : real
  }
  datatype <a href="#type-hit_target3d">hit_target3d</a> =
      <a href="#con-hitnode3d">HitNode3d</a> of Graph.node_id
    | <a href="#con-hitedge3d">HitEdge3d</a> of Graph.edge_id
  type <a href="#type-compiled3d">compiled3d</a> = {
    <a href="#fld-compiled3d.scene3d">scene3d</a> : Draw3d.scene3d,
    <a href="#fld-compiled3d.scene">scene</a> : Draw.scene,
    <a href="#fld-compiled3d.layout">layout</a> : GraphGeom.layout3d,
    <a href="#fld-compiled3d.viewboxpt">viewBoxPt</a> : Geom2d.box,
    <a href="#fld-compiled3d.hits">hits</a> : (int * hit_target3d) vector
  }
  type ('n, 'e) <a href="#type-diagram3d">diagram3d</a>
  val <a href="#val-defaultcamera">defaultCamera</a> : camera_config
  val <a href="#val-diagram3d">diagram3d</a> : ('n, 'e) Graph.t -&gt; ('n, 'e) diagram3d
  val <a href="#val-withalgorithm">withAlgorithm</a> : algorithm -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withhsr">withHsr</a> : Draw3d.hsr_mode -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withcamera">withCamera</a> : camera_config -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withtheme">withTheme</a> : GraphTheme.t -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withtitle">withTitle</a> : string -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withsizept">withSizePt</a> : real * real -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withnodecolor">withNodeColor</a> : (Graph.node_id * 'n -&gt; Color.t) -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withnoderadius">withNodeRadius</a> : (Graph.node_id * 'n -&gt; real) -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withnodelabel">withNodeLabel</a> : (Graph.node_id * 'n -&gt; string option) -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withedgecolor">withEdgeColor</a> : (Graph.edge_id * 'e -&gt; Color.t) -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withedgewidth">withEdgeWidth</a> : (Graph.edge_id * 'e -&gt; real) -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withseed">withSeed</a> : Word64.word -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withiterations">withIterations</a> : int -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-withlimits">withLimits</a> : GraphVizLimits.limits -&gt; ('n, 'e) diagram3d -&gt; ('n, 'e) diagram3d
  val <a href="#val-layout3d">layout3d</a> : ('n, 'e) diagram3d -&gt; GraphGeom.layout3d
  val <a href="#val-toscene3d">toScene3d</a> : FontBook.t -&gt; ('n, 'e) diagram3d -&gt; Draw3d.scene3d
  val <a href="#val-compile">compile</a> : FontBook.t -&gt; ('n, 'e) diagram3d -&gt; compiled3d
  val <a href="#val-hittest3d">hitTest3d</a> : compiled3d * Geom2d.point * real -&gt; hit_target3d list
  val <a href="#val-topanel3d">toPanel3d</a> : ('n, 'e) diagram3d -&gt; VizFigure.panel
  val <a href="#val-extractpanels3d">extractPanels3d</a> : VizFigure.compiled -&gt; compiled3d list
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; ('n, 'e) diagram3d -&gt; Draw.scene
  val <a href="#val-toimage">toImage</a> : FontBook.t * {<a href="#fld-toimage.dpi">dpi</a> : real, <a href="#fld-toimage.supersample">supersample</a> : int} -&gt; ('n, 'e) diagram3d -&gt; Image.t
end
</pre>

## Types

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    ForceFr3d
  | StressMajorization3d
  | Multilevel3d
  | Spherical3d
```

3D graph layout algorithm.

![Side-by-side 3D graph layouts comparing StressMajorization3d on a triangular prism and ForceFr3d on a bipartite cube via toPanel3d.](../fig/GRAPH_VIZ_3D-type-algorithm.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val gPrism = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (4, 5, ()), (5, 3, ()), (0, 3, ()), (1, 4, ()), (2, 5, ())]
  }
  val gK33 = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 3, ()), (0, 4, ()), (0, 5, ()), (1, 3, ()), (1, 4, ()), (1, 5, ()), (2, 3, ()), (2, 4, ()), (2, 5, ())]
  }
  val dStress =
    withSizePt (184.0, 156.0) (
      withTitle "StressMajorization3d" (
        withAlgorithm StressMajorization3d (
          withNodeColor (fn (u, _) => Vector.sub (#palette VizTheme.publication, u mod 3)) (
            diagram3d gPrism))))
  val dFr =
    withSizePt (184.0, 156.0) (
      withTitle "ForceFr3d (K3,3)" (
        withAlgorithm ForceFr3d (
          withTheme GraphTheme.dark (
            withNodeColor (fn (u, _) => if u < 3 then Color.fromRgb8 (100, 195, 255) else Color.fromRgb8 (255, 165, 95)) (
              diagram3d gK33)))))
in
  VizFigure.toDraw book
    (VizFigure.row 10.0 [VizFigure.single (toPanel3d dStress), VizFigure.single (toPanel3d dFr)])
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-forcefr3d"></a>`ForceFr3d` |  | 3D Fruchterman-Reingold spring-electrical layout with cooling. |
| <a name="con-stressmajorization3d"></a>`StressMajorization3d` |  | 3D Gansner-Koren-North stress majorization via `SparseKrylov.cg`. |
| <a name="con-multilevel3d"></a>`Multilevel3d` |  | Coarsened multilevel 3D layout via GraphCommunity.coarsen. |
| <a name="con-spherical3d"></a>`Spherical3d` |  | Geodesic Fibonacci-sphere embedding with neighbor smoothing. |

### <a name="type-camera_config"></a>`camera_config`

```sml
type camera_config = {
  azimuthDeg : real,
  elevationDeg : real,
  distance : real,
  fovYDeg : real
}
```

Orbit camera configuration in spherical coordinates around the graph centroid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-camera_config.azimuthdeg"></a>`azimuthDeg` | `real` |  |
| <a name="fld-camera_config.elevationdeg"></a>`elevationDeg` | `real` |  |
| <a name="fld-camera_config.distance"></a>`distance` | `real` |  |
| <a name="fld-camera_config.fovydeg"></a>`fovYDeg` | `real` |  |

### <a name="type-hit_target3d"></a>`hit_target3d`

```sml
datatype hit_target3d =
    HitNode3d of Graph.node_id
  | HitEdge3d of Graph.edge_id
```

Semantic picking target propagated from [`Draw3d.Tagged3d`](../../draw/sig/DRAW3D.md#con-tagged3d) to 2D [`Draw.hitTest`](../../draw/sig/DRAW.md#val-hittest).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hitnode3d"></a>`HitNode3d` | `Graph.node_id` |  |
| <a name="con-hitedge3d"></a>`HitEdge3d` | `Graph.edge_id` |  |

### <a name="type-compiled3d"></a>`compiled3d`

```sml
type compiled3d = {
  scene3d : Draw3d.scene3d,
  scene : Draw.scene,
  layout : GraphGeom.layout3d,
  viewBoxPt : Geom2d.box,
  hits : (int * hit_target3d) vector
}
```

Compiled 3D graph containing both [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) and projected 2D [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

![3D cube-octahedron graph rendered via GraphViz3d with Spherical3d layout, BspExactVector projection, and Billboard3d labels.](../fig/GRAPH_VIZ_3D-type-compiled3d.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = ["0", "1", "2", "3", "4", "5", "6", "7"],
    edges = [
      (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
      (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 4, ()),
      (0, 4, ()), (1, 5, ()), (2, 6, ()), (3, 7, ())
    ]
  }
  val d3 =
    withSizePt (360.0, 240.0) (
      withTitle "3D Cube Graph (Spherical + BSP)" (
        withAlgorithm Spherical3d (
          withNodeLabel (fn (_, s) => SOME ("$v_{" ^ s ^ "}$")) (
            diagram3d g))))
in
  toDraw book d3
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compiled3d.scene3d"></a>`scene3d` | `Draw3d.scene3d` |  |
| <a name="fld-compiled3d.scene"></a>`scene` | `Draw.scene` |  |
| <a name="fld-compiled3d.layout"></a>`layout` | `GraphGeom.layout3d` |  |
| <a name="fld-compiled3d.viewboxpt"></a>`viewBoxPt` | `Geom2d.box` |  |
| <a name="fld-compiled3d.hits"></a>`hits` | `(int * hit_target3d) vector` |  |

### <a name="type-diagram3d"></a>`diagram3d`

```sml
type ('n, 'e) diagram3d
```

Immutable fluent 3D graph diagram builder.

## Defaults and constructors

### <a name="val-defaultcamera"></a>`defaultCamera`

```sml
val defaultCamera : camera_config
```

Default 3D orbit camera (`azimuthDeg = 38.0`, `elevationDeg = 24.0`, `distance = 4.2`, `fovYDeg = 42.0`).

**Example** `Real.== (#distance defaultCamera, 4.2)`

### <a name="val-diagram3d"></a>`diagram3d`

```sml
val diagram3d : ('n, 'e) Graph.t -> ('n, 'e) diagram3d
```

`diagram3d g` wraps immutable graph `g` in a default 3D graph diagram builder.

**Example** `Vector.length (#nodes (layout3d (diagram3d (Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]})))) = 2`

## Modifiers

### <a name="val-withalgorithm"></a>`withAlgorithm`

```sml
val withAlgorithm : algorithm -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withAlgorithm alg d` selects 3D layout algorithm `alg`.

### <a name="val-withhsr"></a>`withHsr`

```sml
val withHsr : Draw3d.hsr_mode -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withHsr mode d` selects [`Draw3d.hsr_mode`](../../draw/sig/DRAW3D.md#type-hsr_mode) (`BspExactVector` or `DepthSortPainter`).

### <a name="val-withcamera"></a>`withCamera`

```sml
val withCamera : camera_config -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withCamera cam d` sets orbit camera configuration `cam`.

### <a name="val-withtheme"></a>`withTheme`

```sml
val withTheme : GraphTheme.t -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withTheme th d` applies [`GraphTheme.t`](../sig/GRAPH_THEME.md#type-t) `th` for colors and typography.

### <a name="val-withtitle"></a>`withTitle`

```sml
val withTitle : string -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withTitle title d` sets an optional centered diagram title.

### <a name="val-withsizept"></a>`withSizePt`

```sml
val withSizePt : real * real -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withSizePt (w, h) d` sets the viewport dimensions `(w, h)` in points.

### <a name="val-withnodecolor"></a>`withNodeColor`

```sml
val withNodeColor : (Graph.node_id * 'n -> Color.t) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withNodeColor f d` sets node color callback `f (nodeId, nodeData)`.

### <a name="val-withnoderadius"></a>`withNodeRadius`

```sml
val withNodeRadius : (Graph.node_id * 'n -> real) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withNodeRadius f d` sets node marker radius callback `f (nodeId, nodeData)` in points.

### <a name="val-withnodelabel"></a>`withNodeLabel`

```sml
val withNodeLabel : (Graph.node_id * 'n -> string option) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withNodeLabel f d` sets optional `Billboard3d` label callback `f (nodeId, nodeData)`.

### <a name="val-withedgecolor"></a>`withEdgeColor`

```sml
val withEdgeColor : (Graph.edge_id * 'e -> Color.t) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withEdgeColor f d` sets 3D edge color callback `f (edgeId, edgeData)`.

### <a name="val-withedgewidth"></a>`withEdgeWidth`

```sml
val withEdgeWidth : (Graph.edge_id * 'e -> real) -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withEdgeWidth f d` sets 3D edge stroke width callback `f (edgeId, edgeData)` in points.

### <a name="val-withseed"></a>`withSeed`

```sml
val withSeed : Word64.word -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withSeed s d` sets the deterministic PRNG seed for 3D layout initialization.

### <a name="val-withiterations"></a>`withIterations`

```sml
val withIterations : int -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withIterations k d` sets the maximum solver iteration count `k`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : GraphVizLimits.limits -> ('n, 'e) diagram3d -> ('n, 'e) diagram3d
```

`withLimits lim d` attaches [`GraphVizLimits.limits`](../sig/GRAPHVIZ_LIMITS.md#type-limits) `lim` to `d`.

## Layout, compilation, picking, and rendering

### <a name="val-layout3d"></a>`layout3d`

```sml
val layout3d : ('n, 'e) diagram3d -> GraphGeom.layout3d
```

`layout3d d` computes the resolved [`GraphGeom.layout3d`](../sig/GRAPH_GEOM.md#type-layout3d) for `d`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val l = layout3d (withAlgorithm StressMajorization3d (diagram3d g)) in Vector.length (#nodes l) = 3 andalso Vector.length (#edges l) = 2 end`

### <a name="val-toscene3d"></a>`toScene3d`

```sml
val toScene3d : FontBook.t -> ('n, 'e) diagram3d -> Draw3d.scene3d
```

`toScene3d book d` lowers `d` into a [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) with `Tagged3d` and `Billboard3d` nodes.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val sc = toScene3d (FontBook.default ()) (diagram3d g) in Real.== (#widthPt sc, 360.0) end`

### <a name="val-compile"></a>`compile`

```sml
val compile : FontBook.t -> ('n, 'e) diagram3d -> compiled3d
```

`compile book d` lays out, projects via [`Draw3d.projectTo2d`](../../draw/sig/DRAW3D.md#val-projectto2d), and indexes semantic 3D hit targets.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val c = compile (FontBook.default ()) (diagram3d g) in Vector.length (#hits c) >= 2 end`

### <a name="val-hittest3d"></a>`hitTest3d`

```sml
val hitTest3d : compiled3d * Geom2d.point * real -> hit_target3d list
```

`hitTest3d (comp, pt, tolPt)` returns semantic 3D targets hit at screen point `pt` within `tolPt`.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val c = compile (FontBook.default ()) (diagram3d g) in List.length (hitTest3d (c, Geom2d.pt (~999.0, ~999.0), 1.0)) = 0 end`

### <a name="val-topanel3d"></a>`toPanel3d`

```sml
val toPanel3d : ('n, 'e) diagram3d -> VizFigure.panel
```

`toPanel3d d` wraps 3D diagram `d` as a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) composable with 2D plots and graphs.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel3d (diagram3d g))) in Vector.length (#panels comp) = 1 end`

### <a name="val-extractpanels3d"></a>`extractPanels3d`

```sml
val extractPanels3d : VizFigure.compiled -> compiled3d list
```

`extractPanels3d comp` extracts all [`GraphViz3d`](../str/GraphViz3d.md) [`compiled3d`](#type-compiled3d) payloads from a [`VizFigure.compiled`](../../viz/sig/VIZ_FIGURE.md#type-compiled).

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel3d (diagram3d g))) in List.length (extractPanels3d comp) = 1 end`

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> ('n, 'e) diagram3d -> Draw.scene
```

`toDraw book d` projects `d` to a 2D [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) via [`Draw3d.projectTo2d`](../../draw/sig/DRAW3D.md#val-projectto2d).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val sc = toDraw (FontBook.default ()) (diagram3d g) in #widthPt sc > 0.0 end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : FontBook.t * {dpi : real, supersample : int} -> ('n, 'e) diagram3d -> Image.t
```

`toImage (book, cfg) d` renders `d` directly into an [`Image.t`](../../image/sig/IMAGE.md#type-t) via [`Draw3d.rasterizeZBuffer`](../../draw/sig/DRAW3D.md#val-rasterizezbuffer).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid limits or [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) on invalid dimensions/DPI.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]} val img = toImage (FontBook.default (), {dpi = 72.0, supersample = 1}) (withSizePt (40.0, 40.0) (diagram3d g)) in Image.width img = 40 andalso Image.height img = 40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toimage.dpi"></a>`dpi` | `real` |  |
| <a name="fld-toimage.supersample"></a>`supersample` | `int` |  |

---

<sub>Generated by runedoc from lib/graphviz/graphviz\_3d\_sig.sml; do not edit.</sub>
