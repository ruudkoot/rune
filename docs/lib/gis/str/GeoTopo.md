# structure GeoTopo

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoTopo**

|  |  |
| --- | --- |
| Signature | [`GEO_TOPO`](../sig/GEO_TOPO.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/gis/geo\_topo.sml](../../../../lib/gis/geo_topo.sml) |

## Synopsis

```sml
structure GeoTopo :> GEO_TOPO
```

Planar GEOS/JTS DE-9IM topological predicates, spatial metrics,
linear referencing, hulls, Delaunay, Voronoi, and bounding shapes
(docs/plans/lib/gis.md, M4).

## Members

What each means is on [`GEO_TOPO`](../sig/GEO_TOPO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`de9im`](../sig/GEO_TOPO.md#type-de9im) | `{bb : dim_entry, be : dim_entry, bi : dim_entry, eb : dim_entry, ee : dim_entry, ei : dim_entry, ib : dim_entry, ie : dim_entry, ii : dim_entry}` |
| datatype | [`dim_entry`](../sig/GEO_TOPO.md#type-dim_entry) | `DimF` &#124; `Dim0` &#124; `Dim1` &#124; `Dim2` |
| val | [`area`](../sig/GEO_TOPO.md#val-area) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`centroid`](../sig/GEO_TOPO.md#val-centroid) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {m : real option, x : real, y : real, z : real option} option` |
| val | [`concaveHull`](../sig/GEO_TOPO.md#val-concavehull) | `real * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`contains`](../sig/GEO_TOPO.md#val-contains) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`convexHull`](../sig/GEO_TOPO.md#val-convexhull) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`coveredBy`](../sig/GEO_TOPO.md#val-coveredby) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`covers`](../sig/GEO_TOPO.md#val-covers) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`crosses`](../sig/GEO_TOPO.md#val-crosses) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`delaunay`](../sig/GEO_TOPO.md#val-delaunay) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`dimEntryToChar`](../sig/GEO_TOPO.md#val-dimentrytochar) | `dim_entry -> char` |
| val | [`disjoint`](../sig/GEO_TOPO.md#val-disjoint) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`distance`](../sig/GEO_TOPO.md#val-distance) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`equals`](../sig/GEO_TOPO.md#val-equals) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`equalsExact`](../sig/GEO_TOPO.md#val-equalsexact) | `real -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`frechetDistance`](../sig/GEO_TOPO.md#val-frechetdistance) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`hausdorffDistance`](../sig/GEO_TOPO.md#val-hausdorffdistance) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`hausdorffDistanceDensify`](../sig/GEO_TOPO.md#val-hausdorffdistancedensify) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * real -> real` |
| val | [`intersects`](../sig/GEO_TOPO.md#val-intersects) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`length`](../sig/GEO_TOPO.md#val-length) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`lineInterpolatePoint`](../sig/GEO_TOPO.md#val-lineinterpolatepoint) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * real -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`lineLocatePoint`](../sig/GEO_TOPO.md#val-linelocatepoint) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`lineSubstring`](../sig/GEO_TOPO.md#val-linesubstring) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * real * real -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`minimumBoundingCircle`](../sig/GEO_TOPO.md#val-minimumboundingcircle) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`minimumBoundingRadius`](../sig/GEO_TOPO.md#val-minimumboundingradius) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {center : {m : real option, x : real, y : real, z : real option}, radius : real} option` |
| val | [`minimumRotatedRectangle`](../sig/GEO_TOPO.md#val-minimumrotatedrectangle) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`nearestPoints`](../sig/GEO_TOPO.md#val-nearestpoints) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> ({m : real option, x : real, y : real, z : real option} * {m : real option, x : real, y : real, z : real option}) option` |
| val | [`overlaps`](../sig/GEO_TOPO.md#val-overlaps) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`perimeter`](../sig/GEO_TOPO.md#val-perimeter) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`pointOnSurface`](../sig/GEO_TOPO.md#val-pointonsurface) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {m : real option, x : real, y : real, z : real option} option` |
| val | [`polylabel`](../sig/GEO_TOPO.md#val-polylabel) | `real * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {m : real option, x : real, y : real, z : real option} option` |
| val | [`relate`](../sig/GEO_TOPO.md#val-relate) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> de9im` |
| val | [`relateMatch`](../sig/GEO_TOPO.md#val-relatematch) | `de9im * string -> bool` |
| val | [`relateToString`](../sig/GEO_TOPO.md#val-relatetostring) | `de9im -> string` |
| val | [`touches`](../sig/GEO_TOPO.md#val-touches) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |
| val | [`voronoi`](../sig/GEO_TOPO.md#val-voronoi) | `{maxX : real, maxY : real, minX : real, minY : real} option * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`within`](../sig/GEO_TOPO.md#val-within) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> bool` |

---

<sub>Generated by runedoc from lib/gis/geo\_topo.sml; do not edit.</sub>
