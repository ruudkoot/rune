# signature GEODESY

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEODESY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/gis/geodesy\_sig.sml](../../../../lib/gis/geodesy_sig.sml) |

## Synopsis

```sml
signature GEODESY
structure Geodesy :> GEODESY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geodesy`](../str/Geodesy.md) | Ellipsoidal geodesy (Karney 2013 geodesics, rhumb lines, Haversine, Vincenty) and 3D reference-frame transforms (Geodetic, ECEF, ENU, NED) for lib/gis (docs/plans/lib/gis.md, M6). | [lib/gis/geodesy.sml](../../../../lib/gis/geodesy.sml) |

Ellipsoidal geodesy (Karney 2013 geodesics, rhumb lines, Haversine,
Vincenty) and 3D reference-frame transforms (Geodetic, ECEF, ENU, NED) for
`lib/gis`.

## Contents

[Reference ellipsoids](#reference-ellipsoids) &middot;
[Karney (2013) ellipsoidal geodesics](#karney-2013-ellipsoidal-geodesics) &middot;
[Rhumb lines and fast approximations](#rhumb-lines-and-fast-approximations) &middot;
[3D reference frames](#3d-reference-frames)

## Interface

<pre>
signature GEODESY =
sig
  type <a href="#type-ellipsoid">ellipsoid</a> = {
    <a href="#fld-ellipsoid.name">name</a> : string,
    <a href="#fld-ellipsoid.a">a</a> : real,
    <a href="#fld-ellipsoid.invf">invF</a> : real
  }
  val <a href="#val-wgs84">wgs84</a> : ellipsoid
  val <a href="#val-grs80">grs80</a> : ellipsoid
  val <a href="#val-clarke1866">clarke1866</a> : ellipsoid
  val <a href="#val-bessel1841">bessel1841</a> : ellipsoid
  val <a href="#val-airy1830">airy1830</a> : ellipsoid
  val <a href="#val-intl1924">intl1924</a> : ellipsoid
  val <a href="#val-krassowsky1940">krassowsky1940</a> : ellipsoid
  val <a href="#val-everest1830">everest1830</a> : ellipsoid
  val <a href="#val-sphere">sphere</a> : ellipsoid
  val <a href="#val-customellipsoid">customEllipsoid</a> : {<a href="#fld-customellipsoid.name">name</a> : string, <a href="#fld-customellipsoid.a">a</a> : real, <a href="#fld-customellipsoid.invf">invF</a> : real} -&gt; ellipsoid
  val <a href="#val-flattening">flattening</a> : ellipsoid -&gt; real
  val <a href="#val-semiminor">semiMinor</a> : ellipsoid -&gt; real
  val <a href="#val-eccentricitysq">eccentricitySq</a> : ellipsoid -&gt; real
  val <a href="#val-secondeccentricitysq">secondEccentricitySq</a> : ellipsoid -&gt; real
  val <a href="#val-authalicradius">authalicRadius</a> : ellipsoid -&gt; real
  val <a href="#val-direct">direct</a> : ellipsoid -&gt; {
    <a href="#fld-direct.latdeg">latDeg</a> : real,
    <a href="#fld-direct.londeg">lonDeg</a> : real,
    <a href="#fld-direct.azideg">aziDeg</a> : real,
    <a href="#fld-direct.smeters">sMeters</a> : real
  } -&gt; {
    latDeg : real,
    lonDeg : real,
    azi2Deg : real,
    arcDeg : real,
    m12 : real,
    M12 : real,
    M21 : real,
    S12 : real
  }
  val <a href="#val-inverse">inverse</a> : ellipsoid -&gt; {
    <a href="#fld-inverse.lat1deg">lat1Deg</a> : real,
    <a href="#fld-inverse.lon1deg">lon1Deg</a> : real,
    <a href="#fld-inverse.lat2deg">lat2Deg</a> : real,
    <a href="#fld-inverse.lon2deg">lon2Deg</a> : real
  } -&gt; {
    sMeters : real,
    azi1Deg : real,
    azi2Deg : real,
    arcDeg : real,
    m12 : real,
    M12 : real,
    M21 : real,
    S12 : real
  }
  val <a href="#val-geodesicline">geodesicLine</a> : ellipsoid -&gt; {
    <a href="#fld-geodesicline.lat1deg">lat1Deg</a> : real,
    <a href="#fld-geodesicline.lon1deg">lon1Deg</a> : real,
    <a href="#fld-geodesicline.lat2deg">lat2Deg</a> : real,
    <a href="#fld-geodesicline.lon2deg">lon2Deg</a> : real,
    <a href="#fld-geodesicline.nsegments">nSegments</a> : int
  } -&gt; GeoGeom.coord vector
  val <a href="#val-geodesicwaypoints">geodesicWaypoints</a> : ellipsoid -&gt; {
    <a href="#fld-geodesicwaypoints.latdeg">latDeg</a> : real,
    <a href="#fld-geodesicwaypoints.londeg">lonDeg</a> : real,
    <a href="#fld-geodesicwaypoints.azideg">aziDeg</a> : real,
    <a href="#fld-geodesicwaypoints.smeters">sMeters</a> : real,
    <a href="#fld-geodesicwaypoints.nsegments">nSegments</a> : int
  } -&gt; GeoGeom.coord vector
  val <a href="#val-polygonarea">polygonArea</a> : ellipsoid -&gt; GeoGeom.coord vector -&gt; {
    <a href="#fld-polygonarea.areasqmeters">areaSqMeters</a> : real,
    <a href="#fld-polygonarea.perimetermeters">perimeterMeters</a> : real
  }
  val <a href="#val-geompolygonarea">geomPolygonArea</a> : ellipsoid -&gt; GeoGeom.t -&gt; {
    <a href="#fld-geompolygonarea.areasqmeters">areaSqMeters</a> : real,
    <a href="#fld-geompolygonarea.perimetermeters">perimeterMeters</a> : real
  }
  val <a href="#val-geodesiclength">geodesicLength</a> : ellipsoid -&gt; GeoGeom.t -&gt; real
  val <a href="#val-rhumbdirect">rhumbDirect</a> : ellipsoid -&gt; {
    <a href="#fld-rhumbdirect.latdeg">latDeg</a> : real,
    <a href="#fld-rhumbdirect.londeg">lonDeg</a> : real,
    <a href="#fld-rhumbdirect.azideg">aziDeg</a> : real,
    <a href="#fld-rhumbdirect.smeters">sMeters</a> : real
  } -&gt; {
    latDeg : real,
    lonDeg : real,
    S12 : real
  }
  val <a href="#val-rhumbinverse">rhumbInverse</a> : ellipsoid -&gt; {
    <a href="#fld-rhumbinverse.lat1deg">lat1Deg</a> : real,
    <a href="#fld-rhumbinverse.lon1deg">lon1Deg</a> : real,
    <a href="#fld-rhumbinverse.lat2deg">lat2Deg</a> : real,
    <a href="#fld-rhumbinverse.lon2deg">lon2Deg</a> : real
  } -&gt; {
    sMeters : real,
    aziDeg : real,
    S12 : real
  }
  val <a href="#val-haversine">haversine</a> : {
    <a href="#fld-haversine.lat1deg">lat1Deg</a> : real,
    <a href="#fld-haversine.lon1deg">lon1Deg</a> : real,
    <a href="#fld-haversine.lat2deg">lat2Deg</a> : real,
    <a href="#fld-haversine.lon2deg">lon2Deg</a> : real
  } -&gt; real
  val <a href="#val-vincentydirect">vincentyDirect</a> : ellipsoid -&gt; {
    <a href="#fld-vincentydirect.latdeg">latDeg</a> : real,
    <a href="#fld-vincentydirect.londeg">lonDeg</a> : real,
    <a href="#fld-vincentydirect.azideg">aziDeg</a> : real,
    <a href="#fld-vincentydirect.smeters">sMeters</a> : real
  } -&gt; {
    latDeg : real,
    lonDeg : real,
    azi2Deg : real
  }
  val <a href="#val-vincentyinverse">vincentyInverse</a> : ellipsoid -&gt; {
    <a href="#fld-vincentyinverse.lat1deg">lat1Deg</a> : real,
    <a href="#fld-vincentyinverse.lon1deg">lon1Deg</a> : real,
    <a href="#fld-vincentyinverse.lat2deg">lat2Deg</a> : real,
    <a href="#fld-vincentyinverse.lon2deg">lon2Deg</a> : real
  } -&gt; {
    sMeters : real,
    azi1Deg : real,
    azi2Deg : real
  } option
  type <a href="#type-ecef">ecef</a> = {
    <a href="#fld-ecef.x">x</a> : real,
    <a href="#fld-ecef.y">y</a> : real,
    <a href="#fld-ecef.z">z</a> : real
  }
  type <a href="#type-enu">enu</a> = {
    <a href="#fld-enu.east">east</a> : real,
    <a href="#fld-enu.north">north</a> : real,
    <a href="#fld-enu.up">up</a> : real
  }
  type <a href="#type-ned">ned</a> = {
    <a href="#fld-ned.north">north</a> : real,
    <a href="#fld-ned.east">east</a> : real,
    <a href="#fld-ned.down">down</a> : real
  }
  val <a href="#val-geodetictoecef">geodeticToEcef</a> : ellipsoid -&gt; {
    <a href="#fld-geodetictoecef.latdeg">latDeg</a> : real,
    <a href="#fld-geodetictoecef.londeg">lonDeg</a> : real,
    <a href="#fld-geodetictoecef.altmeters">altMeters</a> : real
  } -&gt; ecef
  val <a href="#val-eceftogeodetic">ecefToGeodetic</a> : ellipsoid -&gt; ecef -&gt; {
    <a href="#fld-eceftogeodetic.latdeg">latDeg</a> : real,
    <a href="#fld-eceftogeodetic.londeg">lonDeg</a> : real,
    <a href="#fld-eceftogeodetic.altmeters">altMeters</a> : real
  }
  val <a href="#val-eceftoenu">ecefToEnu</a> : ellipsoid -&gt; {
    <a href="#fld-eceftoenu.latdeg">latDeg</a> : real,
    <a href="#fld-eceftoenu.londeg">lonDeg</a> : real,
    <a href="#fld-eceftoenu.altmeters">altMeters</a> : real
  } -&gt; ecef -&gt; enu
  val <a href="#val-enutoecef">enuToEcef</a> : ellipsoid -&gt; {
    <a href="#fld-enutoecef.latdeg">latDeg</a> : real,
    <a href="#fld-enutoecef.londeg">lonDeg</a> : real,
    <a href="#fld-enutoecef.altmeters">altMeters</a> : real
  } -&gt; enu -&gt; ecef
  val <a href="#val-eceftoned">ecefToNed</a> : ellipsoid -&gt; {
    <a href="#fld-eceftoned.latdeg">latDeg</a> : real,
    <a href="#fld-eceftoned.londeg">lonDeg</a> : real,
    <a href="#fld-eceftoned.altmeters">altMeters</a> : real
  } -&gt; ecef -&gt; ned
  val <a href="#val-nedtoecef">nedToEcef</a> : ellipsoid -&gt; {
    <a href="#fld-nedtoecef.latdeg">latDeg</a> : real,
    <a href="#fld-nedtoecef.londeg">lonDeg</a> : real,
    <a href="#fld-nedtoecef.altmeters">altMeters</a> : real
  } -&gt; ned -&gt; ecef
end
</pre>

## Reference ellipsoids

### <a name="type-ellipsoid"></a>`ellipsoid`

```sml
type ellipsoid = {
  name : string,
  a : real,
  invF : real
}
```

Reference ellipsoid defined by semi-major axis `a` in meters and inverse flattening `invF` (`0.0` for a sphere).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipsoid.name"></a>`name` | `string` |  |
| <a name="fld-ellipsoid.a"></a>`a` | `real` |  |
| <a name="fld-ellipsoid.invf"></a>`invF` | `real` |  |

### <a name="val-wgs84"></a>`wgs84`

```sml
val wgs84 : ellipsoid
```

WGS 84 reference ellipsoid (`a = 6378137.0` m, `invF = 298.257223563`).

### <a name="val-grs80"></a>`grs80`

```sml
val grs80 : ellipsoid
```

GRS 1980 reference ellipsoid (`a = 6378137.0` m, `invF = 298.257222101`).

### <a name="val-clarke1866"></a>`clarke1866`

```sml
val clarke1866 : ellipsoid
```

Clarke 1866 reference ellipsoid (`a = 6378206.4` m, `invF = 294.9786982138982`).

### <a name="val-bessel1841"></a>`bessel1841`

```sml
val bessel1841 : ellipsoid
```

Bessel 1841 reference ellipsoid (`a = 6377397.155` m, `invF = 299.1528128`).

### <a name="val-airy1830"></a>`airy1830`

```sml
val airy1830 : ellipsoid
```

Airy 1830 reference ellipsoid (`a = 6377563.396` m, `invF = 299.3249646`).

### <a name="val-intl1924"></a>`intl1924`

```sml
val intl1924 : ellipsoid
```

International 1924 (Hayford) reference ellipsoid (`a = 6378388.0` m, `invF = 297.0`).

### <a name="val-krassowsky1940"></a>`krassowsky1940`

```sml
val krassowsky1940 : ellipsoid
```

Krassowsky 1940 reference ellipsoid (`a = 6378245.0` m, `invF = 298.3`).

### <a name="val-everest1830"></a>`everest1830`

```sml
val everest1830 : ellipsoid
```

Everest 1830 (1937 Adjustment) reference ellipsoid (`a = 6377276.345` m, `invF = 300.8017`).

### <a name="val-sphere"></a>`sphere`

```sml
val sphere : ellipsoid
```

Mean Earth sphere (`a = 6371008.7714` m, `invF = 0.0`).

### <a name="val-customellipsoid"></a>`customEllipsoid`

```sml
val customEllipsoid : {name : string, a : real, invF : real} -> ellipsoid
```

`customEllipsoid {name, a, invF}` validates and constructs a reference ellipsoid.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `a` is non-positive or non-finite, or `invF` is not `0.0` or `>= 1.0`.

**Example** `Real.== (#a (Geodesy.customEllipsoid {name = "Unit", a = 1.0, invF = 0.0}), 1.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customellipsoid.name"></a>`name` | `string` |  |
| <a name="fld-customellipsoid.a"></a>`a` | `real` |  |
| <a name="fld-customellipsoid.invf"></a>`invF` | `real` |  |

### <a name="val-flattening"></a>`flattening`

```sml
val flattening : ellipsoid -> real
```

`flattening ell` returns the flattening `f` (`0.0` when `invF = 0.0`, otherwise `1.0 / invF`).

**Example** `Real.== (Geodesy.flattening Geodesy.sphere, 0.0)`

### <a name="val-semiminor"></a>`semiMinor`

```sml
val semiMinor : ellipsoid -> real
```

`semiMinor ell` returns the semi-minor axis `b = a * (1.0 - f)` in meters.

**Example** `Real.== (Geodesy.semiMinor Geodesy.sphere, #a Geodesy.sphere)`

### <a name="val-eccentricitysq"></a>`eccentricitySq`

```sml
val eccentricitySq : ellipsoid -> real
```

`eccentricitySq ell` returns the first eccentricity squared `e^2 = f * (2.0 - f)`.

**Example** `Real.== (Geodesy.eccentricitySq Geodesy.sphere, 0.0)`

### <a name="val-secondeccentricitysq"></a>`secondEccentricitySq`

```sml
val secondEccentricitySq : ellipsoid -> real
```

`secondEccentricitySq ell` returns the second eccentricity squared `e'^2 = e^2 / (1.0 - e^2)`.

**Example** `Real.== (Geodesy.secondEccentricitySq Geodesy.sphere, 0.0)`

### <a name="val-authalicradius"></a>`authalicRadius`

```sml
val authalicRadius : ellipsoid -> real
```

`authalicRadius ell` returns the radius in meters of a sphere with the same surface area as `ell`.

**Example** `Real.abs (Geodesy.authalicRadius Geodesy.sphere - #a Geodesy.sphere) < 1.0e~9`

## Karney (2013) ellipsoidal geodesics

### <a name="val-direct"></a>`direct`

```sml
val direct : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  aziDeg : real,
  sMeters : real
} -> {
  latDeg : real,
  lonDeg : real,
  azi2Deg : real,
  arcDeg : real,
  m12 : real,
  M12 : real,
  M21 : real,
  S12 : real
}
```

`direct ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct geodesic problem via Karney (2013).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#latDeg (Geodesy.direct Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = 0.0})) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-direct.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-direct.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-direct.azideg"></a>`aziDeg` | `real` |  |
| <a name="fld-direct.smeters"></a>`sMeters` | `real` |  |

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : ellipsoid -> {
  lat1Deg : real,
  lon1Deg : real,
  lat2Deg : real,
  lon2Deg : real
} -> {
  sMeters : real,
  azi1Deg : real,
  azi2Deg : real,
  arcDeg : real,
  m12 : real,
  M12 : real,
  M21 : real,
  S12 : real
}
```

`inverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` solves the inverse geodesic problem via Karney (2013).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.abs (#sMeters (Geodesy.inverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 0.0})) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverse.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-inverse.lon1deg"></a>`lon1Deg` | `real` |  |
| <a name="fld-inverse.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-inverse.lon2deg"></a>`lon2Deg` | `real` |  |

### <a name="val-geodesicline"></a>`geodesicLine`

```sml
val geodesicLine : ellipsoid -> {
  lat1Deg : real,
  lon1Deg : real,
  lat2Deg : real,
  lon2Deg : real,
  nSegments : int
} -> GeoGeom.coord vector
```

`geodesicLine ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg, nSegments}` samples `nSegments + 1` geodesic waypoints as `(x = lonDeg, y = latDeg)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) if `nSegments < 1`, coordinate limits are exceeded, or latitudes are out of range.

**Example** `Vector.length (Geodesy.geodesicLine Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 10.0, lon2Deg = 10.0, nSegments = 4}) = 5`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geodesicline.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-geodesicline.lon1deg"></a>`lon1Deg` | `real` |  |
| <a name="fld-geodesicline.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-geodesicline.lon2deg"></a>`lon2Deg` | `real` |  |
| <a name="fld-geodesicline.nsegments"></a>`nSegments` | `int` |  |

### <a name="val-geodesicwaypoints"></a>`geodesicWaypoints`

```sml
val geodesicWaypoints : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  aziDeg : real,
  sMeters : real,
  nSegments : int
} -> GeoGeom.coord vector
```

`geodesicWaypoints ell {latDeg, lonDeg, aziDeg, sMeters, nSegments}` samples `nSegments + 1` waypoints along a forward geodesic.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) if `nSegments < 1`, coordinate limits are exceeded, or inputs are outside the valid domain.

**Example** `Vector.length (Geodesy.geodesicWaypoints Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 45.0, sMeters = 1000.0, nSegments = 5}) = 6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geodesicwaypoints.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-geodesicwaypoints.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-geodesicwaypoints.azideg"></a>`aziDeg` | `real` |  |
| <a name="fld-geodesicwaypoints.smeters"></a>`sMeters` | `real` |  |
| <a name="fld-geodesicwaypoints.nsegments"></a>`nSegments` | `int` |  |

### <a name="val-polygonarea"></a>`polygonArea`

```sml
val polygonArea : ellipsoid -> GeoGeom.coord vector -> {
  areaSqMeters : real,
  perimeterMeters : real
}
```

`polygonArea ell ring` computes signed geodesic area in `m^2` (positive CCW) and perimeter in `m` for `ring` (`x = lonDeg`, `y = latDeg`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.abs (#perimeterMeters (Geodesy.polygonArea Geodesy.wgs84 (Vector.fromList []))) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polygonarea.areasqmeters"></a>`areaSqMeters` | `real` |  |
| <a name="fld-polygonarea.perimetermeters"></a>`perimeterMeters` | `real` |  |

### <a name="val-geompolygonarea"></a>`geomPolygonArea`

```sml
val geomPolygonArea : ellipsoid -> GeoGeom.t -> {
  areaSqMeters : real,
  perimeterMeters : real
}
```

`geomPolygonArea ell g` computes non-negative geodesic area in `m^2` and perimeter in `m` across polygons with holes, multipolygons, and collections.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.== (#areaSqMeters (Geodesy.geomPolygonArea Geodesy.wgs84 (GeoGeom.empty GeoGeom.XY (GeoGeom.Polygon NONE))), 0.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geompolygonarea.areasqmeters"></a>`areaSqMeters` | `real` |  |
| <a name="fld-geompolygonarea.perimetermeters"></a>`perimeterMeters` | `real` |  |

### <a name="val-geodesiclength"></a>`geodesicLength`

```sml
val geodesicLength : ellipsoid -> GeoGeom.t -> real
```

`geodesicLength ell g` computes total ellipsoidal geodesic length in meters across linear geometries or polygon boundaries in `g`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) on non-finite coordinates or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.== (Geodesy.geodesicLength Geodesy.wgs84 (GeoGeom.empty GeoGeom.XY (GeoGeom.LineString (Vector.fromList []))), 0.0)`

## Rhumb lines and fast approximations

### <a name="val-rhumbdirect"></a>`rhumbDirect`

```sml
val rhumbDirect : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  aziDeg : real,
  sMeters : real
} -> {
  latDeg : real,
  lonDeg : real,
  S12 : real
}
```

`rhumbDirect ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct ellipsoidal rhumb-line (loxodrome) problem.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on invalid latitudes or paths extending past a pole.

**Example** `Real.abs (#latDeg (Geodesy.rhumbDirect Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = 0.0})) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rhumbdirect.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-rhumbdirect.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-rhumbdirect.azideg"></a>`aziDeg` | `real` |  |
| <a name="fld-rhumbdirect.smeters"></a>`sMeters` | `real` |  |

### <a name="val-rhumbinverse"></a>`rhumbInverse`

```sml
val rhumbInverse : ellipsoid -> {
  lat1Deg : real,
  lon1Deg : real,
  lat2Deg : real,
  lon2Deg : real
} -> {
  sMeters : real,
  aziDeg : real,
  S12 : real
}
```

`rhumbInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` solves the inverse ellipsoidal rhumb-line (loxodrome) problem.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.abs (#sMeters (Geodesy.rhumbInverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 0.0})) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rhumbinverse.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-rhumbinverse.lon1deg"></a>`lon1Deg` | `real` |  |
| <a name="fld-rhumbinverse.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-rhumbinverse.lon2deg"></a>`lon2Deg` | `real` |  |

### <a name="val-haversine"></a>`haversine`

```sml
val haversine : {
  lat1Deg : real,
  lon1Deg : real,
  lat2Deg : real,
  lon2Deg : real
} -> real
```

`haversine {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` returns great-circle distance in meters on the mean Earth sphere (`6371008.7714` m).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

**Example** `Real.== (Geodesy.haversine {lat1Deg = 10.0, lon1Deg = 20.0, lat2Deg = 10.0, lon2Deg = 20.0}, 0.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-haversine.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-haversine.lon1deg"></a>`lon1Deg` | `real` |  |
| <a name="fld-haversine.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-haversine.lon2deg"></a>`lon2Deg` | `real` |  |

### <a name="val-vincentydirect"></a>`vincentyDirect`

```sml
val vincentyDirect : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  aziDeg : real,
  sMeters : real
} -> {
  latDeg : real,
  lonDeg : real,
  azi2Deg : real
}
```

`vincentyDirect ell {latDeg, lonDeg, aziDeg, sMeters}` solves the direct ellipsoidal geodesic using Vincenty's iterative formula.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#latDeg (Geodesy.vincentyDirect Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 0.0, sMeters = 0.0})) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vincentydirect.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-vincentydirect.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-vincentydirect.azideg"></a>`aziDeg` | `real` |  |
| <a name="fld-vincentydirect.smeters"></a>`sMeters` | `real` |  |

### <a name="val-vincentyinverse"></a>`vincentyInverse`

```sml
val vincentyInverse : ellipsoid -> {
  lat1Deg : real,
  lon1Deg : real,
  lat2Deg : real,
  lon2Deg : real
} -> {
  sMeters : real,
  azi1Deg : real,
  azi2Deg : real
} option
```

`vincentyInverse ell {lat1Deg, lon1Deg, lat2Deg, lon2Deg}` returns `SOME {sMeters, azi1Deg, azi2Deg}` or `NONE` if antipodal iteration fails to converge.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or latitudes outside `[-90.0, 90.0]`.

**Example** `isSome (Geodesy.vincentyInverse Geodesy.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 1.0})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vincentyinverse.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-vincentyinverse.lon1deg"></a>`lon1Deg` | `real` |  |
| <a name="fld-vincentyinverse.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-vincentyinverse.lon2deg"></a>`lon2Deg` | `real` |  |

## 3D reference frames

### <a name="type-ecef"></a>`ecef`

```sml
type ecef = {
  x : real,
  y : real,
  z : real
}
```

Earth-Centered, Earth-Fixed (ECEF) Cartesian coordinates in meters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecef.x"></a>`x` | `real` |  |
| <a name="fld-ecef.y"></a>`y` | `real` |  |
| <a name="fld-ecef.z"></a>`z` | `real` |  |

### <a name="type-enu"></a>`enu`

```sml
type enu = {
  east : real,
  north : real,
  up : real
}
```

Local tangent-plane East-North-Up (ENU) coordinates in meters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enu.east"></a>`east` | `real` |  |
| <a name="fld-enu.north"></a>`north` | `real` |  |
| <a name="fld-enu.up"></a>`up` | `real` |  |

### <a name="type-ned"></a>`ned`

```sml
type ned = {
  north : real,
  east : real,
  down : real
}
```

Local tangent-plane North-East-Down (NED) coordinates in meters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ned.north"></a>`north` | `real` |  |
| <a name="fld-ned.east"></a>`east` | `real` |  |
| <a name="fld-ned.down"></a>`down` | `real` |  |

### <a name="val-geodetictoecef"></a>`geodeticToEcef`

```sml
val geodeticToEcef : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
} -> ecef
```

`geodeticToEcef ell {latDeg, lonDeg, altMeters}` converts geodetic coordinates on `ell` to ECEF `(x, y, z)` meters.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#x (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0}) - #a Geodesy.wgs84) < 1.0e~6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geodetictoecef.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-geodetictoecef.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-geodetictoecef.altmeters"></a>`altMeters` | `real` |  |

### <a name="val-eceftogeodetic"></a>`ecefToGeodetic`

```sml
val ecefToGeodetic : ellipsoid -> ecef -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
}
```

`ecefToGeodetic ell pt` converts ECEF `(x, y, z)` meters to geodetic `{latDeg, lonDeg, altMeters}` on `ell`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite coordinates.

**Example** `Real.abs (#altMeters (Geodesy.ecefToGeodetic Geodesy.wgs84 {x = #a Geodesy.wgs84, y = 0.0, z = 0.0})) < 1.0e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eceftogeodetic.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-eceftogeodetic.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-eceftogeodetic.altmeters"></a>`altMeters` | `real` |  |

### <a name="val-eceftoenu"></a>`ecefToEnu`

```sml
val ecefToEnu : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
} -> ecef -> enu
```

`ecefToEnu ell origin pt` transforms ECEF `pt` into local ENU coordinates relative to geodetic `origin`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#up (Geodesy.ecefToEnu Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 10.0})) - 10.0) < 1.0e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eceftoenu.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-eceftoenu.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-eceftoenu.altmeters"></a>`altMeters` | `real` |  |

### <a name="val-enutoecef"></a>`enuToEcef`

```sml
val enuToEcef : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
} -> enu -> ecef
```

`enuToEcef ell origin pt` transforms local ENU `pt` relative to geodetic `origin` into ECEF coordinates.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#x (Geodesy.enuToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} {east = 0.0, north = 0.0, up = 0.0}) - #a Geodesy.wgs84) < 1.0e~6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enutoecef.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-enutoecef.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-enutoecef.altmeters"></a>`altMeters` | `real` |  |

### <a name="val-eceftoned"></a>`ecefToNed`

```sml
val ecefToNed : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
} -> ecef -> ned
```

`ecefToNed ell origin pt` transforms ECEF `pt` into local NED coordinates relative to geodetic `origin`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#down (Geodesy.ecefToNed Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} (Geodesy.geodeticToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 10.0})) + 10.0) < 1.0e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eceftoned.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-eceftoned.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-eceftoned.altmeters"></a>`altMeters` | `real` |  |

### <a name="val-nedtoecef"></a>`nedToEcef`

```sml
val nedToEcef : ellipsoid -> {
  latDeg : real,
  lonDeg : real,
  altMeters : real
} -> ned -> ecef
```

`nedToEcef ell origin pt` transforms local NED `pt` relative to geodetic `origin` into ECEF coordinates.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` on non-finite inputs or `|latDeg| > 90.0`.

**Example** `Real.abs (#x (Geodesy.nedToEcef Geodesy.wgs84 {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0} {north = 0.0, east = 0.0, down = 0.0}) - #a Geodesy.wgs84) < 1.0e~6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nedtoecef.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-nedtoecef.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-nedtoecef.altmeters"></a>`altMeters` | `real` |  |

## See also

[`GIS_ERROR`](../sig/GIS_ERROR.md), [`GEO_GEOM`](../sig/GEO_GEOM.md)

---

<sub>Generated by runedoc from lib/gis/geodesy\_sig.sml; do not edit.</sub>
