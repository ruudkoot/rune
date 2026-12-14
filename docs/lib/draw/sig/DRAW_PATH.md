# signature DRAW_PATH

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_path\_sig.sml](../../../../lib/draw/draw_path_sig.sml) |

## Synopsis

```sml
signature DRAW_PATH
structure DrawPath :> DRAW_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DrawPath`](../str/DrawPath.md) |  | [lib/draw/draw\_path.sml](../../../../lib/draw/draw_path.sml) |

2D vector path builder, arclength dasher, and Kurbo / Tiller-Hanson
parallel Bezier stroke-to-fill expansion over Geom2d contours.

## Contents

[Types](#types) &middot;
[Defaults and fluent path builder](#defaults-and-fluent-path-builder) &middot;
[Standard shape constructors](#standard-shape-constructors) &middot;
[Dashing and Kurbo stroke-to-fill expansion](#dashing-and-kurbo-stroke-to-fill-expansion)

## Interface

<pre>
signature DRAW_PATH =
sig
  datatype <a href="#type-line_cap">line_cap</a> =
      <a href="#con-capbutt">CapButt</a>
    | <a href="#con-capround">CapRound</a>
    | <a href="#con-capsquare">CapSquare</a>
  datatype <a href="#type-line_join">line_join</a> =
      <a href="#con-joinmiter">JoinMiter</a> of real
    | <a href="#con-joinround">JoinRound</a>
    | <a href="#con-joinbevel">JoinBevel</a>
  type <a href="#type-stroke_style">stroke_style</a> = {
    <a href="#fld-stroke_style.widthpt">widthPt</a> : real,
    <a href="#fld-stroke_style.cap">cap</a> : line_cap,
    <a href="#fld-stroke_style.join">join</a> : line_join,
    <a href="#fld-stroke_style.dash">dash</a> : real list,
    <a href="#fld-stroke_style.dashoffset">dashOffset</a> : real
  }
  type <a href="#type-builder">builder</a>
  val <a href="#val-defaultstroke">defaultStroke</a> : stroke_style
  val <a href="#val-empty">empty</a> : builder
  val <a href="#val-moveto">moveTo</a> : Geom2d.point -&gt; builder -&gt; builder
  val <a href="#val-lineto">lineTo</a> : Geom2d.point -&gt; builder -&gt; builder
  val <a href="#val-quadto">quadTo</a> : Geom2d.point * Geom2d.point -&gt; builder -&gt; builder
  val <a href="#val-cubicto">cubicTo</a> : Geom2d.point * Geom2d.point * Geom2d.point -&gt; builder -&gt; builder
  val <a href="#val-closepath">closePath</a> : builder -&gt; builder
  val <a href="#val-build">build</a> : builder -&gt; Geom2d.segment list list
  val <a href="#val-rect">rect</a> : Geom2d.box -&gt; Geom2d.segment list list
  val <a href="#val-roundedrect">roundedRect</a> : Geom2d.box * real * real -&gt; Geom2d.segment list list
  val <a href="#val-circle">circle</a> : Geom2d.point * real -&gt; Geom2d.segment list list
  val <a href="#val-ellipse">ellipse</a> : Geom2d.point * real * real -&gt; Geom2d.segment list list
  val <a href="#val-polyline">polyline</a> : Geom2d.point vector -&gt; Geom2d.segment list list
  val <a href="#val-polygon">polygon</a> : Geom2d.point vector -&gt; Geom2d.segment list list
  val <a href="#val-catmullrom">catmullRom</a> : Geom2d.point vector * bool -&gt; Geom2d.segment list list
  val <a href="#val-dashcontours">dashContours</a> : real list * real -&gt; Geom2d.segment list list -&gt; Geom2d.segment list list
  val <a href="#val-stroketofill">strokeToFill</a> : stroke_style -&gt; Geom2d.segment list list -&gt; Geom2d.segment list list
end
</pre>

## Types

### <a name="type-line_cap"></a>`line_cap`

```sml
datatype line_cap =
    CapButt
  | CapRound
  | CapSquare
```

Endpoint cap geometry applied to open stroked subpaths and zero-length contours.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-capbutt"></a>`CapButt` |  | Flat cut flush at the subpath endpoint. |
| <a name="con-capround"></a>`CapRound` |  | Semicircular cap of radius `widthPt / 2` centered at the endpoint. |
| <a name="con-capsquare"></a>`CapSquare` |  | Rectangular projection extending `widthPt / 2` past the endpoint. |

### <a name="type-line_join"></a>`line_join`

```sml
datatype line_join =
    JoinMiter of real
  | JoinRound
  | JoinBevel
```

Corner join geometry connecting adjacent segments in a stroked subpath.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-joinmiter"></a>`JoinMiter` | `real` | Pointed miter corner falling back to bevel above the given miter ratio limit. |
| <a name="con-joinround"></a>`JoinRound` |  | Circular arc corner of radius `widthPt / 2` centered at the vertex. |
| <a name="con-joinbevel"></a>`JoinBevel` |  | Straight diagonal cut bridging the outer offset endpoints. |

### <a name="type-stroke_style"></a>`stroke_style`

```sml
type stroke_style = {
  widthPt : real,
  cap : line_cap,
  join : line_join,
  dash : real list,
  dashOffset : real
}
```

Stroke width, endpoint cap, corner join, and arclength dash configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stroke_style.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-stroke_style.cap"></a>`cap` | `line_cap` |  |
| <a name="fld-stroke_style.join"></a>`join` | `line_join` |  |
| <a name="fld-stroke_style.dash"></a>`dash` | `real list` |  |
| <a name="fld-stroke_style.dashoffset"></a>`dashOffset` | `real` |  |

### <a name="type-builder"></a>`builder`

```sml
type builder
```

Immutable fluent accumulator for building multi-contour [`Geom2d.segment`](../../geom2d/sig/GEOM2D.md#type-segment) paths.

## Defaults and fluent path builder

### <a name="val-defaultstroke"></a>`defaultStroke`

```sml
val defaultStroke : stroke_style
```

Default 1 pt solid stroke style with [`CapButt`](#con-capbutt) and `JoinMiter 4.0`.

**Example** `Real.== (#widthPt defaultStroke, 1.0) andalso #cap defaultStroke = CapButt`

### <a name="val-empty"></a>`empty`

```sml
val empty : builder
```

Empty path builder with no open or completed contours.

**Example** `List.null (build empty)`

### <a name="val-moveto"></a>`moveTo`

```sml
val moveTo : Geom2d.point -> builder -> builder
```

`moveTo p b` finishes any open subpath in `b` and starts a new subpath at `p`.

**Example** `List.length (build (lineTo (Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty))) = 1`

### <a name="val-lineto"></a>`lineTo`

```sml
val lineTo : Geom2d.point -> builder -> builder
```

`lineTo p b` appends a straight segment from the current point of `b` to `p`.

Starts a new subpath at `p` if `b` has no current point.

**Example** `List.length (List.hd (build (lineTo (Geom2d.pt (5.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1`

### <a name="val-quadto"></a>`quadTo`

```sml
val quadTo : Geom2d.point * Geom2d.point -> builder -> builder
```

`quadTo (c, p) b` appends a quadratic Bezier from the current point through `c` to `p`.

**Example** `List.length (List.hd (build (quadTo (Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1`

### <a name="val-cubicto"></a>`cubicTo`

```sml
val cubicTo : Geom2d.point * Geom2d.point * Geom2d.point -> builder -> builder
```

`cubicTo (c1, c2, p) b` appends a cubic Bezier with control points `c1`, `c2` to `p`.

**Example** `List.length (List.hd (build (cubicTo (Geom2d.pt (2.0, 6.0), Geom2d.pt (8.0, 6.0), Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1`

### <a name="val-closepath"></a>`closePath`

```sml
val closePath : builder -> builder
```

`closePath b` closes the current subpath back to its initial [`moveTo`](#val-moveto) point.

**Example** `List.length (List.hd (build (closePath (lineTo (Geom2d.pt (0.0, 10.0)) (lineTo (Geom2d.pt (10.0, 0.0)) (moveTo Geom2d.origin empty)))))) = 3`

### <a name="val-build"></a>`build`

```sml
val build : builder -> Geom2d.segment list list
```

`build b` finalizes `b` and returns all accumulated contours in construction order.

**Example** `List.length (build (moveTo (Geom2d.pt (1.0, 1.0)) (lineTo (Geom2d.pt (2.0, 0.0)) (moveTo Geom2d.origin empty)))) = 1`

## Standard shape constructors

### <a name="val-rect"></a>`rect`

```sml
val rect : Geom2d.box -> Geom2d.segment list list
```

`rect box` returns a closed 4-edge contour for axis-aligned rectangle `box`.

**Example** `List.length (List.hd (rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 20.0})) = 4`

### <a name="val-roundedrect"></a>`roundedRect`

```sml
val roundedRect : Geom2d.box * real * real -> Geom2d.segment list list
```

`roundedRect (box, rx, ry)` builds a closed rectangle contour with elliptical corners.

Radii `rx` and `ry` are clamped to half the width and height of `box`.

**Example** `List.length (List.hd (roundedRect ({minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, 3.0, 3.0))) = 8`

### <a name="val-circle"></a>`circle`

```sml
val circle : Geom2d.point * real -> Geom2d.segment list list
```

`circle (center, r)` builds a closed 4-cubic circular contour of radius `r` at `center`.

Returns `[]` when `r <= 0.0` or inputs are non-finite.

**Example** `List.length (List.hd (circle (Geom2d.pt (5.0, 5.0), 10.0))) = 4`

### <a name="val-ellipse"></a>`ellipse`

```sml
val ellipse : Geom2d.point * real * real -> Geom2d.segment list list
```

`ellipse (center, rx, ry)` builds a closed 4-cubic elliptical contour with radii `rx`, `ry`.

Returns `[]` when `rx <= 0.0`, `ry <= 0.0`, or inputs are non-finite.

**Example** `List.length (List.hd (ellipse (Geom2d.origin, 8.0, 4.0))) = 4`

### <a name="val-polyline"></a>`polyline`

```sml
val polyline : Geom2d.point vector -> Geom2d.segment list list
```

`polyline pts` builds an open polyline contour connecting consecutive points in `pts`.

Returns `[]` if `pts` has fewer than 2 points.

**Example** `List.length (List.hd (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 0.0), Geom2d.pt (5.0, 5.0)]))) = 2`

### <a name="val-polygon"></a>`polygon`

```sml
val polygon : Geom2d.point vector -> Geom2d.segment list list
```

`polygon pts` builds a closed polygon contour from vertices `pts`.

Returns `[]` if `pts` has fewer than 2 points.

**Example** `List.length (List.hd (polygon (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (4.0, 0.0), Geom2d.pt (2.0, 3.0)]))) = 3`

### <a name="val-catmullrom"></a>`catmullRom`

```sml
val catmullRom : Geom2d.point vector * bool -> Geom2d.segment list list
```

`catmullRom (pts, closed)` interpolates `pts` with a centripetal Catmull-Rom cubic spline.

Wraps tangents periodically when `closed` is `true`; returns `[]` for fewer than 2 points.

**Example** `List.length (List.hd (catmullRom (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)], false))) = 2`

## Dashing and Kurbo stroke-to-fill expansion

### <a name="val-dashcontours"></a>`dashContours`

```sml
val dashContours : real list * real -> Geom2d.segment list list -> Geom2d.segment list list
```

`dashContours (pattern, offset) contours` splits `contours` along arclength dashes.

Odd-length patterns are doubled per SVG/Cairo rules; non-positive or degenerate patterns leave `contours` unchanged.

**Example** `List.length (dashContours ([4.0, 4.0], 0.0) (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (20.0, 0.0)]))) = 3`

### <a name="val-stroketofill"></a>`strokeToFill`

```sml
val strokeToFill : stroke_style -> Geom2d.segment list list -> Geom2d.segment list list
```

`strokeToFill style contours` expands stroked `contours` into closed `NonZero`\-fillable outlines.

Applies arclength dashing, Kurbo parallel Bezier offsetting (`< 0.05 pt` error) with cusp subdivision, and exact caps and joins.

**Example** `not (List.null (strokeToFill defaultStroke (polyline (Vector.fromList [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0)]))))`

---

<sub>Generated by runedoc from lib/draw/draw\_path\_sig.sml; do not edit.</sub>
