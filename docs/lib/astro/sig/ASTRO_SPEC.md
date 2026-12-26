# signature ASTRO_SPEC

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_SPEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_spec\_sig.sml](../../../../lib/astro/astro_spec_sig.sml) |

## Synopsis

```sml
signature ASTRO_SPEC
structure AstroSpec :> ASTRO_SPEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroSpec`](../str/AstroSpec.md) | Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric radial velocity corrections, airmass, and Galactic dust extinction laws. | [lib/astro/astro\_spec.sml](../../../../lib/astro/astro_spec.sml) |

Observational photometry and spectroscopy: AB/ST/Vega/Jansky flux and
Pogson/Lupton magnitudes, Planck blackbody radiation, air-vacuum wavelength
conversions, relativistic Doppler/redshift, cm/s barycentric and heliocentric
radial velocity corrections, airmass, and Galactic dust extinction laws.

## Contents

[Flux &amp; Magnitude Systems](#flux--magnitude-systems) &middot;
[Blackbody Radiation](#blackbody-radiation) &middot;
[Wavelength, Air/Vacuum &amp; Doppler / Radial Velocity](#wavelength-airvacuum--doppler--radial-velocity) &middot;
[Atmospheric Airmass &amp; Galactic Dust Extinction](#atmospheric-airmass--galactic-dust-extinction)

## Interface

<pre>
signature ASTRO_SPEC =
sig
  val <a href="#val-abmagtojy">abMagToJy</a> : real -&gt; real
  val <a href="#val-jytoabmag">jyToAbMag</a> : real -&gt; real
  val <a href="#val-stmagtoflam">stMagToFlam</a> : real -&gt; real
  val <a href="#val-flamtostmag">flamToStMag</a> : real -&gt; real
  val <a href="#val-fnutoflam">fnuToFlam</a> : {<a href="#fld-fnutoflam.fnucgs">fnuCgs</a> : real, <a href="#fld-fnutoflam.wavelengthangstrom">wavelengthAngstrom</a> : real} -&gt; real
  val <a href="#val-flamtofnu">flamToFnu</a> : {<a href="#fld-flamtofnu.flamcgs">flamCgs</a> : real, <a href="#fld-flamtofnu.wavelengthangstrom">wavelengthAngstrom</a> : real} -&gt; real
  val <a href="#val-luptonasinhmag">luptonAsinhMag</a> : {<a href="#fld-luptonasinhmag.flux">flux</a> : real, <a href="#fld-luptonasinhmag.f0">f0</a> : real, <a href="#fld-luptonasinhmag.softeningb">softeningB</a> : real} -&gt; real
  val <a href="#val-absolutemag">absoluteMag</a> : {<a href="#fld-absolutemag.apparentmag">apparentMag</a> : real, <a href="#fld-absolutemag.distancepc">distancePc</a> : real} -&gt; real
  val <a href="#val-planckbnu">planckBnu</a> : {<a href="#fld-planckbnu.tempk">tempK</a> : real, <a href="#fld-planckbnu.freqhz">freqHz</a> : real} -&gt; real
  val <a href="#val-planckblambda">planckBlambda</a> : {<a href="#fld-planckblambda.tempk">tempK</a> : real, <a href="#fld-planckblambda.wavelengthm">wavelengthM</a> : real} -&gt; real
  val <a href="#val-wienpeakwavelengthm">wienPeakWavelengthM</a> : real -&gt; real
  val <a href="#val-stefanboltzmannflux">stefanBoltzmannFlux</a> : real -&gt; real
  datatype <a href="#type-air_vac_model">air_vac_model</a> =
      <a href="#con-morton2000">Morton2000</a>
    | <a href="#con-ciddor1996">Ciddor1996</a>
  val <a href="#val-vactoair">vacToAir</a> : air_vac_model * real -&gt; real
  val <a href="#val-airtovac">airToVac</a> : air_vac_model * real -&gt; real
  datatype <a href="#type-doppler_convention">doppler_convention</a> =
      <a href="#con-doppleroptical">DopplerOptical</a>
    | <a href="#con-dopplerradio">DopplerRadio</a>
    | <a href="#con-dopplerrelativistic">DopplerRelativistic</a>
  val <a href="#val-redshifttovelocity">redshiftToVelocity</a> : doppler_convention * real -&gt; real
  val <a href="#val-velocitytoredshift">velocityToRedshift</a> : doppler_convention * real -&gt; real
  val <a href="#val-barycentricvelcorrfromstate">barycentricVelCorrFromState</a> : {<a href="#fld-barycentricvelcorrfromstate.earthbarystate">earthBaryState</a> : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
  val <a href="#val-heliocentricvelcorrfromstate">heliocentricVelCorrFromState</a> : {<a href="#fld-heliocentricvelcorrfromstate.earthheliostate">earthHelioState</a> : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
  val <a href="#val-barycentrictimecorrfromstate">barycentricTimeCorrFromState</a> : {<a href="#fld-barycentrictimecorrfromstate.earthbaryposkm">earthBaryPosKm</a> : AstroConst.vec3, <a href="#fld-barycentrictimecorrfromstate.sunbaryposkm">sunBaryPosKm</a> : AstroConst.vec3} -&gt; AstroFrame.obs_context -&gt; AstroFrame.sky_coord -&gt; real
  datatype <a href="#type-airmass_model">airmass_model</a> =
      <a href="#con-planeparallel">PlaneParallel</a>
    | <a href="#con-kastenyoung1989">KastenYoung1989</a>
    | <a href="#con-pickering2002">Pickering2002</a>
    | <a href="#con-young1994">Young1994</a>
  val <a href="#val-airmass">airmass</a> : airmass_model * AstroConst.angle -&gt; real
  datatype <a href="#type-extinction_law">extinction_law</a> =
      <a href="#con-ccm89">Ccm89</a> of {<a href="#fld-ccm89.rv">rv</a> : real}
    | <a href="#con-odonnell94">ODonnell94</a> of {<a href="#fld-odonnell94.rv">rv</a> : real}
    | <a href="#con-fitzpatrick99">Fitzpatrick99</a> of {<a href="#fld-fitzpatrick99.rv">rv</a> : real}
    | <a href="#con-calzetti00">Calzetti00</a> of {<a href="#fld-calzetti00.rv">rv</a> : real}
  val <a href="#val-extinctionav">extinctionAv</a> : extinction_law * real * real -&gt; real
  val <a href="#val-dereddenflux">dereddenFlux</a> : extinction_law * real * real * real -&gt; real
end
</pre>

## Flux &amp; Magnitude Systems

### <a name="val-abmagtojy"></a>`abMagToJy`

```sml
val abMagToJy : real -> real
```

`abMagToJy mag` converts AB magnitude to spectral flux density in Janskys (`3631 * 10^(-0.4 * mag)`).

### <a name="val-jytoabmag"></a>`jyToAbMag`

```sml
val jyToAbMag : real -> real
```

`jyToAbMag jy` converts spectral flux density in Janskys to AB magnitude.

### <a name="val-stmagtoflam"></a>`stMagToFlam`

```sml
val stMagToFlam : real -> real
```

`stMagToFlam mag` converts ST magnitude to `F_lambda` in `erg / (s * cm^2 * Angstrom)`.

### <a name="val-flamtostmag"></a>`flamToStMag`

```sml
val flamToStMag : real -> real
```

`flamToStMag flam` converts `F_lambda` (`erg / (s * cm^2 * Angstrom)`) to ST magnitude.

### <a name="val-fnutoflam"></a>`fnuToFlam`

```sml
val fnuToFlam : {fnuCgs : real, wavelengthAngstrom : real} -> real
```

`fnuToFlam {fnuCgs, wavelengthAngstrom}` converts `F_nu` (`erg / (s * cm^2 * Hz)`) to `F_lambda` (`erg / (s * cm^2 * Angstrom)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fnutoflam.fnucgs"></a>`fnuCgs` | `real` |  |
| <a name="fld-fnutoflam.wavelengthangstrom"></a>`wavelengthAngstrom` | `real` |  |

### <a name="val-flamtofnu"></a>`flamToFnu`

```sml
val flamToFnu : {flamCgs : real, wavelengthAngstrom : real} -> real
```

`flamToFnu {flamCgs, wavelengthAngstrom}` converts `F_lambda` to `F_nu`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flamtofnu.flamcgs"></a>`flamCgs` | `real` |  |
| <a name="fld-flamtofnu.wavelengthangstrom"></a>`wavelengthAngstrom` | `real` |  |

### <a name="val-luptonasinhmag"></a>`luptonAsinhMag`

```sml
val luptonAsinhMag : {flux : real, f0 : real, softeningB : real} -> real
```

`luptonAsinhMag {flux, f0, softeningB}` computes the SDSS/Lupton (1999) asinh magnitude `-2.5/ln(10) * (asinh(flux / (2*b*f0)) + ln(b))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-luptonasinhmag.flux"></a>`flux` | `real` |  |
| <a name="fld-luptonasinhmag.f0"></a>`f0` | `real` |  |
| <a name="fld-luptonasinhmag.softeningb"></a>`softeningB` | `real` |  |

### <a name="val-absolutemag"></a>`absoluteMag`

```sml
val absoluteMag : {apparentMag : real, distancePc : real} -> real
```

`absoluteMag {apparentMag, distancePc}` returns `M = m - 5 * log10(d / 10 pc)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-absolutemag.apparentmag"></a>`apparentMag` | `real` |  |
| <a name="fld-absolutemag.distancepc"></a>`distancePc` | `real` |  |

## Blackbody Radiation

### <a name="val-planckbnu"></a>`planckBnu`

```sml
val planckBnu : {tempK : real, freqHz : real} -> real
```

`planckBnu {tempK, freqHz}` evaluates Planck spectral radiance `B_nu(T)` in `W / (m^2 * Hz * sr)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-planckbnu.tempk"></a>`tempK` | `real` |  |
| <a name="fld-planckbnu.freqhz"></a>`freqHz` | `real` |  |

### <a name="val-planckblambda"></a>`planckBlambda`

```sml
val planckBlambda : {tempK : real, wavelengthM : real} -> real
```

`planckBlambda {tempK, wavelengthM}` evaluates Planck spectral radiance `B_lambda(T)` in `W / (m^3 * sr)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-planckblambda.tempk"></a>`tempK` | `real` |  |
| <a name="fld-planckblambda.wavelengthm"></a>`wavelengthM` | `real` |  |

### <a name="val-wienpeakwavelengthm"></a>`wienPeakWavelengthM`

```sml
val wienPeakWavelengthM : real -> real
```

`wienPeakWavelengthM tempK` returns Wien's displacement peak wavelength in meters.

### <a name="val-stefanboltzmannflux"></a>`stefanBoltzmannFlux`

```sml
val stefanBoltzmannFlux : real -> real
```

`stefanBoltzmannFlux tempK` returns bolometric surface flux `sigma * T^4` in `W / m^2`.

## Wavelength, Air/Vacuum &amp; Doppler / Radial Velocity

### <a name="type-air_vac_model"></a>`air_vac_model`

```sml
datatype air_vac_model =
    Morton2000
  | Ciddor1996
```

Air-to-vacuum index-of-refraction formula selection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-morton2000"></a>`Morton2000` |  | IAU standard Morton (2000) / Birch &amp; Downs formula. |
| <a name="con-ciddor1996"></a>`Ciddor1996` |  | High-precision Ciddor (1996) formula (200 nm - 2000 nm). |

### <a name="val-vactoair"></a>`vacToAir`

```sml
val vacToAir : air_vac_model * real -> real
```

`vacToAir (model, lambdaVacAngstrom)` converts vacuum wavelength in Angstroms to standard-air wavelength.

### <a name="val-airtovac"></a>`airToVac`

```sml
val airToVac : air_vac_model * real -> real
```

`airToVac (model, lambdaAirAngstrom)` converts standard-air wavelength in Angstroms to vacuum wavelength.

### <a name="type-doppler_convention"></a>`doppler_convention`

```sml
datatype doppler_convention =
    DopplerOptical
  | DopplerRadio
  | DopplerRelativistic
```

Doppler velocity convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-doppleroptical"></a>`DopplerOptical` |  | `v = c * (lambda - lambda0) / lambda0 = c * z`. |
| <a name="con-dopplerradio"></a>`DopplerRadio` |  | `v = c * (nu0 - nu) / nu0 = c * z / (1 + z)`. |
| <a name="con-dopplerrelativistic"></a>`DopplerRelativistic` |  | `v = c * ((1+z)^2 - 1) / ((1+z)^2 + 1)`. |

### <a name="val-redshifttovelocity"></a>`redshiftToVelocity`

```sml
val redshiftToVelocity : doppler_convention * real -> real
```

`redshiftToVelocity (conv, z)` converts spectroscopic redshift `z` to radial velocity in m/s.

### <a name="val-velocitytoredshift"></a>`velocityToRedshift`

```sml
val velocityToRedshift : doppler_convention * real -> real
```

`velocityToRedshift (conv, velMS)` converts radial velocity in m/s to redshift `z`.

### <a name="val-barycentricvelcorrfromstate"></a>`barycentricVelCorrFromState`

```sml
val barycentricVelCorrFromState : {earthBaryState : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`barycentricVelCorrFromState state obsCtx target` computes the barycentric velocity correction (m/s) toward `target` from Earth's state.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barycentricvelcorrfromstate.earthbarystate"></a>`earthBaryState` | `{posKm : AstroConst.vec3, velKmS : AstroConst.vec3}` |  |

### <a name="val-heliocentricvelcorrfromstate"></a>`heliocentricVelCorrFromState`

```sml
val heliocentricVelCorrFromState : {earthHelioState : {posKm : AstroConst.vec3, velKmS : AstroConst.vec3}} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`heliocentricVelCorrFromState state obsCtx target` computes the heliocentric velocity correction (m/s) toward `target` from Earth's state.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heliocentricvelcorrfromstate.earthheliostate"></a>`earthHelioState` | `{posKm : AstroConst.vec3, velKmS : AstroConst.vec3}` |  |

### <a name="val-barycentrictimecorrfromstate"></a>`barycentricTimeCorrFromState`

```sml
val barycentricTimeCorrFromState : {earthBaryPosKm : AstroConst.vec3, sunBaryPosKm : AstroConst.vec3} -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
```

`barycentricTimeCorrFromState state obsCtx target` computes `(BJD_TDB - JD_TDB)` in seconds toward `target` from Earth/Sun positions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barycentrictimecorrfromstate.earthbaryposkm"></a>`earthBaryPosKm` | `AstroConst.vec3` |  |
| <a name="fld-barycentrictimecorrfromstate.sunbaryposkm"></a>`sunBaryPosKm` | `AstroConst.vec3` |  |

## Atmospheric Airmass &amp; Galactic Dust Extinction

### <a name="type-airmass_model"></a>`airmass_model`

```sml
datatype airmass_model =
    PlaneParallel
  | KastenYoung1989
  | Pickering2002
  | Young1994
```

Airmass approximation model as a function of true/apparent altitude.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-planeparallel"></a>`PlaneParallel` |  | `sec(z) = 1 / sin(alt)`. |
| <a name="con-kastenyoung1989"></a>`KastenYoung1989` |  | Kasten &amp; Young (1989) spherical refracted atmosphere. |
| <a name="con-pickering2002"></a>`Pickering2002` |  | Pickering (2002) apparent-altitude formula down to horizon. |
| <a name="con-young1994"></a>`Young1994` |  | Young (1994) true zenith-distance formula. |

### <a name="val-airmass"></a>`airmass`

```sml
val airmass : airmass_model * AstroConst.angle -> real
```

`airmass (model, alt)` evaluates atmospheric airmass `X(alt)` (`>= 1.0`).

### <a name="type-extinction_law"></a>`extinction_law`

```sml
datatype extinction_law =
    Ccm89 of {rv : real}
  | ODonnell94 of {rv : real}
  | Fitzpatrick99 of {rv : real}
  | Calzetti00 of {rv : real}
```

Galactic &amp; extragalactic dust extinction law.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ccm89"></a>`Ccm89` | `{rv : real}` | Cardelli, Clayton &amp; Mathis (1989), canonical `rv = 3.1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ccm89.rv"></a>`rv` | `real` |  |
| <a name="con-odonnell94"></a>`ODonnell94` | `{rv : real}` | O'Donnell (1994) optical update to CCM89. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-odonnell94.rv"></a>`rv` | `real` |  |
| <a name="con-fitzpatrick99"></a>`Fitzpatrick99` | `{rv : real}` | Fitzpatrick (1999) UV-optical-IR cubic-spline law. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fitzpatrick99.rv"></a>`rv` | `real` |  |
| <a name="con-calzetti00"></a>`Calzetti00` | `{rv : real}` | Calzetti et al. (2000) starburst attenuation curve (`rv = 4.05`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calzetti00.rv"></a>`rv` | `real` |  |

### <a name="val-extinctionav"></a>`extinctionAv`

```sml
val extinctionAv : extinction_law * real * real -> real
```

`extinctionAv (law, av, wavelengthAngstrom)` returns extinction `A(lambda)` in magnitudes for visual extinction `A_V = av`.

### <a name="val-dereddenflux"></a>`dereddenFlux`

```sml
val dereddenFlux : extinction_law * real * real * real -> real
```

`dereddenFlux (law, ebv, wavelengthAngstrom, flux)` removes dust reddening for color excess `E(B-V) = ebv`.

---

<sub>Generated by runedoc from lib/astro/astro\_spec\_sig.sml; do not edit.</sub>
