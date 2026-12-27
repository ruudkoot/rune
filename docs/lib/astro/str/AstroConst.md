# structure AstroConst

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroConst**

|  |  |
| --- | --- |
| Signature | [`ASTRO_CONST`](../sig/ASTRO_CONST.md) |
| Status | required |
| Members | 73 |
| Tests | not listed |
| Source | [lib/astro/astro\_const.sml](../../../../lib/astro/astro_const.sml) |

## Synopsis

```sml
structure AstroConst :> ASTRO_CONST
```

IAU 2012/2015 nominal astronomical and CODATA physical constants,
sexagesimal HMS/DMS angle codecs, IAU designations, and double-precision
SOFA-compatible 3D spherical vector/matrix primitives.

## Members

What each means is on [`ASTRO_CONST`](../sig/ASTRO_CONST.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`angle`](../sig/ASTRO_CONST.md#type-angle) | *a type of its own* |
| type | [`mat3`](../sig/ASTRO_CONST.md#type-mat3) | `{r00 : real, r01 : real, r02 : real, r10 : real, r11 : real, r12 : real, r20 : real, r21 : real, r22 : real}` |
| type | [`pv3`](../sig/ASTRO_CONST.md#type-pv3) | `{pos : vec3, vel : vec3}` |
| type | [`sexagesimal`](../sig/ASTRO_CONST.md#type-sexagesimal) | `{minutes : int, negative : bool, seconds : real, units : int}` |
| type | [`vec3`](../sig/ASTRO_CONST.md#type-vec3) | `{x : real, y : real, z : real}` |
| val | [`arcmin`](../sig/ASTRO_CONST.md#val-arcmin) | `real -> angle` |
| val | [`arcsec`](../sig/ASTRO_CONST.md#val-arcsec) | `real -> angle` |
| val | [`arcsecToRad`](../sig/ASTRO_CONST.md#val-arcsectorad) | `real` |
| val | [`auMeters`](../sig/ASTRO_CONST.md#val-aumeters) | `real` |
| val | [`b1950Jd`](../sig/ASTRO_CONST.md#val-b1950jd) | `real` |
| val | [`c`](../sig/ASTRO_CONST.md#val-c) | `real` |
| val | [`deg`](../sig/ASTRO_CONST.md#val-deg) | `real -> angle` |
| val | [`degToRad`](../sig/ASTRO_CONST.md#val-degtorad) | `real` |
| val | [`earthFlatteningGrs80`](../sig/ASTRO_CONST.md#val-earthflatteninggrs80) | `real` |
| val | [`earthFlatteningWgs84`](../sig/ASTRO_CONST.md#val-earthflatteningwgs84) | `real` |
| val | [`earthRadiusWgs84`](../sig/ASTRO_CONST.md#val-earthradiuswgs84) | `real` |
| val | [`formatDms`](../sig/ASTRO_CONST.md#val-formatdms) | `{alwaysSign : bool, precision : int, sep : string} -> angle -> string` |
| val | [`formatHms`](../sig/ASTRO_CONST.md#val-formathms) | `{precision : int, sep : string} -> angle -> string` |
| val | [`formatIauDesignation`](../sig/ASTRO_CONST.md#val-formatiaudesignation) | `{dec : angle, prefix : string, ra : angle} -> string` |
| val | [`fromDms`](../sig/ASTRO_CONST.md#val-fromdms) | `sexagesimal -> angle` |
| val | [`fromHms`](../sig/ASTRO_CONST.md#val-fromhms) | `sexagesimal -> angle` |
| val | [`gmEarth`](../sig/ASTRO_CONST.md#val-gmearth) | `real` |
| val | [`gmSun`](../sig/ASTRO_CONST.md#val-gmsun) | `real` |
| val | [`gravConst`](../sig/ASTRO_CONST.md#val-gravconst) | `real` |
| val | [`hPlanck`](../sig/ASTRO_CONST.md#val-hplanck) | `real` |
| val | [`hours`](../sig/ASTRO_CONST.md#val-hours) | `real -> angle` |
| val | [`j2000Jd`](../sig/ASTRO_CONST.md#val-j2000jd) | `real` |
| val | [`julianCenturyDays`](../sig/ASTRO_CONST.md#val-juliancenturydays) | `real` |
| val | [`julianYearDays`](../sig/ASTRO_CONST.md#val-julianyeardays) | `real` |
| val | [`kBoltzmann`](../sig/ASTRO_CONST.md#val-kboltzmann) | `real` |
| val | [`lyMeters`](../sig/ASTRO_CONST.md#val-lymeters) | `real` |
| val | [`mas`](../sig/ASTRO_CONST.md#val-mas) | `real -> angle` |
| val | [`masToRad`](../sig/ASTRO_CONST.md#val-mastorad) | `real` |
| val | [`mat3Apply`](../sig/ASTRO_CONST.md#val-mat3apply) | `mat3 * vec3 -> vec3` |
| val | [`mat3ApplyPv`](../sig/ASTRO_CONST.md#val-mat3applypv) | `mat3 * pv3 -> pv3` |
| val | [`mat3Identity`](../sig/ASTRO_CONST.md#val-mat3identity) | `mat3` |
| val | [`mat3Mul`](../sig/ASTRO_CONST.md#val-mat3mul) | `mat3 * mat3 -> mat3` |
| val | [`mat3RotX`](../sig/ASTRO_CONST.md#val-mat3rotx) | `angle -> mat3` |
| val | [`mat3RotY`](../sig/ASTRO_CONST.md#val-mat3roty) | `angle -> mat3` |
| val | [`mat3RotZ`](../sig/ASTRO_CONST.md#val-mat3rotz) | `angle -> mat3` |
| val | [`mat3Transpose`](../sig/ASTRO_CONST.md#val-mat3transpose) | `mat3 -> mat3` |
| val | [`mjdOffset`](../sig/ASTRO_CONST.md#val-mjdoffset) | `real` |
| val | [`parseDms`](../sig/ASTRO_CONST.md#val-parsedms) | `string -> angle` |
| val | [`parseHms`](../sig/ASTRO_CONST.md#val-parsehms) | `string -> angle` |
| val | [`pcMeters`](../sig/ASTRO_CONST.md#val-pcmeters) | `real` |
| val | [`pi`](../sig/ASTRO_CONST.md#val-pi) | `real` |
| val | [`rad`](../sig/ASTRO_CONST.md#val-rad) | `real -> angle` |
| val | [`radToArcsec`](../sig/ASTRO_CONST.md#val-radtoarcsec) | `real` |
| val | [`radToDeg`](../sig/ASTRO_CONST.md#val-radtodeg) | `real` |
| val | [`secondsPerDay`](../sig/ASTRO_CONST.md#val-secondsperday) | `real` |
| val | [`sigmaStefan`](../sig/ASTRO_CONST.md#val-sigmastefan) | `real` |
| val | [`solarLuminosity`](../sig/ASTRO_CONST.md#val-solarluminosity) | `real` |
| val | [`solarRadius`](../sig/ASTRO_CONST.md#val-solarradius) | `real` |
| val | [`sphericalToUnit`](../sig/ASTRO_CONST.md#val-sphericaltounit) | `{lat : angle, lon : angle} -> vec3` |
| val | [`toArcsec`](../sig/ASTRO_CONST.md#val-toarcsec) | `angle -> real` |
| val | [`toDeg`](../sig/ASTRO_CONST.md#val-todeg) | `angle -> real` |
| val | [`toDms`](../sig/ASTRO_CONST.md#val-todms) | `angle -> sexagesimal` |
| val | [`toHms`](../sig/ASTRO_CONST.md#val-tohms) | `angle -> sexagesimal` |
| val | [`toHours`](../sig/ASTRO_CONST.md#val-tohours) | `angle -> real` |
| val | [`toMas`](../sig/ASTRO_CONST.md#val-tomas) | `angle -> real` |
| val | [`toRad`](../sig/ASTRO_CONST.md#val-torad) | `angle -> real` |
| val | [`twoPi`](../sig/ASTRO_CONST.md#val-twopi) | `real` |
| val | [`unitToSpherical`](../sig/ASTRO_CONST.md#val-unittospherical) | `vec3 -> {lat : angle, lon : angle}` |
| val | [`vec3`](../sig/ASTRO_CONST.md#val-vec3) | `real * real * real -> vec3` |
| val | [`vecAdd`](../sig/ASTRO_CONST.md#val-vecadd) | `vec3 * vec3 -> vec3` |
| val | [`vecCross`](../sig/ASTRO_CONST.md#val-veccross) | `vec3 * vec3 -> vec3` |
| val | [`vecDot`](../sig/ASTRO_CONST.md#val-vecdot) | `vec3 * vec3 -> real` |
| val | [`vecNorm`](../sig/ASTRO_CONST.md#val-vecnorm) | `vec3 -> real` |
| val | [`vecScale`](../sig/ASTRO_CONST.md#val-vecscale) | `real * vec3 -> vec3` |
| val | [`vecSub`](../sig/ASTRO_CONST.md#val-vecsub) | `vec3 * vec3 -> vec3` |
| val | [`vecUnit`](../sig/ASTRO_CONST.md#val-vecunit) | `vec3 -> vec3 * real` |
| val | [`wrap2Pi`](../sig/ASTRO_CONST.md#val-wrap2pi) | `angle -> angle` |
| val | [`wrapPi`](../sig/ASTRO_CONST.md#val-wrappi) | `angle -> angle` |

---

<sub>Generated by runedoc from lib/astro/astro\_const.sml; do not edit.</sub>
