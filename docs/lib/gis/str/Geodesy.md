# structure Geodesy

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Geodesy**

|  |  |
| --- | --- |
| Signature | [`GEODESY`](../sig/GEODESY.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/gis/geodesy.sml](../../../../lib/gis/geodesy.sml) |

## Synopsis

```sml
structure Geodesy :> GEODESY
```

Ellipsoidal geodesy (Karney 2013 geodesics, rhumb lines, Haversine,
Vincenty) and 3D reference-frame transforms (Geodetic, ECEF, ENU, NED) for
lib/gis (docs/plans/lib/gis.md, M6).

## Members

What each means is on [`GEODESY`](../sig/GEODESY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ecef`](../sig/GEODESY.md#type-ecef) | `{x : real, y : real, z : real}` |
| type | [`ellipsoid`](../sig/GEODESY.md#type-ellipsoid) | `{a : real, invF : real, name : string}` |
| type | [`enu`](../sig/GEODESY.md#type-enu) | `{east : real, north : real, up : real}` |
| type | [`ned`](../sig/GEODESY.md#type-ned) | `{down : real, east : real, north : real}` |
| val | [`airy1830`](../sig/GEODESY.md#val-airy1830) | `ellipsoid` |
| val | [`authalicRadius`](../sig/GEODESY.md#val-authalicradius) | `ellipsoid -> real` |
| val | [`bessel1841`](../sig/GEODESY.md#val-bessel1841) | `ellipsoid` |
| val | [`clarke1866`](../sig/GEODESY.md#val-clarke1866) | `ellipsoid` |
| val | [`customEllipsoid`](../sig/GEODESY.md#val-customellipsoid) | `ellipsoid -> ellipsoid` |
| val | [`direct`](../sig/GEODESY.md#val-direct) | `ellipsoid -> {aziDeg : real, latDeg : real, lonDeg : real, sMeters : real} -> {M12 : real, M21 : real, S12 : real, arcDeg : real, azi2Deg : real, latDeg : real, lonDeg : real, m12 : real}` |
| val | [`eccentricitySq`](../sig/GEODESY.md#val-eccentricitysq) | `ellipsoid -> real` |
| val | [`ecefToEnu`](../sig/GEODESY.md#val-eceftoenu) | `ellipsoid -> {altMeters : real, latDeg : real, lonDeg : real} -> ecef -> enu` |
| val | [`ecefToGeodetic`](../sig/GEODESY.md#val-eceftogeodetic) | `ellipsoid -> ecef -> {altMeters : real, latDeg : real, lonDeg : real}` |
| val | [`ecefToNed`](../sig/GEODESY.md#val-eceftoned) | `ellipsoid -> {altMeters : real, latDeg : real, lonDeg : real} -> ecef -> ned` |
| val | [`enuToEcef`](../sig/GEODESY.md#val-enutoecef) | `ellipsoid -> {altMeters : real, latDeg : real, lonDeg : real} -> enu -> ecef` |
| val | [`everest1830`](../sig/GEODESY.md#val-everest1830) | `ellipsoid` |
| val | [`flattening`](../sig/GEODESY.md#val-flattening) | `ellipsoid -> real` |
| val | [`geodesicLength`](../sig/GEODESY.md#val-geodesiclength) | `ellipsoid -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> real` |
| val | [`geodesicLine`](../sig/GEODESY.md#val-geodesicline) | `ellipsoid -> {lat1Deg : real, lat2Deg : real, lon1Deg : real, lon2Deg : real, nSegments : int} -> {m : real option, x : real, y : real, z : real option} vector` |
| val | [`geodesicWaypoints`](../sig/GEODESY.md#val-geodesicwaypoints) | `ellipsoid -> {aziDeg : real, latDeg : real, lonDeg : real, nSegments : int, sMeters : real} -> {m : real option, x : real, y : real, z : real option} vector` |
| val | [`geodeticToEcef`](../sig/GEODESY.md#val-geodetictoecef) | `ellipsoid -> {altMeters : real, latDeg : real, lonDeg : real} -> ecef` |
| val | [`geomPolygonArea`](../sig/GEODESY.md#val-geompolygonarea) | `ellipsoid -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {areaSqMeters : real, perimeterMeters : real}` |
| val | [`grs80`](../sig/GEODESY.md#val-grs80) | `ellipsoid` |
| val | [`haversine`](../sig/GEODESY.md#val-haversine) | `{lat1Deg : real, lat2Deg : real, lon1Deg : real, lon2Deg : real} -> real` |
| val | [`intl1924`](../sig/GEODESY.md#val-intl1924) | `ellipsoid` |
| val | [`inverse`](../sig/GEODESY.md#val-inverse) | `ellipsoid -> {lat1Deg : real, lat2Deg : real, lon1Deg : real, lon2Deg : real} -> {M12 : real, M21 : real, S12 : real, arcDeg : real, azi1Deg : real, azi2Deg : real, m12 : real, sMeters : real}` |
| val | [`krassowsky1940`](../sig/GEODESY.md#val-krassowsky1940) | `ellipsoid` |
| val | [`nedToEcef`](../sig/GEODESY.md#val-nedtoecef) | `ellipsoid -> {altMeters : real, latDeg : real, lonDeg : real} -> ned -> ecef` |
| val | [`polygonArea`](../sig/GEODESY.md#val-polygonarea) | `ellipsoid -> {m : real option, x : real, y : real, z : real option} vector -> {areaSqMeters : real, perimeterMeters : real}` |
| val | [`rhumbDirect`](../sig/GEODESY.md#val-rhumbdirect) | `ellipsoid -> {aziDeg : real, latDeg : real, lonDeg : real, sMeters : real} -> {S12 : real, latDeg : real, lonDeg : real}` |
| val | [`rhumbInverse`](../sig/GEODESY.md#val-rhumbinverse) | `ellipsoid -> {lat1Deg : real, lat2Deg : real, lon1Deg : real, lon2Deg : real} -> {S12 : real, aziDeg : real, sMeters : real}` |
| val | [`secondEccentricitySq`](../sig/GEODESY.md#val-secondeccentricitysq) | `ellipsoid -> real` |
| val | [`semiMinor`](../sig/GEODESY.md#val-semiminor) | `ellipsoid -> real` |
| val | [`sphere`](../sig/GEODESY.md#val-sphere) | `ellipsoid` |
| val | [`vincentyDirect`](../sig/GEODESY.md#val-vincentydirect) | `ellipsoid -> {aziDeg : real, latDeg : real, lonDeg : real, sMeters : real} -> {azi2Deg : real, latDeg : real, lonDeg : real}` |
| val | [`vincentyInverse`](../sig/GEODESY.md#val-vincentyinverse) | `ellipsoid -> {lat1Deg : real, lat2Deg : real, lon1Deg : real, lon2Deg : real} -> {azi1Deg : real, azi2Deg : real, sMeters : real} option` |
| val | [`wgs84`](../sig/GEODESY.md#val-wgs84) | `ellipsoid` |

---

<sub>Generated by runedoc from lib/gis/geodesy.sml; do not edit.</sub>
