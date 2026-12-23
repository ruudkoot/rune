# signature CRS

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **CRS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 94 of 94 entries documented |
| Tests | not listed |
| Source | [lib/gis/crs\_sig.sml](../../../../lib/gis/crs_sig.sml) |

## Synopsis

```sml
signature CRS
structure Crs :> CRS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Crs`](../str/Crs.md) | Coordinate Reference Systems, WKT2/WKT1/+proj= parsers and emitters, and built-in EPSG registry for `lib/gis` (docs/plans/lib/gis.md, M7). | [lib/gis/crs.sml](../../../../lib/gis/crs.sml) |

Coordinate Reference Systems (CRS), datums, ellipsoids, units, WKT1/WKT2,
PROJ strings, and offline EPSG registry for `lib/gis`.

## Contents

[Units and prime meridians](#units-and-prime-meridians) &middot;
[Datums and Helmert / grid transformation parameters](#datums-and-helmert--grid-transformation-parameters) &middot;
[Coordinate axes](#coordinate-axes) &middot;
[Map projection methods and parameters](#map-projection-methods-and-parameters) &middot;
[Authority, area of use, and CRS data model](#authority-area-of-use-and-crs-data-model) &middot;
[Built-in canonical CRSs](#built-in-canonical-crss) &middot;
[WKT2, WKT1, and PROJ string codecs](#wkt2-wkt1-and-proj-string-codecs) &middot;
[Extensible registry and built-in EPSG catalog](#extensible-registry-and-built-in-epsg-catalog)

## Interface

<pre>
signature CRS =
sig
  datatype <a href="#type-unit_kind">unit_kind</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-angular">Angular</a>
    | <a href="#con-scale">Scale</a>
  type <a href="#type-crs_unit">crs_unit</a> = {
    <a href="#fld-crs_unit.name">name</a> : string,
    <a href="#fld-crs_unit.kind">kind</a> : unit_kind,
    <a href="#fld-crs_unit.tobasefactor">toBaseFactor</a> : real,
    <a href="#fld-crs_unit.epsg">epsg</a> : int option
  }
  val <a href="#val-metre">metre</a> : crs_unit
  val <a href="#val-kilometre">kilometre</a> : crs_unit
  val <a href="#val-degree">degree</a> : crs_unit
  val <a href="#val-radian">radian</a> : crs_unit
  val <a href="#val-grad">grad</a> : crs_unit
  val <a href="#val-foot">foot</a> : crs_unit
  val <a href="#val-ussurveyfoot">usSurveyFoot</a> : crs_unit
  val <a href="#val-unity">unity</a> : crs_unit
  val <a href="#val-customunit">customUnit</a> : {
    <a href="#fld-customunit.name">name</a> : string,
    <a href="#fld-customunit.kind">kind</a> : unit_kind,
    <a href="#fld-customunit.tobasefactor">toBaseFactor</a> : real,
    <a href="#fld-customunit.epsg">epsg</a> : int option
  } -&gt; crs_unit
  type <a href="#type-prime_meridian">prime_meridian</a> = {
    <a href="#fld-prime_meridian.name">name</a> : string,
    <a href="#fld-prime_meridian.londeg">lonDeg</a> : real,
    <a href="#fld-prime_meridian.epsg">epsg</a> : int option
  }
  val <a href="#val-greenwich">greenwich</a> : prime_meridian
  val <a href="#val-paris">paris</a> : prime_meridian
  val <a href="#val-ferro">ferro</a> : prime_meridian
  val <a href="#val-rome">rome</a> : prime_meridian
  val <a href="#val-madrid">madrid</a> : prime_meridian
  val <a href="#val-lisbon">lisbon</a> : prime_meridian
  val <a href="#val-stockholm">stockholm</a> : prime_meridian
  datatype <a href="#type-datum_shift">datum_shift</a> =
      <a href="#con-noshift">NoShift</a>
    | <a href="#con-helmert3">Helmert3</a> of {<a href="#fld-helmert3.dx">dx</a> : real, <a href="#fld-helmert3.dy">dy</a> : real, <a href="#fld-helmert3.dz">dz</a> : real}
    | <a href="#con-helmert7">Helmert7</a> of {
        <a href="#fld-helmert7.dx">dx</a> : real,
        <a href="#fld-helmert7.dy">dy</a> : real,
        <a href="#fld-helmert7.dz">dz</a> : real,
        <a href="#fld-helmert7.rx">rx</a> : real,
        <a href="#fld-helmert7.ry">ry</a> : real,
        <a href="#fld-helmert7.rz">rz</a> : real,
        <a href="#fld-helmert7.ds">ds</a> : real
      }
    | <a href="#con-helmert14">Helmert14</a> of {
        <a href="#fld-helmert14.dx">dx</a> : real,
        <a href="#fld-helmert14.dy">dy</a> : real,
        <a href="#fld-helmert14.dz">dz</a> : real,
        <a href="#fld-helmert14.rx">rx</a> : real,
        <a href="#fld-helmert14.ry">ry</a> : real,
        <a href="#fld-helmert14.rz">rz</a> : real,
        <a href="#fld-helmert14.ds">ds</a> : real,
        <a href="#fld-helmert14.ddx">ddx</a> : real,
        <a href="#fld-helmert14.ddy">ddy</a> : real,
        <a href="#fld-helmert14.ddz">ddz</a> : real,
        <a href="#fld-helmert14.drx">drx</a> : real,
        <a href="#fld-helmert14.dry">dry</a> : real,
        <a href="#fld-helmert14.drz">drz</a> : real,
        <a href="#fld-helmert14.dds">dds</a> : real,
        <a href="#fld-helmert14.epochyear">epochYear</a> : real
      }
    | <a href="#con-gridshift">GridShift</a> of string
  type <a href="#type-datum">datum</a> = {
    <a href="#fld-datum.name">name</a> : string,
    <a href="#fld-datum.ellipsoid">ellipsoid</a> : Geodesy.ellipsoid,
    <a href="#fld-datum.primemeridian">primeMeridian</a> : prime_meridian,
    <a href="#fld-datum.shift">shift</a> : datum_shift,
    <a href="#fld-datum.gridhint">gridHint</a> : string option,
    <a href="#fld-datum.epsg">epsg</a> : int option
  }
  val <a href="#val-wgs84datum">wgs84Datum</a> : datum
  val <a href="#val-etrs89datum">etrs89Datum</a> : datum
  val <a href="#val-nad83datum">nad83Datum</a> : datum
  val <a href="#val-nad27datum">nad27Datum</a> : datum
  val <a href="#val-osgb36datum">osgb36Datum</a> : datum
  val <a href="#val-amersfoortdatum">amersfoortDatum</a> : datum
  val <a href="#val-dhdndatum">dhdnDatum</a> : datum
  val <a href="#val-ed50datum">ed50Datum</a> : datum
  val <a href="#val-ntfdatum">ntfDatum</a> : datum
  datatype <a href="#type-axis_direction">axis_direction</a> =
      <a href="#con-east">East</a>
    | <a href="#con-west">West</a>
    | <a href="#con-north">North</a>
    | <a href="#con-south">South</a>
    | <a href="#con-up">Up</a>
    | <a href="#con-down">Down</a>
    | <a href="#con-geocentricx">GeocentricX</a>
    | <a href="#con-geocentricy">GeocentricY</a>
    | <a href="#con-geocentricz">GeocentricZ</a>
    | <a href="#con-otheraxis">OtherAxis</a> of string
  type <a href="#type-axis">axis</a> = {
    <a href="#fld-axis.name">name</a> : string,
    <a href="#fld-axis.abbreviation">abbreviation</a> : string,
    <a href="#fld-axis.direction">direction</a> : axis_direction,
    <a href="#fld-axis.unit">unit</a> : crs_unit
  }
  datatype <a href="#type-axis_order">axis_order</a> =
      <a href="#con-eastnorth">EastNorth</a>
    | <a href="#con-northeast">NorthEast</a>
    | <a href="#con-lonlat">LonLat</a>
    | <a href="#con-latlon">LatLon</a>
    | <a href="#con-lonlath">LonLatH</a>
    | <a href="#con-latlonh">LatLonH</a>
    | <a href="#con-eastnorthup">EastNorthUp</a>
    | <a href="#con-northeastup">NorthEastUp</a>
    | <a href="#con-geocentricxyz">GeocentricXYZ</a>
    | <a href="#con-customaxes">CustomAxes</a> of axis list
  val <a href="#val-axisorderaxes">axisOrderAxes</a> : axis_order * crs_unit -&gt; axis list
  val <a href="#val-islatlonorder">isLatLonOrder</a> : axis_order -&gt; bool
  datatype <a href="#type-proj_method">proj_method</a> =
      <a href="#con-transversemercator">TransverseMercator</a>
    | <a href="#con-mercator">Mercator</a>
    | <a href="#con-webmercator">WebMercator</a>
    | <a href="#con-lambertconformalconic">LambertConformalConic</a>
    | <a href="#con-albersequalarea">AlbersEqualArea</a>
    | <a href="#con-stereographic">Stereographic</a>
    | <a href="#con-obliquestereographic">ObliqueStereographic</a>
    | <a href="#con-polarstereographic">PolarStereographic</a>
    | <a href="#con-lambertazimuthalequalarea">LambertAzimuthalEqualArea</a>
    | <a href="#con-cylindricalequalarea">CylindricalEqualArea</a>
    | <a href="#con-obliquemercator">ObliqueMercator</a>
    | <a href="#con-swissobliquemercator">SwissObliqueMercator</a>
    | <a href="#con-cassinisoldner">CassiniSoldner</a>
    | <a href="#con-polyconic">Polyconic</a>
    | <a href="#con-equidistantconic">EquidistantConic</a>
    | <a href="#con-krovak">Krovak</a>
    | <a href="#con-sinusoidal">Sinusoidal</a>
    | <a href="#con-equirectangular">Equirectangular</a>
    | <a href="#con-equalearth">EqualEarth</a>
    | <a href="#con-naturalearth">NaturalEarth</a>
    | <a href="#con-robinson">Robinson</a>
    | <a href="#con-winkeltripel">WinkelTripel</a>
    | <a href="#con-mollweide">Mollweide</a>
    | <a href="#con-eckertiv">EckertIV</a>
    | <a href="#con-eckertvi">EckertVI</a>
    | <a href="#con-wagneriv">WagnerIV</a>
    | <a href="#con-wagnervii">WagnerVII</a>
    | <a href="#con-hammer">Hammer</a>
    | <a href="#con-aitoff">Aitoff</a>
    | <a href="#con-kavrayskiyvii">KavrayskiyVII</a>
    | <a href="#con-bonne">Bonne</a>
    | <a href="#con-vandergrinten">VanDerGrinten</a>
    | <a href="#con-orthographic">Orthographic</a>
    | <a href="#con-gnomonic">Gnomonic</a>
    | <a href="#con-azimuthalequidistant">AzimuthalEquidistant</a>
    | <a href="#con-verticalperspective">VerticalPerspective</a>
    | <a href="#con-geostationary">Geostationary</a>
    | <a href="#con-gallpeters">GallPeters</a>
    | <a href="#con-behrmann">Behrmann</a>
    | <a href="#con-goodehomolosine">GoodeHomolosine</a>
  type <a href="#type-proj_params">proj_params</a> = {
    <a href="#fld-proj_params.lat0deg">lat0Deg</a> : real,
    <a href="#fld-proj_params.lon0deg">lon0Deg</a> : real,
    <a href="#fld-proj_params.lat1deg">lat1Deg</a> : real,
    <a href="#fld-proj_params.lat2deg">lat2Deg</a> : real,
    <a href="#fld-proj_params.k0">k0</a> : real,
    <a href="#fld-proj_params.x0">x0</a> : real,
    <a href="#fld-proj_params.y0">y0</a> : real,
    <a href="#fld-proj_params.azideg">aziDeg</a> : real,
    <a href="#fld-proj_params.rectifiedgridangledeg">rectifiedGridAngleDeg</a> : real,
    <a href="#fld-proj_params.heightmeters">heightMeters</a> : real,
    <a href="#fld-proj_params.south">south</a> : bool,
    <a href="#fld-proj_params.zone">zone</a> : int option,
    <a href="#fld-proj_params.nouoff">noUoff</a> : bool,
    <a href="#fld-proj_params.sweep">sweep</a> : string option
  }
  val <a href="#val-defaultprojparams">defaultProjParams</a> : proj_params
  val <a href="#val-projmethodname">projMethodName</a> : proj_method -&gt; string
  val <a href="#val-projmethodfromname">projMethodFromName</a> : string -&gt; proj_method option
  val <a href="#val-listprojmethods">listProjMethods</a> : unit -&gt; proj_method list
  type <a href="#type-authority">authority</a> = {
    <a href="#fld-authority.authority">authority</a> : string,
    <a href="#fld-authority.code">code</a> : int
  }
  type <a href="#type-area_of_use">area_of_use</a> = {
    <a href="#fld-area_of_use.name">name</a> : string,
    <a href="#fld-area_of_use.westlondeg">westLonDeg</a> : real,
    <a href="#fld-area_of_use.southlatdeg">southLatDeg</a> : real,
    <a href="#fld-area_of_use.eastlondeg">eastLonDeg</a> : real,
    <a href="#fld-area_of_use.northlatdeg">northLatDeg</a> : real
  }
  type <a href="#type-t">t</a>
  datatype <a href="#type-crs_kind">crs_kind</a> =
      <a href="#con-geographic2d">Geographic2D</a> of {
        <a href="#fld-geographic2d.datum">datum</a> : datum,
        <a href="#fld-geographic2d.unit">unit</a> : crs_unit,
        <a href="#fld-geographic2d.axisorder">axisOrder</a> : axis_order
      }
    | <a href="#con-geographic3d">Geographic3D</a> of {
        <a href="#fld-geographic3d.datum">datum</a> : datum,
        <a href="#fld-geographic3d.unit">unit</a> : crs_unit,
        <a href="#fld-geographic3d.zunit">zUnit</a> : crs_unit,
        <a href="#fld-geographic3d.axisorder">axisOrder</a> : axis_order
      }
    | <a href="#con-geocentric">Geocentric</a> of {
        <a href="#fld-geocentric.datum">datum</a> : datum,
        <a href="#fld-geocentric.unit">unit</a> : crs_unit,
        <a href="#fld-geocentric.axisorder">axisOrder</a> : axis_order
      }
    | <a href="#con-projected">Projected</a> of {
        <a href="#fld-projected.basecrs">baseCrs</a> : datum,
        <a href="#fld-projected.method">method</a> : proj_method,
        <a href="#fld-projected.params">params</a> : proj_params,
        <a href="#fld-projected.unit">unit</a> : crs_unit,
        <a href="#fld-projected.axisorder">axisOrder</a> : axis_order
      }
    | <a href="#con-vertical">Vertical</a> of {
        <a href="#fld-vertical.datumname">datumName</a> : string,
        <a href="#fld-vertical.unit">unit</a> : crs_unit,
        <a href="#fld-vertical.axisorder">axisOrder</a> : axis_order,
        <a href="#fld-vertical.geoidmodel">geoidModel</a> : string option
      }
    | <a href="#con-engineering">Engineering</a> of {
        <a href="#fld-engineering.datumname">datumName</a> : string,
        <a href="#fld-engineering.unit">unit</a> : crs_unit,
        <a href="#fld-engineering.axisorder">axisOrder</a> : axis_order
      }
    | <a href="#con-compound">Compound</a> of {
        <a href="#fld-compound.horizontal">horizontal</a> : t,
        <a href="#fld-compound.vertical">vertical</a> : t
      }
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.name">name</a> : string,
    <a href="#fld-make.kind">kind</a> : crs_kind,
    <a href="#fld-make.authority">authority</a> : authority option,
    <a href="#fld-make.scope">scope</a> : string option,
    <a href="#fld-make.area">area</a> : area_of_use option
  } -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-kind">kind</a> : t -&gt; crs_kind
  val <a href="#val-authority">authority</a> : t -&gt; authority option
  val <a href="#val-scope">scope</a> : t -&gt; string option
  val <a href="#val-area">area</a> : t -&gt; area_of_use option
  val <a href="#val-epsgcode">epsgCode</a> : t -&gt; int option
  val <a href="#val-datum">datum</a> : t -&gt; datum option
  val <a href="#val-ellipsoid">ellipsoid</a> : t -&gt; Geodesy.ellipsoid option
  val <a href="#val-unit">unit</a> : t -&gt; crs_unit
  val <a href="#val-axisorder">axisOrder</a> : t -&gt; axis_order
  val <a href="#val-isgeographic">isGeographic</a> : t -&gt; bool
  val <a href="#val-isprojected">isProjected</a> : t -&gt; bool
  val <a href="#val-isgeocentric">isGeocentric</a> : t -&gt; bool
  val <a href="#val-iscompound">isCompound</a> : t -&gt; bool
  val <a href="#val-isvertical">isVertical</a> : t -&gt; bool
  val <a href="#val-isengineering">isEngineering</a> : t -&gt; bool
  val <a href="#val-issame">isSame</a> : t * t -&gt; bool
  val <a href="#val-withauthority">withAuthority</a> : authority option -&gt; t -&gt; t
  val <a href="#val-withaxisorder">withAxisOrder</a> : axis_order -&gt; t -&gt; t
  val <a href="#val-withshift">withShift</a> : datum_shift -&gt; t -&gt; t
  val <a href="#val-wgs84">wgs84</a> : t
  val <a href="#val-wgs84_3d">wgs84_3d</a> : t
  val <a href="#val-wgs84geocentric">wgs84Geocentric</a> : t
  val <a href="#val-crs84">crs84</a> : t
  val <a href="#val-webmercator">webMercator</a> : t
  val <a href="#val-etrs89">etrs89</a> : t
  val <a href="#val-nad83">nad83</a> : t
  val <a href="#val-nad27">nad27</a> : t
  val <a href="#val-utmwgs84">utmWgs84</a> : int * bool -&gt; t
  val <a href="#val-upswgs84">upsWgs84</a> : bool -&gt; t
  val <a href="#val-fromwkt2">fromWkt2</a> : string -&gt; t
  val <a href="#val-towkt2">toWkt2</a> : t -&gt; string
  val <a href="#val-fromwkt1">fromWkt1</a> : string -&gt; t
  val <a href="#val-towkt1">toWkt1</a> : t -&gt; string
  val <a href="#val-fromprojstring">fromProjString</a> : string -&gt; t
  val <a href="#val-toprojstring">toProjString</a> : t -&gt; string
  val <a href="#val-parse">parse</a> : string -&gt; t
  type <a href="#type-registry">registry</a>
  val <a href="#val-emptyregistry">emptyRegistry</a> : registry
  val <a href="#val-builtinregistry">builtinRegistry</a> : registry
  val <a href="#val-register">register</a> : t * registry -&gt; registry
  val <a href="#val-registermany">registerMany</a> : t list * registry -&gt; registry
  val <a href="#val-lookupepsg">lookupEpsg</a> : registry -&gt; int -&gt; t option
  val <a href="#val-lookupcode">lookupCode</a> : registry -&gt; string * int -&gt; t option
  val <a href="#val-listepsg">listEpsg</a> : registry -&gt; int list
  val <a href="#val-registrysize">registrySize</a> : registry -&gt; int
  val <a href="#val-fromepsg">fromEpsg</a> : int -&gt; t
  val <a href="#val-fromauthority">fromAuthority</a> : string * int -&gt; t
end
</pre>

## Units and prime meridians

### <a name="type-unit_kind"></a>`unit_kind`

```sml
datatype unit_kind =
    Linear
  | Angular
  | Scale
```

Measurement domain of a coordinate reference system unit.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  | Distance unit convertible to metres. |
| <a name="con-angular"></a>`Angular` |  | Angle unit convertible to radians. |
| <a name="con-scale"></a>`Scale` |  | Dimensionless ratio convertible to unity. |

### <a name="type-crs_unit"></a>`crs_unit`

```sml
type crs_unit = {
  name : string,
  kind : unit_kind,
  toBaseFactor : real,
  epsg : int option
}
```

A linear, angular, or scale unit with conversion factor to SI base units.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crs_unit.name"></a>`name` | `string` |  |
| <a name="fld-crs_unit.kind"></a>`kind` | `unit_kind` |  |
| <a name="fld-crs_unit.tobasefactor"></a>`toBaseFactor` | `real` |  |
| <a name="fld-crs_unit.epsg"></a>`epsg` | `int option` |  |

### <a name="val-metre"></a>`metre`

```sml
val metre : crs_unit
```

Standard SI metre (`EPSG:9001`).

**Example** `Real.== (#toBaseFactor Crs.metre, 1.0)`

### <a name="val-kilometre"></a>`kilometre`

```sml
val kilometre : crs_unit
```

Standard kilometre (`1000.0` m, `EPSG:9036`).

### <a name="val-degree"></a>`degree`

```sml
val degree : crs_unit
```

Arc degree (`pi / 180` rad, `EPSG:9122`).

### <a name="val-radian"></a>`radian`

```sml
val radian : crs_unit
```

SI radian (`1.0` rad, `EPSG:9101`).

### <a name="val-grad"></a>`grad`

```sml
val grad : crs_unit
```

Gon / grad (`pi / 200` rad, `EPSG:9105`).

### <a name="val-foot"></a>`foot`

```sml
val foot : crs_unit
```

International foot (`0.3048` m, `EPSG:9002`).

### <a name="val-ussurveyfoot"></a>`usSurveyFoot`

```sml
val usSurveyFoot : crs_unit
```

US survey foot (`1200.0 / 3937.0` m, `EPSG:9003`).

### <a name="val-unity"></a>`unity`

```sml
val unity : crs_unit
```

Dimensionless unity scale factor (`1.0`, `EPSG:9201`).

### <a name="val-customunit"></a>`customUnit`

```sml
val customUnit : {
  name : string,
  kind : unit_kind,
  toBaseFactor : real,
  epsg : int option
} -> crs_unit
```

`customUnit spec` validates and constructs a CRS unit.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `toBaseFactor` is non-positive or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customunit.name"></a>`name` | `string` |  |
| <a name="fld-customunit.kind"></a>`kind` | `unit_kind` |  |
| <a name="fld-customunit.tobasefactor"></a>`toBaseFactor` | `real` |  |
| <a name="fld-customunit.epsg"></a>`epsg` | `int option` |  |

### <a name="type-prime_meridian"></a>`prime_meridian`

```sml
type prime_meridian = {
  name : string,
  lonDeg : real,
  epsg : int option
}
```

Reference prime meridian with east-positive Greenwich offset in degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prime_meridian.name"></a>`name` | `string` |  |
| <a name="fld-prime_meridian.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-prime_meridian.epsg"></a>`epsg` | `int option` |  |

### <a name="val-greenwich"></a>`greenwich`

```sml
val greenwich : prime_meridian
```

Greenwich prime meridian (`0.0` deg, `EPSG:8901`).

**Example** `Real.== (#lonDeg Crs.greenwich, 0.0)`

### <a name="val-paris"></a>`paris`

```sml
val paris : prime_meridian
```

Paris prime meridian (`2.33722917` deg E, `EPSG:8903`).

### <a name="val-ferro"></a>`ferro`

```sml
val ferro : prime_meridian
```

Ferro prime meridian (`~17.666666666666668` deg E, `EPSG:8909`).

### <a name="val-rome"></a>`rome`

```sml
val rome : prime_meridian
```

Rome (Monte Mario) prime meridian (`12.452333333333334` deg E, `EPSG:8906`).

### <a name="val-madrid"></a>`madrid`

```sml
val madrid : prime_meridian
```

Madrid prime meridian (`~3.687938888888889` deg E, `EPSG:8905`).

### <a name="val-lisbon"></a>`lisbon`

```sml
val lisbon : prime_meridian
```

Lisbon prime meridian (`~9.131906111111112` deg E, `EPSG:8902`).

### <a name="val-stockholm"></a>`stockholm`

```sml
val stockholm : prime_meridian
```

Stockholm prime meridian (`18.05827777777778` deg E, `EPSG:8911`).

## Datums and Helmert / grid transformation parameters

### <a name="type-datum_shift"></a>`datum_shift`

```sml
datatype datum_shift =
    NoShift
  | Helmert3 of {dx : real, dy : real, dz : real}
  | Helmert7 of {
      dx : real,
      dy : real,
      dz : real,
      rx : real,
      ry : real,
      rz : real,
      ds : real
    }
  | Helmert14 of {
      dx : real,
      dy : real,
      dz : real,
      rx : real,
      ry : real,
      rz : real,
      ds : real,
      ddx : real,
      ddy : real,
      ddz : real,
      drx : real,
      dry : real,
      drz : real,
      dds : real,
      epochYear : real
    }
  | GridShift of string
```

Geodetic datum transformation parameters relative to WGS 84 (Position Vector convention).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noshift"></a>`NoShift` |  |  |
| <a name="con-helmert3"></a>`Helmert3` | `{dx : real, dy : real, dz : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dz"></a>`dz` | `real` |  |
| <a name="con-helmert7"></a>`Helmert7` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.ds"></a>`ds` | `real` |  |
| <a name="con-helmert14"></a>`Helmert14` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real, ddx : real, ddy : real, ddz : real, drx : real, dry : real, drz : real, dds : real, epochYear : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ds"></a>`ds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddx"></a>`ddx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddy"></a>`ddy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddz"></a>`ddz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.drx"></a>`drx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dry"></a>`dry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.drz"></a>`drz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dds"></a>`dds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.epochyear"></a>`epochYear` | `real` |  |
| <a name="con-gridshift"></a>`GridShift` | `string` |  |

### <a name="type-datum"></a>`datum`

```sml
type datum = {
  name : string,
  ellipsoid : Geodesy.ellipsoid,
  primeMeridian : prime_meridian,
  shift : datum_shift,
  gridHint : string option,
  epsg : int option
}
```

Geodetic datum pairing an ellipsoid, prime meridian, shift parameters, and optional grid hint.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-datum.name"></a>`name` | `string` |  |
| <a name="fld-datum.ellipsoid"></a>`ellipsoid` | `Geodesy.ellipsoid` |  |
| <a name="fld-datum.primemeridian"></a>`primeMeridian` | `prime_meridian` |  |
| <a name="fld-datum.shift"></a>`shift` | `datum_shift` |  |
| <a name="fld-datum.gridhint"></a>`gridHint` | `string option` |  |
| <a name="fld-datum.epsg"></a>`epsg` | `int option` |  |

### <a name="val-wgs84datum"></a>`wgs84Datum`

```sml
val wgs84Datum : datum
```

World Geodetic System 1984 datum (`EPSG:6326`).

### <a name="val-etrs89datum"></a>`etrs89Datum`

```sml
val etrs89Datum : datum
```

European Terrestrial Reference System 1989 datum (`EPSG:6258`).

### <a name="val-nad83datum"></a>`nad83Datum`

```sml
val nad83Datum : datum
```

North American Datum 1983 (`EPSG:6269`).

### <a name="val-nad27datum"></a>`nad27Datum`

```sml
val nad27Datum : datum
```

North American Datum 1927 (`EPSG:6267`).

### <a name="val-osgb36datum"></a>`osgb36Datum`

```sml
val osgb36Datum : datum
```

Ordnance Survey of Great Britain 1936 datum (`EPSG:6277`).

### <a name="val-amersfoortdatum"></a>`amersfoortDatum`

```sml
val amersfoortDatum : datum
```

Amersfoort datum (`EPSG:6289`).

### <a name="val-dhdndatum"></a>`dhdnDatum`

```sml
val dhdnDatum : datum
```

Deutsches Hauptdreiecksnetz datum (`EPSG:6314`).

### <a name="val-ed50datum"></a>`ed50Datum`

```sml
val ed50Datum : datum
```

European Datum 1950 (`EPSG:6230`).

### <a name="val-ntfdatum"></a>`ntfDatum`

```sml
val ntfDatum : datum
```

Nouvelle Triangulation Francaise (`EPSG:6275`).

## Coordinate axes

### <a name="type-axis_direction"></a>`axis_direction`

```sml
datatype axis_direction =
    East
  | West
  | North
  | South
  | Up
  | Down
  | GeocentricX
  | GeocentricY
  | GeocentricZ
  | OtherAxis of string
```

Cardinal or geocentric direction of a single coordinate axis.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-east"></a>`East` |  |  |
| <a name="con-west"></a>`West` |  |  |
| <a name="con-north"></a>`North` |  |  |
| <a name="con-south"></a>`South` |  |  |
| <a name="con-up"></a>`Up` |  |  |
| <a name="con-down"></a>`Down` |  |  |
| <a name="con-geocentricx"></a>`GeocentricX` |  |  |
| <a name="con-geocentricy"></a>`GeocentricY` |  |  |
| <a name="con-geocentricz"></a>`GeocentricZ` |  |  |
| <a name="con-otheraxis"></a>`OtherAxis` | `string` |  |

### <a name="type-axis"></a>`axis`

```sml
type axis = {
  name : string,
  abbreviation : string,
  direction : axis_direction,
  unit : crs_unit
}
```

Named coordinate axis with abbreviation, direction, and unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis.name"></a>`name` | `string` |  |
| <a name="fld-axis.abbreviation"></a>`abbreviation` | `string` |  |
| <a name="fld-axis.direction"></a>`direction` | `axis_direction` |  |
| <a name="fld-axis.unit"></a>`unit` | `crs_unit` |  |

### <a name="type-axis_order"></a>`axis_order`

```sml
datatype axis_order =
    EastNorth
  | NorthEast
  | LonLat
  | LatLon
  | LonLatH
  | LatLonH
  | EastNorthUp
  | NorthEastUp
  | GeocentricXYZ
  | CustomAxes of axis list
```

Standard or custom axis ordering of a coordinate reference system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eastnorth"></a>`EastNorth` |  |  |
| <a name="con-northeast"></a>`NorthEast` |  |  |
| <a name="con-lonlat"></a>`LonLat` |  |  |
| <a name="con-latlon"></a>`LatLon` |  |  |
| <a name="con-lonlath"></a>`LonLatH` |  |  |
| <a name="con-latlonh"></a>`LatLonH` |  |  |
| <a name="con-eastnorthup"></a>`EastNorthUp` |  |  |
| <a name="con-northeastup"></a>`NorthEastUp` |  |  |
| <a name="con-geocentricxyz"></a>`GeocentricXYZ` |  |  |
| <a name="con-customaxes"></a>`CustomAxes` | `axis list` |  |

### <a name="val-axisorderaxes"></a>`axisOrderAxes`

```sml
val axisOrderAxes : axis_order * crs_unit -> axis list
```

`axisOrderAxes (ord, u)` returns the concrete axis list for `ord` using unit `u`.

### <a name="val-islatlonorder"></a>`isLatLonOrder`

```sml
val isLatLonOrder : axis_order -> bool
```

`isLatLonOrder ord` returns `true` when latitude precedes longitude or northing precedes easting.

**Example** `Crs.isLatLonOrder Crs.LatLon andalso not (Crs.isLatLonOrder Crs.LonLat)`

## Map projection methods and parameters

### <a name="type-proj_method"></a>`proj_method`

```sml
datatype proj_method =
    TransverseMercator
  | Mercator
  | WebMercator
  | LambertConformalConic
  | AlbersEqualArea
  | Stereographic
  | ObliqueStereographic
  | PolarStereographic
  | LambertAzimuthalEqualArea
  | CylindricalEqualArea
  | ObliqueMercator
  | SwissObliqueMercator
  | CassiniSoldner
  | Polyconic
  | EquidistantConic
  | Krovak
  | Sinusoidal
  | Equirectangular
  | EqualEarth
  | NaturalEarth
  | Robinson
  | WinkelTripel
  | Mollweide
  | EckertIV
  | EckertVI
  | WagnerIV
  | WagnerVII
  | Hammer
  | Aitoff
  | KavrayskiyVII
  | Bonne
  | VanDerGrinten
  | Orthographic
  | Gnomonic
  | AzimuthalEquidistant
  | VerticalPerspective
  | Geostationary
  | GallPeters
  | Behrmann
  | GoodeHomolosine
```

Supported map projection methods across engineering and world cartographic families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transversemercator"></a>`TransverseMercator` |  |  |
| <a name="con-mercator"></a>`Mercator` |  |  |
| <a name="con-webmercator"></a>`WebMercator` |  |  |
| <a name="con-lambertconformalconic"></a>`LambertConformalConic` |  |  |
| <a name="con-albersequalarea"></a>`AlbersEqualArea` |  |  |
| <a name="con-stereographic"></a>`Stereographic` |  |  |
| <a name="con-obliquestereographic"></a>`ObliqueStereographic` |  |  |
| <a name="con-polarstereographic"></a>`PolarStereographic` |  |  |
| <a name="con-lambertazimuthalequalarea"></a>`LambertAzimuthalEqualArea` |  |  |
| <a name="con-cylindricalequalarea"></a>`CylindricalEqualArea` |  |  |
| <a name="con-obliquemercator"></a>`ObliqueMercator` |  |  |
| <a name="con-swissobliquemercator"></a>`SwissObliqueMercator` |  |  |
| <a name="con-cassinisoldner"></a>`CassiniSoldner` |  |  |
| <a name="con-polyconic"></a>`Polyconic` |  |  |
| <a name="con-equidistantconic"></a>`EquidistantConic` |  |  |
| <a name="con-krovak"></a>`Krovak` |  |  |
| <a name="con-sinusoidal"></a>`Sinusoidal` |  |  |
| <a name="con-equirectangular"></a>`Equirectangular` |  |  |
| <a name="con-equalearth"></a>`EqualEarth` |  |  |
| <a name="con-naturalearth"></a>`NaturalEarth` |  |  |
| <a name="con-robinson"></a>`Robinson` |  |  |
| <a name="con-winkeltripel"></a>`WinkelTripel` |  |  |
| <a name="con-mollweide"></a>`Mollweide` |  |  |
| <a name="con-eckertiv"></a>`EckertIV` |  |  |
| <a name="con-eckertvi"></a>`EckertVI` |  |  |
| <a name="con-wagneriv"></a>`WagnerIV` |  |  |
| <a name="con-wagnervii"></a>`WagnerVII` |  |  |
| <a name="con-hammer"></a>`Hammer` |  |  |
| <a name="con-aitoff"></a>`Aitoff` |  |  |
| <a name="con-kavrayskiyvii"></a>`KavrayskiyVII` |  |  |
| <a name="con-bonne"></a>`Bonne` |  |  |
| <a name="con-vandergrinten"></a>`VanDerGrinten` |  |  |
| <a name="con-orthographic"></a>`Orthographic` |  |  |
| <a name="con-gnomonic"></a>`Gnomonic` |  |  |
| <a name="con-azimuthalequidistant"></a>`AzimuthalEquidistant` |  |  |
| <a name="con-verticalperspective"></a>`VerticalPerspective` |  |  |
| <a name="con-geostationary"></a>`Geostationary` |  |  |
| <a name="con-gallpeters"></a>`GallPeters` |  |  |
| <a name="con-behrmann"></a>`Behrmann` |  |  |
| <a name="con-goodehomolosine"></a>`GoodeHomolosine` |  |  |

### <a name="type-proj_params"></a>`proj_params`

```sml
type proj_params = {
  lat0Deg : real,
  lon0Deg : real,
  lat1Deg : real,
  lat2Deg : real,
  k0 : real,
  x0 : real,
  y0 : real,
  aziDeg : real,
  rectifiedGridAngleDeg : real,
  heightMeters : real,
  south : bool,
  zone : int option,
  noUoff : bool,
  sweep : string option
}
```

Projection parameters (angles in degrees, linear offsets/heights in metres).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proj_params.lat0deg"></a>`lat0Deg` | `real` |  |
| <a name="fld-proj_params.lon0deg"></a>`lon0Deg` | `real` |  |
| <a name="fld-proj_params.lat1deg"></a>`lat1Deg` | `real` |  |
| <a name="fld-proj_params.lat2deg"></a>`lat2Deg` | `real` |  |
| <a name="fld-proj_params.k0"></a>`k0` | `real` |  |
| <a name="fld-proj_params.x0"></a>`x0` | `real` |  |
| <a name="fld-proj_params.y0"></a>`y0` | `real` |  |
| <a name="fld-proj_params.azideg"></a>`aziDeg` | `real` |  |
| <a name="fld-proj_params.rectifiedgridangledeg"></a>`rectifiedGridAngleDeg` | `real` |  |
| <a name="fld-proj_params.heightmeters"></a>`heightMeters` | `real` |  |
| <a name="fld-proj_params.south"></a>`south` | `bool` |  |
| <a name="fld-proj_params.zone"></a>`zone` | `int option` |  |
| <a name="fld-proj_params.nouoff"></a>`noUoff` | `bool` |  |
| <a name="fld-proj_params.sweep"></a>`sweep` | `string option` |  |

### <a name="val-defaultprojparams"></a>`defaultProjParams`

```sml
val defaultProjParams : proj_params
```

Default projection parameters centered at `(0, 0)` with `k0 = 1.0`.

**Example** `Real.== (#k0 Crs.defaultProjParams, 1.0)`

### <a name="val-projmethodname"></a>`projMethodName`

```sml
val projMethodName : proj_method -> string
```

`projMethodName m` returns the canonical PROJ short name (e.g. `"tmerc"`, `"eqearth"`).

**Example** `Crs.projMethodName Crs.TransverseMercator = "tmerc"`

### <a name="val-projmethodfromname"></a>`projMethodFromName`

```sml
val projMethodFromName : string -> proj_method option
```

`projMethodFromName name` parses a PROJ, WKT1, or WKT2 projection method name.

### <a name="val-listprojmethods"></a>`listProjMethods`

```sml
val listProjMethods : unit -> proj_method list
```

`listProjMethods ()` returns all supported projection method constructors.

## Authority, area of use, and CRS data model

### <a name="type-authority"></a>`authority`

```sml
type authority = {
  authority : string,
  code : int
}
```

Authority identifier pairing a namespace such as `"EPSG"` with an integer code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-authority.authority"></a>`authority` | `string` |  |
| <a name="fld-authority.code"></a>`code` | `int` |  |

### <a name="type-area_of_use"></a>`area_of_use`

```sml
type area_of_use = {
  name : string,
  westLonDeg : real,
  southLatDeg : real,
  eastLonDeg : real,
  northLatDeg : real
}
```

Geographic extent of validity for a CRS in WGS 84 degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-area_of_use.name"></a>`name` | `string` |  |
| <a name="fld-area_of_use.westlondeg"></a>`westLonDeg` | `real` |  |
| <a name="fld-area_of_use.southlatdeg"></a>`southLatDeg` | `real` |  |
| <a name="fld-area_of_use.eastlondeg"></a>`eastLonDeg` | `real` |  |
| <a name="fld-area_of_use.northlatdeg"></a>`northLatDeg` | `real` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable coordinate reference system value.

### <a name="type-crs_kind"></a>`crs_kind`

```sml
datatype crs_kind =
    Geographic2D of {
      datum : datum,
      unit : crs_unit,
      axisOrder : axis_order
    }
  | Geographic3D of {
      datum : datum,
      unit : crs_unit,
      zUnit : crs_unit,
      axisOrder : axis_order
    }
  | Geocentric of {
      datum : datum,
      unit : crs_unit,
      axisOrder : axis_order
    }
  | Projected of {
      baseCrs : datum,
      method : proj_method,
      params : proj_params,
      unit : crs_unit,
      axisOrder : axis_order
    }
  | Vertical of {
      datumName : string,
      unit : crs_unit,
      axisOrder : axis_order,
      geoidModel : string option
    }
  | Engineering of {
      datumName : string,
      unit : crs_unit,
      axisOrder : axis_order
    }
  | Compound of {
      horizontal : t,
      vertical : t
    }
```

Structural classification of a coordinate reference system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geographic2d"></a>`Geographic2D` | `{ datum : datum, unit : crs_unit, axisOrder : axis_order }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic2d.datum"></a>`datum` | `datum` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic2d.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic2d.axisorder"></a>`axisOrder` | `axis_order` |  |
| <a name="con-geographic3d"></a>`Geographic3D` | `{ datum : datum, unit : crs_unit, zUnit : crs_unit, axisOrder : axis_order }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic3d.datum"></a>`datum` | `datum` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic3d.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic3d.zunit"></a>`zUnit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geographic3d.axisorder"></a>`axisOrder` | `axis_order` |  |
| <a name="con-geocentric"></a>`Geocentric` | `{ datum : datum, unit : crs_unit, axisOrder : axis_order }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geocentric.datum"></a>`datum` | `datum` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geocentric.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geocentric.axisorder"></a>`axisOrder` | `axis_order` |  |
| <a name="con-projected"></a>`Projected` | `{ baseCrs : datum, method : proj_method, params : proj_params, unit : crs_unit, axisOrder : axis_order }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projected.basecrs"></a>`baseCrs` | `datum` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projected.method"></a>`method` | `proj_method` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projected.params"></a>`params` | `proj_params` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projected.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projected.axisorder"></a>`axisOrder` | `axis_order` |  |
| <a name="con-vertical"></a>`Vertical` | `{ datumName : string, unit : crs_unit, axisOrder : axis_order, geoidModel : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertical.datumname"></a>`datumName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertical.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertical.axisorder"></a>`axisOrder` | `axis_order` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vertical.geoidmodel"></a>`geoidModel` | `string option` |  |
| <a name="con-engineering"></a>`Engineering` | `{ datumName : string, unit : crs_unit, axisOrder : axis_order }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-engineering.datumname"></a>`datumName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-engineering.unit"></a>`unit` | `crs_unit` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-engineering.axisorder"></a>`axisOrder` | `axis_order` |  |
| <a name="con-compound"></a>`Compound` | `{ horizontal : t, vertical : t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-compound.horizontal"></a>`horizontal` | `t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-compound.vertical"></a>`vertical` | `t` |  |

### <a name="val-make"></a>`make`

```sml
val make : {
  name : string,
  kind : crs_kind,
  authority : authority option,
  scope : string option,
  area : area_of_use option
} -> t
```

`make spec` constructs a CRS from its kind and metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.name"></a>`name` | `string` |  |
| <a name="fld-make.kind"></a>`kind` | `crs_kind` |  |
| <a name="fld-make.authority"></a>`authority` | `authority option` |  |
| <a name="fld-make.scope"></a>`scope` | `string option` |  |
| <a name="fld-make.area"></a>`area` | `area_of_use option` |  |

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name crs` returns the human-readable name of `crs`.

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> crs_kind
```

`kind crs` returns the structural [`crs_kind`](#type-crs_kind) descriptor of `crs`.

### <a name="val-authority"></a>`authority`

```sml
val authority : t -> authority option
```

`authority crs` returns the optional `{authority, code}` tag of `crs`.

### <a name="val-scope"></a>`scope`

```sml
val scope : t -> string option
```

`scope crs` returns the optional usage scope description of `crs`.

### <a name="val-area"></a>`area`

```sml
val area : t -> area_of_use option
```

`area crs` returns the optional geographic area of use of `crs`.

### <a name="val-epsgcode"></a>`epsgCode`

```sml
val epsgCode : t -> int option
```

`epsgCode crs` returns `SOME code` if `authority crs` is `"EPSG"`, else `NONE`.

**Example** `Crs.epsgCode Crs.wgs84 = SOME 4326`

### <a name="val-datum"></a>`datum`

```sml
val datum : t -> datum option
```

`datum crs` returns the horizontal geodetic datum of `crs`, or `NONE` for standalone vertical/engineering CRSs.

### <a name="val-ellipsoid"></a>`ellipsoid`

```sml
val ellipsoid : t -> Geodesy.ellipsoid option
```

`ellipsoid crs` returns the reference ellipsoid of `crs` when defined.

### <a name="val-unit"></a>`unit`

```sml
val unit : t -> crs_unit
```

`unit crs` returns the primary horizontal or vertical coordinate unit of `crs`.

### <a name="val-axisorder"></a>`axisOrder`

```sml
val axisOrder : t -> axis_order
```

`axisOrder crs` returns the axis order of `crs`.

### <a name="val-isgeographic"></a>`isGeographic`

```sml
val isGeographic : t -> bool
```

`isGeographic crs` returns `true` for [`Geographic2D`](#con-geographic2d) or [`Geographic3D`](#con-geographic3d) CRSs.

### <a name="val-isprojected"></a>`isProjected`

```sml
val isProjected : t -> bool
```

`isProjected crs` returns `true` for [`Projected`](#con-projected) CRSs.

### <a name="val-isgeocentric"></a>`isGeocentric`

```sml
val isGeocentric : t -> bool
```

`isGeocentric crs` returns `true` for [`Geocentric`](#con-geocentric) CRSs.

### <a name="val-iscompound"></a>`isCompound`

```sml
val isCompound : t -> bool
```

`isCompound crs` returns `true` for [`Compound`](#con-compound) CRSs.

### <a name="val-isvertical"></a>`isVertical`

```sml
val isVertical : t -> bool
```

`isVertical crs` returns `true` for [`Vertical`](#con-vertical) CRSs.

### <a name="val-isengineering"></a>`isEngineering`

```sml
val isEngineering : t -> bool
```

`isEngineering crs` returns `true` for [`Engineering`](#con-engineering) CRSs.

### <a name="val-issame"></a>`isSame`

```sml
val isSame : t * t -> bool
```

`isSame (a, b)` tests semantic equivalence of CRSs `a` and `b`.

**Example** `Crs.isSame (Crs.wgs84, Crs.fromEpsg 4326)`

### <a name="val-withauthority"></a>`withAuthority`

```sml
val withAuthority : authority option -> t -> t
```

`withAuthority auth crs` replaces the authority metadata on `crs`.

### <a name="val-withaxisorder"></a>`withAxisOrder`

```sml
val withAxisOrder : axis_order -> t -> t
```

`withAxisOrder ord crs` returns `crs` with its horizontal axis order updated to `ord`.

### <a name="val-withshift"></a>`withShift`

```sml
val withShift : datum_shift -> t -> t
```

`withShift shift crs` updates the datum transformation parameters on `crs`.

## Built-in canonical CRSs

### <a name="val-wgs84"></a>`wgs84`

```sml
val wgs84 : t
```

WGS 84 Geographic 2D (`EPSG:4326`, Lat/Lon).

### <a name="val-wgs84_3d"></a>`wgs84_3d`

```sml
val wgs84_3d : t
```

WGS 84 Geographic 3D (`EPSG:4979`, Lat/Lon/H).

### <a name="val-wgs84geocentric"></a>`wgs84Geocentric`

```sml
val wgs84Geocentric : t
```

WGS 84 Geocentric 3D (`EPSG:4978`, X/Y/Z).

### <a name="val-crs84"></a>`crs84`

```sml
val crs84 : t
```

OGC CRS84 Geographic 2D (WGS 84 Lon/Lat).

### <a name="val-webmercator"></a>`webMercator`

```sml
val webMercator : t
```

WGS 84 / Pseudo-Mercator (`EPSG:3857`).

### <a name="val-etrs89"></a>`etrs89`

```sml
val etrs89 : t
```

ETRS89 Geographic 2D (`EPSG:4258`).

### <a name="val-nad83"></a>`nad83`

```sml
val nad83 : t
```

NAD83 Geographic 2D (`EPSG:4269`).

### <a name="val-nad27"></a>`nad27`

```sml
val nad27 : t
```

NAD27 Geographic 2D (`EPSG:6267` / `EPSG:4267`).

### <a name="val-utmwgs84"></a>`utmWgs84`

```sml
val utmWgs84 : int * bool -> t
```

`utmWgs84 (zone, isNorth)` returns WGS 84 / UTM zone `1..60` North or South (`EPSG:32601..32760`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `zone` is outside `1..60`.

**Example** `Crs.epsgCode (Crs.utmWgs84 (32, true)) = SOME 32632`

### <a name="val-upswgs84"></a>`upsWgs84`

```sml
val upsWgs84 : bool -> t
```

`upsWgs84 isNorth` returns WGS 84 / Universal Polar Stereographic North (`32661`) or South (`32761`).

**Example** `Crs.epsgCode (Crs.upsWgs84 false) = SOME 32761`

## WKT2, WKT1, and PROJ string codecs

### <a name="val-fromwkt2"></a>`fromWkt2`

```sml
val fromWkt2 : string -> t
```

`fromWkt2 text` parses an ISO 19162:2019 WKT2 CRS definition.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded` on malformed or excessively nested input.

### <a name="val-towkt2"></a>`toWkt2`

```sml
val toWkt2 : t -> string
```

`toWkt2 crs` serializes `crs` to ISO 19162:2019 WKT2.

**Example** `String.isSubstring "4326" (Crs.toWkt2 Crs.wgs84)`

### <a name="val-fromwkt1"></a>`fromWkt1`

```sml
val fromWkt1 : string -> t
```

`fromWkt1 text` parses an OGC/ESRI WKT1 CRS definition.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded` on malformed or excessively nested input.

### <a name="val-towkt1"></a>`toWkt1`

```sml
val toWkt1 : t -> string
```

`toWkt1 crs` serializes `crs` to OGC WKT1.

**Example** `String.isSubstring "GEOGCS" (Crs.toWkt1 Crs.wgs84)`

### <a name="val-fromprojstring"></a>`fromProjString`

```sml
val fromProjString : string -> t
```

`fromProjString text` parses a PROJ `+proj=...` or `+init=epsg:...` string.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` on malformed or unsupported parameters.

### <a name="val-toprojstring"></a>`toProjString`

```sml
val toProjString : t -> string
```

`toProjString crs` serializes `crs` as a PROJ `+proj=...` string.

**Example** `String.isSubstring "+proj=merc" (Crs.toProjString Crs.webMercator)`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse text` auto-detects and parses EPSG codes, WKT2, WKT1, or `+proj=` strings.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `LimitExceeded` if `text` is unrecognized or invalid.

**Example** `Crs.epsgCode (Crs.parse "EPSG:3857") = SOME 3857`

## Extensible registry and built-in EPSG catalog

### <a name="type-registry"></a>`registry`

```sml
type registry
```

Immutable authority lookup registry mapping `(authority, code)` pairs to CRSs.

### <a name="val-emptyregistry"></a>`emptyRegistry`

```sml
val emptyRegistry : registry
```

Empty CRS registry.

### <a name="val-builtinregistry"></a>`builtinRegistry`

```sml
val builtinRegistry : registry
```

Built-in offline registry containing curated global/national CRSs and parametric UTM/UPS series.

**Example** `Crs.registrySize Crs.builtinRegistry >= 300`

### <a name="val-register"></a>`register`

```sml
val register : t * registry -> registry
```

`register (crs, reg)` inserts or replaces `crs` under its authority code in `reg`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `crs` has no authority metadata.

### <a name="val-registermany"></a>`registerMany`

```sml
val registerMany : t list * registry -> registry
```

`registerMany (crss, reg)` inserts every CRS in `crss` into `reg`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if any CRS has no authority metadata.

### <a name="val-lookupepsg"></a>`lookupEpsg`

```sml
val lookupEpsg : registry -> int -> t option
```

`lookupEpsg reg code` looks up an EPSG code in `reg`.

**Example** `isSome (Crs.lookupEpsg Crs.builtinRegistry 27700)`

### <a name="val-lookupcode"></a>`lookupCode`

```sml
val lookupCode : registry -> string * int -> t option
```

`lookupCode reg (auth, code)` looks up an arbitrary authority `(auth, code)` pair in `reg`.

### <a name="val-listepsg"></a>`listEpsg`

```sml
val listEpsg : registry -> int list
```

`listEpsg reg` returns all EPSG codes stored in `reg` in ascending order.

### <a name="val-registrysize"></a>`registrySize`

```sml
val registrySize : registry -> int
```

`registrySize reg` returns the total number of registered CRS entries in `reg`.

### <a name="val-fromepsg"></a>`fromEpsg`

```sml
val fromEpsg : int -> t
```

`fromEpsg code` looks up `code` in [`builtinRegistry`](#val-builtinregistry) or parametric series.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `code` is unknown.

**Example** `Crs.epsgCode (Crs.fromEpsg 28992) = SOME 28992`

### <a name="val-fromauthority"></a>`fromAuthority`

```sml
val fromAuthority : string * int -> t
```

`fromAuthority (auth, code)` looks up `(auth, code)` in [`builtinRegistry`](#val-builtinregistry).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` if `(auth, code)` is unknown.

## See also

[`PROJ`](../sig/PROJ.md), [`GEODESY`](../sig/GEODESY.md), [`GIS_ERROR`](../sig/GIS_ERROR.md)

---

<sub>Generated by runedoc from lib/gis/crs\_sig.sml; do not edit.</sub>
