# structure GeoSphere

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoSphere**

|  |  |
| --- | --- |
| Signature | [`GEO_SPHERE`](../sig/GEO_SPHERE.md) |
| Status | required |
| Members | 93 |
| Tests | not listed |
| Source | [lib/gis/geo\_sphere.sml](../../../../lib/gis/geo_sphere.sml) |

## Synopsis

```sml
structure GeoSphere :> GEO_SPHERE
```

Unit-sphere S^2 spherical geometry, adaptive/exact IntInf predicates,
regions, and full spherical boolean algebra engine (docs/plans/lib/gis.md, M5).

## Members

What each means is on [`GEO_SPHERE`](../sig/GEO_SPHERE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`s2_cap`](../sig/GEO_SPHERE.md#type-s2_cap) | *a type of its own* |
| type | [`s2_lat_lng_rect`](../sig/GEO_SPHERE.md#type-s2_lat_lng_rect) | *a type of its own* |
| type | [`s2_loop`](../sig/GEO_SPHERE.md#type-s2_loop) | *a type of its own* |
| type | [`s2_point`](../sig/GEO_SPHERE.md#type-s2_point) | `{x : real, y : real, z : real}` |
| type | [`s2_polygon`](../sig/GEO_SPHERE.md#type-s2_polygon) | *a type of its own* |
| type | [`s2_rect`](../sig/GEO_SPHERE.md#type-s2_rect) | `s2_lat_lng_rect` |
| val | [`angleRad`](../sig/GEO_SPHERE.md#val-anglerad) | `s2_point * s2_point -> real` |
| val | [`areaSqMeters`](../sig/GEO_SPHERE.md#val-areasqmeters) | `real -> s2_polygon -> real` |
| val | [`areaSteradians`](../sig/GEO_SPHERE.md#val-areasteradians) | `s2_polygon -> real` |
| val | [`bufferRad`](../sig/GEO_SPHERE.md#val-bufferrad) | `real -> s2_polygon -> s2_polygon` |
| val | [`capAddPoint`](../sig/GEO_SPHERE.md#val-capaddpoint) | `s2_cap * s2_point -> s2_cap` |
| val | [`capAreaSteradians`](../sig/GEO_SPHERE.md#val-capareasteradians) | `s2_cap -> real` |
| val | [`capAxis`](../sig/GEO_SPHERE.md#val-capaxis) | `s2_cap -> s2_point` |
| val | [`capContains`](../sig/GEO_SPHERE.md#val-capcontains) | `s2_cap * s2_point -> bool` |
| val | [`capContainsCap`](../sig/GEO_SPHERE.md#val-capcontainscap) | `s2_cap * s2_cap -> bool` |
| val | [`capExpand`](../sig/GEO_SPHERE.md#val-capexpand) | `s2_cap * real -> s2_cap` |
| val | [`capFromAxisAngle`](../sig/GEO_SPHERE.md#val-capfromaxisangle) | `s2_point * real -> s2_cap` |
| val | [`capFromAxisArea`](../sig/GEO_SPHERE.md#val-capfromaxisarea) | `s2_point * real -> s2_cap` |
| val | [`capFromAxisHeight`](../sig/GEO_SPHERE.md#val-capfromaxisheight) | `s2_point * real -> s2_cap` |
| val | [`capGetRectBound`](../sig/GEO_SPHERE.md#val-capgetrectbound) | `s2_cap -> s2_lat_lng_rect` |
| val | [`capHeight`](../sig/GEO_SPHERE.md#val-capheight) | `s2_cap -> real` |
| val | [`capIntersects`](../sig/GEO_SPHERE.md#val-capintersects) | `s2_cap * s2_cap -> bool` |
| val | [`capIsEmpty`](../sig/GEO_SPHERE.md#val-capisempty) | `s2_cap -> bool` |
| val | [`capIsFull`](../sig/GEO_SPHERE.md#val-capisfull) | `s2_cap -> bool` |
| val | [`capRadiusRad`](../sig/GEO_SPHERE.md#val-capradiusrad) | `s2_cap -> real` |
| val | [`centroid`](../sig/GEO_SPHERE.md#val-centroid) | `s2_polygon -> s2_point option` |
| val | [`complement`](../sig/GEO_SPHERE.md#val-complement) | `s2_polygon -> s2_polygon` |
| val | [`containsPoint`](../sig/GEO_SPHERE.md#val-containspoint) | `s2_polygon * s2_point -> bool` |
| val | [`cross`](../sig/GEO_SPHERE.md#val-cross) | `s2_point * s2_point -> s2_point` |
| val | [`densify`](../sig/GEO_SPHERE.md#val-densify) | `real -> s2_polygon -> s2_polygon` |
| val | [`difference`](../sig/GEO_SPHERE.md#val-difference) | `s2_polygon * s2_polygon -> s2_polygon` |
| val | [`distanceRad`](../sig/GEO_SPHERE.md#val-distancerad) | `s2_polygon * s2_polygon -> real` |
| val | [`dot`](../sig/GEO_SPHERE.md#val-dot) | `s2_point * s2_point -> real` |
| val | [`earthAuthalicRadius`](../sig/GEO_SPHERE.md#val-earthauthalicradius) | `real` |
| val | [`edgeCross`](../sig/GEO_SPHERE.md#val-edgecross) | `s2_point * s2_point * s2_point * s2_point -> bool` |
| val | [`edgeDistanceRad`](../sig/GEO_SPHERE.md#val-edgedistancerad) | `(s2_point * s2_point) * (s2_point * s2_point) -> real` |
| val | [`edgeIntersection`](../sig/GEO_SPHERE.md#val-edgeintersection) | `s2_point * s2_point * s2_point * s2_point -> s2_point option` |
| val | [`edgeOrVertexCross`](../sig/GEO_SPHERE.md#val-edgeorvertexcross) | `s2_point * s2_point * s2_point * s2_point -> bool` |
| val | [`emptyCap`](../sig/GEO_SPHERE.md#val-emptycap) | `s2_cap` |
| val | [`emptyPolygon`](../sig/GEO_SPHERE.md#val-emptypolygon) | `s2_polygon` |
| val | [`emptyRect`](../sig/GEO_SPHERE.md#val-emptyrect) | `s2_lat_lng_rect` |
| val | [`fromGeoGeom`](../sig/GEO_SPHERE.md#val-fromgeogeom) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> s2_polygon` |
| val | [`fromLonLatDeg`](../sig/GEO_SPHERE.md#val-fromlonlatdeg) | `real * real -> s2_point` |
| val | [`fromLonLatRad`](../sig/GEO_SPHERE.md#val-fromlonlatrad) | `real * real -> s2_point` |
| val | [`fromLoops`](../sig/GEO_SPHERE.md#val-fromloops) | `s2_loop vector -> s2_polygon` |
| val | [`fullCap`](../sig/GEO_SPHERE.md#val-fullcap) | `s2_cap` |
| val | [`fullPolygon`](../sig/GEO_SPHERE.md#val-fullpolygon) | `s2_polygon` |
| val | [`fullRect`](../sig/GEO_SPHERE.md#val-fullrect) | `s2_lat_lng_rect` |
| val | [`interpolate`](../sig/GEO_SPHERE.md#val-interpolate) | `real -> s2_point * s2_point -> s2_point` |
| val | [`intersection`](../sig/GEO_SPHERE.md#val-intersection) | `s2_polygon * s2_polygon -> s2_polygon` |
| val | [`intersects`](../sig/GEO_SPHERE.md#val-intersects) | `s2_polygon * s2_polygon -> bool` |
| val | [`lengthRadians`](../sig/GEO_SPHERE.md#val-lengthradians) | `s2_polygon -> real` |
| val | [`loopAreaSteradians`](../sig/GEO_SPHERE.md#val-loopareasteradians) | `s2_loop -> real` |
| val | [`loopContainsPoint`](../sig/GEO_SPHERE.md#val-loopcontainspoint) | `s2_loop * s2_point -> bool` |
| val | [`loopFromPoints`](../sig/GEO_SPHERE.md#val-loopfrompoints) | `s2_point vector -> s2_loop` |
| val | [`loopGetCapBound`](../sig/GEO_SPHERE.md#val-loopgetcapbound) | `s2_loop -> s2_cap` |
| val | [`loopGetRectBound`](../sig/GEO_SPHERE.md#val-loopgetrectbound) | `s2_loop -> s2_lat_lng_rect` |
| val | [`loopInvert`](../sig/GEO_SPHERE.md#val-loopinvert) | `s2_loop -> s2_loop` |
| val | [`loopIsHole`](../sig/GEO_SPHERE.md#val-loopishole) | `s2_loop -> bool` |
| val | [`loopLengthRadians`](../sig/GEO_SPHERE.md#val-looplengthradians) | `s2_loop -> real` |
| val | [`loopNormalize`](../sig/GEO_SPHERE.md#val-loopnormalize) | `s2_loop -> s2_loop` |
| val | [`loopVertexCount`](../sig/GEO_SPHERE.md#val-loopvertexcount) | `s2_loop -> int` |
| val | [`loopVertices`](../sig/GEO_SPHERE.md#val-loopvertices) | `s2_loop -> s2_point vector` |
| val | [`loops`](../sig/GEO_SPHERE.md#val-loops) | `s2_polygon -> s2_loop vector` |
| val | [`normalize`](../sig/GEO_SPHERE.md#val-normalize) | `s2_point -> s2_point` |
| val | [`pointApproxEqual`](../sig/GEO_SPHERE.md#val-pointapproxequal) | `real -> s2_point * s2_point -> bool` |
| val | [`pointEqual`](../sig/GEO_SPHERE.md#val-pointequal) | `s2_point * s2_point -> bool` |
| val | [`pointToEdgeDistanceRad`](../sig/GEO_SPHERE.md#val-pointtoedgedistancerad) | `s2_point * (s2_point * s2_point) -> real` |
| val | [`polygonIsEmpty`](../sig/GEO_SPHERE.md#val-polygonisempty) | `s2_polygon -> bool` |
| val | [`polygonIsFull`](../sig/GEO_SPHERE.md#val-polygonisfull) | `s2_polygon -> bool` |
| val | [`rectAreaSteradians`](../sig/GEO_SPHERE.md#val-rectareasteradians) | `s2_lat_lng_rect -> real` |
| val | [`rectBoundsDeg`](../sig/GEO_SPHERE.md#val-rectboundsdeg) | `s2_lat_lng_rect -> {hiLat : real, hiLon : real, loLat : real, loLon : real}` |
| val | [`rectBoundsRad`](../sig/GEO_SPHERE.md#val-rectboundsrad) | `s2_lat_lng_rect -> {hiLat : real, hiLon : real, loLat : real, loLon : real}` |
| val | [`rectCenter`](../sig/GEO_SPHERE.md#val-rectcenter) | `s2_lat_lng_rect -> s2_point` |
| val | [`rectContains`](../sig/GEO_SPHERE.md#val-rectcontains) | `s2_lat_lng_rect * s2_point -> bool` |
| val | [`rectContainsLatLonDeg`](../sig/GEO_SPHERE.md#val-rectcontainslatlondeg) | `s2_lat_lng_rect * (real * real) -> bool` |
| val | [`rectContainsRect`](../sig/GEO_SPHERE.md#val-rectcontainsrect) | `s2_lat_lng_rect * s2_lat_lng_rect -> bool` |
| val | [`rectExpand`](../sig/GEO_SPHERE.md#val-rectexpand) | `s2_lat_lng_rect * s2_point -> s2_lat_lng_rect` |
| val | [`rectFromDeg`](../sig/GEO_SPHERE.md#val-rectfromdeg) | `{hiLat : real, hiLon : real, loLat : real, loLon : real} -> s2_lat_lng_rect` |
| val | [`rectFromRad`](../sig/GEO_SPHERE.md#val-rectfromrad) | `{hiLat : real, hiLon : real, loLat : real, loLon : real} -> s2_lat_lng_rect` |
| val | [`rectGetCapBound`](../sig/GEO_SPHERE.md#val-rectgetcapbound) | `s2_lat_lng_rect -> s2_cap` |
| val | [`rectIntersects`](../sig/GEO_SPHERE.md#val-rectintersects) | `s2_lat_lng_rect * s2_lat_lng_rect -> bool` |
| val | [`rectIsEmpty`](../sig/GEO_SPHERE.md#val-rectisempty) | `s2_lat_lng_rect -> bool` |
| val | [`rectIsFull`](../sig/GEO_SPHERE.md#val-rectisfull) | `s2_lat_lng_rect -> bool` |
| val | [`rectIsInverted`](../sig/GEO_SPHERE.md#val-rectisinverted) | `s2_lat_lng_rect -> bool` |
| val | [`rectUnion`](../sig/GEO_SPHERE.md#val-rectunion) | `s2_lat_lng_rect * s2_lat_lng_rect -> s2_lat_lng_rect` |
| val | [`s2Sign`](../sig/GEO_SPHERE.md#val-s2sign) | `s2_point * s2_point * s2_point -> int` |
| val | [`symDifference`](../sig/GEO_SPHERE.md#val-symdifference) | `s2_polygon * s2_polygon -> s2_polygon` |
| val | [`toGeoGeom`](../sig/GEO_SPHERE.md#val-togeogeom) | `s2_polygon -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`toLonLatDeg`](../sig/GEO_SPHERE.md#val-tolonlatdeg) | `s2_point -> real * real` |
| val | [`toLonLatRad`](../sig/GEO_SPHERE.md#val-tolonlatrad) | `s2_point -> real * real` |
| val | [`union`](../sig/GEO_SPHERE.md#val-union) | `s2_polygon * s2_polygon -> s2_polygon` |
| val | [`unionAll`](../sig/GEO_SPHERE.md#val-unionall) | `s2_polygon list -> s2_polygon` |

---

<sub>Generated by runedoc from lib/gis/geo\_sphere.sml; do not edit.</sub>
