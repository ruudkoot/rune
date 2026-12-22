# signature GEO_PREPARED

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_PREPARED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_prepared\_sig.sml](../../../../lib/gis/geo_prepared_sig.sml) |

## Synopsis

```sml
signature GEO_PREPARED
structure GeoPrepared :> GEO_PREPARED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoPrepared`](../str/GeoPrepared.md) | Indexed prepared geometry for fast O(log n) 1-to-many topological predicates and distance queries over GeoGeom.t (docs/plans/lib/gis.md, M4). | [lib/gis/geo\_prepared.sml](../../../../lib/gis/geo_prepared.sml) |

Indexed prepared geometry for fast O(log n) 1-to-many topological predicates
and distance queries over [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t), matching [`GeoTopo`](../str/GeoTopo.md) on all inputs.

Uses [`Geom2dSpatial`](../../geom2d/str/Geom2dSpatial.md) R-trees over monotone segment chains and a fast
per-ring point-location index.

## Interface

<pre>
signature GEO_PREPARED =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-prepare">prepare</a> : GeoGeom.t -&gt; t
  val <a href="#val-geometry">geometry</a> : t -&gt; GeoGeom.t
  val <a href="#val-intersects">intersects</a> : t * GeoGeom.t -&gt; bool
  val <a href="#val-contains">contains</a> : t * GeoGeom.t -&gt; bool
  val <a href="#val-covers">covers</a> : t * GeoGeom.t -&gt; bool
  val <a href="#val-within">within</a> : t * GeoGeom.t -&gt; bool
  val <a href="#val-disjoint">disjoint</a> : t * GeoGeom.t -&gt; bool
  val <a href="#val-distance">distance</a> : t * GeoGeom.t -&gt; real
  val <a href="#val-nearestpoints">nearestPoints</a> : t * GeoGeom.t -&gt; (GeoGeom.coord * GeoGeom.coord) option
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Opaque pre-indexed spatial representation of a [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t).

### <a name="val-prepare"></a>`prepare`

```sml
val prepare : GeoGeom.t -> t
```

`prepare g` builds a spatial index over `g` for repeated predicate and distance queries.

**Example** `let val poly = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))" val p = prepare poly in intersects (p, GeoGeom.point (GeoGeom.xy (5.0, 5.0))) end`

### <a name="val-geometry"></a>`geometry`

```sml
val geometry : t -> GeoGeom.t
```

`geometry p` returns the underlying [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) stored in `p`.

**Example** `GeoGeom.geomTypeName (geometry (prepare (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))) = "Point"`

### <a name="val-intersects"></a>`intersects`

```sml
val intersects : t * GeoGeom.t -> bool
```

`intersects (p, b)` returns `true` iff prepared geometry `p` intersects `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in intersects (p, GeoGeom.point (GeoGeom.xy (2.0, 2.0))) andalso not (intersects (p, GeoGeom.point (GeoGeom.xy (5.0, 5.0)))) end`

### <a name="val-contains"></a>`contains`

```sml
val contains : t * GeoGeom.t -> bool
```

`contains (p, b)` returns `true` iff prepared geometry `p` topologically contains `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in contains (p, GeoGeom.point (GeoGeom.xy (2.0, 2.0))) andalso not (contains (p, GeoGeom.point (GeoGeom.xy (0.0, 2.0)))) end`

### <a name="val-covers"></a>`covers`

```sml
val covers : t * GeoGeom.t -> bool
```

`covers (p, b)` returns `true` iff every point of `b` lies in the interior or boundary of `p`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in covers (p, GeoGeom.point (GeoGeom.xy (0.0, 2.0))) end`

### <a name="val-within"></a>`within`

```sml
val within : t * GeoGeom.t -> bool
```

`within (p, b)` returns `true` iff prepared geometry `p` lies topologically within `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (GeoGeom.point (GeoGeom.xy (2.0, 2.0))) in within (p, Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") end`

### <a name="val-disjoint"></a>`disjoint`

```sml
val disjoint : t * GeoGeom.t -> bool
```

`disjoint (p, b)` returns `true` iff prepared geometry `p` and `b` have no points in common.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in disjoint (p, GeoGeom.point (GeoGeom.xy (6.0, 6.0))) end`

### <a name="val-distance"></a>`distance`

```sml
val distance : t * GeoGeom.t -> real
```

`distance (p, b)` computes the minimum planar Euclidean distance between `p` and `b`.

Returns [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) when either geometry is empty.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in Real.abs (distance (p, GeoGeom.point (GeoGeom.xy (7.0, 2.0))) - 3.0) < 1.0e~12 end`

### <a name="val-nearestpoints"></a>`nearestPoints`

```sml
val nearestPoints : t * GeoGeom.t -> (GeoGeom.coord * GeoGeom.coord) option
```

`nearestPoints (p, b)` returns closest points `(pa, pb)` between `p` and `b`, or `NONE` if empty.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `let val p = prepare (Wkt.fromString "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))") in case nearestPoints (p, GeoGeom.point (GeoGeom.xy (7.0, 2.0))) of SOME (pa, _) => Real.abs (#x pa - 4.0) < 1.0e~12 | NONE => false end`

## See also

[`GEO_TOPO`](../sig/GEO_TOPO.md), [`GEO_GEOM`](../sig/GEO_GEOM.md), `GEOM2D_SPATIAL`

---

<sub>Generated by runedoc from lib/gis/geo\_prepared\_sig.sml; do not edit.</sub>
