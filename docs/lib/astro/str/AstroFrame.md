# structure AstroFrame

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroFrame**

|  |  |
| --- | --- |
| Signature | [`ASTRO_FRAME`](../sig/ASTRO_FRAME.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/astro/astro\_frame.sml](../../../../lib/astro/astro_frame.sml) |

## Synopsis

```sml
structure AstroFrame :> ASTRO_FRAME
```

IAU 2006/2000A (full 1,365-term) and fast IAU 2000B (77-term) precession-
nutation, CIO-based reference frames (ICRS, GCRS, CIRS, TIRS, ITRS, HADec,
AltAz), Galactic/Supergalactic/Ecliptic/FK5/FK4 transforms, 6D space motion,
relativistic aberration &amp; light deflection, and SOFA atmospheric refraction.

## Members

What each means is on [`ASTRO_FRAME`](../sig/ASTRO_FRAME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`catalog_star`](../sig/ASTRO_FRAME.md#type-catalog_star) | `{dec : AstroConst.angle, epoch : AstroTime.t, parallaxMas : real, pmDecMasYr : real, pmRaCosDecMasYr : real, ra : AstroConst.angle, radialVelKmS : real}` |
| type | [`earth_location`](../sig/ASTRO_FRAME.md#type-earth_location) | `{ellipsoid : ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle}` |
| datatype | [`ellipsoid`](../sig/ASTRO_FRAME.md#type-ellipsoid) | `Wgs84` &#124; `Grs80` &#124; `CustomEllipsoid` |
| datatype | [`frame`](../sig/ASTRO_FRAME.md#type-frame) | `ICRS` &#124; `GCRS` &#124; `CIRS` &#124; `TIRS` &#124; `ITRS` &#124; `HADec` &#124; `AltAz` &#124; `Galactic` &#124; `Supergalactic` &#124; `GeocentricMeanEcliptic` &#124; `GeocentricTrueEcliptic` &#124; `HeliocentricMeanEcliptic` &#124; `BarycentricMeanEcliptic` &#124; `FK5` &#124; `FK4` |
| datatype | [`nutation_model`](../sig/ASTRO_FRAME.md#type-nutation_model) | `Iau2006_2000A` &#124; `Iau2006_2000B` |
| type | [`obs_context`](../sig/ASTRO_FRAME.md#type-obs_context) | `{location : earth_location option, nutation : nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : weather}` |
| type | [`observed_place`](../sig/ASTRO_FRAME.md#type-observed_place) | `{altitude : AstroConst.angle, azimuth : AstroConst.angle, cirsDec : AstroConst.angle, cirsRa : AstroConst.angle, hourAngle : AstroConst.angle, observedDec : AstroConst.angle, observedRa : AstroConst.angle, zenithDist : AstroConst.angle}` |
| type | [`sky_coord`](../sig/ASTRO_FRAME.md#type-sky_coord) | `{distancePc : real option, frame : frame, lat : AstroConst.angle, lon : AstroConst.angle}` |
| type | [`weather`](../sig/ASTRO_FRAME.md#type-weather) | `{pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}` |
| val | [`applyRefraction`](../sig/ASTRO_FRAME.md#val-applyrefraction) | `weather * AstroConst.angle -> AstroConst.angle` |
| val | [`c2iMatrix`](../sig/ASTRO_FRAME.md#val-c2imatrix) | `obs_context -> {r00 : real, r01 : real, r02 : real, r10 : real, r11 : real, r12 : real, r20 : real, r21 : real, r22 : real}` |
| val | [`c2tMatrix`](../sig/ASTRO_FRAME.md#val-c2tmatrix) | `obs_context -> {r00 : real, r01 : real, r02 : real, r10 : real, r11 : real, r12 : real, r20 : real, r21 : real, r22 : real}` |
| val | [`catalogToObserved`](../sig/ASTRO_FRAME.md#val-catalogtoobserved) | `obs_context -> catalog_star -> observed_place` |
| val | [`cipXY`](../sig/ASTRO_FRAME.md#val-cipxy) | `nutation_model * AstroTime.t -> {s : real, x : real, y : real}` |
| val | [`defaultObsContext`](../sig/ASTRO_FRAME.md#val-defaultobscontext) | `AstroTime.t -> obs_context` |
| val | [`galacticToSupergalacticMatrix`](../sig/ASTRO_FRAME.md#val-galactictosupergalacticmatrix) | `{r00 : real, r01 : real, r02 : real, r10 : real, r11 : real, r12 : real, r20 : real, r21 : real, r22 : real}` |
| val | [`geodeticToItrs`](../sig/ASTRO_FRAME.md#val-geodetictoitrs) | `earth_location -> {x : real, y : real, z : real}` |
| val | [`icrsDeg`](../sig/ASTRO_FRAME.md#val-icrsdeg) | `real * real -> sky_coord` |
| val | [`icrsToGalacticMatrix`](../sig/ASTRO_FRAME.md#val-icrstogalacticmatrix) | `{r00 : real, r01 : real, r02 : real, r10 : real, r11 : real, r12 : real, r20 : real, r21 : real, r22 : real}` |
| val | [`itrsToGeodetic`](../sig/ASTRO_FRAME.md#val-itrstogeodetic) | `ellipsoid * {x : real, y : real, z : real} -> earth_location` |
| val | [`makeLocation`](../sig/ASTRO_FRAME.md#val-makelocation) | `{heightM : real, latDeg : real, lonDeg : real} -> earth_location` |
| val | [`meanObliquity06`](../sig/ASTRO_FRAME.md#val-meanobliquity06) | `AstroTime.t -> AstroConst.angle` |
| val | [`nutation`](../sig/ASTRO_FRAME.md#val-nutation) | `nutation_model * AstroTime.t -> {dEps : AstroConst.angle, dPsi : AstroConst.angle}` |
| val | [`observedToIcrs`](../sig/ASTRO_FRAME.md#val-observedtoicrs) | `obs_context -> {altitude : AstroConst.angle, azimuth : AstroConst.angle} -> sky_coord` |
| val | [`offsetBy`](../sig/ASTRO_FRAME.md#val-offsetby) | `{origin : sky_coord, posAngle : AstroConst.angle, separation : AstroConst.angle} -> sky_coord` |
| val | [`positionAngle`](../sig/ASTRO_FRAME.md#val-positionangle) | `sky_coord * sky_coord -> AstroConst.angle` |
| val | [`propagateSpaceMotion`](../sig/ASTRO_FRAME.md#val-propagatespacemotion) | `catalog_star * AstroTime.t -> catalog_star` |
| val | [`refractionConstants`](../sig/ASTRO_FRAME.md#val-refractionconstants) | `weather -> {refa : real, refb : real}` |
| val | [`removeRefraction`](../sig/ASTRO_FRAME.md#val-removerefraction) | `weather * AstroConst.angle -> AstroConst.angle` |
| val | [`separation`](../sig/ASTRO_FRAME.md#val-separation) | `sky_coord * sky_coord -> AstroConst.angle` |
| val | [`standardWeather`](../sig/ASTRO_FRAME.md#val-standardweather) | `weather` |
| val | [`transform`](../sig/ASTRO_FRAME.md#val-transform) | `obs_context -> frame -> sky_coord -> sky_coord` |
| val | [`vacuumWeather`](../sig/ASTRO_FRAME.md#val-vacuumweather) | `weather` |

---

<sub>Generated by runedoc from lib/astro/astro\_frame.sml; do not edit.</sub>
