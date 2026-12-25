# signature GEOM2D

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM2D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 83 of 83 entries documented |
| Tests | not listed |
| Source | [lib/geom2d/geom2d\_sig.sml](../../../../lib/geom2d/geom2d_sig.sml) |

## Synopsis

```sml
signature GEOM2D
structure Geom2d :> GEOM2D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom2d`](../str/Geom2d.md) |  | [lib/geom2d/geom2d.sml](../../../../lib/geom2d/geom2d.sml) |

2D affine and curve geometry: points, vectors, monoidal bounding boxes,
3x3 affine matrices, SVG viewBox mapping, Bezier curves, and elliptical arcs.

Matrices use the SVG and PDF column-vector convention `[a c e; b d f; 0 0 1]`
mapping `(x, y)` to `(a * x + c * y + e, b * x + d * y + f)`. Elliptical arcs
follow W3C SVG 1.1 Appendix F.6 (SVG 2 Appendix B.2.4) endpoint-to-center
parameterization with out-of-range radius scaling and Maisonobe cubic Bezier
approximation.

## Contents

[Types](#types) &middot;
[Points and vectors](#points-and-vectors) &middot;
[Axis-aligned bounding boxes](#axis-aligned-bounding-boxes) &middot;
[2D affine transforms](#2d-affine-transforms) &middot;
[SVG viewBox mapping](#svg-viewbox-mapping) &middot;
[Curves, SVG Appendix F.6 arcs, bounds and flattening](#curves-svg-appendix-f6-arcs-bounds-and-flattening) &middot;
[Distance, winding, and contour flattening](#distance-winding-and-contour-flattening)

## Interface

<pre>
signature GEOM2D =
sig
  type <a href="#type-point">point</a> = {<a href="#fld-point.x">x</a> : real, <a href="#fld-point.y">y</a> : real}
  type <a href="#type-vec">vec</a> = {<a href="#fld-vec.dx">dx</a> : real, <a href="#fld-vec.dy">dy</a> : real}
  type <a href="#type-size">size</a> = {<a href="#fld-size.width">width</a> : real, <a href="#fld-size.height">height</a> : real}
  type <a href="#type-box">box</a> = {<a href="#fld-box.minx">minX</a> : real, <a href="#fld-box.miny">minY</a> : real, <a href="#fld-box.maxx">maxX</a> : real, <a href="#fld-box.maxy">maxY</a> : real}
  datatype <a href="#type-bbox">bbox</a> =
      <a href="#con-emptybox">EmptyBox</a>
    | <a href="#con-box">Box</a> of box
  type <a href="#type-matrix">matrix</a> = {<a href="#fld-matrix.a">a</a> : real, <a href="#fld-matrix.b">b</a> : real, <a href="#fld-matrix.c">c</a> : real, <a href="#fld-matrix.d">d</a> : real, <a href="#fld-matrix.e">e</a> : real, <a href="#fld-matrix.f">f</a> : real}
  type <a href="#type-decomposed">decomposed</a> = {
    <a href="#fld-decomposed.tx">tx</a> : real,
    <a href="#fld-decomposed.ty">ty</a> : real,
    <a href="#fld-decomposed.anglerad">angleRad</a> : real,
    <a href="#fld-decomposed.scalex">scaleX</a> : real,
    <a href="#fld-decomposed.scaley">scaleY</a> : real,
    <a href="#fld-decomposed.skewxrad">skewXRad</a> : real
  }
  datatype <a href="#type-align">align</a> =
      <a href="#con-alignnone">AlignNone</a>
    | <a href="#con-xminymin">XMinYMin</a>
    | <a href="#con-xmidymin">XMidYMin</a>
    | <a href="#con-xmaxymin">XMaxYMin</a>
    | <a href="#con-xminymid">XMinYMid</a>
    | <a href="#con-xmidymid">XMidYMid</a>
    | <a href="#con-xmaxymid">XMaxYMid</a>
    | <a href="#con-xminymax">XMinYMax</a>
    | <a href="#con-xmidymax">XMidYMax</a>
    | <a href="#con-xmaxymax">XMaxYMax</a>
  datatype <a href="#type-meet_or_slice">meet_or_slice</a> =
      <a href="#con-meet">Meet</a>
    | <a href="#con-slice">Slice</a>
  type <a href="#type-arc_endpoint">arc_endpoint</a> = {
    <a href="#fld-arc_endpoint.from">from</a> : point,
    <a href="#fld-arc_endpoint.rx">rx</a> : real,
    <a href="#fld-arc_endpoint.ry">ry</a> : real,
    <a href="#fld-arc_endpoint.xaxisrotationdeg">xAxisRotationDeg</a> : real,
    <a href="#fld-arc_endpoint.largearc">largeArc</a> : bool,
    <a href="#fld-arc_endpoint.sweep">sweep</a> : bool,
    <a href="#fld-arc_endpoint.to">to</a> : point
  }
  type <a href="#type-arc_center">arc_center</a> = {
    <a href="#fld-arc_center.cx">cx</a> : real,
    <a href="#fld-arc_center.cy">cy</a> : real,
    <a href="#fld-arc_center.rx">rx</a> : real,
    <a href="#fld-arc_center.ry">ry</a> : real,
    <a href="#fld-arc_center.phirad">phiRad</a> : real,
    <a href="#fld-arc_center.theta1rad">theta1Rad</a> : real,
    <a href="#fld-arc_center.deltathetarad">deltaThetaRad</a> : real
  }
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-segline">SegLine</a> of point * point
    | <a href="#con-segquad">SegQuad</a> of point * point * point
    | <a href="#con-segcubic">SegCubic</a> of point * point * point * point
    | <a href="#con-segarc">SegArc</a> of arc_endpoint
  val <a href="#val-origin">origin</a> : point
  val <a href="#val-zerovec">zeroVec</a> : vec
  val <a href="#val-pt">pt</a> : real * real -&gt; point
  val <a href="#val-vec">vec</a> : real * real -&gt; vec
  val <a href="#val-addvec">addVec</a> : point * vec -&gt; point
  val <a href="#val-subvec">subVec</a> : point * vec -&gt; point
  val <a href="#val-subpt">subPt</a> : point * point -&gt; vec
  val <a href="#val-addvecs">addVecs</a> : vec * vec -&gt; vec
  val <a href="#val-subvecs">subVecs</a> : vec * vec -&gt; vec
  val <a href="#val-negvec">negVec</a> : vec -&gt; vec
  val <a href="#val-scalevec">scaleVec</a> : real * vec -&gt; vec
  val <a href="#val-dot">dot</a> : vec * vec -&gt; real
  val <a href="#val-cross">cross</a> : vec * vec -&gt; real
  val <a href="#val-normsq">normSq</a> : vec -&gt; real
  val <a href="#val-norm">norm</a> : vec -&gt; real
  val <a href="#val-normalize">normalize</a> : vec -&gt; vec
  val <a href="#val-dist">dist</a> : point * point -&gt; real
  val <a href="#val-lerppt">lerpPt</a> : real -&gt; point * point -&gt; point
  val <a href="#val-isfinitepoint">isFinitePoint</a> : point -&gt; bool
  val <a href="#val-emptybbox">emptyBBox</a> : bbox
  val <a href="#val-pointbbox">pointBBox</a> : point -&gt; bbox
  val <a href="#val-expandbbox">expandBBox</a> : bbox * point -&gt; bbox
  val <a href="#val-boxfrompoints">boxFromPoints</a> : point list -&gt; bbox
  val <a href="#val-boxfromrect">boxFromRect</a> : {<a href="#fld-boxfromrect.x">x</a> : real, <a href="#fld-boxfromrect.y">y</a> : real, <a href="#fld-boxfromrect.width">width</a> : real, <a href="#fld-boxfromrect.height">height</a> : real} -&gt; box
  val <a href="#val-unionbox">unionBox</a> : box * box -&gt; box
  val <a href="#val-unionbbox">unionBBox</a> : bbox * bbox -&gt; bbox
  val <a href="#val-intersectbox">intersectBox</a> : box * box -&gt; box option
  val <a href="#val-padbox">padBox</a> : real -&gt; box -&gt; box
  val <a href="#val-padbbox">padBBox</a> : real -&gt; bbox -&gt; bbox
  val <a href="#val-containspoint">containsPoint</a> : box * point -&gt; bool
  val <a href="#val-boxsize">boxSize</a> : box -&gt; size
  val <a href="#val-boxcenter">boxCenter</a> : box -&gt; point
  val <a href="#val-identity">identity</a> : matrix
  val <a href="#val-translate">translate</a> : real * real -&gt; matrix
  val <a href="#val-scale">scale</a> : real * real -&gt; matrix
  val <a href="#val-rotaterad">rotateRad</a> : real -&gt; matrix
  val <a href="#val-rotatedeg">rotateDeg</a> : real -&gt; matrix
  val <a href="#val-rotatearounddeg">rotateAroundDeg</a> : real * real * real -&gt; matrix
  val <a href="#val-skewxdeg">skewXDeg</a> : real -&gt; matrix
  val <a href="#val-skewydeg">skewYDeg</a> : real -&gt; matrix
  val <a href="#val-mul">mul</a> : matrix * matrix -&gt; matrix
  val <a href="#val-det">det</a> : matrix -&gt; real
  val <a href="#val-inverse">inverse</a> : matrix -&gt; matrix option
  val <a href="#val-applypoint">applyPoint</a> : matrix * point -&gt; point
  val <a href="#val-applyvec">applyVec</a> : matrix * vec -&gt; vec
  val <a href="#val-applybox">applyBox</a> : matrix * box -&gt; box
  val <a href="#val-applybbox">applyBBox</a> : matrix * bbox -&gt; bbox
  val <a href="#val-decompose">decompose</a> : matrix -&gt; decomposed option
  val <a href="#val-isfinitematrix">isFiniteMatrix</a> : matrix -&gt; bool
  val <a href="#val-isidentitymatrix">isIdentityMatrix</a> : matrix -&gt; bool
  val <a href="#val-viewboxmatrix">viewBoxMatrix</a> : {
    <a href="#fld-viewboxmatrix.viewbox">viewBox</a> : box,
    <a href="#fld-viewboxmatrix.viewport">viewport</a> : box,
    <a href="#fld-viewboxmatrix.align">align</a> : align,
    <a href="#fld-viewboxmatrix.meetorslice">meetOrSlice</a> : meet_or_slice
  } -&gt; matrix
  val <a href="#val-arctocenter">arcToCenter</a> : arc_endpoint -&gt; arc_center option
  val <a href="#val-arctocubics">arcToCubics</a> : arc_endpoint -&gt; (point * point * point * point) list
  val <a href="#val-quadtocubic">quadToCubic</a> : point * point * point -&gt; point * point * point * point
  val <a href="#val-evalsegment">evalSegment</a> : segment * real -&gt; point
  val <a href="#val-tangentat">tangentAt</a> : segment * real -&gt; vec
  val <a href="#val-startanglerad">startAngleRad</a> : segment -&gt; real option
  val <a href="#val-endanglerad">endAngleRad</a> : segment -&gt; real option
  val <a href="#val-splitsegment">splitSegment</a> : segment * real -&gt; segment * segment
  val <a href="#val-segmentbounds">segmentBounds</a> : segment -&gt; box
  val <a href="#val-segmentlength">segmentLength</a> : segment -&gt; real
  val <a href="#val-flattensegment">flattenSegment</a> : real * segment -&gt; point list
  val <a href="#val-transformsegment">transformSegment</a> : matrix * segment -&gt; segment
  val <a href="#val-isfinitesegment">isFiniteSegment</a> : segment -&gt; bool
  val <a href="#val-segmentstart">segmentStart</a> : segment -&gt; point
  val <a href="#val-segmentend">segmentEnd</a> : segment -&gt; point
  val <a href="#val-contoursbounds">contoursBounds</a> : segment list list -&gt; bbox
  val <a href="#val-transformcontours">transformContours</a> : matrix * segment list list -&gt; segment list list
  val <a href="#val-pointtosegdistsq">pointToSegDistSq</a> : point * point * point -&gt; real
  val <a href="#val-windingnumber">windingNumber</a> : point * (point * point) list -&gt; int
  val <a href="#val-flattencontours">flattenContours</a> : real * segment list list -&gt; (point * point) list
end
</pre>

## Types

### <a name="type-point"></a>`point`

```sml
type point = {x : real, y : real}
```

A 2D Cartesian point with horizontal `x` and vertical `y` coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point.x"></a>`x` | `real` |  |
| <a name="fld-point.y"></a>`y` | `real` |  |

### <a name="type-vec"></a>`vec`

```sml
type vec = {dx : real, dy : real}
```

A 2D displacement or tangent vector `(dx, dy)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vec.dx"></a>`dx` | `real` |  |
| <a name="fld-vec.dy"></a>`dy` | `real` |  |

### <a name="type-size"></a>`size`

```sml
type size = {width : real, height : real}
```

Width and height extents of a 2D rectangle or bounding box.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-size.width"></a>`width` | `real` |  |
| <a name="fld-size.height"></a>`height` | `real` |  |

### <a name="type-box"></a>`box`

```sml
type box = {minX : real, minY : real, maxX : real, maxY : real}
```

A non-empty axis-aligned bounding box `[minX, maxX] x [minY, maxY]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box.minx"></a>`minX` | `real` |  |
| <a name="fld-box.miny"></a>`minY` | `real` |  |
| <a name="fld-box.maxx"></a>`maxX` | `real` |  |
| <a name="fld-box.maxy"></a>`maxY` | `real` |  |

### <a name="type-bbox"></a>`bbox`

```sml
datatype bbox =
    EmptyBox
  | Box of box
```

An axis-aligned bounding box that may be empty, forming a monoid under [`unionBBox`](#val-unionbbox).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptybox"></a>`EmptyBox` |  | the empty bounding box, identity for [`unionBBox`](#val-unionbbox) |
| <a name="con-box"></a>`Box` | `box` | a non-empty bounding box |

### <a name="type-matrix"></a>`matrix`

```sml
type matrix = {a : real, b : real, c : real, d : real, e : real, f : real}
```

A 2D affine matrix `[a c e; b d f; 0 0 1]`, matching SVG `matrix(a b c d e f)` and PDF `cm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix.a"></a>`a` | `real` |  |
| <a name="fld-matrix.b"></a>`b` | `real` |  |
| <a name="fld-matrix.c"></a>`c` | `real` |  |
| <a name="fld-matrix.d"></a>`d` | `real` |  |
| <a name="fld-matrix.e"></a>`e` | `real` |  |
| <a name="fld-matrix.f"></a>`f` | `real` |  |

### <a name="type-decomposed"></a>`decomposed`

```sml
type decomposed = {
  tx : real,
  ty : real,
  angleRad : real,
  scaleX : real,
  scaleY : real,
  skewXRad : real
}
```

QR-style decomposition of an invertible affine matrix as translation, rotation, X-skew and scale.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decomposed.tx"></a>`tx` | `real` |  |
| <a name="fld-decomposed.ty"></a>`ty` | `real` |  |
| <a name="fld-decomposed.anglerad"></a>`angleRad` | `real` |  |
| <a name="fld-decomposed.scalex"></a>`scaleX` | `real` |  |
| <a name="fld-decomposed.scaley"></a>`scaleY` | `real` |  |
| <a name="fld-decomposed.skewxrad"></a>`skewXRad` | `real` |  |

### <a name="type-align"></a>`align`

```sml
datatype align =
    AlignNone
  | XMinYMin
  | XMidYMin
  | XMaxYMin
  | XMinYMid
  | XMidYMid
  | XMaxYMid
  | XMinYMax
  | XMidYMax
  | XMaxYMax
```

Viewport alignment modes matching W3C SVG `preserveAspectRatio`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alignnone"></a>`AlignNone` |  | stretch independently along X and Y without preserving aspect ratio |
| <a name="con-xminymin"></a>`XMinYMin` |  | align viewBox minimum X and minimum Y with viewport |
| <a name="con-xmidymin"></a>`XMidYMin` |  | align viewBox midpoint X and minimum Y with viewport |
| <a name="con-xmaxymin"></a>`XMaxYMin` |  | align viewBox maximum X and minimum Y with viewport |
| <a name="con-xminymid"></a>`XMinYMid` |  | align viewBox minimum X and midpoint Y with viewport |
| <a name="con-xmidymid"></a>`XMidYMid` |  | center viewBox in viewport along both X and Y |
| <a name="con-xmaxymid"></a>`XMaxYMid` |  | align viewBox maximum X and midpoint Y with viewport |
| <a name="con-xminymax"></a>`XMinYMax` |  | align viewBox minimum X and maximum Y with viewport |
| <a name="con-xmidymax"></a>`XMidYMax` |  | align viewBox midpoint X and maximum Y with viewport |
| <a name="con-xmaxymax"></a>`XMaxYMax` |  | align viewBox maximum X and maximum Y with viewport |

### <a name="type-meet_or_slice"></a>`meet_or_slice`

```sml
datatype meet_or_slice =
    Meet
  | Slice
```

Aspect-ratio fitting mode for SVG `preserveAspectRatio`: contain ([`Meet`](#con-meet)) or cover ([`Slice`](#con-slice)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-meet"></a>`Meet` |  | scale uniformly so the entire viewBox fits inside the viewport |
| <a name="con-slice"></a>`Slice` |  | scale uniformly so the entire viewport is covered by the viewBox |

### <a name="type-arc_endpoint"></a>`arc_endpoint`

```sml
type arc_endpoint = {
  from : point,
  rx : real,
  ry : real,
  xAxisRotationDeg : real,
  largeArc : bool,
  sweep : bool,
  to : point
}
```

Endpoint parameterization of an SVG elliptical arc segment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arc_endpoint.from"></a>`from` | `point` |  |
| <a name="fld-arc_endpoint.rx"></a>`rx` | `real` |  |
| <a name="fld-arc_endpoint.ry"></a>`ry` | `real` |  |
| <a name="fld-arc_endpoint.xaxisrotationdeg"></a>`xAxisRotationDeg` | `real` |  |
| <a name="fld-arc_endpoint.largearc"></a>`largeArc` | `bool` |  |
| <a name="fld-arc_endpoint.sweep"></a>`sweep` | `bool` |  |
| <a name="fld-arc_endpoint.to"></a>`to` | `point` |  |

### <a name="type-arc_center"></a>`arc_center`

```sml
type arc_center = {
  cx : real,
  cy : real,
  rx : real,
  ry : real,
  phiRad : real,
  theta1Rad : real,
  deltaThetaRad : real
}
```

Center parameterization of an elliptical arc per W3C SVG Appendix F.6.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arc_center.cx"></a>`cx` | `real` |  |
| <a name="fld-arc_center.cy"></a>`cy` | `real` |  |
| <a name="fld-arc_center.rx"></a>`rx` | `real` |  |
| <a name="fld-arc_center.ry"></a>`ry` | `real` |  |
| <a name="fld-arc_center.phirad"></a>`phiRad` | `real` |  |
| <a name="fld-arc_center.theta1rad"></a>`theta1Rad` | `real` |  |
| <a name="fld-arc_center.deltathetarad"></a>`deltaThetaRad` | `real` |  |

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    SegLine of point * point
  | SegQuad of point * point * point
  | SegCubic of point * point * point * point
  | SegArc of arc_endpoint
```

A single parametric 2D path segment: line, quadratic Bezier, cubic Bezier, or elliptical arc.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-segline"></a>`SegLine` | `point * point` | straight line segment from `p0` to `p1` |
| <a name="con-segquad"></a>`SegQuad` | `point * point * point` | quadratic Bezier `(p0, p1, p2)` |
| <a name="con-segcubic"></a>`SegCubic` | `point * point * point * point` | cubic Bezier `(p0, p1, p2, p3)` |
| <a name="con-segarc"></a>`SegArc` | `arc_endpoint` | elliptical arc in SVG endpoint form |

## Points and vectors

### <a name="val-origin"></a>`origin`

```sml
val origin : point
```

The origin point `(0.0, 0.0)`.

**Example** `Real.== (#x origin, 0.0) andalso Real.== (#y origin, 0.0)`

### <a name="val-zerovec"></a>`zeroVec`

```sml
val zeroVec : vec
```

The zero 2D vector `(0.0, 0.0)`.

**Example** `Real.== (#dx zeroVec, 0.0) andalso Real.== (#dy zeroVec, 0.0)`

### <a name="val-pt"></a>`pt`

```sml
val pt : real * real -> point
```

`pt (x, y)` constructs the point `{x = x, y = y}`.

**Example** `Real.== (#x (pt (3.0, 4.0)), 3.0)`

### <a name="val-vec"></a>`vec`

```sml
val vec : real * real -> vec
```

`vec (dx, dy)` constructs the vector `{dx = dx, dy = dy}`.

**Example** `Real.== (#dy (vec (1.0, ~2.0)), ~2.0)`

### <a name="val-addvec"></a>`addVec`

```sml
val addVec : point * vec -> point
```

`addVec (p, v)` translates point `p` by displacement vector `v`.

**Example** `Real.== (#x (addVec (pt (1.0, 2.0), vec (3.0, 4.0))), 4.0)`

### <a name="val-subvec"></a>`subVec`

```sml
val subVec : point * vec -> point
```

`subVec (p, v)` translates point `p` by the negation of vector `v`.

**Example** `Real.== (#x (subVec (pt (5.0, 4.0), vec (2.0, 1.0))), 3.0)`

### <a name="val-subpt"></a>`subPt`

```sml
val subPt : point * point -> vec
```

`subPt (p1, p2)` is the displacement vector from `p2` to `p1`, `p1 - p2`.

**Example** `Real.== (#dx (subPt (pt (5.0, 2.0), pt (2.0, 6.0))), 3.0)`

### <a name="val-addvecs"></a>`addVecs`

```sml
val addVecs : vec * vec -> vec
```

`addVecs (u, v)` is the componentwise vector sum `u + v`.

**Example** `Real.== (#dx (addVecs (vec (1.0, 2.0), vec (3.0, 4.0))), 4.0)`

### <a name="val-subvecs"></a>`subVecs`

```sml
val subVecs : vec * vec -> vec
```

`subVecs (u, v)` is the componentwise vector difference `u - v`.

**Example** `Real.== (#dy (subVecs (vec (5.0, 7.0), vec (1.0, 2.0))), 5.0)`

### <a name="val-negvec"></a>`negVec`

```sml
val negVec : vec -> vec
```

`negVec v` negates both components of vector `v`.

**Example** `Real.== (#dx (negVec (vec (3.0, ~4.0))), ~3.0)`

### <a name="val-scalevec"></a>`scaleVec`

```sml
val scaleVec : real * vec -> vec
```

`scaleVec (s, v)` multiplies both components of vector `v` by scalar `s`.

**Example** `Real.== (#dy (scaleVec (2.5, vec (2.0, 4.0))), 10.0)`

### <a name="val-dot"></a>`dot`

```sml
val dot : vec * vec -> real
```

`dot (u, v)` is the Euclidean inner product `u.dx * v.dx + u.dy * v.dy`.

**Example** `Real.== (dot (vec (1.0, 2.0), vec (3.0, 4.0)), 11.0)`

### <a name="val-cross"></a>`cross`

```sml
val cross : vec * vec -> real
```

`cross (u, v)` is the 2D signed cross product `u.dx * v.dy - u.dy * v.dx`.

**Example** `Real.== (cross (vec (1.0, 0.0), vec (0.0, 1.0)), 1.0)`

### <a name="val-normsq"></a>`normSq`

```sml
val normSq : vec -> real
```

`normSq v` is the squared Euclidean length `dot (v, v)`.

**Example** `Real.== (normSq (vec (3.0, 4.0)), 25.0)`

### <a name="val-norm"></a>`norm`

```sml
val norm : vec -> real
```

`norm v` is the Euclidean length of vector `v`.

**Example** `Real.== (norm (vec (3.0, 4.0)), 5.0)`

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : vec -> vec
```

`normalize v` returns the unit vector in the direction of `v`, or [`zeroVec`](#val-zerovec) when zero.

**Example** `Real.abs (norm (normalize (vec (3.0, 4.0))) - 1.0) < 1.0e~12`

### <a name="val-dist"></a>`dist`

```sml
val dist : point * point -> real
```

`dist (p1, p2)` is the Euclidean distance between `p1` and `p2`.

**Example** `Real.== (dist (pt (1.0, 2.0), pt (4.0, 6.0)), 5.0)`

### <a name="val-lerppt"></a>`lerpPt`

```sml
val lerpPt : real -> point * point -> point
```

`lerpPt t (p0, p1)` linearly interpolates between `p0` at `t = 0.0` and `p1` at `t = 1.0`.

**Example** `Real.== (#x (lerpPt 0.25 (pt (0.0, 0.0), pt (8.0, 4.0))), 2.0)`

### <a name="val-isfinitepoint"></a>`isFinitePoint`

```sml
val isFinitePoint : point -> bool
```

`isFinitePoint p` returns `true` iff both coordinates of `p` are finite reals.

## Axis-aligned bounding boxes

### <a name="val-emptybbox"></a>`emptyBBox`

```sml
val emptyBBox : bbox
```

The empty 2D bounding box [`EmptyBox`](#con-emptybox), left and right identity of [`unionBBox`](#val-unionbbox).

**Example** `case emptyBBox of EmptyBox => true | Box _ => false`

### <a name="val-pointbbox"></a>`pointBBox`

```sml
val pointBBox : point -> bbox
```

`pointBBox p` returns the degenerate [`Box`](#con-box) whose minimum and maximum corners both equal `p`.

**Example** `case pointBBox (pt (1.0, 2.0)) of Box b => Real.== (#minX b, 1.0) andalso Real.== (#maxY b, 2.0) | EmptyBox => false`

### <a name="val-expandbbox"></a>`expandBBox`

```sml
val expandBBox : bbox * point -> bbox
```

`expandBBox (bb, p)` returns the smallest [`bbox`](#type-bbox) containing both `bb` and point `p`.

**Example** `case expandBBox (emptyBBox, pt (4.0, 5.0)) of Box b => Real.== (#maxX b, 4.0) | EmptyBox => false`

### <a name="val-boxfrompoints"></a>`boxFromPoints`

```sml
val boxFromPoints : point list -> bbox
```

`boxFromPoints pts` is the tight bounding box of `pts`, or [`EmptyBox`](#con-emptybox) if `pts` is empty.

**Example** `case boxFromPoints [] of EmptyBox => true | Box _ => false`

### <a name="val-boxfromrect"></a>`boxFromRect`

```sml
val boxFromRect : {x : real, y : real, width : real, height : real} -> box
```

`boxFromRect {x, y, width, height}` converts a rectangle to a normalized bounding box.

Negative `width` or `height` is normalized so `minX <= maxX` and `minY <= maxY`.

**Example** `Real.== (#maxX (boxFromRect {x = 10.0, y = 20.0, width = 30.0, height = 40.0}), 40.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxfromrect.x"></a>`x` | `real` |  |
| <a name="fld-boxfromrect.y"></a>`y` | `real` |  |
| <a name="fld-boxfromrect.width"></a>`width` | `real` |  |
| <a name="fld-boxfromrect.height"></a>`height` | `real` |  |

### <a name="val-unionbox"></a>`unionBox`

```sml
val unionBox : box * box -> box
```

`unionBox (a, b)` is the smallest bounding box containing both `a` and `b`.

**Example** `Real.== (#maxX (unionBox (boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0}, boxFromRect {x = 3.0, y = 1.0, width = 4.0, height = 1.0})), 7.0)`

### <a name="val-unionbbox"></a>`unionBBox`

```sml
val unionBBox : bbox * bbox -> bbox
```

`unionBBox (a, b)` is the monoidal union of two possibly empty bounding boxes.

[`EmptyBox`](#con-emptybox) is the left and right identity.

**Example** `case unionBBox (EmptyBox, Box (boxFromRect {x = 1.0, y = 2.0, width = 3.0, height = 4.0})) of Box b => Real.== (#minX b, 1.0) | EmptyBox => false`

### <a name="val-intersectbox"></a>`intersectBox`

```sml
val intersectBox : box * box -> box option
```

`intersectBox (a, b)` is `SOME c` where `c` is the overlap of `a` and `b`, or `NONE` if disjoint.

Touching boxes sharing an edge or corner yield a zero-width or zero-height box.

**Example** `isSome (intersectBox (boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0}, boxFromRect {x = 3.0, y = 3.0, width = 5.0, height = 5.0}))`

### <a name="val-padbox"></a>`padBox`

```sml
val padBox : real -> box -> box
```

`padBox d b` expands `b` outward by `d` on all four sides.

A negative `d` shrinks `b`; if `2.0 * d` exceeds an extent, that axis collapses to its midpoint.

**Example** `Real.== (#minX (padBox 2.0 (boxFromRect {x = 10.0, y = 10.0, width = 5.0, height = 5.0})), 8.0)`

### <a name="val-padbbox"></a>`padBBox`

```sml
val padBBox : real -> bbox -> bbox
```

`padBBox d bb` pads `bb` by `d` if non-empty, leaving [`EmptyBox`](#con-emptybox) unchanged.

**Example** `case padBBox 5.0 EmptyBox of EmptyBox => true | Box _ => false`

### <a name="val-containspoint"></a>`containsPoint`

```sml
val containsPoint : box * point -> bool
```

`containsPoint (b, p)` is `true` iff `p` lies inside or on the boundary of `b`.

**Example** `containsPoint (boxFromRect {x = 0.0, y = 0.0, width = 10.0, height = 10.0}, pt (10.0, 5.0))`

### <a name="val-boxsize"></a>`boxSize`

```sml
val boxSize : box -> size
```

`boxSize b` returns the width and height of `b`.

**Example** `Real.== (#height (boxSize (boxFromRect {x = 1.0, y = 2.0, width = 5.0, height = 8.0})), 8.0)`

### <a name="val-boxcenter"></a>`boxCenter`

```sml
val boxCenter : box -> point
```

`boxCenter b` returns the center point of `b`.

**Example** `Real.== (#x (boxCenter (boxFromRect {x = 2.0, y = 4.0, width = 6.0, height = 8.0})), 5.0)`

## 2D affine transforms

### <a name="val-identity"></a>`identity`

```sml
val identity : matrix
```

The 2D identity matrix `{a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0}`.

**Example** `Real.== (det identity, 1.0)`

### <a name="val-translate"></a>`translate`

```sml
val translate : real * real -> matrix
```

`translate (tx, ty)` is the translation matrix shifting by `(tx, ty)`.

**Example** `Real.== (#x (applyPoint (translate (5.0, ~3.0), pt (1.0, 2.0))), 6.0)`

### <a name="val-scale"></a>`scale`

```sml
val scale : real * real -> matrix
```

`scale (sx, sy)` is the scaling matrix multiplying X by `sx` and Y by `sy`.

**Example** `Real.== (det (scale (2.0, 3.0)), 6.0)`

### <a name="val-rotaterad"></a>`rotateRad`

```sml
val rotateRad : real -> matrix
```

`rotateRad rad` is the rotation matrix by `rad` radians around the origin.

Follows the SVG coordinate convention: `(1, 0)` rotates to `(cos rad, sin rad)`.

**Example** `Real.abs (#y (applyPoint (rotateRad (Math.pi / 2.0), pt (1.0, 0.0))) - 1.0) < 1.0e~12`

### <a name="val-rotatedeg"></a>`rotateDeg`

```sml
val rotateDeg : real -> matrix
```

`rotateDeg deg` is the rotation matrix by `deg` degrees around the origin.

**Example** `Real.abs (#x (applyPoint (rotateDeg 180.0, pt (1.0, 0.0))) + 1.0) < 1.0e~12`

### <a name="val-rotatearounddeg"></a>`rotateAroundDeg`

```sml
val rotateAroundDeg : real * real * real -> matrix
```

`rotateAroundDeg (deg, cx, cy)` rotates by `deg` degrees around pivot `(cx, cy)`.

Equivalent to `translate (cx, cy) * rotateDeg deg * translate (~cx, ~cy)`.

**Example** `let val p = applyPoint (rotateAroundDeg (90.0, 10.0, 10.0), pt (10.0, 10.0)) in Real.abs (#x p - 10.0) < 1.0e~12 andalso Real.abs (#y p - 10.0) < 1.0e~12 end`

### <a name="val-skewxdeg"></a>`skewXDeg`

```sml
val skewXDeg : real -> matrix
```

`skewXDeg deg` is the horizontal skew matrix with `c = tan(deg)`.

**Example** `Real.abs (#x (applyPoint (skewXDeg 45.0, pt (0.0, 2.0))) - 2.0) < 1.0e~12`

### <a name="val-skewydeg"></a>`skewYDeg`

```sml
val skewYDeg : real -> matrix
```

`skewYDeg deg` is the vertical skew matrix with `b = tan(deg)`.

**Example** `Real.abs (#y (applyPoint (skewYDeg 45.0, pt (2.0, 0.0))) - 2.0) < 1.0e~12`

### <a name="val-mul"></a>`mul`

```sml
val mul : matrix * matrix -> matrix
```

`mul (m1, m2)` multiplies matrices `m1` and `m2` so `applyPoint (mul (m1, m2), p) = applyPoint (m1, applyPoint (m2, p))`.

**Example** `Real.== (#x (applyPoint (mul (translate (10.0, 0.0), scale (2.0, 2.0)), pt (3.0, 0.0))), 16.0)`

### <a name="val-det"></a>`det`

```sml
val det : matrix -> real
```

`det m` is the determinant `a * d - b * c` of the linear part of `m`.

**Example** `Real.== (det (scale (~2.0, 3.0)), ~6.0)`

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : matrix -> matrix option
```

`inverse m` returns `SOME mInv` such that `mul (m, mInv) = identity`, or `NONE` when `|det m| < 1e~12`.

**Example** `not (isSome (inverse (scale (1.0, 0.0))))`

### <a name="val-applypoint"></a>`applyPoint`

```sml
val applyPoint : matrix * point -> point
```

`applyPoint (m, p)` applies affine transform `m` to point `p`.

**Example** `Real.== (#y (applyPoint (translate (1.0, 2.0), pt (3.0, 4.0))), 6.0)`

### <a name="val-applyvec"></a>`applyVec`

```sml
val applyVec : matrix * vec -> vec
```

`applyVec (m, v)` applies the linear part of `m` to vector `v`, ignoring translation.

**Example** `Real.== (#dx (applyVec (translate (99.0, 99.0), vec (2.0, 3.0))), 2.0)`

### <a name="val-applybox"></a>`applyBox`

```sml
val applyBox : matrix * box -> box
```

`applyBox (m, b)` returns the tight axis-aligned bounding box of all four transformed corners of `b`.

**Example** `Real.== (#maxX (applyBox (scale (2.0, 3.0), boxFromRect {x = 1.0, y = 2.0, width = 4.0, height = 5.0})), 10.0)`

### <a name="val-applybbox"></a>`applyBBox`

```sml
val applyBBox : matrix * bbox -> bbox
```

`applyBBox (m, bb)` transforms `bb` with [`applyBox`](#val-applybox) if non-empty, leaving [`EmptyBox`](#con-emptybox) unchanged.

**Example** `case applyBBox (scale (2.0, 2.0), EmptyBox) of EmptyBox => true | Box _ => false`

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : matrix -> decomposed option
```

`decompose m` factors an invertible matrix into translation, rotation, X-skew and scale, or `NONE` if singular.

Recomposition obeys `mul (translate (tx, ty), mul (rotateRad angleRad, mul (skewXDeg (skewXRad * 180.0 / Math.pi), scale (scaleX, scaleY)))) = m`.

**Example** `case decompose (translate (3.0, 4.0)) of SOME d => Real.== (#tx d, 3.0) andalso Real.== (#ty d, 4.0) | NONE => false`

### <a name="val-isfinitematrix"></a>`isFiniteMatrix`

```sml
val isFiniteMatrix : matrix -> bool
```

`isFiniteMatrix m` returns `true` iff all six entries of `m` are finite reals.

### <a name="val-isidentitymatrix"></a>`isIdentityMatrix`

```sml
val isIdentityMatrix : matrix -> bool
```

`isIdentityMatrix m` returns `true` iff `m` equals [`identity`](#val-identity) within `1.0e~12` in every entry.

## SVG viewBox mapping

### <a name="val-viewboxmatrix"></a>`viewBoxMatrix`

```sml
val viewBoxMatrix : {
  viewBox : box,
  viewport : box,
  align : align,
  meetOrSlice : meet_or_slice
} -> matrix
```

`viewBoxMatrix {viewBox, viewport, align, meetOrSlice}` computes the exact W3C SVG viewport-fitting matrix.

Follows W3C SVG 1.1 section 7.8 and SVG 2 section 8.4 across all 10 `align` modes and [`Meet`](#con-meet)/[`Slice`](#con-slice). Returns [`identity`](#val-identity) if `viewBox` has non-positive width or height.

**Example** `let val m = viewBoxMatrix {viewBox = boxFromRect {x = 0.0, y = 0.0, width = 100.0, height = 50.0}, viewport = boxFromRect {x = 0.0, y = 0.0, width = 200.0, height = 200.0}, align = XMidYMid, meetOrSlice = Meet} val p = applyPoint (m, pt (0.0, 0.0)) in Real.== (#x p, 0.0) andalso Real.== (#y p, 50.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-viewboxmatrix.viewbox"></a>`viewBox` | `box` |  |
| <a name="fld-viewboxmatrix.viewport"></a>`viewport` | `box` |  |
| <a name="fld-viewboxmatrix.align"></a>`align` | `align` |  |
| <a name="fld-viewboxmatrix.meetorslice"></a>`meetOrSlice` | `meet_or_slice` |  |

## Curves, SVG Appendix F.6 arcs, bounds and flattening

### <a name="val-arctocenter"></a>`arcToCenter`

```sml
val arcToCenter : arc_endpoint -> arc_center option
```

`arcToCenter arc` converts an SVG endpoint arc to center parameterization per W3C Appendix F.6.5-F.6.6.

Returns `NONE` when `from` equals `to` or either radius is zero. Out-of-range radii (`Lambda > 1`) are scaled up uniformly per F.6.6.

**Example** `case arcToCenter {from = pt (1.0, 0.0), rx = 1.0, ry = 1.0, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = pt (0.0, 1.0)} of SOME c => Real.abs (#cx c) < 1.0e~12 andalso Real.abs (#cy c) < 1.0e~12 | NONE => false`

### <a name="val-arctocubics"></a>`arcToCubics`

```sml
val arcToCubics : arc_endpoint -> (point * point * point * point) list
```

`arcToCubics arc` approximates an elliptical arc as cubic Bezier segments using Maisonobe's method.

Splits the sweep into `k = max 1 (ceil (|deltaTheta| / (pi / 4)))` cubics so every point stays within `1e~5 * r` of the true ellipse. Degenerate zero-radius arcs fall back to a line cubic; coincident endpoints yield `[]`.

**Example** `List.length (arcToCubics {from = pt (1.0, 0.0), rx = 1.0, ry = 1.0, xAxisRotationDeg = 0.0, largeArc = false, sweep = true, to = pt (0.0, 1.0)}) >= 2`

### <a name="val-quadtocubic"></a>`quadToCubic`

```sml
val quadToCubic : point * point * point -> point * point * point * point
```

`quadToCubic (p0, p1, p2)` degree-elevates a quadratic Bezier to an identical cubic Bezier.

**Example** `let val (q0, q1, q2, q3) = quadToCubic (pt (0.0, 0.0), pt (3.0, 6.0), pt (6.0, 0.0)) in Real.== (#x q1, 2.0) andalso Real.== (#y q2, 4.0) end`

### <a name="val-evalsegment"></a>`evalSegment`

```sml
val evalSegment : segment * real -> point
```

`evalSegment (seg, t)` evaluates parametric segment `seg` at parameter `t` in `[0.0, 1.0]`.

**Example** `Real.== (#x (evalSegment (SegLine (pt (0.0, 0.0), pt (10.0, 0.0)), 0.5)), 5.0)`

### <a name="val-tangentat"></a>`tangentAt`

```sml
val tangentAt : segment * real -> vec
```

`tangentAt (seg, t)` returns the tangent vector of `seg` at parameter `t`.

At endpoints with coincident control points, falls back to higher-order differences per SVG 2 section 9.5 so directionality is preserved.

**Example** `Real.== (#dx (tangentAt (SegLine (pt (1.0, 2.0), pt (4.0, 6.0)), 0.5)), 3.0)`

### <a name="val-startanglerad"></a>`startAngleRad`

```sml
val startAngleRad : segment -> real option
```

`startAngleRad seg` is the initial tangent direction of `seg` in radians, or `NONE` if zero-length.

Handles coincident control points (`P0 = P1` or `P0 = P1 = P2`) per SVG 2 section 9.5.

**Example** `case startAngleRad (SegLine (pt (0.0, 0.0), pt (0.0, 5.0))) of SOME a => Real.abs (a - Math.pi / 2.0) < 1.0e~12 | NONE => false`

### <a name="val-endanglerad"></a>`endAngleRad`

```sml
val endAngleRad : segment -> real option
```

`endAngleRad seg` is the final tangent direction of `seg` in radians, or `NONE` if zero-length.

Handles coincident control points (`P2 = P3` or `P1 = P2 = P3`) per SVG 2 section 9.5.

**Example** `not (isSome (endAngleRad (SegLine (pt (2.0, 2.0), pt (2.0, 2.0)))))`

### <a name="val-splitsegment"></a>`splitSegment`

```sml
val splitSegment : segment * real -> segment * segment
```

`splitSegment (seg, t)` subdivides `seg` at parameter `t` into two contiguous sub-segments.

Uses De Casteljau subdivision for Beziers and exact angular splitting for elliptical arcs.

**Example** `let val (s1, s2) = splitSegment (SegLine (pt (0.0, 0.0), pt (10.0, 0.0)), 0.4) in Real.abs (#x (evalSegment (s1, 1.0)) - 4.0) < 1.0e~12 andalso Real.abs (#x (evalSegment (s2, 0.0)) - 4.0) < 1.0e~12 end`

### <a name="val-segmentbounds"></a>`segmentBounds`

```sml
val segmentBounds : segment -> box
```

`segmentBounds seg` computes the exact analytical tight axis-aligned bounding box of `seg`.

Solves derivative roots for quadratics and cubics (with stable quadratic formula and linear fallback) and checks swept ellipse extrema for arcs.

**Example** `Real.abs (#maxY (segmentBounds (SegQuad (pt (0.0, 0.0), pt (5.0, 10.0), pt (10.0, 0.0)))) - 5.0) < 1.0e~12`

### <a name="val-segmentlength"></a>`segmentLength`

```sml
val segmentLength : segment -> real
```

`segmentLength seg` computes the arc length of `seg` using subdivided 5-point Gauss-Legendre quadrature.

**Example** `Real.== (segmentLength (SegLine (pt (0.0, 0.0), pt (3.0, 4.0))), 5.0)`

### <a name="val-flattensegment"></a>`flattenSegment`

```sml
val flattenSegment : real * segment -> point list
```

`flattenSegment (tol, seg)` adaptively approximates `seg` as a polyline within flatness tolerance `tol`.

The returned list always begins at the start point and ends at the end point of `seg`.

**Example** `List.length (flattenSegment (0.1, SegLine (pt (0.0, 0.0), pt (10.0, 0.0)))) = 2`

### <a name="val-transformsegment"></a>`transformSegment`

```sml
val transformSegment : matrix * segment -> segment
```

`transformSegment (m, seg)` applies affine transform `m` to `seg`, preserving segment kind.

Elliptical arcs are transformed exactly via 2x2 symmetric eigendecomposition of the transformed axes, flipping `sweep` when `det m < 0.0`.

**Example** `Real.== (#x (evalSegment (transformSegment (translate (5.0, 0.0), SegLine (pt (1.0, 0.0), pt (2.0, 0.0))), 1.0)), 7.0)`

### <a name="val-isfinitesegment"></a>`isFiniteSegment`

```sml
val isFiniteSegment : segment -> bool
```

`isFiniteSegment seg` returns `true` iff every coordinate and parameter of `seg` is finite.

### <a name="val-segmentstart"></a>`segmentStart`

```sml
val segmentStart : segment -> point
```

`segmentStart seg` returns the starting endpoint of `seg`.

### <a name="val-segmentend"></a>`segmentEnd`

```sml
val segmentEnd : segment -> point
```

`segmentEnd seg` returns the ending endpoint of `seg`.

### <a name="val-contoursbounds"></a>`contoursBounds`

```sml
val contoursBounds : segment list list -> bbox
```

`contoursBounds contours` computes the tight bounding box of all finite segments in `contours`, or [`EmptyBox`](#con-emptybox).

### <a name="val-transformcontours"></a>`transformContours`

```sml
val transformContours : matrix * segment list list -> segment list list
```

`transformContours (m, contours)` applies finite affine transform `m` to every finite segment in `contours`, returning `[]` if `m` is non-finite.

## Distance, winding, and contour flattening

### <a name="val-pointtosegdistsq"></a>`pointToSegDistSq`

```sml
val pointToSegDistSq : point * point * point -> real
```

`pointToSegDistSq (p, a, b)` returns the squared Euclidean distance from point `p` to segment `a -> b`.

**Example** `Real.== (pointToSegDistSq (pt (0.0, 3.0), pt (~2.0, 0.0), pt (2.0, 0.0)), 9.0)`

### <a name="val-windingnumber"></a>`windingNumber`

```sml
val windingNumber : point * (point * point) list -> int
```

`windingNumber (p, edges)` computes the exact integer winding number of closed edge list `edges` around `p`.

**Example** `windingNumber (pt (1.0, 1.0), [(pt (0.0, 0.0), pt (2.0, 0.0)), (pt (2.0, 0.0), pt (2.0, 2.0)), (pt (2.0, 2.0), pt (0.0, 2.0)), (pt (0.0, 2.0), pt (0.0, 0.0))]) = 1`

### <a name="val-flattencontours"></a>`flattenContours`

```sml
val flattenContours : real * segment list list -> (point * point) list
```

`flattenContours (tolerance, contours)` flattens closed segment contours into straight `(start, end)` edges.

**Example** `List.length (flattenContours (0.1, [[SegLine (pt (0.0, 0.0), pt (2.0, 0.0)), SegLine (pt (2.0, 0.0), pt (2.0, 2.0))]])) = 3`

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_sig.sml; do not edit.</sub>
