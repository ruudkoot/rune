# signature ASTRO_FRAME

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_FRAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_frame\_sig.sml](../../../../lib/astro/astro_frame_sig.sml) |

## Synopsis

```sml
signature ASTRO_FRAME
structure AstroFrame :> ASTRO_FRAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroFrame`](../str/AstroFrame.md) | IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession- nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec, AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion, relativistic aberration &amp; light deflection, and SOFA atmospheric refraction. | [lib/astro/astro\_frame.sml](../../../../lib/astro/astro_frame.sml) |

IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession-
nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec,
AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion,
relativistic aberration &amp; light deflection, and SOFA atmospheric refraction.

## Contents

[Types](#types) &middot;
[Default Weather &amp; Observer Locations](#default-weather--observer-locations) &middot;
[IAU 2006/2000A Precession, Nutation &amp; Bias Matrices](#iau-20062000a-precession-nutation--bias-matrices) &middot;
[Sky Coordinates, Space Motion &amp; Frame Transforms](#sky-coordinates-space-motion--frame-transforms) &middot;
[Spherical Geometry Helpers](#spherical-geometry-helpers)

## Interface

<pre>
signature ASTRO_FRAME =
sig
  datatype <a href="#type-nutation_model">nutation_model</a> =
      <a href="#con-iau2006_2000a">Iau2006_2000A</a>
    | <a href="#con-iau2006_2000b">Iau2006_2000B</a>
  datatype <a href="#type-ellipsoid">ellipsoid</a> =
      <a href="#con-wgs84">Wgs84</a>
    | <a href="#con-grs80">Grs80</a>
    | <a href="#con-customellipsoid">CustomEllipsoid</a> of {<a href="#fld-customellipsoid.equatorialradiusm">equatorialRadiusM</a> : real, <a href="#fld-customellipsoid.flattening">flattening</a> : real}
  type <a href="#type-earth_location">earth_location</a> = {
    <a href="#fld-earth_location.lon">lon</a> : AstroConst.angle,
    <a href="#fld-earth_location.lat">lat</a> : AstroConst.angle,
    <a href="#fld-earth_location.heightm">heightM</a> : real,
    <a href="#fld-earth_location.ellipsoid">ellipsoid</a> : ellipsoid
  }
  type <a href="#type-weather">weather</a> = {
    <a href="#fld-weather.pressurehpa">pressureHpa</a> : real,
    <a href="#fld-weather.tempc">tempC</a> : real,
    <a href="#fld-weather.relhumidity">relHumidity</a> : real,
    <a href="#fld-weather.wavelengthum">wavelengthUm</a> : real
  }
  type <a href="#type-obs_context">obs_context</a> = {
    <a href="#fld-obs_context.time">time</a> : AstroTime.t,
    <a href="#fld-obs_context.timectx">timeCtx</a> : AstroTime.context,
    <a href="#fld-obs_context.location">location</a> : earth_location option,
    <a href="#fld-obs_context.weather">weather</a> : weather,
    <a href="#fld-obs_context.nutation">nutation</a> : nutation_model
  }
  datatype <a href="#type-frame">frame</a> =
      <a href="#con-icrs">ICRS</a>
    | <a href="#con-gcrs">GCRS</a>
    | <a href="#con-cirs">CIRS</a>
    | <a href="#con-tirs">TIRS</a>
    | <a href="#con-itrs">ITRS</a>
    | <a href="#con-hadec">HADec</a>
    | <a href="#con-altaz">AltAz</a>
    | <a href="#con-galactic">Galactic</a>
    | <a href="#con-supergalactic">Supergalactic</a>
    | <a href="#con-geocentricmeanecliptic">GeocentricMeanEcliptic</a> of AstroTime.t
    | <a href="#con-geocentrictrueecliptic">GeocentricTrueEcliptic</a> of AstroTime.t
    | <a href="#con-heliocentricmeanecliptic">HeliocentricMeanEcliptic</a> of AstroTime.t
    | <a href="#con-barycentricmeanecliptic">BarycentricMeanEcliptic</a> of AstroTime.t
    | <a href="#con-fk5">FK5</a> of AstroTime.t
    | <a href="#con-fk4">FK4</a> of AstroTime.t
  type <a href="#type-sky_coord">sky_coord</a> = {
    <a href="#fld-sky_coord.frame">frame</a> : frame,
    <a href="#fld-sky_coord.lon">lon</a> : AstroConst.angle,
    <a href="#fld-sky_coord.lat">lat</a> : AstroConst.angle,
    <a href="#fld-sky_coord.distancepc">distancePc</a> : real option
  }
  type <a href="#type-catalog_star">catalog_star</a> = {
    <a href="#fld-catalog_star.ra">ra</a> : AstroConst.angle,
    <a href="#fld-catalog_star.dec">dec</a> : AstroConst.angle,
    <a href="#fld-catalog_star.pmracosdecmasyr">pmRaCosDecMasYr</a> : real,
    <a href="#fld-catalog_star.pmdecmasyr">pmDecMasYr</a> : real,
    <a href="#fld-catalog_star.parallaxmas">parallaxMas</a> : real,
    <a href="#fld-catalog_star.radialvelkms">radialVelKmS</a> : real,
    <a href="#fld-catalog_star.epoch">epoch</a> : AstroTime.t
  }
  type <a href="#type-observed_place">observed_place</a> = {
    <a href="#fld-observed_place.azimuth">azimuth</a> : AstroConst.angle,
    <a href="#fld-observed_place.altitude">altitude</a> : AstroConst.angle,
    <a href="#fld-observed_place.zenithdist">zenithDist</a> : AstroConst.angle,
    <a href="#fld-observed_place.hourangle">hourAngle</a> : AstroConst.angle,
    <a href="#fld-observed_place.observeddec">observedDec</a> : AstroConst.angle,
    <a href="#fld-observed_place.observedra">observedRa</a> : AstroConst.angle,
    <a href="#fld-observed_place.cirsra">cirsRa</a> : AstroConst.angle,
    <a href="#fld-observed_place.cirsdec">cirsDec</a> : AstroConst.angle
  }
  val <a href="#val-vacuumweather">vacuumWeather</a> : weather
  val <a href="#val-standardweather">standardWeather</a> : weather
  val <a href="#val-makelocation">makeLocation</a> : {<a href="#fld-makelocation.londeg">lonDeg</a> : real, <a href="#fld-makelocation.latdeg">latDeg</a> : real, <a href="#fld-makelocation.heightm">heightM</a> : real} -&gt; earth_location
  val <a href="#val-defaultobscontext">defaultObsContext</a> : AstroTime.t -&gt; obs_context
  val <a href="#val-geodetictoitrs">geodeticToItrs</a> : earth_location -&gt; AstroConst.vec3
  val <a href="#val-itrstogeodetic">itrsToGeodetic</a> : ellipsoid * AstroConst.vec3 -&gt; earth_location
  val <a href="#val-nutation">nutation</a> : nutation_model * AstroTime.t -&gt; {<a href="#fld-nutation.dpsi">dPsi</a> : AstroConst.angle, <a href="#fld-nutation.deps">dEps</a> : AstroConst.angle}
  val <a href="#val-meanobliquity06">meanObliquity06</a> : AstroTime.t -&gt; AstroConst.angle
  val <a href="#val-cipxy">cipXY</a> : nutation_model * AstroTime.t -&gt; {<a href="#fld-cipxy.x">x</a> : real, <a href="#fld-cipxy.y">y</a> : real, <a href="#fld-cipxy.s">s</a> : real}
  val <a href="#val-c2imatrix">c2iMatrix</a> : obs_context -&gt; AstroConst.mat3
  val <a href="#val-c2tmatrix">c2tMatrix</a> : obs_context -&gt; AstroConst.mat3
  val <a href="#val-icrstogalacticmatrix">icrsToGalacticMatrix</a> : AstroConst.mat3
  val <a href="#val-galactictosupergalacticmatrix">galacticToSupergalacticMatrix</a> : AstroConst.mat3
  val <a href="#val-icrsdeg">icrsDeg</a> : real * real -&gt; sky_coord
  val <a href="#val-transform">transform</a> : obs_context -&gt; frame -&gt; sky_coord -&gt; sky_coord
  val <a href="#val-propagatespacemotion">propagateSpaceMotion</a> : catalog_star * AstroTime.t -&gt; catalog_star
  val <a href="#val-catalogtoobserved">catalogToObserved</a> : obs_context -&gt; catalog_star -&gt; observed_place
  val <a href="#val-observedtoicrs">observedToIcrs</a> : obs_context -&gt; {<a href="#fld-observedtoicrs.azimuth">azimuth</a> : AstroConst.angle, <a href="#fld-observedtoicrs.altitude">altitude</a> : AstroConst.angle} -&gt; sky_coord
  val <a href="#val-refractionconstants">refractionConstants</a> : weather -&gt; {<a href="#fld-refractionconstants.refa">refa</a> : real, <a href="#fld-refractionconstants.refb">refb</a> : real}
  val <a href="#val-applyrefraction">applyRefraction</a> : weather * AstroConst.angle -&gt; AstroConst.angle
  val <a href="#val-removerefraction">removeRefraction</a> : weather * AstroConst.angle -&gt; AstroConst.angle
  val <a href="#val-separation">separation</a> : sky_coord * sky_coord -&gt; AstroConst.angle
  val <a href="#val-positionangle">positionAngle</a> : sky_coord * sky_coord -&gt; AstroConst.angle
  val <a href="#val-offsetby">offsetBy</a> : {<a href="#fld-offsetby.origin">origin</a> : sky_coord, <a href="#fld-offsetby.posangle">posAngle</a> : AstroConst.angle, <a href="#fld-offsetby.separation">separation</a> : AstroConst.angle} -&gt; sky_coord
end
</pre>

## Types

### <a name="type-nutation_model"></a>`nutation_model`

```sml
datatype nutation_model =
    Iau2006_2000A
  | Iau2006_2000B
```

Precession-nutation model selection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-iau2006_2000a"></a>`Iau2006_2000A` |  | Full 1,365-term luni-solar + planetary nutation (sub-microarcsecond ERFA parity). |
| <a name="con-iau2006_2000b"></a>`Iau2006_2000B` |  | Fast 77-term truncated nutation (\~1 mas accuracy over 1995-2050). |

### <a name="type-ellipsoid"></a>`ellipsoid`

```sml
datatype ellipsoid =
    Wgs84
  | Grs80
  | CustomEllipsoid of {equatorialRadiusM : real, flattening : real}
```

Reference ellipsoid for geodetic \<-\> ITRS ECEF conversions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wgs84"></a>`Wgs84` |  |  |
| <a name="con-grs80"></a>`Grs80` |  |  |
| <a name="con-customellipsoid"></a>`CustomEllipsoid` | `{equatorialRadiusM : real, flattening : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customellipsoid.equatorialradiusm"></a>`equatorialRadiusM` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customellipsoid.flattening"></a>`flattening` | `real` |  |

### <a name="type-earth_location"></a>`earth_location`

```sml
type earth_location = {
  lon : AstroConst.angle,
  lat : AstroConst.angle,
  heightM : real,
  ellipsoid : ellipsoid
}
```

Topocentric observer location on or above Earth's surface.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-earth_location.lon"></a>`lon` | `AstroConst.angle` | Geodetic east longitude (`[-pi, pi]`). |
| <a name="fld-earth_location.lat"></a>`lat` | `AstroConst.angle` | Geodetic latitude (`[-pi/2, pi/2]`). |
| <a name="fld-earth_location.heightm"></a>`heightM` | `real` | Ellipsoidal height in meters. |
| <a name="fld-earth_location.ellipsoid"></a>`ellipsoid` | `ellipsoid` |  |

### <a name="type-weather"></a>`weather`

```sml
type weather = {
  pressureHpa : real,
  tempC : real,
  relHumidity : real,
  wavelengthUm : real
}
```

Atmospheric weather &amp; wavelength parameters for SOFA `iauRefco` refraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weather.pressurehpa"></a>`pressureHpa` | `real` | Ambient pressure in hPa / mbar (`0.0` disables refraction). |
| <a name="fld-weather.tempc"></a>`tempC` | `real` | Ambient temperature in degrees Celsius. |
| <a name="fld-weather.relhumidity"></a>`relHumidity` | `real` | Relative humidity in `[0.0, 1.0]`. |
| <a name="fld-weather.wavelengthum"></a>`wavelengthUm` | `real` | Effective observing wavelength in micrometers (`0.55` optical, `> 100.0` radio). |

### <a name="type-obs_context"></a>`obs_context`

```sml
type obs_context = {
  time : AstroTime.t,
  timeCtx : AstroTime.context,
  location : earth_location option,
  weather : weather,
  nutation : nutation_model
}
```

Full astronomical observation context governing frame transformations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obs_context.time"></a>`time` | `AstroTime.t` |  |
| <a name="fld-obs_context.timectx"></a>`timeCtx` | `AstroTime.context` |  |
| <a name="fld-obs_context.location"></a>`location` | `earth_location option` |  |
| <a name="fld-obs_context.weather"></a>`weather` | `weather` |  |
| <a name="fld-obs_context.nutation"></a>`nutation` | `nutation_model` |  |

### <a name="type-frame"></a>`frame`

```sml
datatype frame =
    ICRS
  | GCRS
  | CIRS
  | TIRS
  | ITRS
  | HADec
  | AltAz
  | Galactic
  | Supergalactic
  | GeocentricMeanEcliptic of AstroTime.t
  | GeocentricTrueEcliptic of AstroTime.t
  | HeliocentricMeanEcliptic of AstroTime.t
  | BarycentricMeanEcliptic of AstroTime.t
  | FK5 of AstroTime.t
  | FK4 of AstroTime.t
```

Supported celestial, terrestrial, and horizontal reference frames.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-icrs"></a>`ICRS` |  | International Celestial Reference System (barycentric). |
| <a name="con-gcrs"></a>`GCRS` |  | Geocentric Celestial Reference System. |
| <a name="con-cirs"></a>`CIRS` |  | Celestial Intermediate Reference System (CIO-based). |
| <a name="con-tirs"></a>`TIRS` |  | Terrestrial Intermediate Reference System. |
| <a name="con-itrs"></a>`ITRS` |  | International Terrestrial Reference System (Earth-fixed). |
| <a name="con-hadec"></a>`HADec` |  | Topocentric Hour Angle &amp; Declination. |
| <a name="con-altaz"></a>`AltAz` |  | Topocentric Azimuth (N=0, E=90) &amp; Altitude. |
| <a name="con-galactic"></a>`Galactic` |  | IAU 1958 Galactic System II (Hipparcos/ERFA matrix). |
| <a name="con-supergalactic"></a>`Supergalactic` |  | de Vaucouleurs Supergalactic coordinates. |
| <a name="con-geocentricmeanecliptic"></a>`GeocentricMeanEcliptic` | `AstroTime.t` | Mean ecliptic of given equinox epoch. |
| <a name="con-geocentrictrueecliptic"></a>`GeocentricTrueEcliptic` | `AstroTime.t` | True ecliptic of date (including nutation). |
| <a name="con-heliocentricmeanecliptic"></a>`HeliocentricMeanEcliptic` | `AstroTime.t` | Heliocentric mean ecliptic of equinox. |
| <a name="con-barycentricmeanecliptic"></a>`BarycentricMeanEcliptic` | `AstroTime.t` | Barycentric mean ecliptic of equinox. |
| <a name="con-fk5"></a>`FK5` | `AstroTime.t` | IAU 1976 FK5 mean equator &amp; equinox of epoch (e.g. J2000). |
| <a name="con-fk4"></a>`FK4` | `AstroTime.t` | Legacy B1950 FK4 equator &amp; equinox (including E-terms). |

### <a name="type-sky_coord"></a>`sky_coord`

```sml
type sky_coord = {
  frame : frame,
  lon : AstroConst.angle,
  lat : AstroConst.angle,
  distancePc : real option
}
```

Spherical sky position tagged with its reference [`frame`](#type-frame) and optional distance in parsecs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sky_coord.frame"></a>`frame` | `frame` |  |
| <a name="fld-sky_coord.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-sky_coord.lat"></a>`lat` | `AstroConst.angle` |  |
| <a name="fld-sky_coord.distancepc"></a>`distancePc` | `real option` |  |

### <a name="type-catalog_star"></a>`catalog_star`

```sml
type catalog_star = {
  ra : AstroConst.angle,
  dec : AstroConst.angle,
  pmRaCosDecMasYr : real,
  pmDecMasYr : real,
  parallaxMas : real,
  radialVelKmS : real,
  epoch : AstroTime.t
}
```

6D astrometric catalog star record matching Hipparcos / Gaia / SOFA `iauPmsafe`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-catalog_star.ra"></a>`ra` | `AstroConst.angle` |  |
| <a name="fld-catalog_star.dec"></a>`dec` | `AstroConst.angle` |  |
| <a name="fld-catalog_star.pmracosdecmasyr"></a>`pmRaCosDecMasYr` | `real` | Proper motion in RA \* cos(Dec) in mas/yr. |
| <a name="fld-catalog_star.pmdecmasyr"></a>`pmDecMasYr` | `real` | Proper motion in Dec in mas/yr. |
| <a name="fld-catalog_star.parallaxmas"></a>`parallaxMas` | `real` | Trigonometric parallax in mas (`0.0` if unknown). |
| <a name="fld-catalog_star.radialvelkms"></a>`radialVelKmS` | `real` | Barycentric radial velocity in km/s (`+` receding). |
| <a name="fld-catalog_star.epoch"></a>`epoch` | `AstroTime.t` | Catalog reference epoch (e.g. `J2000.0` or Gaia `J2016.0`). |

### <a name="type-observed_place"></a>`observed_place`

```sml
type observed_place = {
  azimuth : AstroConst.angle,
  altitude : AstroConst.angle,
  zenithDist : AstroConst.angle,
  hourAngle : AstroConst.angle,
  observedDec : AstroConst.angle,
  observedRa : AstroConst.angle,
  cirsRa : AstroConst.angle,
  cirsDec : AstroConst.angle
}
```

Complete astrometric reduction output from ICRS catalog star to observed AltAz/CIRS.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-observed_place.azimuth"></a>`azimuth` | `AstroConst.angle` | Observed azimuth (N=0, E=90). |
| <a name="fld-observed_place.altitude"></a>`altitude` | `AstroConst.angle` | Observed refracted altitude (`90 deg - zenithDist`). |
| <a name="fld-observed_place.zenithdist"></a>`zenithDist` | `AstroConst.angle` | Observed refracted zenith distance. |
| <a name="fld-observed_place.hourangle"></a>`hourAngle` | `AstroConst.angle` | Local hour angle. |
| <a name="fld-observed_place.observeddec"></a>`observedDec` | `AstroConst.angle` | Observed topocentric declination. |
| <a name="fld-observed_place.observedra"></a>`observedRa` | `AstroConst.angle` | Observed topocentric right ascension (CIO-based). |
| <a name="fld-observed_place.cirsra"></a>`cirsRa` | `AstroConst.angle` | Geocentric CIRS right ascension. |
| <a name="fld-observed_place.cirsdec"></a>`cirsDec` | `AstroConst.angle` | Geocentric CIRS declination. |

## Default Weather &amp; Observer Locations

### <a name="val-vacuumweather"></a>`vacuumWeather`

```sml
val vacuumWeather : weather
```

Vacuum weather (`pressureHpa = 0.0`, disables atmospheric refraction).

### <a name="val-standardweather"></a>`standardWeather`

```sml
val standardWeather : weather
```

Standard optical observing weather (`1013.25 hPa`, `10 C`, `50% RH`, `0.55 um`).

### <a name="val-makelocation"></a>`makeLocation`

```sml
val makeLocation : {lonDeg : real, latDeg : real, heightM : real} -> earth_location
```

`makeLocation {lonDeg, latDeg, heightM}` builds a WGS84 [`earth_location`](#type-earth_location).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makelocation.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-makelocation.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-makelocation.heightm"></a>`heightM` | `real` |  |

### <a name="val-defaultobscontext"></a>`defaultObsContext`

```sml
val defaultObsContext : AstroTime.t -> obs_context
```

`defaultObsContext tm` constructs an observation context at `tm` with [`Iau2006_2000A`](#con-iau2006_2000a) and [`standardWeather`](#val-standardweather).

### <a name="val-geodetictoitrs"></a>`geodeticToItrs`

```sml
val geodeticToItrs : earth_location -> AstroConst.vec3
```

`geodeticToItrs loc` converts geodetic `loc` to geocentric ITRS Cartesian meters (SOFA `iauGd2gc`).

### <a name="val-itrstogeodetic"></a>`itrsToGeodetic`

```sml
val itrsToGeodetic : ellipsoid * AstroConst.vec3 -> earth_location
```

`itrsToGeodetic (ellip, xyzM)` converts geocentric ITRS Cartesian meters to geodetic [`earth_location`](#type-earth_location) (SOFA `iauGc2gd`).

## IAU 2006/2000A Precession, Nutation &amp; Bias Matrices

### <a name="val-nutation"></a>`nutation`

```sml
val nutation : nutation_model * AstroTime.t -> {dPsi : AstroConst.angle, dEps : AstroConst.angle}
```

`nutation (model, tt)` computes nutation in longitude and obliquity `{dPsi, dEps}` (SOFA `iauNut00a`/`iauNut00b`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nutation.dpsi"></a>`dPsi` | `AstroConst.angle` |  |
| <a name="fld-nutation.deps"></a>`dEps` | `AstroConst.angle` |  |

### <a name="val-meanobliquity06"></a>`meanObliquity06`

```sml
val meanObliquity06 : AstroTime.t -> AstroConst.angle
```

`meanObliquity06 tt` returns IAU 2006 mean obliquity of the ecliptic (SOFA `iauObl06`).

### <a name="val-cipxy"></a>`cipXY`

```sml
val cipXY : nutation_model * AstroTime.t -> {x : real, y : real, s : real}
```

`cipXY (model, tt)` returns Celestial Intermediate Pole coordinates `{x, y}` and CIO locator `s` (SOFA `iauXys06a`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cipxy.x"></a>`x` | `real` |  |
| <a name="fld-cipxy.y"></a>`y` | `real` |  |
| <a name="fld-cipxy.s"></a>`s` | `real` |  |

### <a name="val-c2imatrix"></a>`c2iMatrix`

```sml
val c2iMatrix : obs_context -> AstroConst.mat3
```

`c2iMatrix ctx` computes the GCRS-to-CIRS matrix `C` including optional IERS `(dX, dY)` offsets (SOFA `iauC2i06a`).

### <a name="val-c2tmatrix"></a>`c2tMatrix`

```sml
val c2tMatrix : obs_context -> AstroConst.mat3
```

`c2tMatrix ctx` computes the full GCRS-to-ITRS celestial-to-terrestrial rotation matrix (SOFA `iauC2t06a`).

### <a name="val-icrstogalacticmatrix"></a>`icrsToGalacticMatrix`

```sml
val icrsToGalacticMatrix : AstroConst.mat3
```

[`icrsToGalacticMatrix`](#val-icrstogalacticmatrix) is the exact IAU/Hipparcos/ERFA `ICRS -> Galactic` 3x3 rotation matrix.

### <a name="val-galactictosupergalacticmatrix"></a>`galacticToSupergalacticMatrix`

```sml
val galacticToSupergalacticMatrix : AstroConst.mat3
```

[`galacticToSupergalacticMatrix`](#val-galactictosupergalacticmatrix) is the de Vaucouleurs `Galactic -> Supergalactic` 3x3 rotation matrix.

## Sky Coordinates, Space Motion &amp; Frame Transforms

### <a name="val-icrsdeg"></a>`icrsDeg`

```sml
val icrsDeg : real * real -> sky_coord
```

`icrsDeg (raDeg, decDeg)` builds an [`ICRS`](#con-icrs) [`sky_coord`](#type-sky_coord) from degrees.

### <a name="val-transform"></a>`transform`

```sml
val transform : obs_context -> frame -> sky_coord -> sky_coord
```

`transform ctx targetFrame coord` transforms `coord` from its frame to `targetFrame`.

### <a name="val-propagatespacemotion"></a>`propagateSpaceMotion`

```sml
val propagateSpaceMotion : catalog_star * AstroTime.t -> catalog_star
```

`propagateSpaceMotion (star, targetEpoch)` propagates a 6D catalog star to `targetEpoch` (SOFA `iauPmsafe`).

### <a name="val-catalogtoobserved"></a>`catalogToObserved`

```sml
val catalogToObserved : obs_context -> catalog_star -> observed_place
```

`catalogToObserved ctx star` runs the full ERFA `iauAtco13` chain (space motion, parallax, light deflection, aberration, CIO, refraction).

### <a name="val-observedtoicrs"></a>`observedToIcrs`

```sml
val observedToIcrs : obs_context -> {azimuth : AstroConst.angle, altitude : AstroConst.angle} -> sky_coord
```

`observedToIcrs ctx {azimuth, altitude}` inverts observed AltAz back to astrometric ICRS (SOFA `iauAtoc13`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-observedtoicrs.azimuth"></a>`azimuth` | `AstroConst.angle` |  |
| <a name="fld-observedtoicrs.altitude"></a>`altitude` | `AstroConst.angle` |  |

### <a name="val-refractionconstants"></a>`refractionConstants`

```sml
val refractionConstants : weather -> {refa : real, refb : real}
```

`refractionConstants w` returns SOFA `iauRefco` constants `{refa, refb}` in radians.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-refractionconstants.refa"></a>`refa` | `real` |  |
| <a name="fld-refractionconstants.refb"></a>`refb` | `real` |  |

### <a name="val-applyrefraction"></a>`applyRefraction`

```sml
val applyRefraction : weather * AstroConst.angle -> AstroConst.angle
```

`applyRefraction (w, trueAlt)` computes apparent refracted altitude from unrefracted `trueAlt`.

### <a name="val-removerefraction"></a>`removeRefraction`

```sml
val removeRefraction : weather * AstroConst.angle -> AstroConst.angle
```

`removeRefraction (w, appAlt)` inverts atmospheric refraction to recover unrefracted altitude.

## Spherical Geometry Helpers

### <a name="val-separation"></a>`separation`

```sml
val separation : sky_coord * sky_coord -> AstroConst.angle
```

`separation (a, b)` computes exact great-circle angular separation via the numerically stable Vincenty formula (requires matching frames).

### <a name="val-positionangle"></a>`positionAngle`

```sml
val positionAngle : sky_coord * sky_coord -> AstroConst.angle
```

`positionAngle (from, to)` returns the East-of-North position angle from `from` to `to` in `[0, 2*pi)`.

### <a name="val-offsetby"></a>`offsetBy`

```sml
val offsetBy : {origin : sky_coord, posAngle : AstroConst.angle, separation : AstroConst.angle} -> sky_coord
```

`offsetBy {origin, posAngle, separation}` steps along the great circle from `origin` by `separation` at `posAngle`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-offsetby.origin"></a>`origin` | `sky_coord` |  |
| <a name="fld-offsetby.posangle"></a>`posAngle` | `AstroConst.angle` |  |
| <a name="fld-offsetby.separation"></a>`separation` | `AstroConst.angle` |  |

---

<sub>Generated by runedoc from lib/astro/astro\_frame\_sig.sml; do not edit.</sub>
