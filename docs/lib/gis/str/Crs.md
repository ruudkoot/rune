# structure Crs

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Crs**

|  |  |
| --- | --- |
| Signature | [`CRS`](../sig/CRS.md) |
| Status | required |
| Members | 94 |
| Tests | not listed |
| Source | [lib/gis/crs.sml](../../../../lib/gis/crs.sml) |

## Synopsis

```sml
structure Crs :> CRS
```

Coordinate Reference Systems, WKT2/WKT1/+proj= parsers and emitters,
and built-in EPSG registry for `lib/gis` (docs/plans/lib/gis.md, M7).

## Members

What each means is on [`CRS`](../sig/CRS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`area_of_use`](../sig/CRS.md#type-area_of_use) | `{eastLonDeg : real, name : string, northLatDeg : real, southLatDeg : real, westLonDeg : real}` |
| type | [`authority`](../sig/CRS.md#type-authority) | `{authority : string, code : int}` |
| type | [`axis`](../sig/CRS.md#type-axis) | `{abbreviation : string, direction : axis_direction, name : string, unit : crs_unit}` |
| datatype | [`axis_direction`](../sig/CRS.md#type-axis_direction) | `East` &#124; `West` &#124; `North` &#124; `South` &#124; `Up` &#124; `Down` &#124; `GeocentricX` &#124; `GeocentricY` &#124; `GeocentricZ` &#124; `OtherAxis` |
| datatype | [`axis_order`](../sig/CRS.md#type-axis_order) | `EastNorth` &#124; `NorthEast` &#124; `LonLat` &#124; `LatLon` &#124; `LonLatH` &#124; `LatLonH` &#124; `EastNorthUp` &#124; `NorthEastUp` &#124; `GeocentricXYZ` &#124; `CustomAxes` |
| datatype | [`crs_kind`](../sig/CRS.md#type-crs_kind) | `Geographic2D` &#124; `Geographic3D` &#124; `Geocentric` &#124; `Projected` &#124; `Vertical` &#124; `Engineering` &#124; `Compound` |
| type | [`crs_unit`](../sig/CRS.md#type-crs_unit) | `{epsg : int option, kind : unit_kind, name : string, toBaseFactor : real}` |
| type | [`datum`](../sig/CRS.md#type-datum) | `{ellipsoid : {a : real, invF : real, name : string}, epsg : int option, gridHint : string option, name : string, primeMeridian : prime_meridian, shift : datum_shift}` |
| datatype | [`datum_shift`](../sig/CRS.md#type-datum_shift) | `NoShift` &#124; `Helmert3` &#124; `Helmert7` &#124; `Helmert14` &#124; `GridShift` |
| type | [`prime_meridian`](../sig/CRS.md#type-prime_meridian) | `{epsg : int option, lonDeg : real, name : string}` |
| datatype | [`proj_method`](../sig/CRS.md#type-proj_method) | `TransverseMercator` &#124; `Mercator` &#124; `WebMercator` &#124; `LambertConformalConic` &#124; `AlbersEqualArea` &#124; `Stereographic` &#124; `ObliqueStereographic` &#124; `PolarStereographic` &#124; `LambertAzimuthalEqualArea` &#124; `CylindricalEqualArea` &#124; `ObliqueMercator` &#124; `SwissObliqueMercator` &#124; `CassiniSoldner` &#124; `Polyconic` &#124; `EquidistantConic` &#124; `Krovak` &#124; `Sinusoidal` &#124; `Equirectangular` &#124; `EqualEarth` &#124; `NaturalEarth` &#124; `Robinson` &#124; `WinkelTripel` &#124; `Mollweide` &#124; `EckertIV` &#124; `EckertVI` &#124; `WagnerIV` &#124; `WagnerVII` &#124; `Hammer` &#124; `Aitoff` &#124; `KavrayskiyVII` &#124; `Bonne` &#124; `VanDerGrinten` &#124; `Orthographic` &#124; `Gnomonic` &#124; `AzimuthalEquidistant` &#124; `VerticalPerspective` &#124; `Geostationary` &#124; `GallPeters` &#124; `Behrmann` &#124; `GoodeHomolosine` |
| type | [`proj_params`](../sig/CRS.md#type-proj_params) | `{aziDeg : real, heightMeters : real, k0 : real, lat0Deg : real, lat1Deg : real, lat2Deg : real, lon0Deg : real, noUoff : bool, rectifiedGridAngleDeg : real, south : bool, sweep : string option, x0 : real, y0 : real, zone : int option}` |
| type | [`registry`](../sig/CRS.md#type-registry) | *a type of its own* |
| type | [`t`](../sig/CRS.md#type-t) | *a type of its own* |
| datatype | [`unit_kind`](../sig/CRS.md#type-unit_kind) | `Linear` &#124; `Angular` &#124; `Scale` |
| val | [`amersfoortDatum`](../sig/CRS.md#val-amersfoortdatum) | `datum` |
| val | [`area`](../sig/CRS.md#val-area) | `t -> area_of_use option` |
| val | [`authority`](../sig/CRS.md#val-authority) | `t -> authority option` |
| val | [`axisOrder`](../sig/CRS.md#val-axisorder) | `t -> axis_order` |
| val | [`axisOrderAxes`](../sig/CRS.md#val-axisorderaxes) | `axis_order * crs_unit -> axis list` |
| val | [`builtinRegistry`](../sig/CRS.md#val-builtinregistry) | `registry` |
| val | [`crs84`](../sig/CRS.md#val-crs84) | `t` |
| val | [`customUnit`](../sig/CRS.md#val-customunit) | `crs_unit -> crs_unit` |
| val | [`datum`](../sig/CRS.md#val-datum) | `t -> datum option` |
| val | [`defaultProjParams`](../sig/CRS.md#val-defaultprojparams) | `proj_params` |
| val | [`degree`](../sig/CRS.md#val-degree) | `crs_unit` |
| val | [`dhdnDatum`](../sig/CRS.md#val-dhdndatum) | `datum` |
| val | [`ed50Datum`](../sig/CRS.md#val-ed50datum) | `datum` |
| val | [`ellipsoid`](../sig/CRS.md#val-ellipsoid) | `t -> {a : real, invF : real, name : string} option` |
| val | [`emptyRegistry`](../sig/CRS.md#val-emptyregistry) | `registry` |
| val | [`epsgCode`](../sig/CRS.md#val-epsgcode) | `t -> int option` |
| val | [`etrs89`](../sig/CRS.md#val-etrs89) | `t` |
| val | [`etrs89Datum`](../sig/CRS.md#val-etrs89datum) | `datum` |
| val | [`ferro`](../sig/CRS.md#val-ferro) | `prime_meridian` |
| val | [`foot`](../sig/CRS.md#val-foot) | `crs_unit` |
| val | [`fromAuthority`](../sig/CRS.md#val-fromauthority) | `string * int -> t` |
| val | [`fromEpsg`](../sig/CRS.md#val-fromepsg) | `int -> t` |
| val | [`fromProjString`](../sig/CRS.md#val-fromprojstring) | `string -> t` |
| val | [`fromWkt1`](../sig/CRS.md#val-fromwkt1) | `string -> t` |
| val | [`fromWkt2`](../sig/CRS.md#val-fromwkt2) | `string -> t` |
| val | [`grad`](../sig/CRS.md#val-grad) | `crs_unit` |
| val | [`greenwich`](../sig/CRS.md#val-greenwich) | `prime_meridian` |
| val | [`isCompound`](../sig/CRS.md#val-iscompound) | `t -> bool` |
| val | [`isEngineering`](../sig/CRS.md#val-isengineering) | `t -> bool` |
| val | [`isGeocentric`](../sig/CRS.md#val-isgeocentric) | `t -> bool` |
| val | [`isGeographic`](../sig/CRS.md#val-isgeographic) | `t -> bool` |
| val | [`isLatLonOrder`](../sig/CRS.md#val-islatlonorder) | `axis_order -> bool` |
| val | [`isProjected`](../sig/CRS.md#val-isprojected) | `t -> bool` |
| val | [`isSame`](../sig/CRS.md#val-issame) | `t * t -> bool` |
| val | [`isVertical`](../sig/CRS.md#val-isvertical) | `t -> bool` |
| val | [`kilometre`](../sig/CRS.md#val-kilometre) | `crs_unit` |
| val | [`kind`](../sig/CRS.md#val-kind) | `t -> crs_kind` |
| val | [`lisbon`](../sig/CRS.md#val-lisbon) | `prime_meridian` |
| val | [`listEpsg`](../sig/CRS.md#val-listepsg) | `registry -> int list` |
| val | [`listProjMethods`](../sig/CRS.md#val-listprojmethods) | `unit -> proj_method list` |
| val | [`lookupCode`](../sig/CRS.md#val-lookupcode) | `registry -> string * int -> t option` |
| val | [`lookupEpsg`](../sig/CRS.md#val-lookupepsg) | `registry -> int -> t option` |
| val | [`madrid`](../sig/CRS.md#val-madrid) | `prime_meridian` |
| val | [`make`](../sig/CRS.md#val-make) | `{area : area_of_use option, authority : authority option, kind : crs_kind, name : string, scope : string option} -> t` |
| val | [`metre`](../sig/CRS.md#val-metre) | `crs_unit` |
| val | [`nad27`](../sig/CRS.md#val-nad27) | `t` |
| val | [`nad27Datum`](../sig/CRS.md#val-nad27datum) | `datum` |
| val | [`nad83`](../sig/CRS.md#val-nad83) | `t` |
| val | [`nad83Datum`](../sig/CRS.md#val-nad83datum) | `datum` |
| val | [`name`](../sig/CRS.md#val-name) | `t -> string` |
| val | [`ntfDatum`](../sig/CRS.md#val-ntfdatum) | `datum` |
| val | [`osgb36Datum`](../sig/CRS.md#val-osgb36datum) | `datum` |
| val | [`paris`](../sig/CRS.md#val-paris) | `prime_meridian` |
| val | [`parse`](../sig/CRS.md#val-parse) | `string -> t` |
| val | [`projMethodFromName`](../sig/CRS.md#val-projmethodfromname) | `string -> proj_method option` |
| val | [`projMethodName`](../sig/CRS.md#val-projmethodname) | `proj_method -> string` |
| val | [`radian`](../sig/CRS.md#val-radian) | `crs_unit` |
| val | [`register`](../sig/CRS.md#val-register) | `t * registry -> registry` |
| val | [`registerMany`](../sig/CRS.md#val-registermany) | `t list * registry -> registry` |
| val | [`registrySize`](../sig/CRS.md#val-registrysize) | `registry -> int` |
| val | [`rome`](../sig/CRS.md#val-rome) | `prime_meridian` |
| val | [`scope`](../sig/CRS.md#val-scope) | `t -> string option` |
| val | [`stockholm`](../sig/CRS.md#val-stockholm) | `prime_meridian` |
| val | [`toProjString`](../sig/CRS.md#val-toprojstring) | `t -> string` |
| val | [`toWkt1`](../sig/CRS.md#val-towkt1) | `t -> string` |
| val | [`toWkt2`](../sig/CRS.md#val-towkt2) | `t -> string` |
| val | [`unit`](../sig/CRS.md#val-unit) | `t -> crs_unit` |
| val | [`unity`](../sig/CRS.md#val-unity) | `crs_unit` |
| val | [`upsWgs84`](../sig/CRS.md#val-upswgs84) | `bool -> t` |
| val | [`usSurveyFoot`](../sig/CRS.md#val-ussurveyfoot) | `crs_unit` |
| val | [`utmWgs84`](../sig/CRS.md#val-utmwgs84) | `int * bool -> t` |
| val | [`webMercator`](../sig/CRS.md#val-webmercator) | `t` |
| val | [`wgs84`](../sig/CRS.md#val-wgs84) | `t` |
| val | [`wgs84Datum`](../sig/CRS.md#val-wgs84datum) | `datum` |
| val | [`wgs84Geocentric`](../sig/CRS.md#val-wgs84geocentric) | `t` |
| val | [`wgs84_3d`](../sig/CRS.md#val-wgs84_3d) | `t` |
| val | [`withAuthority`](../sig/CRS.md#val-withauthority) | `authority option -> t -> t` |
| val | [`withAxisOrder`](../sig/CRS.md#val-withaxisorder) | `axis_order -> t -> t` |
| val | [`withShift`](../sig/CRS.md#val-withshift) | `datum_shift -> t -> t` |

---

<sub>Generated by runedoc from lib/gis/crs.sml; do not edit.</sub>
