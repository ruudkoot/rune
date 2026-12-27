# signature ASTRO_CONST

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_CONST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 73 of 73 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_const\_sig.sml](../../../../lib/astro/astro_const_sig.sml) |

## Synopsis

```sml
signature ASTRO_CONST
structure AstroConst :> ASTRO_CONST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroConst`](../str/AstroConst.md) | IAU 2012/2015 nominal astronomical and CODATA physical constants, sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision SOFA-compatible 3D spherical vector/matrix primitives. | [lib/astro/astro\_const.sml](../../../../lib/astro/astro_const.sml) |

IAU 2012/2015 nominal astronomical and CODATA physical constants,
sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision
SOFA-compatible 3D spherical vector/matrix primitives.

## Contents

[Mathematical &amp; Angular Constants](#mathematical--angular-constants) &middot;
[IAU 2012 / 2015 Nominal &amp; CODATA Physical Constants (SI)](#iau-2012--2015-nominal--codata-physical-constants-si) &middot;
[Angles &amp; Sexagesimal Formatting](#angles--sexagesimal-formatting) &middot;
[SOFA-Compatible 3D Vectors, Position-Velocity Pairs &amp; 3x3 Matrices](#sofa-compatible-3d-vectors-position-velocity-pairs--3x3-matrices)

## Interface

<pre>
signature ASTRO_CONST =
sig
  val <a href="#val-pi">pi</a> : real
  val <a href="#val-twopi">twoPi</a> : real
  val <a href="#val-degtorad">degToRad</a> : real
  val <a href="#val-radtodeg">radToDeg</a> : real
  val <a href="#val-arcsectorad">arcsecToRad</a> : real
  val <a href="#val-radtoarcsec">radToArcsec</a> : real
  val <a href="#val-mastorad">masToRad</a> : real
  val <a href="#val-c">c</a> : real
  val <a href="#val-aumeters">auMeters</a> : real
  val <a href="#val-pcmeters">pcMeters</a> : real
  val <a href="#val-lymeters">lyMeters</a> : real
  val <a href="#val-gmsun">gmSun</a> : real
  val <a href="#val-gmearth">gmEarth</a> : real
  val <a href="#val-solarradius">solarRadius</a> : real
  val <a href="#val-solarluminosity">solarLuminosity</a> : real
  val <a href="#val-gravconst">gravConst</a> : real
  val <a href="#val-hplanck">hPlanck</a> : real
  val <a href="#val-kboltzmann">kBoltzmann</a> : real
  val <a href="#val-sigmastefan">sigmaStefan</a> : real
  val <a href="#val-earthradiuswgs84">earthRadiusWgs84</a> : real
  val <a href="#val-earthflatteningwgs84">earthFlatteningWgs84</a> : real
  val <a href="#val-earthflatteninggrs80">earthFlatteningGrs80</a> : real
  val <a href="#val-j2000jd">j2000Jd</a> : real
  val <a href="#val-mjdoffset">mjdOffset</a> : real
  val <a href="#val-b1950jd">b1950Jd</a> : real
  val <a href="#val-julianyeardays">julianYearDays</a> : real
  val <a href="#val-juliancenturydays">julianCenturyDays</a> : real
  val <a href="#val-secondsperday">secondsPerDay</a> : real
  type <a href="#type-angle">angle</a>
  type <a href="#type-sexagesimal">sexagesimal</a> = {
    <a href="#fld-sexagesimal.negative">negative</a> : bool,
    <a href="#fld-sexagesimal.units">units</a> : int,
    <a href="#fld-sexagesimal.minutes">minutes</a> : int,
    <a href="#fld-sexagesimal.seconds">seconds</a> : real
  }
  val <a href="#val-rad">rad</a> : real -&gt; angle
  val <a href="#val-deg">deg</a> : real -&gt; angle
  val <a href="#val-arcmin">arcmin</a> : real -&gt; angle
  val <a href="#val-arcsec">arcsec</a> : real -&gt; angle
  val <a href="#val-mas">mas</a> : real -&gt; angle
  val <a href="#val-hours">hours</a> : real -&gt; angle
  val <a href="#val-fromdms">fromDms</a> : sexagesimal -&gt; angle
  val <a href="#val-fromhms">fromHms</a> : sexagesimal -&gt; angle
  val <a href="#val-torad">toRad</a> : angle -&gt; real
  val <a href="#val-todeg">toDeg</a> : angle -&gt; real
  val <a href="#val-toarcsec">toArcsec</a> : angle -&gt; real
  val <a href="#val-tomas">toMas</a> : angle -&gt; real
  val <a href="#val-tohours">toHours</a> : angle -&gt; real
  val <a href="#val-todms">toDms</a> : angle -&gt; sexagesimal
  val <a href="#val-tohms">toHms</a> : angle -&gt; sexagesimal
  val <a href="#val-wrap2pi">wrap2Pi</a> : angle -&gt; angle
  val <a href="#val-wrappi">wrapPi</a> : angle -&gt; angle
  val <a href="#val-parsedms">parseDms</a> : string -&gt; angle
  val <a href="#val-parsehms">parseHms</a> : string -&gt; angle
  val <a href="#val-formatdms">formatDms</a> : {<a href="#fld-formatdms.precision">precision</a> : int, <a href="#fld-formatdms.sep">sep</a> : string, <a href="#fld-formatdms.alwayssign">alwaysSign</a> : bool} -&gt; angle -&gt; string
  val <a href="#val-formathms">formatHms</a> : {<a href="#fld-formathms.precision">precision</a> : int, <a href="#fld-formathms.sep">sep</a> : string} -&gt; angle -&gt; string
  val <a href="#val-formatiaudesignation">formatIauDesignation</a> : {<a href="#fld-formatiaudesignation.prefix">prefix</a> : string, <a href="#fld-formatiaudesignation.ra">ra</a> : angle, <a href="#fld-formatiaudesignation.dec">dec</a> : angle} -&gt; string
  type <a href="#type-vec3">vec3</a> = {<a href="#fld-vec3.x">x</a> : real, <a href="#fld-vec3.y">y</a> : real, <a href="#fld-vec3.z">z</a> : real}
  type <a href="#type-pv3">pv3</a> = {<a href="#fld-pv3.pos">pos</a> : vec3, <a href="#fld-pv3.vel">vel</a> : vec3}
  type <a href="#type-mat3">mat3</a> = {
    <a href="#fld-mat3.r00">r00</a> : real, <a href="#fld-mat3.r01">r01</a> : real, <a href="#fld-mat3.r02">r02</a> : real,
    <a href="#fld-mat3.r10">r10</a> : real, <a href="#fld-mat3.r11">r11</a> : real, <a href="#fld-mat3.r12">r12</a> : real,
    <a href="#fld-mat3.r20">r20</a> : real, <a href="#fld-mat3.r21">r21</a> : real, <a href="#fld-mat3.r22">r22</a> : real
  }
  val <a href="#val-vec3">vec3</a> : real * real * real -&gt; vec3
  val <a href="#val-vecadd">vecAdd</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-vecsub">vecSub</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-vecscale">vecScale</a> : real * vec3 -&gt; vec3
  val <a href="#val-vecdot">vecDot</a> : vec3 * vec3 -&gt; real
  val <a href="#val-veccross">vecCross</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-vecnorm">vecNorm</a> : vec3 -&gt; real
  val <a href="#val-vecunit">vecUnit</a> : vec3 -&gt; vec3 * real
  val <a href="#val-sphericaltounit">sphericalToUnit</a> : {<a href="#fld-sphericaltounit.lon">lon</a> : angle, <a href="#fld-sphericaltounit.lat">lat</a> : angle} -&gt; vec3
  val <a href="#val-unittospherical">unitToSpherical</a> : vec3 -&gt; {<a href="#fld-unittospherical.lon">lon</a> : angle, <a href="#fld-unittospherical.lat">lat</a> : angle}
  val <a href="#val-mat3identity">mat3Identity</a> : mat3
  val <a href="#val-mat3rotx">mat3RotX</a> : angle -&gt; mat3
  val <a href="#val-mat3roty">mat3RotY</a> : angle -&gt; mat3
  val <a href="#val-mat3rotz">mat3RotZ</a> : angle -&gt; mat3
  val <a href="#val-mat3mul">mat3Mul</a> : mat3 * mat3 -&gt; mat3
  val <a href="#val-mat3transpose">mat3Transpose</a> : mat3 -&gt; mat3
  val <a href="#val-mat3apply">mat3Apply</a> : mat3 * vec3 -&gt; vec3
  val <a href="#val-mat3applypv">mat3ApplyPv</a> : mat3 * pv3 -&gt; pv3
end
</pre>

## Mathematical &amp; Angular Constants

### <a name="val-pi"></a>`pi`

```sml
val pi : real
```

Mathematical constant pi.

### <a name="val-twopi"></a>`twoPi`

```sml
val twoPi : real
```

Two times pi (`2 * pi` radians = 360 degrees).

### <a name="val-degtorad"></a>`degToRad`

```sml
val degToRad : real
```

Radians per degree (`pi / 180`).

### <a name="val-radtodeg"></a>`radToDeg`

```sml
val radToDeg : real
```

Degrees per radian (`180 / pi`).

### <a name="val-arcsectorad"></a>`arcsecToRad`

```sml
val arcsecToRad : real
```

Radians per arcsecond (`pi / 648000`).

### <a name="val-radtoarcsec"></a>`radToArcsec`

```sml
val radToArcsec : real
```

Arcseconds per radian (`648000 / pi`).

### <a name="val-mastorad"></a>`masToRad`

```sml
val masToRad : real
```

Radians per milliarcsecond (`arcsecToRad / 1000`).

## IAU 2012 / 2015 Nominal &amp; CODATA Physical Constants (SI)

### <a name="val-c"></a>`c`

```sml
val c : real
```

Exact speed of light in vacuum (`299792458.0 m/s`).

### <a name="val-aumeters"></a>`auMeters`

```sml
val auMeters : real
```

Exact IAU 2012 Astronomical Unit (`149597870700.0 m`).

### <a name="val-pcmeters"></a>`pcMeters`

```sml
val pcMeters : real
```

Exact parsec (`648000 / pi * auMeters` m).

### <a name="val-lymeters"></a>`lyMeters`

```sml
val lyMeters : real
```

Exact Julian light-year (`c * 365.25 * 86400` m).

### <a name="val-gmsun"></a>`gmSun`

```sml
val gmSun : real
```

IAU 2015 nominal solar mass parameter `GM_sun` (`1.3271244e20 m^3/s^2`).

### <a name="val-gmearth"></a>`gmEarth`

```sml
val gmEarth : real
```

IAU 2015 nominal terrestrial mass parameter `GM_earth` (`3.986004e14 m^3/s^2`).

### <a name="val-solarradius"></a>`solarRadius`

```sml
val solarRadius : real
```

IAU 2015 nominal solar equatorial radius (`6.957e8 m`).

### <a name="val-solarluminosity"></a>`solarLuminosity`

```sml
val solarLuminosity : real
```

IAU 2015 nominal solar luminosity (`3.828e26 W`).

### <a name="val-gravconst"></a>`gravConst`

```sml
val gravConst : real
```

CODATA gravitational constant `G` (`6.67430e-11 m^3/(kg*s^2)`).

### <a name="val-hplanck"></a>`hPlanck`

```sml
val hPlanck : real
```

Exact Planck constant `h` (`6.62607015e-34 J*s`).

### <a name="val-kboltzmann"></a>`kBoltzmann`

```sml
val kBoltzmann : real
```

Exact Boltzmann constant `k_B` (`1.380649e-23 J/K`).

### <a name="val-sigmastefan"></a>`sigmaStefan`

```sml
val sigmaStefan : real
```

Stefan-Boltzmann constant `sigma` (`5.670374419e-8 W/(m^2*K^4)`).

### <a name="val-earthradiuswgs84"></a>`earthRadiusWgs84`

```sml
val earthRadiusWgs84 : real
```

WGS84 Earth equatorial radius `a` (`6378137.0 m`).

### <a name="val-earthflatteningwgs84"></a>`earthFlatteningWgs84`

```sml
val earthFlatteningWgs84 : real
```

WGS84 Earth flattening `f` (`1.0 / 298.257223563`).

### <a name="val-earthflatteninggrs80"></a>`earthFlatteningGrs80`

```sml
val earthFlatteningGrs80 : real
```

GRS80 Earth flattening `f` (`1.0 / 298.257222101`).

### <a name="val-j2000jd"></a>`j2000Jd`

```sml
val j2000Jd : real
```

Standard J2000.0 epoch Julian Date (`2451545.0`).

### <a name="val-mjdoffset"></a>`mjdOffset`

```sml
val mjdOffset : real
```

Offset between Julian Date and Modified Julian Date (`2400000.5`).

### <a name="val-b1950jd"></a>`b1950Jd`

```sml
val b1950Jd : real
```

Standard Besselian B1950.0 epoch Julian Date (`2433282.42345905`).

### <a name="val-julianyeardays"></a>`julianYearDays`

```sml
val julianYearDays : real
```

Exact length of one Julian year in days (`365.25`).

### <a name="val-juliancenturydays"></a>`julianCenturyDays`

```sml
val julianCenturyDays : real
```

Exact length of one Julian century in days (`36525.0`).

### <a name="val-secondsperday"></a>`secondsPerDay`

```sml
val secondsPerDay : real
```

Exact length of one SI day in seconds (`86400.0`).

## Angles &amp; Sexagesimal Formatting

### <a name="type-angle"></a>`angle`

```sml
type angle
```

Opaque finite angle stored canonically in radians.

### <a name="type-sexagesimal"></a>`sexagesimal`

```sml
type sexagesimal = {
  negative : bool,
  units : int,
  minutes : int,
  seconds : real
}
```

Signed sexagesimal components `{negative, units, minutes, seconds}` (hours or degrees).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sexagesimal.negative"></a>`negative` | `bool` |  |
| <a name="fld-sexagesimal.units"></a>`units` | `int` |  |
| <a name="fld-sexagesimal.minutes"></a>`minutes` | `int` |  |
| <a name="fld-sexagesimal.seconds"></a>`seconds` | `real` |  |

### <a name="val-rad"></a>`rad`

```sml
val rad : real -> angle
```

`rad r` constructs an angle from `r` radians; raises [`AstroError`](../str/AstroError.md) (`InvalidArgument`) if non-finite.

### <a name="val-deg"></a>`deg`

```sml
val deg : real -> angle
```

`deg d` constructs an angle from `d` degrees.

### <a name="val-arcmin"></a>`arcmin`

```sml
val arcmin : real -> angle
```

`arcmin m` constructs an angle from `m` arcminutes.

### <a name="val-arcsec"></a>`arcsec`

```sml
val arcsec : real -> angle
```

`arcsec s` constructs an angle from `s` arcseconds.

### <a name="val-mas"></a>`mas`

```sml
val mas : real -> angle
```

`mas m` constructs an angle from `m` milliarcseconds.

### <a name="val-hours"></a>`hours`

```sml
val hours : real -> angle
```

`hours h` constructs an angle from `h` right-ascension hours (`15` degrees per hour).

### <a name="val-fromdms"></a>`fromDms`

```sml
val fromDms : sexagesimal -> angle
```

`fromDms s` constructs an angle from signed degree-minute-second sexagesimal components.

### <a name="val-fromhms"></a>`fromHms`

```sml
val fromHms : sexagesimal -> angle
```

`fromHms s` constructs an angle from signed hour-minute-second sexagesimal components.

### <a name="val-torad"></a>`toRad`

```sml
val toRad : angle -> real
```

`toRad a` returns `a` in radians.

### <a name="val-todeg"></a>`toDeg`

```sml
val toDeg : angle -> real
```

`toDeg a` returns `a` in degrees.

### <a name="val-toarcsec"></a>`toArcsec`

```sml
val toArcsec : angle -> real
```

`toArcsec a` returns `a` in arcseconds.

### <a name="val-tomas"></a>`toMas`

```sml
val toMas : angle -> real
```

`toMas a` returns `a` in milliarcseconds.

### <a name="val-tohours"></a>`toHours`

```sml
val toHours : angle -> real
```

`toHours a` returns `a` in hours (`toDeg a / 15.0`).

### <a name="val-todms"></a>`toDms`

```sml
val toDms : angle -> sexagesimal
```

`toDms a` decomposes `a` into signed degrees, arcminutes, and arcseconds.

### <a name="val-tohms"></a>`toHms`

```sml
val toHms : angle -> sexagesimal
```

`toHms a` decomposes `a` normalized into `[0, 24)` hours into hours, minutes, and seconds.

### <a name="val-wrap2pi"></a>`wrap2Pi`

```sml
val wrap2Pi : angle -> angle
```

`wrap2Pi a` normalizes `a` into `[0, 2*pi)`.

### <a name="val-wrappi"></a>`wrapPi`

```sml
val wrapPi : angle -> angle
```

`wrapPi a` normalizes `a` into `[-pi, pi)`.

### <a name="val-parsedms"></a>`parseDms`

```sml
val parseDms : string -> angle
```

`parseDms text` parses DMS text (`+12:34:56.78`, `-12d34m56.78s`, `-12 34 56.78`, or decimal degrees).

### <a name="val-parsehms"></a>`parseHms`

```sml
val parseHms : string -> angle
```

`parseHms text` parses HMS text (`12:34:56.789`, `12h34m56.789s`, `12 34 56.789`, or decimal hours).

### <a name="val-formatdms"></a>`formatDms`

```sml
val formatDms : {precision : int, sep : string, alwaysSign : bool} -> angle -> string
```

`formatDms {precision, sep, alwaysSign} a` formats `a` as DMS text (`sep = ":"` or `"dms"` or `" "`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatdms.precision"></a>`precision` | `int` |  |
| <a name="fld-formatdms.sep"></a>`sep` | `string` |  |
| <a name="fld-formatdms.alwayssign"></a>`alwaysSign` | `bool` |  |

### <a name="val-formathms"></a>`formatHms`

```sml
val formatHms : {precision : int, sep : string} -> angle -> string
```

`formatHms {precision, sep} a` formats `a` wrapped into `[0, 24h)` as HMS text.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formathms.precision"></a>`precision` | `int` |  |
| <a name="fld-formathms.sep"></a>`sep` | `string` |  |

### <a name="val-formatiaudesignation"></a>`formatIauDesignation`

```sml
val formatIauDesignation : {prefix : string, ra : angle, dec : angle} -> string
```

`formatIauDesignation {prefix, ra, dec}` formats an IAU J2000 source name (e.g. `"J123456.78-012345.6"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatiaudesignation.prefix"></a>`prefix` | `string` |  |
| <a name="fld-formatiaudesignation.ra"></a>`ra` | `angle` |  |
| <a name="fld-formatiaudesignation.dec"></a>`dec` | `angle` |  |

## SOFA-Compatible 3D Vectors, Position-Velocity Pairs &amp; 3x3 Matrices

### <a name="type-vec3"></a>`vec3`

```sml
type vec3 = {x : real, y : real, z : real}
```

3D Cartesian vector `(x, y, z)` matching SOFA `p`\-vector conventions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vec3.x"></a>`x` | `real` |  |
| <a name="fld-vec3.y"></a>`y` | `real` |  |
| <a name="fld-vec3.z"></a>`z` | `real` |  |

### <a name="type-pv3"></a>`pv3`

```sml
type pv3 = {pos : vec3, vel : vec3}
```

3D position and velocity state `{pos, vel}` matching SOFA `pv`\-vector conventions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pv3.pos"></a>`pos` | `vec3` |  |
| <a name="fld-pv3.vel"></a>`vel` | `vec3` |  |

### <a name="type-mat3"></a>`mat3`

```sml
type mat3 = {
  r00 : real, r01 : real, r02 : real,
  r10 : real, r11 : real, r12 : real,
  r20 : real, r21 : real, r22 : real
}
```

Row-major 3x3 real matrix matching SOFA `r`\-matrix conventions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mat3.r00"></a>`r00` | `real` |  |
| <a name="fld-mat3.r01"></a>`r01` | `real` |  |
| <a name="fld-mat3.r02"></a>`r02` | `real` |  |
| <a name="fld-mat3.r10"></a>`r10` | `real` |  |
| <a name="fld-mat3.r11"></a>`r11` | `real` |  |
| <a name="fld-mat3.r12"></a>`r12` | `real` |  |
| <a name="fld-mat3.r20"></a>`r20` | `real` |  |
| <a name="fld-mat3.r21"></a>`r21` | `real` |  |
| <a name="fld-mat3.r22"></a>`r22` | `real` |  |

### <a name="val-vec3"></a>`vec3`

```sml
val vec3 : real * real * real -> vec3
```

`vec3 (x, y, z)` builds `{x = x, y = y, z = z}`.

### <a name="val-vecadd"></a>`vecAdd`

```sml
val vecAdd : vec3 * vec3 -> vec3
```

`vecAdd (a, b)` returns componentwise `a + b`.

### <a name="val-vecsub"></a>`vecSub`

```sml
val vecSub : vec3 * vec3 -> vec3
```

`vecSub (a, b)` returns componentwise `a - b`.

### <a name="val-vecscale"></a>`vecScale`

```sml
val vecScale : real * vec3 -> vec3
```

`vecScale (s, v)` returns `s * v`.

### <a name="val-vecdot"></a>`vecDot`

```sml
val vecDot : vec3 * vec3 -> real
```

`vecDot (a, b)` returns the Euclidean inner product `a . b`.

### <a name="val-veccross"></a>`vecCross`

```sml
val vecCross : vec3 * vec3 -> vec3
```

`vecCross (a, b)` returns the right-handed cross product `a x b`.

### <a name="val-vecnorm"></a>`vecNorm`

```sml
val vecNorm : vec3 -> real
```

`vecNorm v` returns the overflow-safe Euclidean length `|v|`.

### <a name="val-vecunit"></a>`vecUnit`

```sml
val vecUnit : vec3 -> vec3 * real
```

`vecUnit v` returns `v / |v|` and its original norm, raising `SingularTransform` if zero.

### <a name="val-sphericaltounit"></a>`sphericalToUnit`

```sml
val sphericalToUnit : {lon : angle, lat : angle} -> vec3
```

`sphericalToUnit {lon, lat}` converts `(lon, lat)` to a unit [`vec3`](#val-vec3) (SOFA `iauS2c`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sphericaltounit.lon"></a>`lon` | `angle` |  |
| <a name="fld-sphericaltounit.lat"></a>`lat` | `angle` |  |

### <a name="val-unittospherical"></a>`unitToSpherical`

```sml
val unitToSpherical : vec3 -> {lon : angle, lat : angle}
```

`unitToSpherical v` converts `v` to `{lon, lat}` with `lon in [0, 2*pi)` (SOFA `iauC2s`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unittospherical.lon"></a>`lon` | `angle` |  |
| <a name="fld-unittospherical.lat"></a>`lat` | `angle` |  |

### <a name="val-mat3identity"></a>`mat3Identity`

```sml
val mat3Identity : mat3
```

[`mat3Identity`](#val-mat3identity) is the 3x3 identity rotation matrix.

### <a name="val-mat3rotx"></a>`mat3RotX`

```sml
val mat3RotX : angle -> mat3
```

`mat3RotX a` builds the right-handed frame rotation about the X axis by `a` (SOFA `iauRx`).

### <a name="val-mat3roty"></a>`mat3RotY`

```sml
val mat3RotY : angle -> mat3
```

`mat3RotY a` builds the right-handed frame rotation about the Y axis by `a` (SOFA `iauRy`).

### <a name="val-mat3rotz"></a>`mat3RotZ`

```sml
val mat3RotZ : angle -> mat3
```

`mat3RotZ a` builds the right-handed frame rotation about the Z axis by `a` (SOFA `iauRz`).

### <a name="val-mat3mul"></a>`mat3Mul`

```sml
val mat3Mul : mat3 * mat3 -> mat3
```

`mat3Mul (a, b)` computes matrix product `a * b`.

### <a name="val-mat3transpose"></a>`mat3Transpose`

```sml
val mat3Transpose : mat3 -> mat3
```

`mat3Transpose m` returns the transpose `m^T`.

### <a name="val-mat3apply"></a>`mat3Apply`

```sml
val mat3Apply : mat3 * vec3 -> vec3
```

`mat3Apply (m, v)` computes `m * v`.

### <a name="val-mat3applypv"></a>`mat3ApplyPv`

```sml
val mat3ApplyPv : mat3 * pv3 -> pv3
```

`mat3ApplyPv (m, pv)` applies rotation `m` to both position and velocity of `pv`.

---

<sub>Generated by runedoc from lib/astro/astro\_const\_sig.sml; do not edit.</sub>
