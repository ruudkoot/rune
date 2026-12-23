# signature GEO_OVERLAY

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_OVERLAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_overlay\_sig.sml](../../../../lib/gis/geo_overlay_sig.sml) |

## Synopsis

```sml
signature GEO_OVERLAY
structure GeoOverlay :> GEO_OVERLAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoOverlay`](../str/GeoOverlay.md) | Snap-rounded planar boolean overlays, noding, polygonization, line merging, splitting, snapping, and RFC 7946 antimeridian operations (docs/plans/lib/gis.md, M4). | [lib/gis/geo\_overlay.sml](../../../../lib/gis/geo_overlay.sml) |

Snap-rounded planar boolean overlays, noding, polygonization, line merging,
splitting, snapping, and RFC 7946 antimeridian operations for `lib/gis`.

## Contents

[Binary and n-ary boolean operations](#binary-and-n-ary-boolean-operations) &middot;
[Clipping, noding, polygonization, and snapping](#clipping-noding-polygonization-and-snapping) &middot;
[Antimeridian normalization](#antimeridian-normalization)

## Interface

<pre>
signature GEO_OVERLAY =
sig
  val <a href="#val-union">union</a> : GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-unionwith">unionWith</a> : GisLimits.limits -&gt; GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-unaryunion">unaryUnion</a> : GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-unaryunionwith">unaryUnionWith</a> : GisLimits.limits -&gt; GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-cascadedunion">cascadedUnion</a> : GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-cascadedunionwith">cascadedUnionWith</a> : GisLimits.limits -&gt; GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-intersection">intersection</a> : GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-intersectionwith">intersectionWith</a> : GisLimits.limits -&gt; GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-difference">difference</a> : GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-differencewith">differenceWith</a> : GisLimits.limits -&gt; GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-symdifference">symDifference</a> : GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-symdifferencewith">symDifferenceWith</a> : GisLimits.limits -&gt; GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-clipbyrect">clipByRect</a> : GeoGeom.bbox * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-polygonize">polygonize</a> : GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-polygonizewith">polygonizeWith</a> : GisLimits.limits -&gt; GeoGeom.t vector -&gt; GeoGeom.t
  val <a href="#val-linemerge">lineMerge</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-node">node</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-nodewith">nodeWith</a> : GisLimits.limits -&gt; GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-snap">snap</a> : real * GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-splitbyline">splitByLine</a> : GeoGeom.t * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-cutantimeridian">cutAntimeridian</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-wrapantimeridian">wrapAntimeridian</a> : GeoGeom.t -&gt; GeoGeom.t
end
</pre>

## Binary and n-ary boolean operations

### <a name="val-union"></a>`union`

```sml
val union : GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`union (a, b)` computes the planar boolean union of `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (union (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 6.0) < 1.0e~9`

### <a name="val-unionwith"></a>`unionWith`

```sml
val unionWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`unionWith lim (a, b)` computes the planar union enforcing explicit resource limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-unaryunion"></a>`unaryUnion`

```sml
val unaryUnion : GeoGeom.t vector -> GeoGeom.t
```

`unaryUnion geoms` computes the planar union of all geometries in `geoms`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (unaryUnion (Vector.fromList [Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))"])) - 6.0) < 1.0e~9`

### <a name="val-unaryunionwith"></a>`unaryUnionWith`

```sml
val unaryUnionWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t
```

`unaryUnionWith lim geoms` computes `unaryUnion geoms` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-cascadedunion"></a>`cascadedUnion`

```sml
val cascadedUnion : GeoGeom.t vector -> GeoGeom.t
```

`cascadedUnion geoms` computes the union via spatial sorting and balanced binary merging.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (cascadedUnion (Vector.fromList [Wkt.fromString "POLYGON ((0 0, 1 0, 1 1, 0 1, 0 0))", Wkt.fromString "POLYGON ((1 0, 2 0, 2 1, 1 1, 1 0))", Wkt.fromString "POLYGON ((2 0, 3 0, 3 1, 2 1, 2 0))"])) - 3.0) < 1.0e~9`

### <a name="val-cascadedunionwith"></a>`cascadedUnionWith`

```sml
val cascadedUnionWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t
```

`cascadedUnionWith lim geoms` computes `cascadedUnion geoms` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`intersection (a, b)` computes the planar boolean intersection of `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (intersection (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 2.0) < 1.0e~9`

### <a name="val-intersectionwith"></a>`intersectionWith`

```sml
val intersectionWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`intersectionWith lim (a, b)` computes `intersection (a, b)` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-difference"></a>`difference`

```sml
val difference : GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`difference (a, b)` computes the planar boolean difference `a \ b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (difference (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 2.0) < 1.0e~9`

### <a name="val-differencewith"></a>`differenceWith`

```sml
val differenceWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`differenceWith lim (a, b)` computes `difference (a, b)` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-symdifference"></a>`symDifference`

```sml
val symDifference : GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`symDifference (a, b)` computes the planar symmetric difference `(a \ b) U (b \ a)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (symDifference (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))")) - 4.0) < 1.0e~9`

### <a name="val-symdifferencewith"></a>`symDifferenceWith`

```sml
val symDifferenceWith : GisLimits.limits -> GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`symDifferenceWith lim (a, b)` computes `symDifference (a, b)` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

## Clipping, noding, polygonization, and snapping

### <a name="val-clipbyrect"></a>`clipByRect`

```sml
val clipByRect : GeoGeom.bbox * GeoGeom.t -> GeoGeom.t
```

`clipByRect (rect, g)` clips geometry `g` against axis-aligned bounding box `rect`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `rect` is inverted or non-finite.

**Example** `Real.abs (GeoTopo.area (clipByRect ({minX = 0.0, minY = 0.0, maxX = 1.5, maxY = 2.0}, Wkt.fromString "POLYGON ((0 0, 3 0, 3 2, 0 2, 0 0))")) - 3.0) < 1.0e~9`

### <a name="val-polygonize"></a>`polygonize`

```sml
val polygonize : GeoGeom.t vector -> GeoGeom.t
```

`polygonize geoms` builds closed valid polygons from noded linework in `geoms`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (polygonize (Vector.fromList [Wkt.fromString "LINESTRING (0 0, 2 0)", Wkt.fromString "LINESTRING (2 0, 2 2, 0 2, 0 0)"])) - 4.0) < 1.0e~9`

### <a name="val-polygonizewith"></a>`polygonizeWith`

```sml
val polygonizeWith : GisLimits.limits -> GeoGeom.t vector -> GeoGeom.t
```

`polygonizeWith lim geoms` polygonizes `geoms` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded`.

### <a name="val-linemerge"></a>`lineMerge`

```sml
val lineMerge : GeoGeom.t -> GeoGeom.t
```

`lineMerge g` merges connected degree-2 line segments in `g` into maximal LineStrings.

**Example** `GeoGeom.partCount (lineMerge (Wkt.fromString "MULTILINESTRING ((0 0, 1 0), (1 0, 2 0))")) = 1`

### <a name="val-node"></a>`node`

```sml
val node : GeoGeom.t -> GeoGeom.t
```

`node g` splits all segments in `g` at intersections and deduplicates coincident sub-segments.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` if limits are exceeded.

**Example** `GeoGeom.partCount (node (Wkt.fromString "MULTILINESTRING ((0 0, 2 2), (0 2, 2 0))")) = 4`

### <a name="val-nodewith"></a>`nodeWith`

```sml
val nodeWith : GisLimits.limits -> GeoGeom.t -> GeoGeom.t
```

`nodeWith lim g` nodes segments in `g` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `LimitExceeded` if limits are exceeded.

### <a name="val-snap"></a>`snap`

```sml
val snap : real * GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`snap (tol, g, target)` snaps vertices and segments of `g` to vertices of `target` within `tol`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch or `InvalidGeometry` on negative `tol`.

**Example** `GeoTopo.intersects (snap (0.2, GeoGeom.point (GeoGeom.xy (0.05, 0.0)), GeoGeom.point (GeoGeom.xy (0.0, 0.0))), GeoGeom.point (GeoGeom.xy (0.0, 0.0)))`

### <a name="val-splitbyline"></a>`splitByLine`

```sml
val splitByLine : GeoGeom.t * GeoGeom.t -> GeoGeom.t
```

`splitByLine (g, blade)` splits polygons or lines in `g` along cutting lines `blade`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on SRID mismatch.

**Example** `GeoGeom.partCount (splitByLine (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))", Wkt.fromString "LINESTRING (1 -1, 1 3)")) = 2`

## Antimeridian normalization

### <a name="val-cutantimeridian"></a>`cutAntimeridian`

```sml
val cutAntimeridian : GeoGeom.t -> GeoGeom.t
```

`cutAntimeridian g` splits lines and polygons crossing `lon = +/-180` per RFC 7946.

**Example** `GeoGeom.partCount (cutAntimeridian (Wkt.fromString "LINESTRING (170 0, -170 0)")) = 2`

### <a name="val-wrapantimeridian"></a>`wrapAntimeridian`

```sml
val wrapAntimeridian : GeoGeom.t -> GeoGeom.t
```

`wrapAntimeridian g` wraps longitudes into `[-180, 180]` and cuts crossing geometries cleanly.

**Example** `case GeoGeom.envelope (wrapAntimeridian (GeoGeom.point (GeoGeom.xy (190.0, 10.0)))) of SOME b => Real.abs (#minX b + 170.0) < 1.0e~9 | NONE => false`

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GEO_TOPO`](../sig/GEO_TOPO.md), [`GIS_LIMITS`](../sig/GIS_LIMITS.md)

---

<sub>Generated by runedoc from lib/gis/geo\_overlay\_sig.sml; do not edit.</sub>
