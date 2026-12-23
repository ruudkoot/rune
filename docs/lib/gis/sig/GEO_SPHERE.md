# signature GEO_SPHERE

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_SPHERE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 93 of 93 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_sphere\_sig.sml](../../../../lib/gis/geo_sphere_sig.sml) |

## Synopsis

```sml
signature GEO_SPHERE
structure GeoSphere :> GEO_SPHERE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoSphere`](../str/GeoSphere.md) | Unit-sphere S^2 spherical geometry, adaptive/exact IntInf predicates, regions, and full spherical boolean algebra engine (docs/plans/lib/gis.md, M5). | [lib/gis/geo\_sphere.sml](../../../../lib/gis/geo_sphere.sml) |

Unit-sphere S^2 spherical geometry, exact predicates, regions, and boolean
algebra engine for `lib/gis`.

## Contents

[Types and constants](#types-and-constants) &middot;
[Unit-sphere points and vector operations](#unit-sphere-points-and-vector-operations) &middot;
[Exact S^2 predicates and edge operations](#exact-s2-predicates-and-edge-operations) &middot;
[Spherical caps](#spherical-caps) &middot;
[Latitude-longitude rectangles](#latitude-longitude-rectangles) &middot;
[Spherical loops](#spherical-loops) &middot;
[Spherical polygons and boolean algebra](#spherical-polygons-and-boolean-algebra)

## Interface

<pre>
signature GEO_SPHERE =
sig
  type <a href="#type-s2_point">s2_point</a> = {<a href="#fld-s2_point.x">x</a> : real, <a href="#fld-s2_point.y">y</a> : real, <a href="#fld-s2_point.z">z</a> : real}
  type <a href="#type-s2_cap">s2_cap</a>
  type <a href="#type-s2_lat_lng_rect">s2_lat_lng_rect</a>
  type <a href="#type-s2_rect">s2_rect</a> = s2_lat_lng_rect
  type <a href="#type-s2_loop">s2_loop</a>
  type <a href="#type-s2_polygon">s2_polygon</a>
  val <a href="#val-earthauthalicradius">earthAuthalicRadius</a> : real
  val <a href="#val-normalize">normalize</a> : {<a href="#fld-normalize.x">x</a> : real, <a href="#fld-normalize.y">y</a> : real, <a href="#fld-normalize.z">z</a> : real} -&gt; s2_point
  val <a href="#val-fromlonlatdeg">fromLonLatDeg</a> : real * real -&gt; s2_point
  val <a href="#val-tolonlatdeg">toLonLatDeg</a> : s2_point -&gt; real * real
  val <a href="#val-fromlonlatrad">fromLonLatRad</a> : real * real -&gt; s2_point
  val <a href="#val-tolonlatrad">toLonLatRad</a> : s2_point -&gt; real * real
  val <a href="#val-dot">dot</a> : s2_point * s2_point -&gt; real
  val <a href="#val-cross">cross</a> : s2_point * s2_point -&gt; {<a href="#fld-cross.x">x</a> : real, <a href="#fld-cross.y">y</a> : real, <a href="#fld-cross.z">z</a> : real}
  val <a href="#val-anglerad">angleRad</a> : s2_point * s2_point -&gt; real
  val <a href="#val-pointequal">pointEqual</a> : s2_point * s2_point -&gt; bool
  val <a href="#val-pointapproxequal">pointApproxEqual</a> : real -&gt; s2_point * s2_point -&gt; bool
  val <a href="#val-interpolate">interpolate</a> : real -&gt; s2_point * s2_point -&gt; s2_point
  val <a href="#val-s2sign">s2Sign</a> : s2_point * s2_point * s2_point -&gt; int
  val <a href="#val-edgecross">edgeCross</a> : s2_point * s2_point * s2_point * s2_point -&gt; bool
  val <a href="#val-edgeorvertexcross">edgeOrVertexCross</a> : s2_point * s2_point * s2_point * s2_point -&gt; bool
  val <a href="#val-edgeintersection">edgeIntersection</a> : s2_point * s2_point * s2_point * s2_point -&gt; s2_point option
  val <a href="#val-pointtoedgedistancerad">pointToEdgeDistanceRad</a> : s2_point * (s2_point * s2_point) -&gt; real
  val <a href="#val-edgedistancerad">edgeDistanceRad</a> : (s2_point * s2_point) * (s2_point * s2_point) -&gt; real
  val <a href="#val-emptycap">emptyCap</a> : s2_cap
  val <a href="#val-fullcap">fullCap</a> : s2_cap
  val <a href="#val-capfromaxisheight">capFromAxisHeight</a> : s2_point * real -&gt; s2_cap
  val <a href="#val-capfromaxisangle">capFromAxisAngle</a> : s2_point * real -&gt; s2_cap
  val <a href="#val-capfromaxisarea">capFromAxisArea</a> : s2_point * real -&gt; s2_cap
  val <a href="#val-capaxis">capAxis</a> : s2_cap -&gt; s2_point
  val <a href="#val-capheight">capHeight</a> : s2_cap -&gt; real
  val <a href="#val-capradiusrad">capRadiusRad</a> : s2_cap -&gt; real
  val <a href="#val-capisempty">capIsEmpty</a> : s2_cap -&gt; bool
  val <a href="#val-capisfull">capIsFull</a> : s2_cap -&gt; bool
  val <a href="#val-capcontains">capContains</a> : s2_cap * s2_point -&gt; bool
  val <a href="#val-capcontainscap">capContainsCap</a> : s2_cap * s2_cap -&gt; bool
  val <a href="#val-capintersects">capIntersects</a> : s2_cap * s2_cap -&gt; bool
  val <a href="#val-capaddpoint">capAddPoint</a> : s2_cap * s2_point -&gt; s2_cap
  val <a href="#val-capexpand">capExpand</a> : s2_cap * real -&gt; s2_cap
  val <a href="#val-capareasteradians">capAreaSteradians</a> : s2_cap -&gt; real
  val <a href="#val-capgetrectbound">capGetRectBound</a> : s2_cap -&gt; s2_lat_lng_rect
  val <a href="#val-emptyrect">emptyRect</a> : s2_lat_lng_rect
  val <a href="#val-fullrect">fullRect</a> : s2_lat_lng_rect
  val <a href="#val-rectfromdeg">rectFromDeg</a> : {<a href="#fld-rectfromdeg.lolon">loLon</a> : real, <a href="#fld-rectfromdeg.lolat">loLat</a> : real, <a href="#fld-rectfromdeg.hilon">hiLon</a> : real, <a href="#fld-rectfromdeg.hilat">hiLat</a> : real} -&gt; s2_lat_lng_rect
  val <a href="#val-rectfromrad">rectFromRad</a> : {<a href="#fld-rectfromrad.lolon">loLon</a> : real, <a href="#fld-rectfromrad.lolat">loLat</a> : real, <a href="#fld-rectfromrad.hilon">hiLon</a> : real, <a href="#fld-rectfromrad.hilat">hiLat</a> : real} -&gt; s2_lat_lng_rect
  val <a href="#val-rectboundsdeg">rectBoundsDeg</a> : s2_lat_lng_rect -&gt; {<a href="#fld-rectboundsdeg.lolon">loLon</a> : real, <a href="#fld-rectboundsdeg.lolat">loLat</a> : real, <a href="#fld-rectboundsdeg.hilon">hiLon</a> : real, <a href="#fld-rectboundsdeg.hilat">hiLat</a> : real}
  val <a href="#val-rectboundsrad">rectBoundsRad</a> : s2_lat_lng_rect -&gt; {<a href="#fld-rectboundsrad.lolon">loLon</a> : real, <a href="#fld-rectboundsrad.lolat">loLat</a> : real, <a href="#fld-rectboundsrad.hilon">hiLon</a> : real, <a href="#fld-rectboundsrad.hilat">hiLat</a> : real}
  val <a href="#val-rectisempty">rectIsEmpty</a> : s2_lat_lng_rect -&gt; bool
  val <a href="#val-rectisfull">rectIsFull</a> : s2_lat_lng_rect -&gt; bool
  val <a href="#val-rectisinverted">rectIsInverted</a> : s2_lat_lng_rect -&gt; bool
  val <a href="#val-rectcontains">rectContains</a> : s2_lat_lng_rect * s2_point -&gt; bool
  val <a href="#val-rectcontainslatlondeg">rectContainsLatLonDeg</a> : s2_lat_lng_rect * (real * real) -&gt; bool
  val <a href="#val-rectcontainsrect">rectContainsRect</a> : s2_lat_lng_rect * s2_lat_lng_rect -&gt; bool
  val <a href="#val-rectintersects">rectIntersects</a> : s2_lat_lng_rect * s2_lat_lng_rect -&gt; bool
  val <a href="#val-rectareasteradians">rectAreaSteradians</a> : s2_lat_lng_rect -&gt; real
  val <a href="#val-rectcenter">rectCenter</a> : s2_lat_lng_rect -&gt; s2_point
  val <a href="#val-rectexpand">rectExpand</a> : s2_lat_lng_rect * s2_point -&gt; s2_lat_lng_rect
  val <a href="#val-rectunion">rectUnion</a> : s2_lat_lng_rect * s2_lat_lng_rect -&gt; s2_lat_lng_rect
  val <a href="#val-rectgetcapbound">rectGetCapBound</a> : s2_lat_lng_rect -&gt; s2_cap
  val <a href="#val-loopfrompoints">loopFromPoints</a> : s2_point vector -&gt; s2_loop
  val <a href="#val-loopvertices">loopVertices</a> : s2_loop -&gt; s2_point vector
  val <a href="#val-loopvertexcount">loopVertexCount</a> : s2_loop -&gt; int
  val <a href="#val-loopareasteradians">loopAreaSteradians</a> : s2_loop -&gt; real
  val <a href="#val-looplengthradians">loopLengthRadians</a> : s2_loop -&gt; real
  val <a href="#val-loopcontainspoint">loopContainsPoint</a> : s2_loop * s2_point -&gt; bool
  val <a href="#val-loopishole">loopIsHole</a> : s2_loop -&gt; bool
  val <a href="#val-loopinvert">loopInvert</a> : s2_loop -&gt; s2_loop
  val <a href="#val-loopnormalize">loopNormalize</a> : s2_loop -&gt; s2_loop
  val <a href="#val-loopgetrectbound">loopGetRectBound</a> : s2_loop -&gt; s2_lat_lng_rect
  val <a href="#val-loopgetcapbound">loopGetCapBound</a> : s2_loop -&gt; s2_cap
  val <a href="#val-emptypolygon">emptyPolygon</a> : s2_polygon
  val <a href="#val-fullpolygon">fullPolygon</a> : s2_polygon
  val <a href="#val-polygonisempty">polygonIsEmpty</a> : s2_polygon -&gt; bool
  val <a href="#val-polygonisfull">polygonIsFull</a> : s2_polygon -&gt; bool
  val <a href="#val-fromloops">fromLoops</a> : s2_loop vector -&gt; s2_polygon
  val <a href="#val-loops">loops</a> : s2_polygon -&gt; s2_loop vector
  val <a href="#val-fromgeogeom">fromGeoGeom</a> : GeoGeom.t -&gt; s2_polygon
  val <a href="#val-togeogeom">toGeoGeom</a> : s2_polygon -&gt; GeoGeom.t
  val <a href="#val-containspoint">containsPoint</a> : s2_polygon * s2_point -&gt; bool
  val <a href="#val-intersects">intersects</a> : s2_polygon * s2_polygon -&gt; bool
  val <a href="#val-areasteradians">areaSteradians</a> : s2_polygon -&gt; real
  val <a href="#val-areasqmeters">areaSqMeters</a> : real -&gt; s2_polygon -&gt; real
  val <a href="#val-lengthradians">lengthRadians</a> : s2_polygon -&gt; real
  val <a href="#val-distancerad">distanceRad</a> : s2_polygon * s2_polygon -&gt; real
  val <a href="#val-densify">densify</a> : real -&gt; s2_polygon -&gt; s2_polygon
  val <a href="#val-bufferrad">bufferRad</a> : real -&gt; s2_polygon -&gt; s2_polygon
  val <a href="#val-centroid">centroid</a> : s2_polygon -&gt; s2_point option
  val <a href="#val-complement">complement</a> : s2_polygon -&gt; s2_polygon
  val <a href="#val-union">union</a> : s2_polygon * s2_polygon -&gt; s2_polygon
  val <a href="#val-intersection">intersection</a> : s2_polygon * s2_polygon -&gt; s2_polygon
  val <a href="#val-difference">difference</a> : s2_polygon * s2_polygon -&gt; s2_polygon
  val <a href="#val-symdifference">symDifference</a> : s2_polygon * s2_polygon -&gt; s2_polygon
  val <a href="#val-unionall">unionAll</a> : s2_polygon list -&gt; s2_polygon
end
</pre>

## Types and constants

### <a name="type-s2_point"></a>`s2_point`

```sml
type s2_point = {x : real, y : real, z : real}
```

A unit vector `{x, y, z}` on the unit sphere `S^2` (`x^2 + y^2 + z^2 = 1`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s2_point.x"></a>`x` | `real` |  |
| <a name="fld-s2_point.y"></a>`y` | `real` |  |
| <a name="fld-s2_point.z"></a>`z` | `real` |  |

### <a name="type-s2_cap"></a>`s2_cap`

```sml
type s2_cap
```

A spherical cap defined by a unit axis and chordal height `1 - cos(r)`.

### <a name="type-s2_lat_lng_rect"></a>`s2_lat_lng_rect`

```sml
type s2_lat_lng_rect
```

An antimeridian-aware latitude-longitude rectangle on `S^2`.

### <a name="type-s2_rect"></a>`s2_rect`

```sml
type s2_rect = s2_lat_lng_rect
```

Alias for [`s2_lat_lng_rect`](#type-s2_lat_lng_rect).

### <a name="type-s2_loop"></a>`s2_loop`

```sml
type s2_loop
```

A simple closed counter-clockwise great-circle loop on `S^2`.

### <a name="type-s2_polygon"></a>`s2_polygon`

```sml
type s2_polygon
```

A spherical polygon supporting nested shells, holes, poles, and the antimeridian.

### <a name="val-earthauthalicradius"></a>`earthAuthalicRadius`

```sml
val earthAuthalicRadius : real
```

WGS84 authalic sphere radius in meters (`6371008.7714`).

**Example** `Real.== (GeoSphere.earthAuthalicRadius, 6371008.7714)`

## Unit-sphere points and vector operations

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : {x : real, y : real, z : real} -> s2_point
```

`normalize v` scales non-zero finite vector `v` to unit length on `S^2`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `v` is zero or non-finite.

**Example** `Real.== (#x (GeoSphere.normalize {x = 3.0, y = 0.0, z = 0.0}), 1.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalize.x"></a>`x` | `real` |  |
| <a name="fld-normalize.y"></a>`y` | `real` |  |
| <a name="fld-normalize.z"></a>`z` | `real` |  |

### <a name="val-fromlonlatdeg"></a>`fromLonLatDeg`

```sml
val fromLonLatDeg : real * real -> s2_point
```

`fromLonLatDeg (lonDeg, latDeg)` maps degrees `(lon, lat)` onto `S^2`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or `|latDeg| > 90.0`.

**Example** `Real.== (#z (GeoSphere.fromLonLatDeg (0.0, 90.0)), 1.0)`

### <a name="val-tolonlatdeg"></a>`toLonLatDeg`

```sml
val toLonLatDeg : s2_point -> real * real
```

`toLonLatDeg p` converts unit-sphere point `p` to `(lonDeg, latDeg)`.

**Example** `let val (lon, lat) = GeoSphere.toLonLatDeg (GeoSphere.fromLonLatDeg (0.0, 90.0)) in Real.== (lon, 0.0) andalso Real.== (lat, 90.0) end`

### <a name="val-fromlonlatrad"></a>`fromLonLatRad`

```sml
val fromLonLatRad : real * real -> s2_point
```

`fromLonLatRad (lonRad, latRad)` maps radians `(lon, lat)` onto `S^2`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or `|latRad| > pi/2`.

### <a name="val-tolonlatrad"></a>`toLonLatRad`

```sml
val toLonLatRad : s2_point -> real * real
```

`toLonLatRad p` converts unit-sphere point `p` to `(lonRad, latRad)`.

### <a name="val-dot"></a>`dot`

```sml
val dot : s2_point * s2_point -> real
```

`dot (a, b)` computes the 3D dot product `a.x * b.x + a.y * b.y + a.z * b.z`.

**Example** `Real.== (GeoSphere.dot (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0)), 0.0)`

### <a name="val-cross"></a>`cross`

```sml
val cross : s2_point * s2_point -> {x : real, y : real, z : real}
```

`cross (a, b)` computes the 3D cross product `a x b`.

**Example** `Real.== (#z (GeoSphere.cross (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0))), 1.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cross.x"></a>`x` | `real` |  |
| <a name="fld-cross.y"></a>`y` | `real` |  |
| <a name="fld-cross.z"></a>`z` | `real` |  |

### <a name="val-anglerad"></a>`angleRad`

```sml
val angleRad : s2_point * s2_point -> real
```

`angleRad (a, b)` computes the great-circle angle in `[0, pi]` between `a` and `b`.

Uses `2 * atan2(|a - b|, |a + b|)` for accuracy at both tiny and antipodal separations.

**Example** `Real.abs (GeoSphere.angleRad (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (0.0, 90.0)) - Math.pi / 2.0) < 1.0e~12`

### <a name="val-pointequal"></a>`pointEqual`

```sml
val pointEqual : s2_point * s2_point -> bool
```

`pointEqual (a, b)` tests exact [`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) equality of all three coordinates.

### <a name="val-pointapproxequal"></a>`pointApproxEqual`

```sml
val pointApproxEqual : real -> s2_point * s2_point -> bool
```

`pointApproxEqual eps (a, b)` tests `angleRad (a, b) <= eps`.

### <a name="val-interpolate"></a>`interpolate`

```sml
val interpolate : real -> s2_point * s2_point -> s2_point
```

`interpolate t (a, b)` interpolates along the great-circle arc from `a` to `b` at fraction `t`.

## Exact S^2 predicates and edge operations

### <a name="val-s2sign"></a>`s2Sign`

```sml
val s2Sign : s2_point * s2_point * s2_point -> int
```

`s2Sign (a, b, c)` returns the exact orientation `~1`, `0`, or `1` of `(a, b, c)`.

Uses an adaptive floating-point filter with exact [`IntInf`](../../basis/str/IntInf.md) determinant fallback
and Simulation-of-Simplicity symbolic perturbation so distinct points are always
strictly nonzero and odd permutations always negate the sign.

**Example** `GeoSphere.s2Sign (GeoSphere.fromLonLatDeg (0.0, 0.0), GeoSphere.fromLonLatDeg (90.0, 0.0), GeoSphere.fromLonLatDeg (0.0, 90.0)) = 1`

### <a name="val-edgecross"></a>`edgeCross`

```sml
val edgeCross : s2_point * s2_point * s2_point * s2_point -> bool
```

`edgeCross (a, b, c, d)` tests whether geodesic edges `(a, b)` and `(c, d)` strictly cross.

Returns `false` if either edge is degenerate or shares an endpoint.

**Example** `GeoSphere.edgeCross (GeoSphere.fromLonLatDeg (~10.0, 0.0), GeoSphere.fromLonLatDeg (10.0, 0.0), GeoSphere.fromLonLatDeg (0.0, ~10.0), GeoSphere.fromLonLatDeg (0.0, 10.0))`

### <a name="val-edgeorvertexcross"></a>`edgeOrVertexCross`

```sml
val edgeOrVertexCross : s2_point * s2_point * s2_point * s2_point -> bool
```

`edgeOrVertexCross (a, b, c, d)` tests geodesic crossing including shared-endpoint parity.

### <a name="val-edgeintersection"></a>`edgeIntersection`

```sml
val edgeIntersection : s2_point * s2_point * s2_point * s2_point -> s2_point option
```

`edgeIntersection (a, b, c, d)` returns the unit-sphere crossing of `(a, b)` and `(c, d)`.

Returns `NONE` when `edgeCross (a, b, c, d)` is `false`.

### <a name="val-pointtoedgedistancerad"></a>`pointToEdgeDistanceRad`

```sml
val pointToEdgeDistanceRad : s2_point * (s2_point * s2_point) -> real
```

`pointToEdgeDistanceRad (p, (a, b))` computes the spherical distance from `p` to edge `(a, b)`.

### <a name="val-edgedistancerad"></a>`edgeDistanceRad`

```sml
val edgeDistanceRad : (s2_point * s2_point) * (s2_point * s2_point) -> real
```

`edgeDistanceRad ((a, b), (c, d))` computes the minimum spherical distance between two edges.

## Spherical caps

### <a name="val-emptycap"></a>`emptyCap`

```sml
val emptyCap : s2_cap
```

The empty spherical cap containing no points.

**Example** `GeoSphere.capIsEmpty GeoSphere.emptyCap`

### <a name="val-fullcap"></a>`fullCap`

```sml
val fullCap : s2_cap
```

The full spherical cap covering all of `S^2` (`4 * pi` steradians).

**Example** `GeoSphere.capIsFull GeoSphere.fullCap`

### <a name="val-capfromaxisheight"></a>`capFromAxisHeight`

```sml
val capFromAxisHeight : s2_point * real -> s2_cap
```

`capFromAxisHeight (axis, height)` constructs a cap with chordal height `1 - cos(r)`.

### <a name="val-capfromaxisangle"></a>`capFromAxisAngle`

```sml
val capFromAxisAngle : s2_point * real -> s2_cap
```

`capFromAxisAngle (axis, angleRad)` constructs a cap of angular radius `angleRad`.

### <a name="val-capfromaxisarea"></a>`capFromAxisArea`

```sml
val capFromAxisArea : s2_point * real -> s2_cap
```

`capFromAxisArea (axis, areaSr)` constructs a cap enclosing `areaSr` steradians.

### <a name="val-capaxis"></a>`capAxis`

```sml
val capAxis : s2_cap -> s2_point
```

`capAxis cap` returns the unit center axis of `cap`.

### <a name="val-capheight"></a>`capHeight`

```sml
val capHeight : s2_cap -> real
```

`capHeight cap` returns the chordal height of `cap` (`< 0` empty, `>= 2` full).

### <a name="val-capradiusrad"></a>`capRadiusRad`

```sml
val capRadiusRad : s2_cap -> real
```

`capRadiusRad cap` returns the angular radius in `[0, pi]` (`< 0` when empty).

### <a name="val-capisempty"></a>`capIsEmpty`

```sml
val capIsEmpty : s2_cap -> bool
```

`capIsEmpty cap` returns `true` iff `cap` is empty.

### <a name="val-capisfull"></a>`capIsFull`

```sml
val capIsFull : s2_cap -> bool
```

`capIsFull cap` returns `true` iff `cap` covers all of `S^2`.

### <a name="val-capcontains"></a>`capContains`

```sml
val capContains : s2_cap * s2_point -> bool
```

`capContains (cap, p)` tests whether `p` lies in or on `cap`.

**Example** `GeoSphere.capContains (GeoSphere.capFromAxisAngle (GeoSphere.fromLonLatDeg (0.0, 90.0), 0.2), GeoSphere.fromLonLatDeg (45.0, 85.0))`

### <a name="val-capcontainscap"></a>`capContainsCap`

```sml
val capContainsCap : s2_cap * s2_cap -> bool
```

`capContainsCap (a, b)` tests whether cap `a` completely encloses cap `b`.

### <a name="val-capintersects"></a>`capIntersects`

```sml
val capIntersects : s2_cap * s2_cap -> bool
```

`capIntersects (a, b)` tests whether caps `a` and `b` share any point.

### <a name="val-capaddpoint"></a>`capAddPoint`

```sml
val capAddPoint : s2_cap * s2_point -> s2_cap
```

`capAddPoint (cap, p)` expands `cap` minimally to include point `p`.

### <a name="val-capexpand"></a>`capExpand`

```sml
val capExpand : s2_cap * real -> s2_cap
```

`capExpand (cap, angleRad)` widens the radius of a non-empty `cap` by `angleRad`.

### <a name="val-capareasteradians"></a>`capAreaSteradians`

```sml
val capAreaSteradians : s2_cap -> real
```

`capAreaSteradians cap` computes the solid-angle area of `cap` in `[0, 4 * pi]`.

### <a name="val-capgetrectbound"></a>`capGetRectBound`

```sml
val capGetRectBound : s2_cap -> s2_lat_lng_rect
```

`capGetRectBound cap` computes an enclosing [`s2_lat_lng_rect`](#type-s2_lat_lng_rect) for `cap`.

## Latitude-longitude rectangles

### <a name="val-emptyrect"></a>`emptyRect`

```sml
val emptyRect : s2_lat_lng_rect
```

The empty latitude-longitude rectangle.

**Example** `GeoSphere.rectIsEmpty GeoSphere.emptyRect`

### <a name="val-fullrect"></a>`fullRect`

```sml
val fullRect : s2_lat_lng_rect
```

The full sphere latitude-longitude rectangle `[-180, 180] x [-90, 90]`.

**Example** `GeoSphere.rectIsFull GeoSphere.fullRect`

### <a name="val-rectfromdeg"></a>`rectFromDeg`

```sml
val rectFromDeg : {loLon : real, loLat : real, hiLon : real, hiLat : real} -> s2_lat_lng_rect
```

`rectFromDeg {loLon, loLat, hiLon, hiLat}` creates an antimeridian-aware rect in degrees.

When `loLon > hiLon`, the longitude interval wraps across the antimeridian.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or `|lat| > 90`.

**Example** `GeoSphere.rectIsInverted (GeoSphere.rectFromDeg {loLon = 170.0, loLat = ~20.0, hiLon = ~170.0, hiLat = ~15.0})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rectfromdeg.lolon"></a>`loLon` | `real` |  |
| <a name="fld-rectfromdeg.lolat"></a>`loLat` | `real` |  |
| <a name="fld-rectfromdeg.hilon"></a>`hiLon` | `real` |  |
| <a name="fld-rectfromdeg.hilat"></a>`hiLat` | `real` |  |

### <a name="val-rectfromrad"></a>`rectFromRad`

```sml
val rectFromRad : {loLon : real, loLat : real, hiLon : real, hiLat : real} -> s2_lat_lng_rect
```

`rectFromRad {loLon, loLat, hiLon, hiLat}` creates an antimeridian-aware rect in radians.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or `|lat| > pi/2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rectfromrad.lolon"></a>`loLon` | `real` |  |
| <a name="fld-rectfromrad.lolat"></a>`loLat` | `real` |  |
| <a name="fld-rectfromrad.hilon"></a>`hiLon` | `real` |  |
| <a name="fld-rectfromrad.hilat"></a>`hiLat` | `real` |  |

### <a name="val-rectboundsdeg"></a>`rectBoundsDeg`

```sml
val rectBoundsDeg : s2_lat_lng_rect -> {loLon : real, loLat : real, hiLon : real, hiLat : real}
```

`rectBoundsDeg r` returns `{loLon, loLat, hiLon, hiLat}` in degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rectboundsdeg.lolon"></a>`loLon` | `real` |  |
| <a name="fld-rectboundsdeg.lolat"></a>`loLat` | `real` |  |
| <a name="fld-rectboundsdeg.hilon"></a>`hiLon` | `real` |  |
| <a name="fld-rectboundsdeg.hilat"></a>`hiLat` | `real` |  |

### <a name="val-rectboundsrad"></a>`rectBoundsRad`

```sml
val rectBoundsRad : s2_lat_lng_rect -> {loLon : real, loLat : real, hiLon : real, hiLat : real}
```

`rectBoundsRad r` returns `{loLon, loLat, hiLon, hiLat}` in radians.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rectboundsrad.lolon"></a>`loLon` | `real` |  |
| <a name="fld-rectboundsrad.lolat"></a>`loLat` | `real` |  |
| <a name="fld-rectboundsrad.hilon"></a>`hiLon` | `real` |  |
| <a name="fld-rectboundsrad.hilat"></a>`hiLat` | `real` |  |

### <a name="val-rectisempty"></a>`rectIsEmpty`

```sml
val rectIsEmpty : s2_lat_lng_rect -> bool
```

`rectIsEmpty r` returns `true` iff `r` is empty.

### <a name="val-rectisfull"></a>`rectIsFull`

```sml
val rectIsFull : s2_lat_lng_rect -> bool
```

`rectIsFull r` returns `true` iff `r` covers the entire sphere.

### <a name="val-rectisinverted"></a>`rectIsInverted`

```sml
val rectIsInverted : s2_lat_lng_rect -> bool
```

`rectIsInverted r` returns `true` iff `r` crosses the antimeridian (`loLon > hiLon`).

### <a name="val-rectcontains"></a>`rectContains`

```sml
val rectContains : s2_lat_lng_rect * s2_point -> bool
```

`rectContains (r, p)` tests whether `p` lies inside or on `r`.

**Example** `GeoSphere.rectContains (GeoSphere.rectFromDeg {loLon = 170.0, loLat = ~20.0, hiLon = ~170.0, hiLat = ~15.0}, GeoSphere.fromLonLatDeg (179.0, ~18.0))`

### <a name="val-rectcontainslatlondeg"></a>`rectContainsLatLonDeg`

```sml
val rectContainsLatLonDeg : s2_lat_lng_rect * (real * real) -> bool
```

`rectContainsLatLonDeg (r, (lonDeg, latDeg))` tests degree coordinates against `r`.

### <a name="val-rectcontainsrect"></a>`rectContainsRect`

```sml
val rectContainsRect : s2_lat_lng_rect * s2_lat_lng_rect -> bool
```

`rectContainsRect (a, b)` tests whether rectangle `a` completely encloses `b`.

### <a name="val-rectintersects"></a>`rectIntersects`

```sml
val rectIntersects : s2_lat_lng_rect * s2_lat_lng_rect -> bool
```

`rectIntersects (a, b)` tests whether rectangles `a` and `b` overlap or touch.

### <a name="val-rectareasteradians"></a>`rectAreaSteradians`

```sml
val rectAreaSteradians : s2_lat_lng_rect -> real
```

`rectAreaSteradians r` computes the exact spherical area of `r` in steradians.

### <a name="val-rectcenter"></a>`rectCenter`

```sml
val rectCenter : s2_lat_lng_rect -> s2_point
```

`rectCenter r` returns the center point of a non-empty rectangle `r`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `r` is empty.

### <a name="val-rectexpand"></a>`rectExpand`

```sml
val rectExpand : s2_lat_lng_rect * s2_point -> s2_lat_lng_rect
```

`rectExpand (r, p)` expands `r` to include unit-sphere point `p`.

### <a name="val-rectunion"></a>`rectUnion`

```sml
val rectUnion : s2_lat_lng_rect * s2_lat_lng_rect -> s2_lat_lng_rect
```

`rectUnion (a, b)` computes the minimal rectangle containing both `a` and `b`.

### <a name="val-rectgetcapbound"></a>`rectGetCapBound`

```sml
val rectGetCapBound : s2_lat_lng_rect -> s2_cap
```

`rectGetCapBound r` computes an enclosing [`s2_cap`](#type-s2_cap) for `r`.

## Spherical loops

### <a name="val-loopfrompoints"></a>`loopFromPoints`

```sml
val loopFromPoints : s2_point vector -> s2_loop
```

`loopFromPoints pts` builds a spherical loop from a cycle of unit-sphere vertices.

Interior lies to the left of directed edges. Deduplicates consecutive identical
vertices and raises [`GisError.InvalidGeometry`](../sig/GIS_ERROR.md#con-invalidgeometry) if fewer than 3 vertices remain.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if degenerate.

### <a name="val-loopvertices"></a>`loopVertices`

```sml
val loopVertices : s2_loop -> s2_point vector
```

`loopVertices loop` returns the vertices of `loop` without closing duplicate.

### <a name="val-loopvertexcount"></a>`loopVertexCount`

```sml
val loopVertexCount : s2_loop -> int
```

`loopVertexCount loop` returns the number of vertices in `loop`.

### <a name="val-loopareasteradians"></a>`loopAreaSteradians`

```sml
val loopAreaSteradians : s2_loop -> real
```

`loopAreaSteradians loop` computes the spherical area of `loop` in `[0, 4 * pi]`.

### <a name="val-looplengthradians"></a>`loopLengthRadians`

```sml
val loopLengthRadians : s2_loop -> real
```

`loopLengthRadians loop` computes the perimeter of `loop` in radians.

### <a name="val-loopcontainspoint"></a>`loopContainsPoint`

```sml
val loopContainsPoint : s2_loop * s2_point -> bool
```

`loopContainsPoint (loop, p)` tests whether `p` is inside `loop` via exact [`s2Sign`](#val-s2sign) ray-casting.

### <a name="val-loopishole"></a>`loopIsHole`

```sml
val loopIsHole : s2_loop -> bool
```

`loopIsHole loop` returns `true` when `loop` encloses more than one hemisphere (`area > 2 * pi`).

### <a name="val-loopinvert"></a>`loopInvert`

```sml
val loopInvert : s2_loop -> s2_loop
```

`loopInvert loop` reverses the vertex order of `loop` to represent its complement.

### <a name="val-loopnormalize"></a>`loopNormalize`

```sml
val loopNormalize : s2_loop -> s2_loop
```

`loopNormalize loop` ensures `loop` encloses at most one hemisphere (`area <= 2 * pi`).

### <a name="val-loopgetrectbound"></a>`loopGetRectBound`

```sml
val loopGetRectBound : s2_loop -> s2_lat_lng_rect
```

`loopGetRectBound loop` computes a tight enclosing [`s2_lat_lng_rect`](#type-s2_lat_lng_rect) for `loop`.

### <a name="val-loopgetcapbound"></a>`loopGetCapBound`

```sml
val loopGetCapBound : s2_loop -> s2_cap
```

`loopGetCapBound loop` computes an enclosing [`s2_cap`](#type-s2_cap) for `loop`.

## Spherical polygons and boolean algebra

### <a name="val-emptypolygon"></a>`emptyPolygon`

```sml
val emptyPolygon : s2_polygon
```

The empty spherical polygon (`0.0` steradians).

**Example** `GeoSphere.polygonIsEmpty GeoSphere.emptyPolygon`

### <a name="val-fullpolygon"></a>`fullPolygon`

```sml
val fullPolygon : s2_polygon
```

The full spherical polygon covering all of `S^2` (`4 * pi` steradians).

**Example** `GeoSphere.polygonIsFull GeoSphere.fullPolygon`

### <a name="val-polygonisempty"></a>`polygonIsEmpty`

```sml
val polygonIsEmpty : s2_polygon -> bool
```

`polygonIsEmpty p` returns `true` iff `p` is the empty polygon.

### <a name="val-polygonisfull"></a>`polygonIsFull`

```sml
val polygonIsFull : s2_polygon -> bool
```

`polygonIsFull p` returns `true` iff `p` covers all of `S^2`.

### <a name="val-fromloops"></a>`fromLoops`

```sml
val fromLoops : s2_loop vector -> s2_polygon
```

`fromLoops ls` assembles nested spherical loops into an [`s2_polygon`](#type-s2_polygon).

Supports both all-CCW loops (computing nesting depth automatically) and
already-oriented shell-CCW / hole-CW loops.

### <a name="val-loops"></a>`loops`

```sml
val loops : s2_polygon -> s2_loop vector
```

`loops poly` returns the oriented loops of `poly` (shells CCW, holes CW).

### <a name="val-fromgeogeom"></a>`fromGeoGeom`

```sml
val fromGeoGeom : GeoGeom.t -> s2_polygon
```

`fromGeoGeom g` converts an areal [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) (lon/lat degrees) to an [`s2_polygon`](#type-s2_polygon).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-empty Point or LineString geometries.

### <a name="val-togeogeom"></a>`toGeoGeom`

```sml
val toGeoGeom : s2_polygon -> GeoGeom.t
```

`toGeoGeom poly` converts an [`s2_polygon`](#type-s2_polygon) to a [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) (`SRID = SOME 4326`, lon/lat degrees).

### <a name="val-containspoint"></a>`containsPoint`

```sml
val containsPoint : s2_polygon * s2_point -> bool
```

`containsPoint (poly, p)` tests whether unit-sphere point `p` lies inside `poly`.

### <a name="val-intersects"></a>`intersects`

```sml
val intersects : s2_polygon * s2_polygon -> bool
```

`intersects (a, b)` tests whether spherical polygons `a` and `b` share any interior or boundary point.

### <a name="val-areasteradians"></a>`areaSteradians`

```sml
val areaSteradians : s2_polygon -> real
```

`areaSteradians poly` computes the exact spherical area of `poly` in `[0, 4 * pi]`.

### <a name="val-areasqmeters"></a>`areaSqMeters`

```sml
val areaSqMeters : real -> s2_polygon -> real
```

`areaSqMeters radiusMeters poly` scales `areaSteradians poly` by `radiusMeters^2`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `radiusMeters < 0.0` or non-finite.

### <a name="val-lengthradians"></a>`lengthRadians`

```sml
val lengthRadians : s2_polygon -> real
```

`lengthRadians poly` returns the total boundary perimeter of `poly` in radians.

### <a name="val-distancerad"></a>`distanceRad`

```sml
val distanceRad : s2_polygon * s2_polygon -> real
```

`distanceRad (a, b)` computes the minimum spherical distance in radians between `a` and `b`.

### <a name="val-densify"></a>`densify`

```sml
val densify : real -> s2_polygon -> s2_polygon
```

`densify maxEdgeRad poly` subdivides great-circle edges exceeding `maxEdgeRad` radians.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `maxEdgeRad <= 0.0` or non-finite.

### <a name="val-bufferrad"></a>`bufferRad`

```sml
val bufferRad : real -> s2_polygon -> s2_polygon
```

`bufferRad radiusRad poly` computes the spherical Minkowski buffer (positive) or erosion (negative).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `radiusRad` is non-finite.

### <a name="val-centroid"></a>`centroid`

```sml
val centroid : s2_polygon -> s2_point option
```

`centroid poly` computes the unit-sphere area centroid of `poly`, or `NONE` if empty or balanced.

### <a name="val-complement"></a>`complement`

```sml
val complement : s2_polygon -> s2_polygon
```

`complement poly` computes `S^2 \ poly`.

### <a name="val-union"></a>`union`

```sml
val union : s2_polygon * s2_polygon -> s2_polygon
```

`union (a, b)` computes the exact spherical boolean union `a U b`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : s2_polygon * s2_polygon -> s2_polygon
```

`intersection (a, b)` computes the exact spherical boolean intersection `a /\ b`.

### <a name="val-difference"></a>`difference`

```sml
val difference : s2_polygon * s2_polygon -> s2_polygon
```

`difference (a, b)` computes the exact spherical boolean difference `a \ b`.

### <a name="val-symdifference"></a>`symDifference`

```sml
val symDifference : s2_polygon * s2_polygon -> s2_polygon
```

`symDifference (a, b)` computes the exact spherical boolean symmetric difference `a ^ b`.

### <a name="val-unionall"></a>`unionAll`

```sml
val unionAll : s2_polygon list -> s2_polygon
```

`unionAll polys` computes the cascaded spherical union of a list of polygons.

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GIS_ERROR`](../sig/GIS_ERROR.md)

---

<sub>Generated by runedoc from lib/gis/geo\_sphere\_sig.sml; do not edit.</sub>
