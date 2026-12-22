# structure GeoGeom

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoGeom**

|  |  |
| --- | --- |
| Signature | [`GEO_GEOM`](../sig/GEO_GEOM.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/gis/geo\_geom.sml](../../../../lib/gis/geo_geom.sml) |

## Synopsis

```sml
structure GeoGeom :> GEO_GEOM
```

Immutable OGC Simple Features 1.2.1 geometry model (docs/plans/lib/gis.md, M3).

## Members

What each means is on [`GEO_GEOM`](../sig/GEO_GEOM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bbox`](../sig/GEO_GEOM.md#type-bbox) | `{maxX : real, maxY : real, minX : real, minY : real}` |
| type | [`coord`](../sig/GEO_GEOM.md#type-coord) | `{m : real option, x : real, y : real, z : real option}` |
| datatype | [`dim`](../sig/GEO_GEOM.md#type-dim) | `XY` &#124; `XYZ` &#124; `XYM` &#124; `XYZM` |
| type | [`feature`](../sig/GEO_GEOM.md#type-feature) | `{geometry : t option, id : string option, props : (string * string) list}` |
| datatype | [`geom`](../sig/GEO_GEOM.md#type-geom) | `Point` &#124; `LineString` &#124; `Polygon` &#124; `MultiPoint` &#124; `MultiLineString` &#124; `MultiPolygon` &#124; `GeometryCollection` |
| type | [`t`](../sig/GEO_GEOM.md#type-t) | `{dim : dim, geom : geom, srid : int option}` |
| val | [`bboxContains`](../sig/GEO_GEOM.md#val-bboxcontains) | `bbox * bbox -> bool` |
| val | [`bboxContainsCoord`](../sig/GEO_GEOM.md#val-bboxcontainscoord) | `bbox * coord -> bool` |
| val | [`bboxExpand`](../sig/GEO_GEOM.md#val-bboxexpand) | `bbox * coord -> bbox` |
| val | [`bboxFromCoords`](../sig/GEO_GEOM.md#val-bboxfromcoords) | `coord vector -> bbox option` |
| val | [`bboxFromGeom2d`](../sig/GEO_GEOM.md#val-bboxfromgeom2d) | `bbox -> bbox` |
| val | [`bboxIntersects`](../sig/GEO_GEOM.md#val-bboxintersects) | `bbox * bbox -> bool` |
| val | [`bboxToGeom2d`](../sig/GEO_GEOM.md#val-bboxtogeom2d) | `bbox -> bbox` |
| val | [`bboxUnion`](../sig/GEO_GEOM.md#val-bboxunion) | `bbox * bbox -> bbox` |
| val | [`coordApproxEqual`](../sig/GEO_GEOM.md#val-coordapproxequal) | `real -> coord * coord -> bool` |
| val | [`coordCount`](../sig/GEO_GEOM.md#val-coordcount) | `t -> int` |
| val | [`coordDim`](../sig/GEO_GEOM.md#val-coorddim) | `coord -> dim` |
| val | [`coordEqual`](../sig/GEO_GEOM.md#val-coordequal) | `coord * coord -> bool` |
| val | [`dimComponents`](../sig/GEO_GEOM.md#val-dimcomponents) | `dim -> int` |
| val | [`empty`](../sig/GEO_GEOM.md#val-empty) | `dim -> geom -> t` |
| val | [`envelope`](../sig/GEO_GEOM.md#val-envelope) | `t -> bbox option` |
| val | [`equalsExact`](../sig/GEO_GEOM.md#val-equalsexact) | `real -> t * t -> bool` |
| val | [`force2d`](../sig/GEO_GEOM.md#val-force2d) | `t -> t` |
| val | [`force3d`](../sig/GEO_GEOM.md#val-force3d) | `real -> t -> t` |
| val | [`forceDim`](../sig/GEO_GEOM.md#val-forcedim) | `dim -> t -> t` |
| val | [`fromGeom2dPoint`](../sig/GEO_GEOM.md#val-fromgeom2dpoint) | `{x : real, y : real} -> coord` |
| val | [`geomIsEmpty`](../sig/GEO_GEOM.md#val-geomisempty) | `geom -> bool` |
| val | [`geomTypeName`](../sig/GEO_GEOM.md#val-geomtypename) | `t -> string` |
| val | [`geometryCollection`](../sig/GEO_GEOM.md#val-geometrycollection) | `t vector -> t` |
| val | [`hasM`](../sig/GEO_GEOM.md#val-hasm) | `dim -> bool` |
| val | [`hasZ`](../sig/GEO_GEOM.md#val-hasz) | `dim -> bool` |
| val | [`isEmpty`](../sig/GEO_GEOM.md#val-isempty) | `t -> bool` |
| val | [`isFiniteCoord`](../sig/GEO_GEOM.md#val-isfinitecoord) | `coord -> bool` |
| val | [`lineString`](../sig/GEO_GEOM.md#val-linestring) | `coord vector -> t` |
| val | [`linearizeArc`](../sig/GEO_GEOM.md#val-linearizearc) | `{p0 : coord, p1 : coord, p2 : coord, segmentsPerQuadrant : int, tolerance : real option} -> coord vector` |
| val | [`linearizeCircle`](../sig/GEO_GEOM.md#val-linearizecircle) | `{center : coord, radius : real, segments : int} -> coord vector` |
| val | [`make`](../sig/GEO_GEOM.md#val-make) | `int option -> dim -> geom -> t` |
| val | [`multiLineString`](../sig/GEO_GEOM.md#val-multilinestring) | `coord vector vector -> t` |
| val | [`multiPoint`](../sig/GEO_GEOM.md#val-multipoint) | `coord vector -> t` |
| val | [`multiPolygon`](../sig/GEO_GEOM.md#val-multipolygon) | `{exterior : coord vector, holes : coord vector vector} vector -> t` |
| val | [`normalize`](../sig/GEO_GEOM.md#val-normalize) | `t -> t` |
| val | [`partCount`](../sig/GEO_GEOM.md#val-partcount) | `t -> int` |
| val | [`point`](../sig/GEO_GEOM.md#val-point) | `coord -> t` |
| val | [`polygon`](../sig/GEO_GEOM.md#val-polygon) | `{exterior : coord vector, holes : coord vector vector} -> t` |
| val | [`reverse`](../sig/GEO_GEOM.md#val-reverse) | `t -> t` |
| val | [`ringCount`](../sig/GEO_GEOM.md#val-ringcount) | `t -> int` |
| val | [`toGeom2dPoint`](../sig/GEO_GEOM.md#val-togeom2dpoint) | `coord -> {x : real, y : real}` |
| val | [`toPoints`](../sig/GEO_GEOM.md#val-topoints) | `t -> coord vector` |
| val | [`transformCoords`](../sig/GEO_GEOM.md#val-transformcoords) | `(coord -> coord) -> t -> t` |
| val | [`withSrid`](../sig/GEO_GEOM.md#val-withsrid) | `int option -> t -> t` |
| val | [`xy`](../sig/GEO_GEOM.md#val-xy) | `real * real -> coord` |
| val | [`xym`](../sig/GEO_GEOM.md#val-xym) | `real * real * real -> coord` |
| val | [`xyz`](../sig/GEO_GEOM.md#val-xyz) | `real * real * real -> coord` |
| val | [`xyzm`](../sig/GEO_GEOM.md#val-xyzm) | `real * real * real * real -> coord` |

---

<sub>Generated by runedoc from lib/gis/geo\_geom.sml; do not edit.</sub>
