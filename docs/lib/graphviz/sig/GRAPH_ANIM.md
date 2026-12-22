# signature GRAPH_ANIM

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_ANIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_anim\_sig.sml](../../../../lib/graphviz/graph_anim_sig.sml) |

## Synopsis

```sml
signature GRAPH_ANIM
structure GraphAnim :> GRAPH_ANIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphAnim`](../str/GraphAnim.md) | Pure layout animation, easing curves, arc-length-resampled edge curve morphing, GraphDynamic temporal interpolation, Oklab style blending, and dirty-rect computation for DrawRaster.clipRectPx (M19). | [lib/graphviz/graph\_anim.sml](../../../../lib/graphviz/graph_anim.sml) |

Pure layout animation, easing curves, arc-length-resampled edge curve
morphing, GraphDynamic temporal interpolation, Oklab style blending,
and dirty-rect computation for DrawRaster.clipRectPx.

## Contents

[Types](#types) &middot;
[Defaults and helpers](#defaults-and-helpers) &middot;
[Layout interpolation and temporal morphing](#layout-interpolation-and-temporal-morphing) &middot;
[Dirty region tracking and frame generation](#dirty-region-tracking-and-frame-generation)

## Interface

<pre>
signature GRAPH_ANIM =
sig
  datatype <a href="#type-easing">easing</a> =
      <a href="#con-easelinear">EaseLinear</a>
    | <a href="#con-easeinoutquad">EaseInOutQuad</a>
    | <a href="#con-easeinoutcubic">EaseInOutCubic</a>
    | <a href="#con-easeoutcubic">EaseOutCubic</a>
    | <a href="#con-easeinoutsine">EaseInOutSine</a>
    | <a href="#con-easecustom">EaseCustom</a> of real -&gt; real
  type <a href="#type-morph_options">morph_options</a> = {
    <a href="#fld-morph_options.easing">easing</a> : easing,
    <a href="#fld-morph_options.colorspace">colorSpace</a> : ColorPalette.interp_space,
    <a href="#fld-morph_options.edgesamples">edgeSamples</a> : int,
    <a href="#fld-morph_options.enterexitscale">enterExitScale</a> : real
  }
  val <a href="#val-defaultmorph">defaultMorph</a> : morph_options
  val <a href="#val-evaleasing">evalEasing</a> : easing -&gt; real -&gt; real
  val <a href="#val-interpolatecolor">interpolateColor</a> : ColorPalette.interp_space -&gt; real -&gt; Color.t * Color.t -&gt; Color.t
  val <a href="#val-interpolatelayout">interpolateLayout</a> : morph_options -&gt; real -&gt; GraphGeom.layout * GraphGeom.layout -&gt; GraphGeom.layout
  val <a href="#val-interpolatedynamic">interpolateDynamic</a> : morph_options -&gt; real -&gt; ('n, 'e) GraphDynamic.t * (real -&gt; GraphGeom.layout) -&gt; GraphGeom.layout
  val <a href="#val-layoutdiff">layoutDiff</a> : GraphGeom.layout * GraphGeom.layout -&gt; Geom2d.bbox
  val <a href="#val-dirtyrectpx">dirtyRectPx</a> : {
    <a href="#fld-dirtyrectpx.dpi">dpi</a> : real,
    <a href="#fld-dirtyrectpx.padpt">padPt</a> : real,
    <a href="#fld-dirtyrectpx.widthpt">widthPt</a> : real,
    <a href="#fld-dirtyrectpx.heightpt">heightPt</a> : real
  } -&gt; GraphGeom.layout * GraphGeom.layout -&gt; DrawRaster.rect_px option
  val <a href="#val-rendermorphframes">renderMorphFrames</a> : {
    <a href="#fld-rendermorphframes.frames">frames</a> : int,
    <a href="#fld-rendermorphframes.morph">morph</a> : morph_options,
    <a href="#fld-rendermorphframes.book">book</a> : FontBook.t,
    <a href="#fld-rendermorphframes.theme">theme</a> : GraphTheme.t,
    <a href="#fld-rendermorphframes.sizept">sizePt</a> : (real * real) option,
    <a href="#fld-rendermorphframes.from">from</a> : GraphGeom.layout,
    <a href="#fld-rendermorphframes.to">to</a> : GraphGeom.layout
  } -&gt; Draw.scene vector
  val <a href="#val-rendermorphframeswith">renderMorphFramesWith</a> : {
    <a href="#fld-rendermorphframeswith.frames">frames</a> : int,
    <a href="#fld-rendermorphframeswith.morph">morph</a> : morph_options,
    <a href="#fld-rendermorphframeswith.render">render</a> : real * GraphGeom.layout -&gt; Draw.scene,
    <a href="#fld-rendermorphframeswith.from">from</a> : GraphGeom.layout,
    <a href="#fld-rendermorphframeswith.to">to</a> : GraphGeom.layout
  } -&gt; Draw.scene vector
end
</pre>

## Types

### <a name="type-easing"></a>`easing`

```sml
datatype easing =
    EaseLinear
  | EaseInOutQuad
  | EaseInOutCubic
  | EaseOutCubic
  | EaseInOutSine
  | EaseCustom of real -> real
```

Easing curve mapping normalized progress `t in [0, 1]` to `[0, 1]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-easelinear"></a>`EaseLinear` |  | Linear constant-speed progression `t`. |
| <a name="con-easeinoutquad"></a>`EaseInOutQuad` |  | Symmetric quadratic ease-in and ease-out. |
| <a name="con-easeinoutcubic"></a>`EaseInOutCubic` |  | Symmetric cubic ease-in and ease-out. |
| <a name="con-easeoutcubic"></a>`EaseOutCubic` |  | Fast-start decelerating cubic ease-out. |
| <a name="con-easeinoutsine"></a>`EaseInOutSine` |  | Smooth sinusoidal ease-in and ease-out. |
| <a name="con-easecustom"></a>`EaseCustom` | `real -> real` | User-supplied monotonic easing function over `[0, 1]`. |

### <a name="type-morph_options"></a>`morph_options`

```sml
type morph_options = {
  easing : easing,
  colorSpace : ColorPalette.interp_space,
  edgeSamples : int,
  enterExitScale : real
}
```

Options controlling layout morphing, perceptual color blending, and curve resampling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morph_options.easing"></a>`easing` | `easing` |  |
| <a name="fld-morph_options.colorspace"></a>`colorSpace` | `ColorPalette.interp_space` |  |
| <a name="fld-morph_options.edgesamples"></a>`edgeSamples` | `int` |  |
| <a name="fld-morph_options.enterexitscale"></a>`enterExitScale` | `real` |  |

## Defaults and helpers

### <a name="val-defaultmorph"></a>`defaultMorph`

```sml
val defaultMorph : morph_options
```

Default morph options ([`EaseInOutCubic`](#con-easeinoutcubic), `InterpOklab`, `edgeSamples = 24`, `enterExitScale = 0.25`).

**Example** `#edgeSamples defaultMorph = 24 andalso Real.== (#enterExitScale defaultMorph, 0.25)`

### <a name="val-evaleasing"></a>`evalEasing`

```sml
val evalEasing : easing -> real -> real
```

`evalEasing e t` evaluates easing curve `e` on clamped progress `t in [0.0, 1.0]`.

**Example** `Real.== (evalEasing EaseInOutCubic 0.0, 0.0) andalso Real.== (evalEasing EaseInOutCubic 1.0, 1.0)`

### <a name="val-interpolatecolor"></a>`interpolateColor`

```sml
val interpolateColor : ColorPalette.interp_space -> real -> Color.t * Color.t -> Color.t
```

`interpolateColor space t (c0, c1)` blends colors `c0` and `c1` at `t in [0, 1]` in `space`.

**Example** `Color.approxEqual 1.0e~6 (interpolateColor ColorPalette.InterpOklab 0.0 (Color.black, Color.white), Color.black)`

## Layout interpolation and temporal morphing

### <a name="val-interpolatelayout"></a>`interpolateLayout`

```sml
val interpolateLayout : morph_options -> real -> GraphGeom.layout * GraphGeom.layout -> GraphGeom.layout
```

`interpolateLayout opts t (l0, l1)` morphs node boxes, ports, clusters, labels, and arc-length-resampled edges at `t in [0, 1]`.

Returns `l0` identically when `t <= 0.0` and `l1` identically when `t >= 1.0`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `t` or options are invalid.

![Keyframes at t = 0.0, 0.5, 1.0 morphing between a layered straight layout and a force layout with curved edges.](../fig/GRAPH_ANIM-val-interpolatelayout.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ())]
  }
  fun mkN (id, cx, cy, w, h, shp) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = Geom2d.pt (cx, cy),
    shape = shp
  }
  val l0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkN (0, 55.0, 22.0, 22.0, 16.0, GraphShape.Box),
      mkN (1, 25.0, 70.0, 22.0, 16.0, GraphShape.Box),
      mkN (2, 85.0, 70.0, 22.0, 16.0, GraphShape.Box),
      mkN (3, 55.0, 118.0, 22.0, 16.0, GraphShape.Box)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [
      {edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (55.0, 30.0), Geom2d.pt (25.0, 62.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 1, segments = [Geom2d.SegLine (Geom2d.pt (55.0, 30.0), Geom2d.pt (85.0, 62.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 2, segments = [Geom2d.SegLine (Geom2d.pt (25.0, 78.0), Geom2d.pt (55.0, 110.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 3, segments = [Geom2d.SegLine (Geom2d.pt (85.0, 78.0), Geom2d.pt (55.0, 110.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
    ],
    labels = Vector.fromList []
  }
  val l1 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkN (0, 20.0, 70.0, 20.0, 20.0, GraphShape.Circle),
      mkN (1, 55.0, 25.0, 20.0, 20.0, GraphShape.Circle),
      mkN (2, 55.0, 115.0, 20.0, 20.0, GraphShape.Circle),
      mkN (3, 90.0, 70.0, 20.0, 20.0, GraphShape.Circle)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [
      {edge = 0, segments = [Geom2d.SegQuad (Geom2d.pt (20.0, 60.0), Geom2d.pt (25.0, 28.0), Geom2d.pt (45.0, 25.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 1, segments = [Geom2d.SegQuad (Geom2d.pt (20.0, 80.0), Geom2d.pt (25.0, 112.0), Geom2d.pt (45.0, 115.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 2, segments = [Geom2d.SegQuad (Geom2d.pt (65.0, 25.0), Geom2d.pt (85.0, 28.0), Geom2d.pt (90.0, 60.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
      {edge = 3, segments = [Geom2d.SegQuad (Geom2d.pt (65.0, 115.0), Geom2d.pt (85.0, 112.0), Geom2d.pt (90.0, 80.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
    ],
    labels = Vector.fromList []
  }
  val lm = interpolateLayout defaultMorph 0.5 (l0, l1)
  val _ = g
  fun drawKey (title, lay : GraphGeom.layout, xOff) =
    let
      val shifted = GraphGeom.translateLayout (xOff, 22.0) lay
      val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (70, 100, 145))} :: acc) [] (#edges shifted)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = #shape ng, box = #box ng,
          fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
          stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
          strokeStyle = nSty
        } :: acc) [] (#nodes shifted)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.5, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (xOff + 55.0 - 0.5 * #widthPt p, 6.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 360.0,
    heightPt = 162.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawKey ("t = 0.0 (Layered)", l0, 8.0),
      drawKey ("t = 0.5 (Morphed)", lm, 125.0),
      drawKey ("t = 1.0 (Curved)", l1, 242.0)
    ]
  }
end
```

</details>

### <a name="val-interpolatedynamic"></a>`interpolateDynamic`

```sml
val interpolateDynamic : morph_options -> real -> ('n, 'e) GraphDynamic.t * (real -> GraphGeom.layout) -> GraphGeom.layout
```

`interpolateDynamic opts t (dyn, layoutAt)` interpolates a temporal [`GraphDynamic.t`](../../graph/sig/GRAPH_DYNAMIC.md#type-t) layout smoothly at time `t`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `t` is non-finite or `opts` is invalid.

**Example** `let val dyn = GraphDynamic.fromEvents (GraphCsr.Directed, [GraphDynamic.AddNode {time = 0.0, id = 0, data = ()}, GraphDynamic.AddNode {time = 10.0, id = 1, data = ()}]) fun layAt t = let val g = GraphDynamic.snapshotAt t dyn val ns = Vector.fromList (List.map (fn (u, _) => {node = u, box = {minX = Real.fromInt u * 20.0, minY = 0.0, maxX = Real.fromInt u * 20.0 + 10.0, maxY = 10.0}, center = Geom2d.pt (Real.fromInt u * 20.0 + 5.0, 5.0), shape = GraphShape.Box}) (Graph.nodes g)) in GraphGeom.makeLayout {nodes = ns, ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} end val mid = interpolateDynamic defaultMorph 5.0 (dyn, layAt) in Vector.length (#nodes mid) = 2 end`

## Dirty region tracking and frame generation

### <a name="val-layoutdiff"></a>`layoutDiff`

```sml
val layoutDiff : GraphGeom.layout * GraphGeom.layout -> Geom2d.bbox
```

`layoutDiff (l0, l1)` returns the tight 2D bounding box of all elements that changed between `l0` and `l1`.

**Example** `case layoutDiff (GraphGeom.emptyLayout, GraphGeom.emptyLayout) of Geom2d.EmptyBox => true | Geom2d.Box _ => false`

### <a name="val-dirtyrectpx"></a>`dirtyRectPx`

```sml
val dirtyRectPx : {
  dpi : real,
  padPt : real,
  widthPt : real,
  heightPt : real
} -> GraphGeom.layout * GraphGeom.layout -> DrawRaster.rect_px option
```

`dirtyRectPx cfg (l0, l1)` converts `layoutDiff (l0, l1)` padded by `#padPt cfg` into a [`DrawRaster.rect_px`](../../draw/sig/DRAW_RASTER.md#type-rect_px) scissor box.

**Example** `not (Option.isSome (dirtyRectPx {dpi = 72.0, padPt = 2.0, widthPt = 100.0, heightPt = 100.0} (GraphGeom.emptyLayout, GraphGeom.emptyLayout)))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirtyrectpx.dpi"></a>`dpi` | `real` |  |
| <a name="fld-dirtyrectpx.padpt"></a>`padPt` | `real` |  |
| <a name="fld-dirtyrectpx.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-dirtyrectpx.heightpt"></a>`heightPt` | `real` |  |

### <a name="val-rendermorphframes"></a>`renderMorphFrames`

```sml
val renderMorphFrames : {
  frames : int,
  morph : morph_options,
  book : FontBook.t,
  theme : GraphTheme.t,
  sizePt : (real * real) option,
  from : GraphGeom.layout,
  to : GraphGeom.layout
} -> Draw.scene vector
```

`renderMorphFrames cfg` generates [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) frames morphing from `#from cfg` to `#to cfg` with Oklab fade on enter/exit elements.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `#frames cfg < 1` or options are invalid.

![Four-panel morph progression (t = 0.0, 0.33, 0.67, 1.0) from GraphLayered to GraphCircular rendered via renderMorphFrames.](../fig/GRAPH_ANIM-val-rendermorphframes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 4, ()), (3, 5, ()), (4, 5, ()), (1, 4, ())]
  }
  val l0 = GraphGeom.fitToBox ({minX = 12.0, minY = 12.0, maxX = 128.0, maxY = 108.0}, {marginPt = 6.0, preserveAspect = true})
    (GraphLayered.layout GraphLayered.defaultOptions g)
  val l1 = GraphGeom.fitToBox ({minX = 12.0, minY = 12.0, maxX = 128.0, maxY = 108.0}, {marginPt = 6.0, preserveAspect = true})
    (GraphCircular.layout GraphCircular.defaultSingleCycleOptions g)
  val frames = renderMorphFrames {
    frames = 4,
    morph = defaultMorph,
    book = book,
    theme = GraphTheme.publication,
    sizePt = SOME (140.0, 120.0),
    from = l0,
    to = l1
  }
  val labels = ["t = 0.00 (Layered)", "t = 0.33", "t = 0.67", "t = 1.00 (Circular)"]
  val panels = List.tabulate (4, fn i =>
    let
      val sc = Vector.sub (frames, i)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.2, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } (List.nth (labels, i))
      val titleN = Draw.Paragraph {origin = Geom2d.pt (70.0 - 0.5 * #widthPt p, 4.0), paragraph = p, paint = Draw.Solid Color.black}
      val frameN = Draw.Stroke {
        contours = DrawPath.roundedRect ({minX = 2.0, minY = 2.0, maxX = 138.0, maxY = 118.0}, 4.0, 4.0),
        style = {widthPt = 0.7, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        paint = Draw.Solid (Color.fromRgb8 (200, 210, 224))
      }
    in
      VizFigure.single (VizFigure.fromScene {
        widthPt = 140.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Group [#root sc, frameN, titleN]
      })
    end)
in
  VizFigure.toDraw book
    (VizFigure.withTitle "Layered-to-Circular Layout Morph (GraphAnim)"
      (VizFigure.grid {rows = 2, cols = 2, gapPt = 8.0} panels))
end
```

</details>

**Example** `let val n0 = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box} val l0 = GraphGeom.makeLayout {nodes = Vector.fromList [n0], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val l1 = GraphGeom.translateLayout (30.0, 10.0) l0 val fs = renderMorphFrames {frames = 5, morph = defaultMorph, book = FontBook.default (), theme = GraphTheme.publication, sizePt = NONE, from = l0, to = l1} in Vector.length fs = 5 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rendermorphframes.frames"></a>`frames` | `int` |  |
| <a name="fld-rendermorphframes.morph"></a>`morph` | `morph_options` |  |
| <a name="fld-rendermorphframes.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-rendermorphframes.theme"></a>`theme` | `GraphTheme.t` |  |
| <a name="fld-rendermorphframes.sizept"></a>`sizePt` | `(real * real) option` |  |
| <a name="fld-rendermorphframes.from"></a>`from` | `GraphGeom.layout` |  |
| <a name="fld-rendermorphframes.to"></a>`to` | `GraphGeom.layout` |  |

### <a name="val-rendermorphframeswith"></a>`renderMorphFramesWith`

```sml
val renderMorphFramesWith : {
  frames : int,
  morph : morph_options,
  render : real * GraphGeom.layout -> Draw.scene,
  from : GraphGeom.layout,
  to : GraphGeom.layout
} -> Draw.scene vector
```

`renderMorphFramesWith cfg` samples interpolated layouts and invokes `#render cfg (t, layout)` for each frame.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `#frames cfg < 1` or options are invalid.

**Example** `let val fs = renderMorphFramesWith {frames = 3, morph = defaultMorph, render = fn (_, lay) => {widthPt = Real.max (10.0, #widthPt lay), heightPt = Real.max (10.0, #heightPt lay), background = SOME Color.white, root = Draw.Empty}, from = GraphGeom.emptyLayout, to = GraphGeom.emptyLayout} in Vector.length fs = 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rendermorphframeswith.frames"></a>`frames` | `int` |  |
| <a name="fld-rendermorphframeswith.morph"></a>`morph` | `morph_options` |  |
| <a name="fld-rendermorphframeswith.render"></a>`render` | `real * GraphGeom.layout -> Draw.scene` |  |
| <a name="fld-rendermorphframeswith.from"></a>`from` | `GraphGeom.layout` |  |
| <a name="fld-rendermorphframeswith.to"></a>`to` | `GraphGeom.layout` |  |

---

<sub>Generated by runedoc from lib/graphviz/graph\_anim\_sig.sml; do not edit.</sub>
