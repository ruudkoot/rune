# structure GeoOverlay

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoOverlay**

|  |  |
| --- | --- |
| Signature | [`GEO_OVERLAY`](../sig/GEO_OVERLAY.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/gis/geo\_overlay.sml](../../../../lib/gis/geo_overlay.sml) |

## Synopsis

```sml
structure GeoOverlay :> GEO_OVERLAY
```

Snap-rounded planar boolean overlays, noding, polygonization, line merging,
splitting, snapping, and RFC 7946 antimeridian operations
(docs/plans/lib/gis.md, M4).

## Members

What each means is on [`GEO_OVERLAY`](../sig/GEO_OVERLAY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`cascadedUnion`](../sig/GEO_OVERLAY.md#val-cascadedunion) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`cascadedUnionWith`](../sig/GEO_OVERLAY.md#val-cascadedunionwith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`clipByRect`](../sig/GEO_OVERLAY.md#val-clipbyrect) | `{maxX : real, maxY : real, minX : real, minY : real} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`cutAntimeridian`](../sig/GEO_OVERLAY.md#val-cutantimeridian) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`difference`](../sig/GEO_OVERLAY.md#val-difference) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`differenceWith`](../sig/GEO_OVERLAY.md#val-differencewith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`intersection`](../sig/GEO_OVERLAY.md#val-intersection) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`intersectionWith`](../sig/GEO_OVERLAY.md#val-intersectionwith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`lineMerge`](../sig/GEO_OVERLAY.md#val-linemerge) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`node`](../sig/GEO_OVERLAY.md#val-node) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`nodeWith`](../sig/GEO_OVERLAY.md#val-nodewith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`polygonize`](../sig/GEO_OVERLAY.md#val-polygonize) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`polygonizeWith`](../sig/GEO_OVERLAY.md#val-polygonizewith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`snap`](../sig/GEO_OVERLAY.md#val-snap) | `real * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`splitByLine`](../sig/GEO_OVERLAY.md#val-splitbyline) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`symDifference`](../sig/GEO_OVERLAY.md#val-symdifference) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`symDifferenceWith`](../sig/GEO_OVERLAY.md#val-symdifferencewith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`unaryUnion`](../sig/GEO_OVERLAY.md#val-unaryunion) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`unaryUnionWith`](../sig/GEO_OVERLAY.md#val-unaryunionwith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`union`](../sig/GEO_OVERLAY.md#val-union) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`unionWith`](../sig/GEO_OVERLAY.md#val-unionwith) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`wrapAntimeridian`](../sig/GEO_OVERLAY.md#val-wrapantimeridian) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |

---

<sub>Generated by runedoc from lib/gis/geo\_overlay.sml; do not edit.</sub>
