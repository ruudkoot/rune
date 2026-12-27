# structure AstroSpec

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroSpec**

|  |  |
| --- | --- |
| Signature | [`ASTRO_SPEC`](../sig/ASTRO_SPEC.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/astro/astro\_spec.sml](../../../../lib/astro/astro_spec.sml) |

## Synopsis

```sml
structure AstroSpec :> ASTRO_SPEC
```

Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and
Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength
conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric
radial velocity corrections, airmass, and Galactic dust extinction laws.

## Members

What each means is on [`ASTRO_SPEC`](../sig/ASTRO_SPEC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`air_vac_model`](../sig/ASTRO_SPEC.md#type-air_vac_model) | `Morton2000` &#124; `Ciddor1996` |
| datatype | [`airmass_model`](../sig/ASTRO_SPEC.md#type-airmass_model) | `PlaneParallel` &#124; `KastenYoung1989` &#124; `Pickering2002` &#124; `Young1994` |
| datatype | [`doppler_convention`](../sig/ASTRO_SPEC.md#type-doppler_convention) | `DopplerOptical` &#124; `DopplerRadio` &#124; `DopplerRelativistic` |
| datatype | [`extinction_law`](../sig/ASTRO_SPEC.md#type-extinction_law) | `Ccm89` &#124; `ODonnell94` &#124; `Fitzpatrick99` &#124; `Calzetti00` |
| val | [`abMagToJy`](../sig/ASTRO_SPEC.md#val-abmagtojy) | `real -> real` |
| val | [`absoluteMag`](../sig/ASTRO_SPEC.md#val-absolutemag) | `{apparentMag : real, distancePc : real} -> real` |
| val | [`airToVac`](../sig/ASTRO_SPEC.md#val-airtovac) | `air_vac_model * real -> real` |
| val | [`airmass`](../sig/ASTRO_SPEC.md#val-airmass) | `airmass_model * AstroConst.angle -> real` |
| val | [`barycentricTimeCorrFromState`](../sig/ASTRO_SPEC.md#val-barycentrictimecorrfromstate) | `{earthBaryPosKm : {x : real, y : real, z : real}, sunBaryPosKm : {x : real, y : real, z : real}} -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`barycentricVelCorrFromState`](../sig/ASTRO_SPEC.md#val-barycentricvelcorrfromstate) | `{earthBaryState : {posKm : {x : real, y : real, z : real}, velKmS : {x : real, y : real, z : real}}} -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`dereddenFlux`](../sig/ASTRO_SPEC.md#val-dereddenflux) | `extinction_law * real * real * real -> real` |
| val | [`extinctionAv`](../sig/ASTRO_SPEC.md#val-extinctionav) | `extinction_law * real * real -> real` |
| val | [`flamToFnu`](../sig/ASTRO_SPEC.md#val-flamtofnu) | `{flamCgs : real, wavelengthAngstrom : real} -> real` |
| val | [`flamToStMag`](../sig/ASTRO_SPEC.md#val-flamtostmag) | `real -> real` |
| val | [`fnuToFlam`](../sig/ASTRO_SPEC.md#val-fnutoflam) | `{fnuCgs : real, wavelengthAngstrom : real} -> real` |
| val | [`heliocentricVelCorrFromState`](../sig/ASTRO_SPEC.md#val-heliocentricvelcorrfromstate) | `{earthHelioState : {posKm : {x : real, y : real, z : real}, velKmS : {x : real, y : real, z : real}}} -> {location : {ellipsoid : AstroFrame.ellipsoid, heightM : real, lat : AstroConst.angle, lon : AstroConst.angle} option, nutation : AstroFrame.nutation_model, time : AstroTime.t, timeCtx : {eopFallback : AstroTime.eop_fallback, eopTable : AstroTime.eop_table, leapTable : DateTime.leap_table}, weather : {pressureHpa : real, relHumidity : real, tempC : real, wavelengthUm : real}} -> {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle} -> real` |
| val | [`jyToAbMag`](../sig/ASTRO_SPEC.md#val-jytoabmag) | `real -> real` |
| val | [`luptonAsinhMag`](../sig/ASTRO_SPEC.md#val-luptonasinhmag) | `{f0 : real, flux : real, softeningB : real} -> real` |
| val | [`planckBlambda`](../sig/ASTRO_SPEC.md#val-planckblambda) | `{tempK : real, wavelengthM : real} -> real` |
| val | [`planckBnu`](../sig/ASTRO_SPEC.md#val-planckbnu) | `{freqHz : real, tempK : real} -> real` |
| val | [`redshiftToVelocity`](../sig/ASTRO_SPEC.md#val-redshifttovelocity) | `doppler_convention * real -> real` |
| val | [`stMagToFlam`](../sig/ASTRO_SPEC.md#val-stmagtoflam) | `real -> real` |
| val | [`stefanBoltzmannFlux`](../sig/ASTRO_SPEC.md#val-stefanboltzmannflux) | `real -> real` |
| val | [`vacToAir`](../sig/ASTRO_SPEC.md#val-vactoair) | `air_vac_model * real -> real` |
| val | [`velocityToRedshift`](../sig/ASTRO_SPEC.md#val-velocitytoredshift) | `doppler_convention * real -> real` |
| val | [`wienPeakWavelengthM`](../sig/ASTRO_SPEC.md#val-wienpeakwavelengthm) | `real -> real` |

---

<sub>Generated by runedoc from lib/astro/astro\_spec.sml; do not edit.</sub>
