# signature SVG_PATH

[SVG](../README.md) &rsaquo; Graphics &rsaquo; **SVG_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/svg/svg\_path\_sig.sml](../../../../lib/svg/svg_path_sig.sml) |

## Synopsis

```sml
signature SVG_PATH
structure SvgPath : SVG_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SvgPath`](../str/SvgPath.md) |  | [lib/svg/svg\_path.sml](../../../../lib/svg/svg_path.sml) |

W3C SVG 1.1 and SVG 2 path data parsing, formatting, curve algebra, and
shape-to-path constructors.

Supports all 20 SVG path commands (`M/m`, `L/l`, `H/h`, `V/v`, `C/c`, `S/s`,
`Q/q`, `T/t`, `A/a`, `Z/z`), including implicit `L`/`l` continuations after
`M`/`m`, packed negative signs and chained decimals, and single-bit
elliptical-arc flag scanning (`"0150"`).

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Parsing and serialization](#parsing-and-serialization) &middot;
[Algebraic transformations and curve queries](#algebraic-transformations-and-curve-queries) &middot;
[Shape-to-path constructors and splines](#shape-to-path-constructors-and-splines)

## Interface

<pre>
signature SVG_PATH =
sig
  datatype <a href="#type-cmd">cmd</a> =
      <a href="#con-moveto">MoveTo</a> of {<a href="#fld-moveto.rel">rel</a> : bool, <a href="#fld-moveto.pt">pt</a> : Geom2d.point}
    | <a href="#con-lineto">LineTo</a> of {<a href="#fld-lineto.rel">rel</a> : bool, <a href="#fld-lineto.pt">pt</a> : Geom2d.point}
    | <a href="#con-horizto">HorizTo</a> of {<a href="#fld-horizto.rel">rel</a> : bool, <a href="#fld-horizto.x">x</a> : real}
    | <a href="#con-vertto">VertTo</a> of {<a href="#fld-vertto.rel">rel</a> : bool, <a href="#fld-vertto.y">y</a> : real}
    | <a href="#con-cubicto">CubicTo</a> of {<a href="#fld-cubicto.rel">rel</a> : bool, <a href="#fld-cubicto.c1">c1</a> : Geom2d.point, <a href="#fld-cubicto.c2">c2</a> : Geom2d.point, <a href="#fld-cubicto.pt">pt</a> : Geom2d.point}
    | <a href="#con-smoothcubicto">SmoothCubicTo</a> of {<a href="#fld-smoothcubicto.rel">rel</a> : bool, <a href="#fld-smoothcubicto.c2">c2</a> : Geom2d.point, <a href="#fld-smoothcubicto.pt">pt</a> : Geom2d.point}
    | <a href="#con-quadto">QuadTo</a> of {<a href="#fld-quadto.rel">rel</a> : bool, <a href="#fld-quadto.c">c</a> : Geom2d.point, <a href="#fld-quadto.pt">pt</a> : Geom2d.point}
    | <a href="#con-smoothquadto">SmoothQuadTo</a> of {<a href="#fld-smoothquadto.rel">rel</a> : bool, <a href="#fld-smoothquadto.pt">pt</a> : Geom2d.point}
    | <a href="#con-arcto">ArcTo</a> of {
        <a href="#fld-arcto.rel">rel</a> : bool, <a href="#fld-arcto.rx">rx</a> : real, <a href="#fld-arcto.ry">ry</a> : real, <a href="#fld-arcto.xaxisrotation">xAxisRotation</a> : real,
        <a href="#fld-arcto.largearc">largeArc</a> : bool, <a href="#fld-arcto.sweep">sweep</a> : bool, <a href="#fld-arcto.pt">pt</a> : Geom2d.point
      }
    | <a href="#con-closepath">ClosePath</a>
  type <a href="#type-t">t</a> = cmd list
  exception <a href="#exn-patherror">PathError</a> of {<a href="#fld-patherror.offset">offset</a> : int, <a href="#fld-patherror.message">message</a> : string}
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-tocompactstring">toCompactString</a> : {<a href="#fld-tocompactstring.precision">precision</a> : int} -&gt; t -&gt; string
  val <a href="#val-toabsolute">toAbsolute</a> : t -&gt; t
  val <a href="#val-torelative">toRelative</a> : t -&gt; t
  val <a href="#val-expandshorthands">expandShorthands</a> : t -&gt; t
  val <a href="#val-arcstocubics">arcsToCubics</a> : t -&gt; t
  val <a href="#val-tosubpaths">toSubpaths</a> : t -&gt; Geom2d.segment list list
  val <a href="#val-transform">transform</a> : Geom2d.matrix -&gt; t -&gt; t
  val <a href="#val-reverse">reverse</a> : t -&gt; t
  val <a href="#val-bounds">bounds</a> : t -&gt; Geom2d.bbox
  val <a href="#val-totallength">totalLength</a> : t -&gt; real
  val <a href="#val-ofrect">ofRect</a> : {<a href="#fld-ofrect.x">x</a> : real, <a href="#fld-ofrect.y">y</a> : real, <a href="#fld-ofrect.width">width</a> : real, <a href="#fld-ofrect.height">height</a> : real, <a href="#fld-ofrect.rx">rx</a> : real, <a href="#fld-ofrect.ry">ry</a> : real} -&gt; t
  val <a href="#val-ofcircle">ofCircle</a> : {<a href="#fld-ofcircle.cx">cx</a> : real, <a href="#fld-ofcircle.cy">cy</a> : real, <a href="#fld-ofcircle.r">r</a> : real} -&gt; t
  val <a href="#val-ofellipse">ofEllipse</a> : {<a href="#fld-ofellipse.cx">cx</a> : real, <a href="#fld-ofellipse.cy">cy</a> : real, <a href="#fld-ofellipse.rx">rx</a> : real, <a href="#fld-ofellipse.ry">ry</a> : real} -&gt; t
  val <a href="#val-ofline">ofLine</a> : {<a href="#fld-ofline.x1">x1</a> : real, <a href="#fld-ofline.y1">y1</a> : real, <a href="#fld-ofline.x2">x2</a> : real, <a href="#fld-ofline.y2">y2</a> : real} -&gt; t
  val <a href="#val-ofpolyline">ofPolyline</a> : Geom2d.point list -&gt; t
  val <a href="#val-ofpolygon">ofPolygon</a> : Geom2d.point list -&gt; t
  val <a href="#val-catmullrom">catmullRom</a> : {<a href="#fld-catmullrom.tension">tension</a> : real, <a href="#fld-catmullrom.closed">closed</a> : bool} -&gt; Geom2d.point list -&gt; t
end
</pre>

## Types and exceptions

### <a name="type-cmd"></a>`cmd`

```sml
datatype cmd =
    MoveTo of {rel : bool, pt : Geom2d.point}
  | LineTo of {rel : bool, pt : Geom2d.point}
  | HorizTo of {rel : bool, x : real}
  | VertTo of {rel : bool, y : real}
  | CubicTo of {rel : bool, c1 : Geom2d.point, c2 : Geom2d.point, pt : Geom2d.point}
  | SmoothCubicTo of {rel : bool, c2 : Geom2d.point, pt : Geom2d.point}
  | QuadTo of {rel : bool, c : Geom2d.point, pt : Geom2d.point}
  | SmoothQuadTo of {rel : bool, pt : Geom2d.point}
  | ArcTo of {
      rel : bool, rx : real, ry : real, xAxisRotation : real,
      largeArc : bool, sweep : bool, pt : Geom2d.point
    }
  | ClosePath
```

A single SVG path command with absolute (`rel = false`) or relative (`rel = true`) coordinates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-moveto"></a>`MoveTo` | `{rel : bool, pt : Geom2d.point}` | Move to `pt`, starting a new subpath (`M` / `m`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moveto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moveto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-lineto"></a>`LineTo` | `{rel : bool, pt : Geom2d.point}` | Straight line segment to `pt` (`L` / `l`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lineto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-horizto"></a>`HorizTo` | `{rel : bool, x : real}` | Horizontal line segment to coordinate `x` (`H` / `h`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-horizto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-horizto.x"></a>`x` | `real` |  |
| <a name="con-vertto"></a>`VertTo` | `{rel : bool, y : real}` | Vertical line segment to coordinate `y` (`V` / `v`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertto.y"></a>`y` | `real` |  |
| <a name="con-cubicto"></a>`CubicTo` | `{rel : bool, c1 : Geom2d.point, c2 : Geom2d.point, pt : Geom2d.point}` | Cubic Bezier curve with control points `c1`, `c2` and end point `pt` (`C` / `c`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubicto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubicto.c1"></a>`c1` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubicto.c2"></a>`c2` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubicto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-smoothcubicto"></a>`SmoothCubicTo` | `{rel : bool, c2 : Geom2d.point, pt : Geom2d.point}` | Smooth cubic Bezier curve reflecting the prior cubic control point (`S` / `s`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smoothcubicto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smoothcubicto.c2"></a>`c2` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smoothcubicto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-quadto"></a>`QuadTo` | `{rel : bool, c : Geom2d.point, pt : Geom2d.point}` | Quadratic Bezier curve with control point `c` and end point `pt` (`Q` / `q`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quadto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quadto.c"></a>`c` | `Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-quadto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-smoothquadto"></a>`SmoothQuadTo` | `{rel : bool, pt : Geom2d.point}` | Smooth quadratic Bezier curve reflecting the prior quadratic control point (`T` / [`t`](#type-t)). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smoothquadto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smoothquadto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-arcto"></a>`ArcTo` | `{ rel : bool, rx : real, ry : real, xAxisRotation : real, largeArc : bool, sweep : bool, pt : Geom2d.point }` | Elliptical arc segment with radii `(rx, ry)`, rotation in degrees, flags, and end point `pt` (`A` / `a`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.rel"></a>`rel` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.xaxisrotation"></a>`xAxisRotation` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.largearc"></a>`largeArc` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.sweep"></a>`sweep` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arcto.pt"></a>`pt` | `Geom2d.point` |  |
| <a name="con-closepath"></a>`ClosePath` |  | Close the current subpath back to its initial point (`Z` / `z`). |

### <a name="type-t"></a>`t`

```sml
type t = cmd list
```

A parsed or constructed SVG path represented as an ordered list of commands.

### <a name="exn-patherror"></a>`PathError`

```sml
exception PathError of {offset : int, message : string}
```

Raised by [`parse`](#val-parse) on malformed SVG path data, reporting byte `offset` and diagnostic `message`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-patherror.offset"></a>`offset` | `int` |  |
| <a name="fld-patherror.message"></a>`message` | `string` |  |

## Parsing and serialization

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse s` parses an SVG `d` attribute string into a path command list.

Implements W3C SVG 1.1 section 8.3 and SVG 2 section 9.3, including
implicit `L`/`l` continuations after `M`/`m`, packed signs and decimals,
and single-bit elliptical-arc flag scanning without trailing whitespace.

**Raises** [`PathError`](#exn-patherror) if `s` is malformed or non-empty without an initial `M`/`m`.

**Example** `List.length (parse "M0 0 10 20 Z") = 3`

**Example** `case parse "M0 0 a25,25-30 0150,-25" of [MoveTo _, ArcTo {largeArc = false, sweep = true, ...}] => true | _ => false`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString path` formats `path` as readable space-separated SVG path commands at default precision.

**Raises** [`SvgNum.SvgNumberError`](../sig/SVG_NUM.md#exn-svgnumbererror) if any coordinate in `path` is non-finite.

**Example** `toString [MoveTo {rel = false, pt = Geom2d.pt (0.0, 0.0)}, LineTo {rel = false, pt = Geom2d.pt (10.0, ~5.0)}, ClosePath] = "M 0 0 L 10 -5 Z"`

### <a name="val-tocompactstring"></a>`toCompactString`

```sml
val toCompactString : {precision : int} -> t -> string
```

`toCompactString {precision} path` formats `path` compactly at `precision` fractional digits.

Collapses repeated command letters (including `L`/`l` after `M`/`m`) and
omits redundant spaces before `-` and after command letters.

**Raises** [`SvgNum.SvgNumberError`](../sig/SVG_NUM.md#exn-svgnumbererror) if any coordinate in `path` is non-finite.

**Example** `toCompactString {precision = 2} [MoveTo {rel = false, pt = Geom2d.pt (0.0, 0.0)}, LineTo {rel = false, pt = Geom2d.pt (10.0, ~5.0)}, ClosePath] = "M0 0 10-5Z"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocompactstring.precision"></a>`precision` | `int` |  |

## Algebraic transformations and curve queries

### <a name="val-toabsolute"></a>`toAbsolute`

```sml
val toAbsolute : t -> t
```

`toAbsolute path` rewrites every command in `path` to absolute coordinates (`rel = false`).

**Example** `toString (toAbsolute (parse "M 10 20 l 5 -5 h 10")) = "M 10 20 L 15 15 H 25"`

### <a name="val-torelative"></a>`toRelative`

```sml
val toRelative : t -> t
```

`toRelative path` rewrites every command in `path` to relative coordinates (`rel = true`).

**Example** `toString (toAbsolute (toRelative (parse "M 10 20 L 25 35 Z"))) = "M 10 20 L 25 35 Z"`

### <a name="val-expandshorthands"></a>`expandShorthands`

```sml
val expandShorthands : t -> t
```

`expandShorthands path` expands `H`/`h`, `V`/`v`, `S`/`s`, and `T`/[`t`](#type-t) into explicit lines and Beziers.

Applies W3C reflection rules for `S`/`s` and `T`/[`t`](#type-t), resetting reflection
after [`ClosePath`](#con-closepath) or any non-matching command.

**Example** `toString (expandShorthands (parse "M 0 0 C 0 10 10 10 20 0 S 40 -10 40 0")) = "M 0 0 C 0 10 10 10 20 0 C 30 -10 40 -10 40 0"`

### <a name="val-arcstocubics"></a>`arcsToCubics`

```sml
val arcsToCubics : t -> t
```

`arcsToCubics path` replaces every [`ArcTo`](#con-arcto) command in `path` with cubic Bezier segments via [`Geom2d.arcToCubics`](../../geom2d/sig/GEOM2D.md#val-arctocubics).

**Example** `List.all (fn ArcTo _ => false | _ => true) (arcsToCubics (ofCircle {cx = 0.0, cy = 0.0, r = 10.0}))`

### <a name="val-tosubpaths"></a>`toSubpaths`

```sml
val toSubpaths : t -> Geom2d.segment list list
```

`toSubpaths path` converts `path` into lists of absolute [`Geom2d.segment`](../../geom2d/sig/GEOM2D.md#type-segment) values grouped by subpath.

Emits a closing [`Geom2d.SegLine`](../../geom2d/sig/GEOM2D.md#con-segline) on [`ClosePath`](#con-closepath) whenever the current point
differs from the subpath start point.

**Example** `List.length (List.hd (toSubpaths (parse "M 0 0 L 10 0 L 10 10 Z"))) = 3`

### <a name="val-transform"></a>`transform`

```sml
val transform : Geom2d.matrix -> t -> t
```

`transform m path` applies affine matrix `m` to every command in `path`, returning an absolute path.

Elliptical arcs are transformed exactly via [`Geom2d.transformSegment`](../../geom2d/sig/GEOM2D.md#val-transformsegment),
including sweep-flag reversal under negative determinants.

**Example** `toString (transform (Geom2d.translate (5.0, ~2.0)) (parse "M 1 2 H 11")) = "M 6 0 L 16 0"`

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : t -> t
```

`reverse path` reverses the direction of every subpath in `path`, preserving exact curve geometry.

**Example** `toString (reverse (parse "M 0 0 L 10 0 L 10 10")) = "M 10 10 L 10 0 L 0 0"`

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> Geom2d.bbox
```

`bounds path` computes the tight analytical axis-aligned bounding box of `path`.

Uses [`Geom2d.segmentBounds`](../../geom2d/sig/GEOM2D.md#val-segmentbounds) across all subpaths, falling back to [`MoveTo`](#con-moveto)
coordinates when a path has no drawing segments, and [`Geom2d.EmptyBox`](../../geom2d/sig/GEOM2D.md#con-emptybox) for
an empty path.

**Example** `case bounds (parse "M 0 0 Q 5 10 10 0") of Geom2d.Box b => Real.abs (#maxY b - 5.0) < 1.0e~12 | Geom2d.EmptyBox => false`

### <a name="val-totallength"></a>`totalLength`

```sml
val totalLength : t -> real
```

`totalLength path` computes the total arc length of all segments in `path` via [`Geom2d.segmentLength`](../../geom2d/sig/GEOM2D.md#val-segmentlength).

**Example** `Real.abs (totalLength (parse "M 0 0 L 3 4 L 3 10") - 11.0) < 1.0e~12`

## Shape-to-path constructors and splines

### <a name="val-ofrect"></a>`ofRect`

```sml
val ofRect : {x : real, y : real, width : real, height : real, rx : real, ry : real} -> t
```

`ofRect {x, y, width, height, rx, ry}` converts an SVG rectangle to its equivalent path per SVG 2 section 9.2.

Returns `[]` when `width <= 0.0` or `height <= 0.0`. Corner radii `rx` and
`ry` are clamped to `width / 2.0` and `height / 2.0`; if either is `<= 0.0`
a sharp rectangle is emitted, otherwise four elliptical corner arcs.

**Example** `Real.abs (totalLength (ofRect {x = 0.0, y = 0.0, width = 10.0, height = 5.0, rx = 0.0, ry = 0.0}) - 30.0) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofrect.x"></a>`x` | `real` |  |
| <a name="fld-ofrect.y"></a>`y` | `real` |  |
| <a name="fld-ofrect.width"></a>`width` | `real` |  |
| <a name="fld-ofrect.height"></a>`height` | `real` |  |
| <a name="fld-ofrect.rx"></a>`rx` | `real` |  |
| <a name="fld-ofrect.ry"></a>`ry` | `real` |  |

### <a name="val-ofcircle"></a>`ofCircle`

```sml
val ofCircle : {cx : real, cy : real, r : real} -> t
```

`ofCircle {cx, cy, r}` converts a circle of center `(cx, cy)` and radius `r` to a two-arc closed path.

Returns `[]` when `r <= 0.0`.

**Example** `Real.abs (totalLength (ofCircle {cx = 0.0, cy = 0.0, r = 5.0}) - 10.0 * Math.pi) < 1.0e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofcircle.cx"></a>`cx` | `real` |  |
| <a name="fld-ofcircle.cy"></a>`cy` | `real` |  |
| <a name="fld-ofcircle.r"></a>`r` | `real` |  |

### <a name="val-ofellipse"></a>`ofEllipse`

```sml
val ofEllipse : {cx : real, cy : real, rx : real, ry : real} -> t
```

`ofEllipse {cx, cy, rx, ry}` converts an ellipse of center `(cx, cy)` and radii `(rx, ry)` to a two-arc closed path.

Returns `[]` when `rx <= 0.0` or `ry <= 0.0`.

**Example** `case bounds (ofEllipse {cx = 10.0, cy = 20.0, rx = 4.0, ry = 7.0}) of Geom2d.Box b => Real.abs (#minX b - 6.0) < 1.0e~12 andalso Real.abs (#maxY b - 27.0) < 1.0e~12 | Geom2d.EmptyBox => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofellipse.cx"></a>`cx` | `real` |  |
| <a name="fld-ofellipse.cy"></a>`cy` | `real` |  |
| <a name="fld-ofellipse.rx"></a>`rx` | `real` |  |
| <a name="fld-ofellipse.ry"></a>`ry` | `real` |  |

### <a name="val-ofline"></a>`ofLine`

```sml
val ofLine : {x1 : real, y1 : real, x2 : real, y2 : real} -> t
```

`ofLine {x1, y1, x2, y2}` converts a line segment from `(x1, y1)` to `(x2, y2)` to a path.

**Example** `toString (ofLine {x1 = 1.0, y1 = 2.0, x2 = 4.0, y2 = 6.0}) = "M 1 2 L 4 6"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ofline.x1"></a>`x1` | `real` |  |
| <a name="fld-ofline.y1"></a>`y1` | `real` |  |
| <a name="fld-ofline.x2"></a>`x2` | `real` |  |
| <a name="fld-ofline.y2"></a>`y2` | `real` |  |

### <a name="val-ofpolyline"></a>`ofPolyline`

```sml
val ofPolyline : Geom2d.point list -> t
```

`ofPolyline pts` converts a sequence of vertices into an open [`MoveTo`](#con-moveto)/[`LineTo`](#con-lineto) path.

**Example** `toString (ofPolyline [Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0), Geom2d.pt (10.0, 0.0)]) = "M 0 0 L 5 5 L 10 0"`

### <a name="val-ofpolygon"></a>`ofPolygon`

```sml
val ofPolygon : Geom2d.point list -> t
```

`ofPolygon pts` converts a sequence of vertices into a closed [`MoveTo`](#con-moveto)/[`LineTo`](#con-lineto)/[`ClosePath`](#con-closepath) path.

**Example** `toString (ofPolygon [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0), Geom2d.pt (5.0, 10.0)]) = "M 0 0 L 10 0 L 5 10 Z"`

### <a name="val-catmullrom"></a>`catmullRom`

```sml
val catmullRom : {tension : real, closed : bool} -> Geom2d.point list -> t
```

`catmullRom {tension, closed} pts` interpolates `pts` with a smooth Cardinal/Catmull-Rom cubic Bezier spline.

Uses Cardinal tangent scale `(1.0 - tension) / 2.0`, so `tension = 0.0` is
the classic Catmull-Rom spline and `tension = 1.0` yields straight chords.
When `closed = true`, indices wrap cyclically and the path ends with [`ClosePath`](#con-closepath).

**Example** `List.length (catmullRom {tension = 0.0, closed = false} [Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 10.0), Geom2d.pt (20.0, 0.0)]) = 3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-catmullrom.tension"></a>`tension` | `real` |  |
| <a name="fld-catmullrom.closed"></a>`closed` | `bool` |  |

---

<sub>Generated by runedoc from lib/svg/svg\_path\_sig.sml; do not edit.</sub>
