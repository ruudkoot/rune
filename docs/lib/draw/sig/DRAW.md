# signature DRAW

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_sig.sml](../../../../lib/draw/draw_sig.sml) |

## Synopsis

```sml
signature DRAW
structure Draw :> DRAW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Draw`](../str/Draw.md) |  | [lib/draw/draw.sml](../../../../lib/draw/draw.sml) |

Immutable algebraic 2D scalable vector scene DAG with paint shaders,
Porter-Duff / W3C SVG blend modes, clipping, masking, and rich text/math.

## Contents

[Types](#types) &middot;
[Scene queries, picking, and transformations](#scene-queries-picking-and-transformations)

## Interface

<pre>
signature DRAW =
sig
  datatype <a href="#type-fill_rule">fill_rule</a> = datatype Geom2dRaster.fill_rule
  datatype <a href="#type-blend_mode">blend_mode</a> =
      <a href="#con-srcover">SrcOver</a>
    | <a href="#con-multiply">Multiply</a>
    | <a href="#con-screen">Screen</a>
    | <a href="#con-overlay">Overlay</a>
    | <a href="#con-darken">Darken</a>
    | <a href="#con-lighten">Lighten</a>
  type <a href="#type-gradient_stop">gradient_stop</a> = {<a href="#fld-gradient_stop.offset">offset</a> : real, <a href="#fld-gradient_stop.color">color</a> : Color.t}
  datatype <a href="#type-paint">paint</a> =
      <a href="#con-solid">Solid</a> of Color.t
    | <a href="#con-lineargradient">LinearGradient</a> of {
        <a href="#fld-lineargradient.p0">p0</a> : Geom2d.point,
        <a href="#fld-lineargradient.p1">p1</a> : Geom2d.point,
        <a href="#fld-lineargradient.space">space</a> : ColorPalette.interp_space,
        <a href="#fld-lineargradient.stops">stops</a> : gradient_stop list
      }
    | <a href="#con-radialgradient">RadialGradient</a> of {
        <a href="#fld-radialgradient.center">center</a> : Geom2d.point,
        <a href="#fld-radialgradient.focal">focal</a> : Geom2d.point,
        <a href="#fld-radialgradient.radius">radius</a> : real,
        <a href="#fld-radialgradient.space">space</a> : ColorPalette.interp_space,
        <a href="#fld-radialgradient.stops">stops</a> : gradient_stop list
      }
    | <a href="#con-imagepattern">ImagePattern</a> of {
        <a href="#fld-imagepattern.image">image</a> : Image.t,
        <a href="#fld-imagepattern.transform">transform</a> : Geom2d.matrix,
        <a href="#fld-imagepattern.bilinear">bilinear</a> : bool
      }
  datatype <a href="#type-mask_mode">mask_mode</a> =
      <a href="#con-maskalpha">MaskAlpha</a>
    | <a href="#con-maskluminance">MaskLuminance</a>
  datatype <a href="#type-node">node</a> =
      <a href="#con-empty">Empty</a>
    | <a href="#con-fill">Fill</a> of {
        <a href="#fld-fill.contours">contours</a> : Geom2d.segment list list,
        <a href="#fld-fill.rule">rule</a> : fill_rule,
        <a href="#fld-fill.paint">paint</a> : paint
      }
    | <a href="#con-stroke">Stroke</a> of {
        <a href="#fld-stroke.contours">contours</a> : Geom2d.segment list list,
        <a href="#fld-stroke.style">style</a> : DrawPath.stroke_style,
        <a href="#fld-stroke.paint">paint</a> : paint
      }
    | <a href="#con-fillandstroke">FillAndStroke</a> of {
        <a href="#fld-fillandstroke.contours">contours</a> : Geom2d.segment list list,
        <a href="#fld-fillandstroke.rule">rule</a> : fill_rule,
        <a href="#fld-fillandstroke.fill">fill</a> : paint,
        <a href="#fld-fillandstroke.style">style</a> : DrawPath.stroke_style,
        <a href="#fld-fillandstroke.stroke">stroke</a> : paint
      }
    | <a href="#con-glyphrun">GlyphRun</a> of {
        <a href="#fld-glyphrun.origin">origin</a> : Geom2d.point,
        <a href="#fld-glyphrun.glyphs">glyphs</a> : FontShape.shaped_glyph list,
        <a href="#fld-glyphrun.paint">paint</a> : paint
      }
    | <a href="#con-paragraph">Paragraph</a> of {
        <a href="#fld-paragraph.origin">origin</a> : Geom2d.point,
        <a href="#fld-paragraph.paragraph">paragraph</a> : FontLayout.paragraph,
        <a href="#fld-paragraph.paint">paint</a> : paint
      }
    | <a href="#con-math">Math</a> of {
        <a href="#fld-math.origin">origin</a> : Geom2d.point,
        <a href="#fld-math.mathbox">mathBox</a> : FontMath.math_box,
        <a href="#fld-math.paint">paint</a> : paint
      }
    | <a href="#con-raster">Raster</a> of {
        <a href="#fld-raster.image">image</a> : Image.t,
        <a href="#fld-raster.dest">dest</a> : Geom2d.box,
        <a href="#fld-raster.bilinear">bilinear</a> : bool
      }
    | <a href="#con-tagged">Tagged</a> of {<a href="#fld-tagged.id">id</a> : int, <a href="#fld-tagged.role">role</a> : string, <a href="#fld-tagged.child">child</a> : node}
    | <a href="#con-group">Group</a> of node list
    | <a href="#con-transform">Transform</a> of Geom2d.matrix * node
    | <a href="#con-clip">Clip</a> of {<a href="#fld-clip.contours">contours</a> : Geom2d.segment list list, <a href="#fld-clip.rule">rule</a> : fill_rule, <a href="#fld-clip.child">child</a> : node}
    | <a href="#con-mask">Mask</a> of {<a href="#fld-mask.mode">mode</a> : mask_mode, <a href="#fld-mask.mask">mask</a> : node, <a href="#fld-mask.child">child</a> : node}
    | <a href="#con-opacity">Opacity</a> of real * node
    | <a href="#con-blend">Blend</a> of blend_mode * node
    | <a href="#con-dropshadow">DropShadow</a> of {
        <a href="#fld-dropshadow.dxpt">dxPt</a> : real,
        <a href="#fld-dropshadow.dypt">dyPt</a> : real,
        <a href="#fld-dropshadow.blurradiuspt">blurRadiusPt</a> : real,
        <a href="#fld-dropshadow.color">color</a> : Color.t,
        <a href="#fld-dropshadow.child">child</a> : node
      }
  type <a href="#type-scene">scene</a> = {
    <a href="#fld-scene.widthpt">widthPt</a> : real,
    <a href="#fld-scene.heightpt">heightPt</a> : real,
    <a href="#fld-scene.background">background</a> : Color.t option,
    <a href="#fld-scene.root">root</a> : node
  }
  val <a href="#val-bounds">bounds</a> : node -&gt; Geom2d.bbox
  val <a href="#val-hittest">hitTest</a> : scene * Geom2d.point * real -&gt; int list
  val <a href="#val-flattenstrokes">flattenStrokes</a> : scene -&gt; scene
  val <a href="#val-translate">translate</a> : real * real -&gt; node -&gt; node
  val <a href="#val-scale">scale</a> : real * real -&gt; node -&gt; node
  val <a href="#val-rotatedeg">rotateDeg</a> : real -&gt; node -&gt; node
  val <a href="#val-sortgradientstops">sortGradientStops</a> : gradient_stop list -&gt; (real * Color.t) list
  val <a href="#val-labelhalo">labelHalo</a> : {<a href="#fld-labelhalo.halocolor">haloColor</a> : Color.t, <a href="#fld-labelhalo.halowidthpt">haloWidthPt</a> : real, <a href="#fld-labelhalo.node">node</a> : node} -&gt; node
end
</pre>

## Types

### <a name="type-fill_rule"></a>`fill_rule`

```sml
datatype fill_rule = datatype Geom2dRaster.fill_rule
```

Winding rule determining interior regions of filled and clipped paths.

### <a name="type-blend_mode"></a>`blend_mode`

```sml
datatype blend_mode =
    SrcOver
  | Multiply
  | Screen
  | Overlay
  | Darken
  | Lighten
```

Compositing and W3C SVG separable blend modes evaluated in linear sRGB.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-srcover"></a>`SrcOver` |  | Standard Porter-Duff source-over compositing. |
| <a name="con-multiply"></a>`Multiply` |  | Multiplies source and backdrop linear RGB channels. |
| <a name="con-screen"></a>`Screen` |  | Inverts, multiplies, and reinverts source and backdrop channels. |
| <a name="con-overlay"></a>`Overlay` |  | Applies Multiply on dark backdrops and Screen on bright backdrops. |
| <a name="con-darken"></a>`Darken` |  | Selects the darker linear RGB channel of source and backdrop. |
| <a name="con-lighten"></a>`Lighten` |  | Selects the lighter linear RGB channel of source and backdrop. |

### <a name="type-gradient_stop"></a>`gradient_stop`

```sml
type gradient_stop = {offset : real, color : Color.t}
```

Single color stop at normalized position `offset` in `[0.0, 1.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradient_stop.offset"></a>`offset` | `real` |  |
| <a name="fld-gradient_stop.color"></a>`color` | `Color.t` |  |

### <a name="type-paint"></a>`paint`

```sml
datatype paint =
    Solid of Color.t
  | LinearGradient of {
      p0 : Geom2d.point,
      p1 : Geom2d.point,
      space : ColorPalette.interp_space,
      stops : gradient_stop list
    }
  | RadialGradient of {
      center : Geom2d.point,
      focal : Geom2d.point,
      radius : real,
      space : ColorPalette.interp_space,
      stops : gradient_stop list
    }
  | ImagePattern of {
      image : Image.t,
      transform : Geom2d.matrix,
      bilinear : bool
    }
```

Surface paint shader applied to filled, stroked, and text geometry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solid"></a>`Solid` | `Color.t` | Uniform solid color paint. |
| <a name="con-lineargradient"></a>`LinearGradient` | `{ p0 : Geom2d.point, p1 : Geom2d.point, space : ColorPalette.interp_space, stops : gradient_stop list }` | Linear gradient along axis `p0` to `p1` interpolated in `space`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.p0"></a>`p0` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.p1"></a>`p1` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.space"></a>`space` | `ColorPalette.interp_space` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineargradient.stops"></a>`stops` | `gradient_stop list` |  |
| <a name="con-radialgradient"></a>`RadialGradient` | `{ center : Geom2d.point, focal : Geom2d.point, radius : real, space : ColorPalette.interp_space, stops : gradient_stop list }` | Radial gradient centered at `center` with focal point `focal` and `radius`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.center"></a>`center` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.focal"></a>`focal` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.radius"></a>`radius` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.space"></a>`space` | `ColorPalette.interp_space` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-radialgradient.stops"></a>`stops` | `gradient_stop list` |  |
| <a name="con-imagepattern"></a>`ImagePattern` | `{ image : Image.t, transform : Geom2d.matrix, bilinear : bool }` | Repeating tiled raster image pattern with affine `transform` and optional bilinear filtering. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagepattern.image"></a>`image` | `Image.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagepattern.transform"></a>`transform` | `Geom2d.matrix` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imagepattern.bilinear"></a>`bilinear` | `bool` |  |

### <a name="type-mask_mode"></a>`mask_mode`

```sml
datatype mask_mode =
    MaskAlpha
  | MaskLuminance
```

Channel function converting a rendered mask subtree into scalar coverage.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-maskalpha"></a>`MaskAlpha` |  | Uses the mask subtree's alpha channel directly as coverage. |
| <a name="con-maskluminance"></a>`MaskLuminance` |  | Uses ITU-R BT.709 linear luminance weighted by alpha as coverage. |

### <a name="type-node"></a>`node`

```sml
datatype node =
    Empty
  | Fill of {
      contours : Geom2d.segment list list,
      rule : fill_rule,
      paint : paint
    }
  | Stroke of {
      contours : Geom2d.segment list list,
      style : DrawPath.stroke_style,
      paint : paint
    }
  | FillAndStroke of {
      contours : Geom2d.segment list list,
      rule : fill_rule,
      fill : paint,
      style : DrawPath.stroke_style,
      stroke : paint
    }
  | GlyphRun of {
      origin : Geom2d.point,
      glyphs : FontShape.shaped_glyph list,
      paint : paint
    }
  | Paragraph of {
      origin : Geom2d.point,
      paragraph : FontLayout.paragraph,
      paint : paint
    }
  | Math of {
      origin : Geom2d.point,
      mathBox : FontMath.math_box,
      paint : paint
    }
  | Raster of {
      image : Image.t,
      dest : Geom2d.box,
      bilinear : bool
    }
  | Tagged of {id : int, role : string, child : node}
  | Group of node list
  | Transform of Geom2d.matrix * node
  | Clip of {contours : Geom2d.segment list list, rule : fill_rule, child : node}
  | Mask of {mode : mask_mode, mask : node, child : node}
  | Opacity of real * node
  | Blend of blend_mode * node
  | DropShadow of {
      dxPt : real,
      dyPt : real,
      blurRadiusPt : real,
      color : Color.t,
      child : node
    }
```

Algebraic 2D scene graph node in top-down point coordinates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-empty"></a>`Empty` |  | No-op node with empty bounds. |
| <a name="con-fill"></a>`Fill` | `{ contours : Geom2d.segment list list, rule : fill_rule, paint : paint }` | Filled vector contours under `rule` shaded with [`paint`](#type-paint). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fill.contours"></a>`contours` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fill.rule"></a>`rule` | `fill_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fill.paint"></a>`paint` | `paint` |  |
| <a name="con-stroke"></a>`Stroke` | `{ contours : Geom2d.segment list list, style : DrawPath.stroke_style, paint : paint }` | Stroked vector contours expanded with `style` and shaded with [`paint`](#type-paint). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stroke.contours"></a>`contours` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stroke.style"></a>`style` | `DrawPath.stroke_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stroke.paint"></a>`paint` | `paint` |  |
| <a name="con-fillandstroke"></a>`FillAndStroke` | `{ contours : Geom2d.segment list list, rule : fill_rule, fill : paint, style : DrawPath.stroke_style, stroke : paint }` | Vector contours filled with `fill` then stroked on top with `stroke`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fillandstroke.contours"></a>`contours` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fillandstroke.rule"></a>`rule` | `fill_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fillandstroke.fill"></a>`fill` | `paint` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fillandstroke.style"></a>`style` | `DrawPath.stroke_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fillandstroke.stroke"></a>`stroke` | `paint` |  |
| <a name="con-glyphrun"></a>`GlyphRun` | `{ origin : Geom2d.point, glyphs : FontShape.shaped_glyph list, paint : paint }` | Single-line shaped glyph run with baseline starting at `origin`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-glyphrun.origin"></a>`origin` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-glyphrun.glyphs"></a>`glyphs` | `FontShape.shaped_glyph list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-glyphrun.paint"></a>`paint` | `paint` |  |
| <a name="con-paragraph"></a>`Paragraph` | `{ origin : Geom2d.point, paragraph : FontLayout.paragraph, paint : paint }` | Multi-line laid-out paragraph with top-left corner at `origin`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.origin"></a>`origin` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.paragraph"></a>`paragraph` | `FontLayout.paragraph` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.paint"></a>`paint` | `paint` |  |
| <a name="con-math"></a>`Math` | `{ origin : Geom2d.point, mathBox : FontMath.math_box, paint : paint }` | Laid-out OpenType MATH formula with baseline starting at `origin`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-math.origin"></a>`origin` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-math.mathbox"></a>`mathBox` | `FontMath.math_box` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-math.paint"></a>`paint` | `paint` |  |
| <a name="con-raster"></a>`Raster` | `{ image : Image.t, dest : Geom2d.box, bilinear : bool }` | Raster image mapped into destination rectangle `dest`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raster.image"></a>`image` | `Image.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raster.dest"></a>`dest` | `Geom2d.box` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raster.bilinear"></a>`bilinear` | `bool` |  |
| <a name="con-tagged"></a>`Tagged` | `{id : int, role : string, child : node}` | Semantic picking identity attached to `child` for [`hitTest`](#val-hittest). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.role"></a>`role` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged.child"></a>`child` | `node` |  |
| <a name="con-group"></a>`Group` | `node list` | Ordered sequence of child nodes rendered back-to-front. |
| <a name="con-transform"></a>`Transform` | `Geom2d.matrix * node` | Child node transformed by 2D affine matrix. |
| <a name="con-clip"></a>`Clip` | `{contours : Geom2d.segment list list, rule : fill_rule, child : node}` | Child node clipped to vector `contours` under `rule`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clip.contours"></a>`contours` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clip.rule"></a>`rule` | `fill_rule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clip.child"></a>`child` | `node` |  |
| <a name="con-mask"></a>`Mask` | `{mode : mask_mode, mask : node, child : node}` | Child node modulated by rendered `mask` subtree under `mode`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.mode"></a>`mode` | `mask_mode` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.mask"></a>`mask` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mask.child"></a>`child` | `node` |  |
| <a name="con-opacity"></a>`Opacity` | `real * node` | Isolated group opacity multiplier in `[0.0, 1.0]` applied to `child`. |
| <a name="con-blend"></a>`Blend` | `blend_mode * node` | Isolated group composited onto backdrop with [`blend_mode`](#type-blend_mode). |
| <a name="con-dropshadow"></a>`DropShadow` | `{ dxPt : real, dyPt : real, blurRadiusPt : real, color : Color.t, child : node }` | Gaussian drop shadow rendered behind `child` offset by `(dxPt, dyPt)` with `blurRadiusPt`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dropshadow.dxpt"></a>`dxPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dropshadow.dypt"></a>`dyPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dropshadow.blurradiuspt"></a>`blurRadiusPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dropshadow.color"></a>`color` | `Color.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dropshadow.child"></a>`child` | `node` |  |

### <a name="type-scene"></a>`scene`

```sml
type scene = {
  widthPt : real,
  heightPt : real,
  background : Color.t option,
  root : node
}
```

Root 2D vector drawing canvas with point dimensions and optional background fill.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scene.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-scene.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-scene.background"></a>`background` | `Color.t option` |  |
| <a name="fld-scene.root"></a>`root` | `node` |  |

## Scene queries, picking, and transformations

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : node -> Geom2d.bbox
```

`bounds n` computes the tight analytical axis-aligned bounding box of `n`.

**Example** `case bounds (Fill {contours = DrawPath.rect {minX = 2.0, minY = 3.0, maxX = 12.0, maxY = 18.0}, rule = NonZero, paint = Solid Color.black}) of Geom2d.Box b => Real.== (#minX b, 2.0) andalso Real.== (#maxY b, 18.0) | Geom2d.EmptyBox => false`

### <a name="val-hittest"></a>`hitTest`

```sml
val hitTest : scene * Geom2d.point * real -> int list
```

`hitTest (sc, pt, tolPt)` returns matching [`Tagged`](#con-tagged) IDs at `pt` in topmost-first order.

Honors nested [`Transform`](#con-transform) and [`Clip`](#con-clip) scopes, exact `NonZero`/`EvenOdd` inclusion on fills, and `tolPt` proximity on strokes.

**Example** `let val n = Tagged {id = 7, role = "box", child = Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, rule = NonZero, paint = Solid Color.black}} val sc = {widthPt = 20.0, heightPt = 20.0, background = NONE, root = n} in hitTest (sc, Geom2d.pt (5.0, 5.0), 0.5) = [7] end`

### <a name="val-flattenstrokes"></a>`flattenStrokes`

```sml
val flattenStrokes : scene -> scene
```

`flattenStrokes sc` rewrites all [`Stroke`](#con-stroke) and [`FillAndStroke`](#con-fillandstroke) nodes in `sc` into [`Fill`](#con-fill) nodes.

Uses [`DrawPath.strokeToFill`](../sig/DRAW_PATH.md#val-stroketofill) so downstream backends see filled contours only.

**Example** `let val n = Stroke {contours = DrawPath.polyline (Vector.fromList [Geom2d.origin, Geom2d.pt (10.0, 0.0)]), style = DrawPath.defaultStroke, paint = Solid Color.black} val sc = flattenStrokes {widthPt = 20.0, heightPt = 20.0, background = NONE, root = n} in case #root sc of Fill _ => true | _ => false end`

### <a name="val-translate"></a>`translate`

```sml
val translate : real * real -> node -> node
```

`translate (tx, ty) n` wraps `n` in a translation [`Transform`](#con-transform) by `(tx, ty)`.

**Example** `case bounds (translate (5.0, 10.0) (Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 3.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.== (#minX b, 5.0) andalso Real.== (#maxY b, 13.0) | Geom2d.EmptyBox => false`

### <a name="val-scale"></a>`scale`

```sml
val scale : real * real -> node -> node
```

`scale (sx, sy) n` wraps `n` in a scaling [`Transform`](#con-transform) by `(sx, sy)`.

**Example** `case bounds (scale (2.0, 3.0) (Fill {contours = DrawPath.rect {minX = 1.0, minY = 1.0, maxX = 4.0, maxY = 5.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.== (#maxX b, 8.0) andalso Real.== (#maxY b, 15.0) | Geom2d.EmptyBox => false`

### <a name="val-rotatedeg"></a>`rotateDeg`

```sml
val rotateDeg : real -> node -> node
```

`rotateDeg deg n` wraps `n` in a rotation [`Transform`](#con-transform) by `deg` degrees around the origin.

**Example** `case bounds (rotateDeg 90.0 (Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 0.0}, rule = NonZero, paint = Solid Color.black})) of Geom2d.Box b => Real.abs (#maxY b - 10.0) < 1.0e~9 | Geom2d.EmptyBox => false`

### <a name="val-sortgradientstops"></a>`sortGradientStops`

```sml
val sortGradientStops : gradient_stop list -> (real * Color.t) list
```

`sortGradientStops stops` filters non-finite offsets, clamps offsets to `[0.0, 1.0]`, and stably sorts `stops` by offset.

**Example** `List.length (sortGradientStops [{offset = 1.5, color = Color.white}, {offset = 0.0 / 0.0, color = Color.transparent}, {offset = ~0.2, color = Color.black}]) = 2`

### <a name="val-labelhalo"></a>`labelHalo`

```sml
val labelHalo : {haloColor : Color.t, haloWidthPt : real, node : node} -> node
```

`labelHalo {haloColor, haloWidthPt, node}` wraps `node` with a soft background outline halo for legibility over edges.

Extracts geometry and glyph outlines from `node` and strokes a `2.0 * haloWidthPt` rounded halo in `haloColor` behind `node`.

**Example** `case labelHalo {haloColor = Color.white, haloWidthPt = 1.5, node = Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 4.0, maxY = 4.0}, rule = NonZero, paint = Solid Color.black}} of Group _ => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-labelhalo.halocolor"></a>`haloColor` | `Color.t` |  |
| <a name="fld-labelhalo.halowidthpt"></a>`haloWidthPt` | `real` |  |
| <a name="fld-labelhalo.node"></a>`node` | `node` |  |

---

<sub>Generated by runedoc from lib/draw/draw\_sig.sml; do not edit.</sub>
