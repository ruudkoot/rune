# structure AstroEphem

[Astronomy and astrophysics ephemerides](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroEphem**

|  |  |
| --- | --- |
| Signature | [`ASTRO_EPHEM`](../sig/ASTRO_EPHEM.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/astro/ephem/astro\_ephem.sml](../../../../lib/astro/ephem/astro_ephem.sml) |

## Synopsis

```sml
structure AstroEphem :> ASTRO_EPHEM
```

Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00,
full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory
pure-SML JPL NAIF SPICE DAF/SPK &amp; JPL DE binary readers, PCK/LSK text
kernels, physical ephemerides, and observational phenomena.

## Members

What each means is on [`ASTRO_EPHEM`](../sig/ASTRO_EPHEM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`body`](../sig/ASTRO_EPHEM.md#type-body) | `SolarSystemBarycenter` &#124; `MercuryBarycenter` &#124; `VenusBarycenter` &#124; `EarthMoonBarycenter` &#124; `MarsBarycenter` &#124; `JupiterBarycenter` &#124; `SaturnBarycenter` &#124; `UranusBarycenter` &#124; `NeptuneBarycenter` &#124; `PlutoBarycenter` &#124; `Sun` &#124; `Mercury` &#124; `Venus` &#124; `Earth` &#124; `Moon` &#124; `Mars` &#124; `Jupiter` &#124; `Saturn` &#124; `Uranus` &#124; `Neptune` &#124; `Pluto` &#124; `NaifId` |
| type | [`eclipse_event`](../sig/ASTRO_EPHEM.md#type-eclipse_event) | `{durationSec : real option, gamma : real, greatestTime : AstroTime.t, kind : eclipse_kind, magnitude : real}` |
| datatype | [`eclipse_kind`](../sig/ASTRO_EPHEM.md#type-eclipse_kind) | `SolarTotal` &#124; `SolarAnnular` &#124; `SolarHybrid` &#124; `SolarPartial` &#124; `LunarTotal` &#124; `LunarPartial` &#124; `LunarPenumbral` |
| datatype | [`event_kind`](../sig/ASTRO_EPHEM.md#type-event_kind) | `Rise` &#124; `UpperTransit` &#124; `Set` &#124; `LowerTransit` |
| datatype | [`horizon`](../sig/ASTRO_EPHEM.md#type-horizon) | `StandardRefracted` &#124; `CivilTwilight` &#124; `NauticalTwilight` &#124; `AstronomicalTwilight` &#124; `CustomAltitude` |
| type | [`jpl_de_kernel`](../sig/ASTRO_EPHEM.md#type-jpl_de_kernel) | *a type of its own* |
| datatype | [`light_time_mode`](../sig/ASTRO_EPHEM.md#type-light_time_mode) | `Geometric` &#124; `LightTime` &#124; `Apparent` |
| datatype | [`moon_phase`](../sig/ASTRO_EPHEM.md#type-moon_phase) | `NewMoon` &#124; `FirstQuarter` &#124; `FullMoon` &#124; `LastQuarter` |
| type | [`physical_ephem`](../sig/ASTRO_EPHEM.md#type-physical_ephem) | `{angularDiameter : AstroConst.angle, apparentMag : real option, elongation : AstroConst.angle, illuminatedFraction : real, phaseAngle : AstroConst.angle}` |
| datatype | [`provider`](../sig/ASTRO_EPHEM.md#type-provider) | `BuiltInEpv00` &#124; `BuiltInFull` &#124; `SpkStack` &#124; `JplDe` |
| type | [`rise_set_event`](../sig/ASTRO_EPHEM.md#type-rise_set_event) | `{altitude : AstroConst.angle, azimuth : AstroConst.angle, kind : event_kind, time : AstroTime.t}` |
| type | [`spk_kernel`](../sig/ASTRO_EPHEM.md#type-spk_kernel) | *a type of its own* |
| type | [`spk_segment_info`](../sig/ASTRO_EPHEM.md#type-spk_segment_info) | `{centerId : int, dataType : int, descriptor : string, frameId : int, startEtSec : real, stopEtSec : real, targetId : int}` |
| type | [`state_km`](../sig/ASTRO_EPHEM.md#type-state_km) | `{posKm : {x : real, y : real, z : real}, velKmS : {x : real, y : real, z : real}}` |
| type | [`text_kernel`](../sig/ASTRO_EPHEM.md#type-text_kernel) | *a type of its own* |
| val | [`barycentricTimeCorr`](../sig/ASTRO_EPHEM.md#val-barycentrictimecorr) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`barycentricVelCorr`](../sig/ASTRO_EPHEM.md#val-barycentricvelcorr) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`bodyToNaifId`](../sig/ASTRO_EPHEM.md#val-bodytonaifid) | `body -> int` |
| val | [`closeJplDe`](../sig/ASTRO_EPHEM.md#val-closejplde) | `jpl_de_kernel -> unit` |
| val | [`closeSpk`](../sig/ASTRO_EPHEM.md#val-closespk) | `spk_kernel -> unit` |
| val | [`epv00`](../sig/ASTRO_EPHEM.md#val-epv00) | `AstroTime.t -> {barycentric : {pos : {x : real, y : real, z : real}, vel : {x : real, y : real, z : real}}, heliocentric : {pos : {x : real, y : real, z : real}, vel : {x : real, y : real, z : real}}}` |
| val | [`findEclipses`](../sig/ASTRO_EPHEM.md#val-findeclipses) | `provider -> {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table} -> {start : AstroTime.t, stop : AstroTime.t} -> eclipse_event list` |
| val | [`findRiseSetTransit`](../sig/ASTRO_EPHEM.md#val-findrisesettransit) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {body : body, horizon : horizon, start : AstroTime.t, stop : AstroTime.t} -> rise_set_event list` |
| val | [`heliocentricVelCorr`](../sig/ASTRO_EPHEM.md#val-heliocentricvelcorr) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`jplDeInfo`](../sig/ASTRO_EPHEM.md#val-jpldeinfo) | `jpl_de_kernel -> {auKm : real, deNumber : int, emrat : real, startJd : real, stepDays : real, stopJd : real}` |
| val | [`nextMoonPhase`](../sig/ASTRO_EPHEM.md#val-nextmoonphase) | `provider -> {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table} -> {after : AstroTime.t, phase : moon_phase} -> AstroTime.t` |
| val | [`openJplDe`](../sig/ASTRO_EPHEM.md#val-openjplde) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> jpl_de_kernel` |
| val | [`openSpk`](../sig/ASTRO_EPHEM.md#val-openspk) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> spk_kernel` |
| val | [`parseTextKernel`](../sig/ASTRO_EPHEM.md#val-parsetextkernel) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> text_kernel` |
| val | [`physicalEphem`](../sig/ASTRO_EPHEM.md#val-physicalephem) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> body -> physical_ephem` |
| val | [`skyPosition`](../sig/ASTRO_EPHEM.md#val-skyposition) | `provider -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> light_time_mode -> body -> {coord : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}, distanceAu : real, lightTimeSec : real}` |
| val | [`spkSegments`](../sig/ASTRO_EPHEM.md#val-spksegments) | `spk_kernel -> spk_segment_info list` |
| val | [`stateRelative`](../sig/ASTRO_EPHEM.md#val-staterelative) | `provider -> {mode : light_time_mode, observer : body, target : body, time : AstroTime.t} -> {lightTimeSec : real, state : state_km}` |
| val | [`textKernelReals`](../sig/ASTRO_EPHEM.md#val-textkernelreals) | `text_kernel * string -> real vector option` |
| val | [`textKernelStrings`](../sig/ASTRO_EPHEM.md#val-textkernelstrings) | `text_kernel * string -> string vector option` |

---

<sub>Generated by runedoc from lib/astro/ephem/astro\_ephem.sml; do not edit.</sub>
