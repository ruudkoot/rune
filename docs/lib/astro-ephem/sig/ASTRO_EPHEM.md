# signature ASTRO_EPHEM

[Astronomy and astrophysics ephemerides](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_EPHEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/astro/ephem/astro\_ephem\_sig.sml](../../../../lib/astro/ephem/astro_ephem_sig.sml) |

## Synopsis

```sml
signature ASTRO_EPHEM
structure AstroEphem :> ASTRO_EPHEM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroEphem`](../str/AstroEphem.md) | Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00, full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory pure-SML JPL NAIF SPICE DAF/SPK &amp; JPL DE binary readers, PCK/LSK text kernels, physical ephemerides, and observational phenomena. | [lib/astro/ephem/astro\_ephem.sml](../../../../lib/astro/ephem/astro_ephem.sml) |

Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00,
full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory
pure-SML JPL NAIF SPICE DAF/SPK &amp; JPL DE binary readers, PCK/LSK text
kernels, physical ephemerides, and observational phenomena.

## Contents

[Bodies &amp; State Vectors](#bodies--state-vectors) &middot;
[Ephemeris Providers &amp; Binary Kernels](#ephemeris-providers--binary-kernels) &middot;
[NAIF IDs &amp; Kernel I/O](#naif-ids--kernel-io) &middot;
[State Vectors, Earth Ephemeris &amp; Apparent Positions](#state-vectors-earth-ephemeris--apparent-positions) &middot;
[Observational Phenomena](#observational-phenomena) &middot;
[Barycentric &amp; Heliocentric Radial Velocity / Time Corrections](#barycentric--heliocentric-radial-velocity--time-corrections)

## Interface

<pre>
signature ASTRO_EPHEM =
sig
  datatype <a href="#type-body">body</a> =
      <a href="#con-solarsystembarycenter">SolarSystemBarycenter</a>
    | <a href="#con-mercurybarycenter">MercuryBarycenter</a>
    | <a href="#con-venusbarycenter">VenusBarycenter</a>
    | <a href="#con-earthmoonbarycenter">EarthMoonBarycenter</a>
    | <a href="#con-marsbarycenter">MarsBarycenter</a>
    | <a href="#con-jupiterbarycenter">JupiterBarycenter</a>
    | <a href="#con-saturnbarycenter">SaturnBarycenter</a>
    | <a href="#con-uranusbarycenter">UranusBarycenter</a>
    | <a href="#con-neptunebarycenter">NeptuneBarycenter</a>
    | <a href="#con-plutobarycenter">PlutoBarycenter</a>
    | <a href="#con-sun">Sun</a>
    | <a href="#con-mercury">Mercury</a>
    | <a href="#con-venus">Venus</a>
    | <a href="#con-earth">Earth</a>
    | <a href="#con-moon">Moon</a>
    | <a href="#con-mars">Mars</a>
    | <a href="#con-jupiter">Jupiter</a>
    | <a href="#con-saturn">Saturn</a>
    | <a href="#con-uranus">Uranus</a>
    | <a href="#con-neptune">Neptune</a>
    | <a href="#con-pluto">Pluto</a>
    | <a href="#con-naifid">NaifId</a> of int
  type <a href="#type-state_km">state_km</a> = {
    <a href="#fld-state_km.poskm">posKm</a> : AstroConst.vec3,
    <a href="#fld-state_km.velkms">velKmS</a> : AstroConst.vec3
  }
  datatype <a href="#type-light_time_mode">light_time_mode</a> =
      <a href="#con-geometric">Geometric</a>
    | <a href="#con-lighttime">LightTime</a>
    | <a href="#con-apparent">Apparent</a>
  type <a href="#type-spk_kernel">spk_kernel</a>
  type <a href="#type-jpl_de_kernel">jpl_de_kernel</a>
  type <a href="#type-spk_segment_info">spk_segment_info</a> = {
    <a href="#fld-spk_segment_info.targetid">targetId</a> : int,
    <a href="#fld-spk_segment_info.centerid">centerId</a> : int,
    <a href="#fld-spk_segment_info.frameid">frameId</a> : int,
    <a href="#fld-spk_segment_info.datatype">dataType</a> : int,
    <a href="#fld-spk_segment_info.startetsec">startEtSec</a> : real,
    <a href="#fld-spk_segment_info.stopetsec">stopEtSec</a> : real,
    <a href="#fld-spk_segment_info.descriptor">descriptor</a> : string
  }
  type <a href="#type-text_kernel">text_kernel</a>
  datatype <a href="#type-provider">provider</a> =
      <a href="#con-builtinepv00">BuiltInEpv00</a>
    | <a href="#con-builtinfull">BuiltInFull</a>
    | <a href="#con-spkstack">SpkStack</a> of spk_kernel list
    | <a href="#con-jplde">JplDe</a> of jpl_de_kernel
  val <a href="#val-bodytonaifid">bodyToNaifId</a> : body -&gt; int
  val <a href="#val-openspk">openSpk</a> : AstroError.limits -&gt; ByteSource.source -&gt; spk_kernel
  val <a href="#val-spksegments">spkSegments</a> : spk_kernel -&gt; spk_segment_info list
  val <a href="#val-closespk">closeSpk</a> : spk_kernel -&gt; unit
  val <a href="#val-openjplde">openJplDe</a> : AstroError.limits -&gt; ByteSource.source -&gt; jpl_de_kernel
  val <a href="#val-jpldeinfo">jplDeInfo</a> : jpl_de_kernel -&gt; {
    <a href="#fld-jpldeinfo.denumber">deNumber</a> : int,
    <a href="#fld-jpldeinfo.startjd">startJd</a> : real,
    <a href="#fld-jpldeinfo.stopjd">stopJd</a> : real,
    <a href="#fld-jpldeinfo.stepdays">stepDays</a> : real,
    <a href="#fld-jpldeinfo.aukm">auKm</a> : real,
    <a href="#fld-jpldeinfo.emrat">emrat</a> : real
  }
  val <a href="#val-closejplde">closeJplDe</a> : jpl_de_kernel -&gt; unit
  val <a href="#val-parsetextkernel">parseTextKernel</a> : AstroError.limits -&gt; string -&gt; text_kernel
  val <a href="#val-textkernelreals">textKernelReals</a> : text_kernel * string -&gt; real vector option
  val <a href="#val-textkernelstrings">textKernelStrings</a> : text_kernel * string -&gt; string vector option
  val <a href="#val-epv00">epv00</a> : AstroTime.t -&gt; {<a href="#fld-epv00.heliocentric">heliocentric</a> : AstroConst.pv3, <a href="#fld-epv00.barycentric">barycentric</a> : AstroConst.pv3}
  val <a href="#val-staterelative">stateRelative</a> : provider -&gt; {
    <a href="#fld-staterelative.target">target</a> : body,
    <a href="#fld-staterelative.observer">observer</a> : body,
    <a href="#fld-staterelative.time">time</a> : AstroTime.t,
    <a href="#fld-staterelative.mode">mode</a> : light_time_mode
  } -&gt; {state : state_km, lightTimeSec : real}
  val <a href="#val-skyposition">skyPosition</a> : provider -&gt; AstroFrame.obs_context -&gt; light_time_mode -&gt; body -&gt; {
    <a href="#fld-skyposition.coord">coord</a> : AstroFrame.sky_coord,
    <a href="#fld-skyposition.distanceau">distanceAu</a> : real,
    <a href="#fld-skyposition.lighttimesec">lightTimeSec</a> : real
  }
  type <a href="#type-physical_ephem">physical_ephem</a> = {
    <a href="#fld-physical_ephem.elongation">elongation</a> : AstroConst.angle,
    <a href="#fld-physical_ephem.phaseangle">phaseAngle</a> : AstroConst.angle,
    <a href="#fld-physical_ephem.illuminatedfraction">illuminatedFraction</a> : real,
    <a href="#fld-physical_ephem.angulardiameter">angularDiameter</a> : AstroConst.angle,
    <a href="#fld-physical_ephem.apparentmag">apparentMag</a> : real option
  }
  val <a href="#val-physicalephem">physicalEphem</a> : provider -&gt; AstroFrame.obs_context -&gt; body -&gt; physical_ephem
  datatype <a href="#type-horizon">horizon</a> =
      <a href="#con-standardrefracted">StandardRefracted</a>
    | <a href="#con-civiltwilight">CivilTwilight</a>
    | <a href="#con-nauticaltwilight">NauticalTwilight</a>
    | <a href="#con-astronomicaltwilight">AstronomicalTwilight</a>
    | <a href="#con-customaltitude">CustomAltitude</a> of AstroConst.angle
  datatype <a href="#type-event_kind">event_kind</a> = <a href="#con-rise">Rise</a> | <a href="#con-uppertransit">UpperTransit</a> | <a href="#con-set">Set</a> | <a href="#con-lowertransit">LowerTransit</a>
  type <a href="#type-rise_set_event">rise_set_event</a> = {
    <a href="#fld-rise_set_event.kind">kind</a> : event_kind,
    <a href="#fld-rise_set_event.time">time</a> : AstroTime.t,
    <a href="#fld-rise_set_event.azimuth">azimuth</a> : AstroConst.angle,
    <a href="#fld-rise_set_event.altitude">altitude</a> : AstroConst.angle
  }
  val <a href="#val-findrisesettransit">findRiseSetTransit</a> : provider -&gt; AstroFrame.obs_context -&gt; {
    <a href="#fld-findrisesettransit.body">body</a> : body,
    <a href="#fld-findrisesettransit.horizon">horizon</a> : horizon,
    <a href="#fld-findrisesettransit.start">start</a> : AstroTime.t,
    <a href="#fld-findrisesettransit.stop">stop</a> : AstroTime.t
  } -&gt; rise_set_event list
  datatype <a href="#type-moon_phase">moon_phase</a> = <a href="#con-newmoon">NewMoon</a> | <a href="#con-firstquarter">FirstQuarter</a> | <a href="#con-fullmoon">FullMoon</a> | <a href="#con-lastquarter">LastQuarter</a>
  val <a href="#val-nextmoonphase">nextMoonPhase</a> : provider -&gt; AstroTime.context -&gt; {<a href="#fld-nextmoonphase.phase">phase</a> : moon_phase, <a href="#fld-nextmoonphase.after">after</a> : AstroTime.t} -&gt; AstroTime.t
  datatype <a href="#type-eclipse_kind">eclipse_kind</a> =
      <a href="#con-solartotal">SolarTotal</a> | <a href="#con-solarannular">SolarAnnular</a> | <a href="#con-solarhybrid">SolarHybrid</a> | <a href="#con-solarpartial">SolarPartial</a>
    | <a href="#con-lunartotal">LunarTotal</a> | <a href="#con-lunarpartial">LunarPartial</a> | <a href="#con-lunarpenumbral">LunarPenumbral</a>
  type <a href="#type-eclipse_event">eclipse_event</a> = {
    <a href="#fld-eclipse_event.kind">kind</a> : eclipse_kind,
    <a href="#fld-eclipse_event.greatesttime">greatestTime</a> : AstroTime.t,
    <a href="#fld-eclipse_event.magnitude">magnitude</a> : real,
    <a href="#fld-eclipse_event.gamma">gamma</a> : real,
    <a href="#fld-eclipse_event.durationsec">durationSec</a> : real option
  }
  val <a href="#val-findeclipses">findEclipses</a> : provider -&gt; AstroTime.context -&gt; {<a href="#fld-findeclipses.start">start</a> : AstroTime.t, <a href="#fld-findeclipses.stop">stop</a> : AstroTime.t} -&gt; eclipse_event list
  val <a href="#val-barycentricvelcorr">barycentricVelCorr</a> : provider -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
  val <a href="#val-heliocentricvelcorr">heliocentricVelCorr</a> : provider -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
  val <a href="#val-barycentrictimecorr">barycentricTimeCorr</a> : provider -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
end
</pre>

## Bodies &amp; State Vectors

### <a name="type-body"></a>`body`

```sml
datatype body =
    SolarSystemBarycenter
  | MercuryBarycenter
  | VenusBarycenter
  | EarthMoonBarycenter
  | MarsBarycenter
  | JupiterBarycenter
  | SaturnBarycenter
  | UranusBarycenter
  | NeptuneBarycenter
  | PlutoBarycenter
  | Sun
  | Mercury
  | Venus
  | Earth
  | Moon
  | Mars
  | Jupiter
  | Saturn
  | Uranus
  | Neptune
  | Pluto
  | NaifId of int
```

Standard Solar System bodies with NAIF SPICE integer ID mappings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solarsystembarycenter"></a>`SolarSystemBarycenter` |  | NAIF 0 |
| <a name="con-mercurybarycenter"></a>`MercuryBarycenter` |  | NAIF 1 |
| <a name="con-venusbarycenter"></a>`VenusBarycenter` |  | NAIF 2 |
| <a name="con-earthmoonbarycenter"></a>`EarthMoonBarycenter` |  | NAIF 3 |
| <a name="con-marsbarycenter"></a>`MarsBarycenter` |  | NAIF 4 |
| <a name="con-jupiterbarycenter"></a>`JupiterBarycenter` |  | NAIF 5 |
| <a name="con-saturnbarycenter"></a>`SaturnBarycenter` |  | NAIF 6 |
| <a name="con-uranusbarycenter"></a>`UranusBarycenter` |  | NAIF 7 |
| <a name="con-neptunebarycenter"></a>`NeptuneBarycenter` |  | NAIF 8 |
| <a name="con-plutobarycenter"></a>`PlutoBarycenter` |  | NAIF 9 |
| <a name="con-sun"></a>`Sun` |  | NAIF 10 |
| <a name="con-mercury"></a>`Mercury` |  | NAIF 199 |
| <a name="con-venus"></a>`Venus` |  | NAIF 299 |
| <a name="con-earth"></a>`Earth` |  | NAIF 399 |
| <a name="con-moon"></a>`Moon` |  | NAIF 301 |
| <a name="con-mars"></a>`Mars` |  | NAIF 499 |
| <a name="con-jupiter"></a>`Jupiter` |  | NAIF 599 |
| <a name="con-saturn"></a>`Saturn` |  | NAIF 699 |
| <a name="con-uranus"></a>`Uranus` |  | NAIF 799 |
| <a name="con-neptune"></a>`Neptune` |  | NAIF 899 |
| <a name="con-pluto"></a>`Pluto` |  | NAIF 999 |
| <a name="con-naifid"></a>`NaifId` | `int` | Arbitrary NAIF SPICE integer ID (satellites, asteroids, spacecraft). |

### <a name="type-state_km"></a>`state_km`

```sml
type state_km = {
  posKm : AstroConst.vec3,
  velKmS : AstroConst.vec3
}
```

ICRF barycentric/relative Cartesian state `{posKm, velKmS}` in km and km/s.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-state_km.poskm"></a>`posKm` | `AstroConst.vec3` |  |
| <a name="fld-state_km.velkms"></a>`velKmS` | `AstroConst.vec3` |  |

### <a name="type-light_time_mode"></a>`light_time_mode`

```sml
datatype light_time_mode =
    Geometric
  | LightTime
  | Apparent
```

Aberration &amp; light-time mode matching NAIF SPICE `abcorr`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geometric"></a>`Geometric` |  | Instantaneous geometric state (no light-time or aberration). |
| <a name="con-lighttime"></a>`LightTime` |  | Astrometric position corrected for one-way light travel time (`LT`). |
| <a name="con-apparent"></a>`Apparent` |  | Full apparent place including light time and stellar aberration (`LT+S`). |

## Ephemeris Providers &amp; Binary Kernels

### <a name="type-spk_kernel"></a>`spk_kernel`

```sml
type spk_kernel
```

Open handle to an \$O(1)\$-memory random-access NAIF SPICE DAF/SPK binary file.

### <a name="type-jpl_de_kernel"></a>`jpl_de_kernel`

```sml
type jpl_de_kernel
```

Open handle to an \$O(1)\$-memory random-access JPL DE binary ephemeris (DE405-DE440).

### <a name="type-spk_segment_info"></a>`spk_segment_info`

```sml
type spk_segment_info = {
  targetId : int,
  centerId : int,
  frameId : int,
  dataType : int,
  startEtSec : real,
  stopEtSec : real,
  descriptor : string
}
```

Metadata summary of a single SPK segment inside a DAF file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spk_segment_info.targetid"></a>`targetId` | `int` |  |
| <a name="fld-spk_segment_info.centerid"></a>`centerId` | `int` |  |
| <a name="fld-spk_segment_info.frameid"></a>`frameId` | `int` |  |
| <a name="fld-spk_segment_info.datatype"></a>`dataType` | `int` | SPK Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21. |
| <a name="fld-spk_segment_info.startetsec"></a>`startEtSec` | `real` | TDB seconds past J2000.0. |
| <a name="fld-spk_segment_info.stopetsec"></a>`stopEtSec` | `real` |  |
| <a name="fld-spk_segment_info.descriptor"></a>`descriptor` | `string` |  |

### <a name="type-text_kernel"></a>`text_kernel`

```sml
type text_kernel
```

Parsed NAIF text kernel (`PCK` planetary constants or `LSK` leapseconds).

### <a name="type-provider"></a>`provider`

```sml
datatype provider =
    BuiltInEpv00
  | BuiltInFull
  | SpkStack of spk_kernel list
  | JplDe of jpl_de_kernel
```

Unified ephemeris provider combining built-in analytical series and external binary kernels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-builtinepv00"></a>`BuiltInEpv00` |  | Fast built-in ERFA `iauEpv00` Earth/Sun state (\~10 m / 0.005 mas). |
| <a name="con-builtinfull"></a>`BuiltInFull` |  | Full untruncated IMCCE VSOP87 (Mercury-Neptune) + full ELP2000-82B (Moon) + Pluto. |
| <a name="con-spkstack"></a>`SpkStack` | `spk_kernel list` | Priority-ordered list of SPICE SPK kernels with automatic center-chaining. |
| <a name="con-jplde"></a>`JplDe` | `jpl_de_kernel` | Binary JPL DE405/DE421/DE430/DE440 Chebyshev kernel. |

## NAIF IDs &amp; Kernel I/O

### <a name="val-bodytonaifid"></a>`bodyToNaifId`

```sml
val bodyToNaifId : body -> int
```

`bodyToNaifId b` returns the canonical NAIF integer ID of `b`.

### <a name="val-openspk"></a>`openSpk`

```sml
val openSpk : AstroError.limits -> ByteSource.source -> spk_kernel
```

`openSpk lim src` indexes DAF/SPK headers from `src` in \$O(1)\$ data memory without reading Chebyshev records.

### <a name="val-spksegments"></a>`spkSegments`

```sml
val spkSegments : spk_kernel -> spk_segment_info list
```

`spkSegments k` lists metadata for every SPK segment indexed in `k`.

### <a name="val-closespk"></a>`closeSpk`

```sml
val closeSpk : spk_kernel -> unit
```

`closeSpk k` releases the underlying [`ByteSource`](../../io/str/ByteSource.md) of `k` (idempotent).

### <a name="val-openjplde"></a>`openJplDe`

```sml
val openJplDe : AstroError.limits -> ByteSource.source -> jpl_de_kernel
```

`openJplDe lim src` indexes a binary JPL DE file (auto-detecting endianness, DE number, and constants).

### <a name="val-jpldeinfo"></a>`jplDeInfo`

```sml
val jplDeInfo : jpl_de_kernel -> {
  deNumber : int,
  startJd : real,
  stopJd : real,
  stepDays : real,
  auKm : real,
  emrat : real
}
```

`jplDeInfo k` returns metadata `{deNumber, startJd, stopJd, stepDays, auKm, emrat}` of `k`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jpldeinfo.denumber"></a>`deNumber` | `int` |  |
| <a name="fld-jpldeinfo.startjd"></a>`startJd` | `real` |  |
| <a name="fld-jpldeinfo.stopjd"></a>`stopJd` | `real` |  |
| <a name="fld-jpldeinfo.stepdays"></a>`stepDays` | `real` |  |
| <a name="fld-jpldeinfo.aukm"></a>`auKm` | `real` |  |
| <a name="fld-jpldeinfo.emrat"></a>`emrat` | `real` |  |

### <a name="val-closejplde"></a>`closeJplDe`

```sml
val closeJplDe : jpl_de_kernel -> unit
```

`closeJplDe k` releases the underlying [`ByteSource`](../../io/str/ByteSource.md) of `k`.

### <a name="val-parsetextkernel"></a>`parseTextKernel`

```sml
val parseTextKernel : AstroError.limits -> string -> text_kernel
```

`parseTextKernel lim text` parses a NAIF SPICE text kernel (`PCK` / `LSK` `KPL/...` `\begindata` assignments).

### <a name="val-textkernelreals"></a>`textKernelReals`

```sml
val textKernelReals : text_kernel * string -> real vector option
```

`textKernelReals (k, name)` looks up a numeric array variable in `k`.

### <a name="val-textkernelstrings"></a>`textKernelStrings`

```sml
val textKernelStrings : text_kernel * string -> string vector option
```

`textKernelStrings (k, name)` looks up a string array variable in `k`.

## State Vectors, Earth Ephemeris &amp; Apparent Positions

### <a name="val-epv00"></a>`epv00`

```sml
val epv00 : AstroTime.t -> {heliocentric : AstroConst.pv3, barycentric : AstroConst.pv3}
```

`epv00 tdb` evaluates ERFA `iauEpv00` returning `{heliocentric, barycentric}` Earth `pv3` in AU and AU/day.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-epv00.heliocentric"></a>`heliocentric` | `AstroConst.pv3` |  |
| <a name="fld-epv00.barycentric"></a>`barycentric` | `AstroConst.pv3` |  |

### <a name="val-staterelative"></a>`stateRelative`

```sml
val stateRelative : provider -> {
  target : body,
  observer : body,
  time : AstroTime.t,
  mode : light_time_mode
} -> {state : state_km, lightTimeSec : real}
```

`stateRelative prov {target, observer, time, mode}` computes the ICRF state of `target` relative to `observer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-staterelative.target"></a>`target` | `body` |  |
| <a name="fld-staterelative.observer"></a>`observer` | `body` |  |
| <a name="fld-staterelative.time"></a>`time` | `AstroTime.t` |  |
| <a name="fld-staterelative.mode"></a>`mode` | `light_time_mode` |  |

### <a name="val-skyposition"></a>`skyPosition`

```sml
val skyPosition : provider -> AstroFrame.obs_context -> light_time_mode -> body -> {
  coord : AstroFrame.sky_coord,
  distanceAu : real,
  lightTimeSec : real
}
```

`skyPosition prov obsCtx mode target` returns the sky coordinate (ICRS/GCRS or topocentric if `location` is set) and distance in AU.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skyposition.coord"></a>`coord` | `AstroFrame.sky_coord` |  |
| <a name="fld-skyposition.distanceau"></a>`distanceAu` | `real` |  |
| <a name="fld-skyposition.lighttimesec"></a>`lightTimeSec` | `real` |  |

### <a name="type-physical_ephem"></a>`physical_ephem`

```sml
type physical_ephem = {
  elongation : AstroConst.angle,
  phaseAngle : AstroConst.angle,
  illuminatedFraction : real,
  angularDiameter : AstroConst.angle,
  apparentMag : real option
}
```

Physical illumination and apparent-size data for a Solar System body.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-physical_ephem.elongation"></a>`elongation` | `AstroConst.angle` |  |
| <a name="fld-physical_ephem.phaseangle"></a>`phaseAngle` | `AstroConst.angle` |  |
| <a name="fld-physical_ephem.illuminatedfraction"></a>`illuminatedFraction` | `real` |  |
| <a name="fld-physical_ephem.angulardiameter"></a>`angularDiameter` | `AstroConst.angle` |  |
| <a name="fld-physical_ephem.apparentmag"></a>`apparentMag` | `real option` |  |

### <a name="val-physicalephem"></a>`physicalEphem`

```sml
val physicalEphem : provider -> AstroFrame.obs_context -> body -> physical_ephem
```

`physicalEphem prov obsCtx target` computes phase angle, elongation, illuminated fraction, angular diameter, and visual magnitude.

## Observational Phenomena

### <a name="type-horizon"></a>`horizon`

```sml
datatype horizon =
    StandardRefracted
  | CivilTwilight
  | NauticalTwilight
  | AstronomicalTwilight
  | CustomAltitude of AstroConst.angle
```

Horizon altitude convention for rise/set/twilight calculations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standardrefracted"></a>`StandardRefracted` |  | `-0.5667 deg` (stars/planets), `-0.8333 deg` (Sun upper limb). |
| <a name="con-civiltwilight"></a>`CivilTwilight` |  | `-6.0 deg` geometric Sun center. |
| <a name="con-nauticaltwilight"></a>`NauticalTwilight` |  | `-12.0 deg` geometric Sun center. |
| <a name="con-astronomicaltwilight"></a>`AstronomicalTwilight` |  | `-18.0 deg` geometric Sun center. |
| <a name="con-customaltitude"></a>`CustomAltitude` | `AstroConst.angle` |  |

### <a name="type-event_kind"></a>`event_kind`

```sml
datatype event_kind = Rise | UpperTransit | Set | LowerTransit
```

Rise, transit, or set event result on a searched time window.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rise"></a>`Rise` |  |  |
| <a name="con-uppertransit"></a>`UpperTransit` |  |  |
| <a name="con-set"></a>`Set` |  |  |
| <a name="con-lowertransit"></a>`LowerTransit` |  |  |

### <a name="type-rise_set_event"></a>`rise_set_event`

```sml
type rise_set_event = {
  kind : event_kind,
  time : AstroTime.t,
  azimuth : AstroConst.angle,
  altitude : AstroConst.angle
}
```

Single timestamped phenomenon event.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rise_set_event.kind"></a>`kind` | `event_kind` |  |
| <a name="fld-rise_set_event.time"></a>`time` | `AstroTime.t` |  |
| <a name="fld-rise_set_event.azimuth"></a>`azimuth` | `AstroConst.angle` |  |
| <a name="fld-rise_set_event.altitude"></a>`altitude` | `AstroConst.angle` |  |

### <a name="val-findrisesettransit"></a>`findRiseSetTransit`

```sml
val findRiseSetTransit : provider -> AstroFrame.obs_context -> {
  body : body,
  horizon : horizon,
  start : AstroTime.t,
  stop : AstroTime.t
} -> rise_set_event list
```

`findRiseSetTransit prov obsCtx {body, horizon, start, stop}` finds all rise, set, and transit instants in `[start, stop]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findrisesettransit.body"></a>`body` | `body` |  |
| <a name="fld-findrisesettransit.horizon"></a>`horizon` | `horizon` |  |
| <a name="fld-findrisesettransit.start"></a>`start` | `AstroTime.t` |  |
| <a name="fld-findrisesettransit.stop"></a>`stop` | `AstroTime.t` |  |

### <a name="type-moon_phase"></a>`moon_phase`

```sml
datatype moon_phase = NewMoon | FirstQuarter | FullMoon | LastQuarter
```

Principal lunar phase tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-newmoon"></a>`NewMoon` |  |  |
| <a name="con-firstquarter"></a>`FirstQuarter` |  |  |
| <a name="con-fullmoon"></a>`FullMoon` |  |  |
| <a name="con-lastquarter"></a>`LastQuarter` |  |  |

### <a name="val-nextmoonphase"></a>`nextMoonPhase`

```sml
val nextMoonPhase : provider -> AstroTime.context -> {phase : moon_phase, after : AstroTime.t} -> AstroTime.t
```

`nextMoonPhase prov timeCtx {phase, after}` finds the earliest instant \>= `after` of `phase`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nextmoonphase.phase"></a>`phase` | `moon_phase` |  |
| <a name="fld-nextmoonphase.after"></a>`after` | `AstroTime.t` |  |

### <a name="type-eclipse_kind"></a>`eclipse_kind`

```sml
datatype eclipse_kind =
    SolarTotal | SolarAnnular | SolarHybrid | SolarPartial
  | LunarTotal | LunarPartial | LunarPenumbral
```

Solar/lunar eclipse classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solartotal"></a>`SolarTotal` |  |  |
| <a name="con-solarannular"></a>`SolarAnnular` |  |  |
| <a name="con-solarhybrid"></a>`SolarHybrid` |  |  |
| <a name="con-solarpartial"></a>`SolarPartial` |  |  |
| <a name="con-lunartotal"></a>`LunarTotal` |  |  |
| <a name="con-lunarpartial"></a>`LunarPartial` |  |  |
| <a name="con-lunarpenumbral"></a>`LunarPenumbral` |  |  |

### <a name="type-eclipse_event"></a>`eclipse_event`

```sml
type eclipse_event = {
  kind : eclipse_kind,
  greatestTime : AstroTime.t,
  magnitude : real,
  gamma : real,
  durationSec : real option
}
```

Summary prediction for one solar or lunar eclipse.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eclipse_event.kind"></a>`kind` | `eclipse_kind` |  |
| <a name="fld-eclipse_event.greatesttime"></a>`greatestTime` | `AstroTime.t` |  |
| <a name="fld-eclipse_event.magnitude"></a>`magnitude` | `real` |  |
| <a name="fld-eclipse_event.gamma"></a>`gamma` | `real` |  |
| <a name="fld-eclipse_event.durationsec"></a>`durationSec` | `real option` |  |

### <a name="val-findeclipses"></a>`findEclipses`

```sml
val findEclipses : provider -> AstroTime.context -> {start : AstroTime.t, stop : AstroTime.t} -> eclipse_event list
```

`findEclipses prov timeCtx {start, stop}` finds all solar and lunar eclipses in `[start, stop]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findeclipses.start"></a>`start` | `AstroTime.t` |  |
| <a name="fld-findeclipses.stop"></a>`stop` | `AstroTime.t` |  |

## Barycentric &amp; Heliocentric Radial Velocity / Time Corrections

### <a name="val-barycentricvelcorr"></a>`barycentricVelCorr`

```sml
val barycentricVelCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`barycentricVelCorr prov obsCtx target` computes the observer's barycentric velocity correction (m/s) toward `target` (matching `astropy` cm/s precision).

### <a name="val-heliocentricvelcorr"></a>`heliocentricVelCorr`

```sml
val heliocentricVelCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`heliocentricVelCorr prov obsCtx target` computes the observer's heliocentric velocity correction (m/s) toward `target`.

### <a name="val-barycentrictimecorr"></a>`barycentricTimeCorr`

```sml
val barycentricTimeCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`barycentricTimeCorr prov obsCtx target` computes light-travel time offset `(BJD_TDB - JD_TDB)` in seconds toward `target`.

---

<sub>Generated by runedoc from lib/astro/ephem/astro\_ephem\_sig.sml; do not edit.</sub>
