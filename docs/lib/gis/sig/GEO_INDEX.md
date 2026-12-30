# signature GEO_INDEX

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_INDEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_index\_sig.sml](../../../../lib/gis/geo_index_sig.sml) |

## Synopsis

```sml
signature GEO_INDEX
structure GeoIndex :> GEO_INDEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoIndex`](../str/GeoIndex.md) | Polymorphic planar R-tree spatial index (filter-and-refine queries, kNN, within-distance, dual-tree spatial join), 2D Hilbert and Morton Z-order curves, and S2-cell-backed spherical spatial index for `lib/gis` (docs/plans/lib/gis.md, M8). | [lib/gis/geo\_index.sml](../../../../lib/gis/geo_index.sml) |

Polymorphic planar R-tree spatial index, 2D Hilbert and Morton Z-order
encoders, and S2-cell spherical spatial index for `lib/gis`.

Supports exact filter-and-refine queries, kNN, within-distance searches,
and dual-tree spatial joins.

## Contents

[Planar polymorphic R-tree spatial index](#planar-polymorphic-r-tree-spatial-index) &middot;
[2D Hilbert and Morton Z-order space-filling curves](#2d-hilbert-and-morton-z-order-space-filling-curves) &middot;
[S2-cell-backed spherical spatial index](#s2-cell-backed-spherical-spatial-index)

## Interface

<pre>
signature GEO_INDEX =
sig
  type 'a <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : 'a t
  val <a href="#val-bulkload">bulkLoad</a> : ('a * GeoGeom.t) vector -&gt; 'a t
  val <a href="#val-insert">insert</a> : 'a t * 'a * GeoGeom.t -&gt; 'a t
  val <a href="#val-delete">delete</a> : 'a t * GeoGeom.t * ('a -&gt; bool) -&gt; 'a t
  val <a href="#val-deleteinbox">deleteInBox</a> : 'a t * GeoGeom.bbox * ('a -&gt; bool) -&gt; 'a t
  val <a href="#val-size">size</a> : 'a t -&gt; int
  val <a href="#val-bounds">bounds</a> : 'a t -&gt; GeoGeom.bbox option
  val <a href="#val-querybox">queryBox</a> : 'a t * GeoGeom.bbox -&gt; ('a * GeoGeom.t) list
  val <a href="#val-querygeom">queryGeom</a> : 'a t * GeoGeom.t -&gt; ('a * GeoGeom.t) list
  val <a href="#val-nearestk">nearestK</a> : 'a t * GeoGeom.t * int -&gt; ('a * GeoGeom.t * real) list
  val <a href="#val-withindistance">withinDistance</a> : 'a t * GeoGeom.t * real -&gt; ('a * GeoGeom.t * real) list
  val <a href="#val-spatialjoin">spatialJoin</a> : 'a t * 'b t -&gt; (('a * GeoGeom.t) * ('b * GeoGeom.t)) list
  val <a href="#val-hilbertencode">hilbertEncode</a> : int -&gt; int * int -&gt; Word64.word
  val <a href="#val-hilbertdecode">hilbertDecode</a> : int -&gt; Word64.word -&gt; int * int
  val <a href="#val-hilbertencodepoint">hilbertEncodePoint</a> : GeoGeom.bbox -&gt; real * real -&gt; Word64.word
  val <a href="#val-mortonencode">mortonEncode</a> : int -&gt; int * int -&gt; Word64.word
  val <a href="#val-mortondecode">mortonDecode</a> : int -&gt; Word64.word -&gt; int * int
  type 'a <a href="#type-sphere_index">sphere_index</a>
  val <a href="#val-emptysphere">emptySphere</a> : 'a sphere_index
  val <a href="#val-bulkloadsphere">bulkLoadSphere</a> : ('a * GeoSphere.s2_polygon) vector -&gt; 'a sphere_index
  val <a href="#val-insertsphere">insertSphere</a> : 'a sphere_index * 'a * GeoSphere.s2_polygon -&gt; 'a sphere_index
  val <a href="#val-spheresize">sphereSize</a> : 'a sphere_index -&gt; int
  val <a href="#val-queryspherecap">querySphereCap</a> : 'a sphere_index * GeoSphere.s2_cap -&gt; ('a * GeoSphere.s2_polygon) list
  val <a href="#val-querysphererect">querySphereRect</a> : 'a sphere_index * GeoSphere.s2_lat_lng_rect -&gt; ('a * GeoSphere.s2_polygon) list
  val <a href="#val-queryspherepolygon">querySpherePolygon</a> : 'a sphere_index * GeoSphere.s2_polygon -&gt; ('a * GeoSphere.s2_polygon) list
  val <a href="#val-nearestksphere">nearestKSphere</a> : 'a sphere_index * GeoSphere.s2_point * int -&gt; ('a * GeoSphere.s2_polygon * real) list
end
</pre>

## Planar polymorphic R-tree spatial index

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable planar spatial index storing `'a` values paired with [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) geometries.

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a t
```

The empty planar spatial index.

**Example** `GeoIndex.size GeoIndex.empty = 0`

### <a name="val-bulkload"></a>`bulkLoad`

```sml
val bulkLoad : ('a * GeoGeom.t) vector -> 'a t
```

`bulkLoad entries` constructs a balanced STR-packed R-tree from `(value, geom)` pairs.

**Example** `GeoIndex.size (GeoIndex.bulkLoad (Vector.fromList [("p", GeoGeom.point (GeoGeom.xy (1.0, 2.0)))])) = 1`

### <a name="val-insert"></a>`insert`

```sml
val insert : 'a t * 'a * GeoGeom.t -> 'a t
```

`insert (idx, value, geom)` returns a new index containing `(value, geom)`.

**Example** `GeoIndex.size (GeoIndex.insert (GeoIndex.empty, 1, GeoGeom.point (GeoGeom.xy (0.0, 0.0)))) = 1`

### <a name="val-delete"></a>`delete`

```sml
val delete : 'a t * GeoGeom.t * ('a -> bool) -> 'a t
```

`delete (idx, geom, pred)` removes the first entry intersecting `geom`'s bounds matching `pred`.

**Example** `let val g = GeoGeom.point (GeoGeom.xy (1.0, 1.0)) val idx = GeoIndex.insert (GeoIndex.empty, "a", g) in GeoIndex.size (GeoIndex.delete (idx, g, fn x => x = "a")) = 0 end`

### <a name="val-deleteinbox"></a>`deleteInBox`

```sml
val deleteInBox : 'a t * GeoGeom.bbox * ('a -> bool) -> 'a t
```

`deleteInBox (idx, bbox, pred)` removes the first entry overlapping `bbox` whose value satisfies `pred`.

### <a name="val-size"></a>`size`

```sml
val size : 'a t -> int
```

`size idx` returns the total number of entries stored in `idx`.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : 'a t -> GeoGeom.bbox option
```

`bounds idx` returns the enclosing 2D bounding box of all finite entries in `idx`, or `NONE` if empty.

### <a name="val-querybox"></a>`queryBox`

```sml
val queryBox : 'a t * GeoGeom.bbox -> ('a * GeoGeom.t) list
```

`queryBox (idx, bbox)` returns all entries whose geometries intersect `bbox` (filter-and-refine).

**Example** `List.length (GeoIndex.queryBox (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0))), (2, GeoGeom.point (GeoGeom.xy (5.0, 5.0)))]), {minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 2.0})) = 1`

### <a name="val-querygeom"></a>`queryGeom`

```sml
val queryGeom : 'a t * GeoGeom.t -> ('a * GeoGeom.t) list
```

`queryGeom (idx, query)` returns all entries whose geometries topologically intersect `query`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `List.length (GeoIndex.queryGeom (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))]), Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")) = 1`

### <a name="val-nearestk"></a>`nearestK`

```sml
val nearestK : 'a t * GeoGeom.t * int -> ('a * GeoGeom.t * real) list
```

`nearestK (idx, query, k)` returns up to `k` `(value, geom, dist)` tuples nearest to `query`, sorted ascending.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `case GeoIndex.nearestK (GeoIndex.bulkLoad (Vector.fromList [("a", GeoGeom.point (GeoGeom.xy (3.0, 4.0))), ("b", GeoGeom.point (GeoGeom.xy (10.0, 0.0)))]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)), 1) of [("a", _, d)] => Real.abs (d - 5.0) < 1.0e~12 | _ => false`

### <a name="val-withindistance"></a>`withinDistance`

```sml
val withinDistance : 'a t * GeoGeom.t * real -> ('a * GeoGeom.t * real) list
```

`withinDistance (idx, query, maxDist)` returns all entries with `GeoTopo.distance (query, g) <= maxDist`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `List.length (GeoIndex.withinDistance (GeoIndex.bulkLoad (Vector.fromList [("a", GeoGeom.point (GeoGeom.xy (3.0, 4.0)))]), GeoGeom.point (GeoGeom.xy (0.0, 0.0)), 5.0)) = 1`

### <a name="val-spatialjoin"></a>`spatialJoin`

```sml
val spatialJoin : 'a t * 'b t -> (('a * GeoGeom.t) * ('b * GeoGeom.t)) list
```

`spatialJoin (a, b)` returns all intersecting `(entryA, entryB)` pairs between indexes `a` and `b`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on mismatched non-`NONE` SRIDs.

**Example** `List.length (GeoIndex.spatialJoin (GeoIndex.bulkLoad (Vector.fromList [(1, GeoGeom.point (GeoGeom.xy (1.0, 1.0)))]), GeoIndex.bulkLoad (Vector.fromList [("box", Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")]))) = 1`

## 2D Hilbert and Morton Z-order space-filling curves

### <a name="val-hilbertencode"></a>`hilbertEncode`

```sml
val hilbertEncode : int -> int * int -> Word64.word
```

`hilbertEncode bits (x, y)` encodes integer `(x, y)` in `[0, 2^bits - 1]` to a 64-bit Hilbert index.

`bits` must be in `1..30`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bits`, `x`, or `y` is out of range.

**Example** `GeoIndex.hilbertDecode 8 (GeoIndex.hilbertEncode 8 (13, 27)) = (13, 27)`

### <a name="val-hilbertdecode"></a>`hilbertDecode`

```sml
val hilbertDecode : int -> Word64.word -> int * int
```

`hilbertDecode bits d` decodes a 64-bit Hilbert curve index `d` of order `bits` (`1..30`) back to `(x, y)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bits` is outside `1..30`.

### <a name="val-hilbertencodepoint"></a>`hilbertEncodePoint`

```sml
val hilbertEncodePoint : GeoGeom.bbox -> real * real -> Word64.word
```

`hilbertEncodePoint bbox (x, y)` quantizes `(x, y)` inside `bbox` to a 60-bit (`bits = 30`) Hilbert key.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `bbox` is invalid or coordinates are non-finite.

### <a name="val-mortonencode"></a>`mortonEncode`

```sml
val mortonEncode : int -> int * int -> Word64.word
```

`mortonEncode bits (x, y)` interleaves `bits` (`1..30`) of `(x, y)` into a 64-bit Z-order Morton key.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bits`, `x`, or `y` is out of range.

**Example** `GeoIndex.mortonDecode 8 (GeoIndex.mortonEncode 8 (13, 27)) = (13, 27)`

### <a name="val-mortondecode"></a>`mortonDecode`

```sml
val mortonDecode : int -> Word64.word -> int * int
```

`mortonDecode bits code` de-interleaves a 64-bit Z-order Morton key of order `bits` (`1..30`) to `(x, y)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bits` is outside `1..30`.

## S2-cell-backed spherical spatial index

### <a name="type-sphere_index"></a>`sphere_index`

```sml
type 'a sphere_index
```

Immutable spherical spatial index over [`S2Cell`](../str/S2Cell.md) coverings and [`GeoSphere`](../str/GeoSphere.md) polygons.

### <a name="val-emptysphere"></a>`emptySphere`

```sml
val emptySphere : 'a sphere_index
```

The empty spherical spatial index.

**Example** `GeoIndex.sphereSize GeoIndex.emptySphere = 0`

### <a name="val-bulkloadsphere"></a>`bulkLoadSphere`

```sml
val bulkLoadSphere : ('a * GeoSphere.s2_polygon) vector -> 'a sphere_index
```

`bulkLoadSphere entries` builds a spherical spatial index from `(value, s2_polygon)` pairs.

**Example** `GeoIndex.sphereSize (GeoIndex.bulkLoadSphere (Vector.fromList [("cell", S2Cell.cellPolygon (S2Cell.fromToken "14"))])) = 1`

### <a name="val-insertsphere"></a>`insertSphere`

```sml
val insertSphere : 'a sphere_index * 'a * GeoSphere.s2_polygon -> 'a sphere_index
```

`insertSphere (idx, value, poly)` adds `(value, poly)` to spherical index `idx`.

### <a name="val-spheresize"></a>`sphereSize`

```sml
val sphereSize : 'a sphere_index -> int
```

`sphereSize idx` returns the number of polygons indexed in `idx`.

### <a name="val-queryspherecap"></a>`querySphereCap`

```sml
val querySphereCap : 'a sphere_index * GeoSphere.s2_cap -> ('a * GeoSphere.s2_polygon) list
```

`querySphereCap (idx, cap)` returns all entries intersecting spherical cap `cap`.

**Example** `List.length (GeoIndex.querySphereCap (GeoIndex.bulkLoadSphere (Vector.fromList [("c", S2Cell.cellPolygon (S2Cell.fromToken "14"))]), GeoSphere.capFromAxisAngle (S2Cell.toPoint (S2Cell.fromToken "14"), 0.05))) = 1`

### <a name="val-querysphererect"></a>`querySphereRect`

```sml
val querySphereRect : 'a sphere_index * GeoSphere.s2_lat_lng_rect -> ('a * GeoSphere.s2_polygon) list
```

`querySphereRect (idx, rect)` returns all entries intersecting lat-lng rectangle `rect`.

### <a name="val-queryspherepolygon"></a>`querySpherePolygon`

```sml
val querySpherePolygon : 'a sphere_index * GeoSphere.s2_polygon -> ('a * GeoSphere.s2_polygon) list
```

`querySpherePolygon (idx, poly)` returns all entries intersecting spherical polygon `poly`.

### <a name="val-nearestksphere"></a>`nearestKSphere`

```sml
val nearestKSphere : 'a sphere_index * GeoSphere.s2_point * int -> ('a * GeoSphere.s2_polygon * real) list
```

`nearestKSphere (idx, pt, k)` returns up to `k` `(value, poly, angleRad)` entries nearest to `pt`.

## See also

`GEOM2D_SPATIAL`, [`GEO_TOPO`](../sig/GEO_TOPO.md), [`GEO_PREPARED`](../sig/GEO_PREPARED.md), [`GEO_SPHERE`](../sig/GEO_SPHERE.md), [`S2_CELL`](../sig/S2_CELL.md)

---

<sub>Generated by runedoc from lib/gis/geo\_index\_sig.sml; do not edit.</sub>
