# signature ASTRO_COSMO

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_COSMO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_cosmo\_sig.sml](../../../../lib/astro/astro_cosmo_sig.sml) |

## Synopsis

```sml
signature ASTRO_COSMO
structure AstroCosmo :> ASTRO_COSMO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroCosmo`](../str/AstroCosmo.md) | Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`, `FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter distances, lookback time, age, volume elements, and inverse [`zAtValue`](#val-zatvalue). | [lib/astro/astro\_cosmo.sml](../../../../lib/astro/astro_cosmo.sml) |

Flat, open, and closed FLRW cosmological models (`FlatLambdaCDM`, `LambdaCDM`,
`FlatwCDM`, `wCDM`, `Flatw0waCDM`, `w0waCDM`), relativistic radiation and
neutrinos, standard Planck/WMAP presets, comoving/luminosity/angular-diameter
distances, lookback time, age, volume elements, and inverse [`zAtValue`](#val-zatvalue).

## Contents

[Types &amp; Models](#types--models) &middot;
[Constructors &amp; Standard Presets](#constructors--standard-presets) &middot;
[Expansion History &amp; Density Parameters](#expansion-history--density-parameters) &middot;
[Distances, Volumes &amp; Times](#distances-volumes--times)

## Interface

<pre>
signature ASTRO_COSMO =
sig
  datatype <a href="#type-dark_energy">dark_energy</a> =
      <a href="#con-lambda">Lambda</a>
    | <a href="#con-constantw">ConstantW</a> of real
    | <a href="#con-chevallierpolarskilinder">ChevallierPolarskiLinder</a> of {<a href="#fld-chevallierpolarskilinder.w0">w0</a> : real, <a href="#fld-chevallierpolarskilinder.wa">wa</a> : real}
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.name">name</a> : string,
    <a href="#fld-params.h0">h0</a> : real,
    <a href="#fld-params.omegam0">omegaM0</a> : real,
    <a href="#fld-params.omegade0">omegaDe0</a> : real,
    <a href="#fld-params.omegab0">omegaB0</a> : real option,
    <a href="#fld-params.tcmb0k">tCmb0K</a> : real,
    <a href="#fld-params.neff">nEff</a> : real,
    <a href="#fld-params.mnuev">mNuEv</a> : real list,
    <a href="#fld-params.darkenergy">darkEnergy</a> : dark_energy
  }
  type <a href="#type-t">t</a>
  val <a href="#val-make">make</a> : params -&gt; t
  val <a href="#val-flatlambdacdm">flatLambdaCdm</a> : {<a href="#fld-flatlambdacdm.h0">h0</a> : real, <a href="#fld-flatlambdacdm.omegam0">omegaM0</a> : real, <a href="#fld-flatlambdacdm.tcmb0k">tCmb0K</a> : real} -&gt; t
  val <a href="#val-planck18">planck18</a> : t
  val <a href="#val-planck15">planck15</a> : t
  val <a href="#val-wmap9">wmap9</a> : t
  val <a href="#val-wmap7">wmap7</a> : t
  val <a href="#val-paramsof">paramsOf</a> : t -&gt; params
  val <a href="#val-omegak0">omegaK0</a> : t -&gt; real
  val <a href="#val-hubbledistancempc">hubbleDistanceMpc</a> : t -&gt; real
  val <a href="#val-hubbletimegyr">hubbleTimeGyr</a> : t -&gt; real
  val <a href="#val-efunc">efunc</a> : t -&gt; real -&gt; real
  val <a href="#val-invefunc">invEfunc</a> : t -&gt; real -&gt; real
  val <a href="#val-hubblez">hubbleZ</a> : t -&gt; real -&gt; real
  val <a href="#val-omegam">omegaM</a> : t -&gt; real -&gt; real
  val <a href="#val-omegade">omegaDe</a> : t -&gt; real -&gt; real
  val <a href="#val-criticaldensitykgm3">criticalDensityKgM3</a> : t -&gt; real -&gt; real
  val <a href="#val-comovingdistancempc">comovingDistanceMpc</a> : t -&gt; real -&gt; real
  val <a href="#val-comovingtransversedistancempc">comovingTransverseDistanceMpc</a> : t -&gt; real -&gt; real
  val <a href="#val-angulardiameterdistancempc">angularDiameterDistanceMpc</a> : t -&gt; real -&gt; real
  val <a href="#val-angulardiameterdistancez1z2mpc">angularDiameterDistanceZ1Z2Mpc</a> : t -&gt; real * real -&gt; real
  val <a href="#val-luminositydistancempc">luminosityDistanceMpc</a> : t -&gt; real -&gt; real
  val <a href="#val-distancemodulus">distanceModulus</a> : t -&gt; real -&gt; real
  val <a href="#val-comovingvolumempc3">comovingVolumeMpc3</a> : t -&gt; real -&gt; real
  val <a href="#val-differentialcomovingvolumempc3sr">differentialComovingVolumeMpc3Sr</a> : t -&gt; real -&gt; real
  val <a href="#val-lookbacktimegyr">lookbackTimeGyr</a> : t -&gt; real -&gt; real
  val <a href="#val-agegyr">ageGyr</a> : t -&gt; real -&gt; real
  val <a href="#val-kpcproperperarcmin">kpcProperPerArcmin</a> : t -&gt; real -&gt; real
  val <a href="#val-arcsecperkpcproper">arcsecPerKpcProper</a> : t -&gt; real -&gt; real
  val <a href="#val-zatvalue">zAtValue</a> : {
    <a href="#fld-zatvalue.func">func</a> : real -&gt; real,
    <a href="#fld-zatvalue.target">target</a> : real,
    <a href="#fld-zatvalue.zmin">zMin</a> : real,
    <a href="#fld-zatvalue.zmax">zMax</a> : real,
    <a href="#fld-zatvalue.tol">tol</a> : real
  } -&gt; real
end
</pre>

## Types &amp; Models

### <a name="type-dark_energy"></a>`dark_energy`

```sml
datatype dark_energy =
    Lambda
  | ConstantW of real
  | ChevallierPolarskiLinder of {w0 : real, wa : real}
```

Dark-energy equation-of-state parameterization `w(z)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lambda"></a>`Lambda` |  | Constant cosmological constant `w = -1`. |
| <a name="con-constantw"></a>`ConstantW` | `real` | Constant equation-of-state `w0`. |
| <a name="con-chevallierpolarskilinder"></a>`ChevallierPolarskiLinder` | `{w0 : real, wa : real}` | CPL `w(a) = w0 + wa * (1 - a)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chevallierpolarskilinder.w0"></a>`w0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chevallierpolarskilinder.wa"></a>`wa` | `real` |  |

### <a name="type-params"></a>`params`

```sml
type params = {
  name : string,
  h0 : real,
  omegaM0 : real,
  omegaDe0 : real,
  omegaB0 : real option,
  tCmb0K : real,
  nEff : real,
  mNuEv : real list,
  darkEnergy : dark_energy
}
```

Complete FLRW cosmological parameter specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.name"></a>`name` | `string` |  |
| <a name="fld-params.h0"></a>`h0` | `real` | Present Hubble constant `H_0` in km/s/Mpc (`> 0`). |
| <a name="fld-params.omegam0"></a>`omegaM0` | `real` | Present total matter density parameter `Omega_m,0` (`>= 0`). |
| <a name="fld-params.omegade0"></a>`omegaDe0` | `real` | Present dark-energy density parameter `Omega_de,0`. |
| <a name="fld-params.omegab0"></a>`omegaB0` | `real option` | Optional present baryon density `Omega_b,0`. |
| <a name="fld-params.tcmb0k"></a>`tCmb0K` | `real` | Present CMB temperature in Kelvin (`0.0` disables photons/neutrinos). |
| <a name="fld-params.neff"></a>`nEff` | `real` | Effective number of relativistic neutrino species (e.g. `3.046`). |
| <a name="fld-params.mnuev"></a>`mNuEv` | `real list` | Individual neutrino masses in eV (empty = massless). |
| <a name="fld-params.darkenergy"></a>`darkEnergy` | `dark_energy` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Validated immutable FLRW cosmology instance.

## Constructors &amp; Standard Presets

### <a name="val-make"></a>`make`

```sml
val make : params -> t
```

`make p` validates parameters `p` and constructs an FLRW cosmology [`t`](#type-t).

### <a name="val-flatlambdacdm"></a>`flatLambdaCdm`

```sml
val flatLambdaCdm : {h0 : real, omegaM0 : real, tCmb0K : real} -> t
```

`flatLambdaCdm {h0, omegaM0, tCmb0K}` constructs a spatially flat `Omega_k = 0` LambdaCDM model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flatlambdacdm.h0"></a>`h0` | `real` |  |
| <a name="fld-flatlambdacdm.omegam0"></a>`omegaM0` | `real` |  |
| <a name="fld-flatlambdacdm.tcmb0k"></a>`tCmb0K` | `real` |  |

### <a name="val-planck18"></a>`planck18`

```sml
val planck18 : t
```

Planck 2018 TT,TE,EE+lowE+lensing+BAO flat LambdaCDM (`H0 = 67.66`, `Om0 = 0.30966`, `Ob0 = 0.04897`, `Tcmb0 = 2.7255 K`, `Neff = 3.046`, `m_nu = [0, 0, 0.06] eV`).

### <a name="val-planck15"></a>`planck15`

```sml
val planck15 : t
```

Planck 2015 flat LambdaCDM (`H0 = 67.74`, `Om0 = 0.3075`).

### <a name="val-wmap9"></a>`wmap9`

```sml
val wmap9 : t
```

WMAP 9-year flat LambdaCDM (`H0 = 69.32`, `Om0 = 0.2865`).

### <a name="val-wmap7"></a>`wmap7`

```sml
val wmap7 : t
```

WMAP 7-year flat LambdaCDM (`H0 = 70.4`, `Om0 = 0.272`).

### <a name="val-paramsof"></a>`paramsOf`

```sml
val paramsOf : t -> params
```

`paramsOf c` returns the resolved [`params`](#type-params) of `c`.

### <a name="val-omegak0"></a>`omegaK0`

```sml
val omegaK0 : t -> real
```

`omegaK0 c` returns present curvature density `1 - Omega_m0 - Omega_de0 - Omega_r0`.

### <a name="val-hubbledistancempc"></a>`hubbleDistanceMpc`

```sml
val hubbleDistanceMpc : t -> real
```

`hubbleDistanceMpc c` returns `c / H_0` in Mpc.

### <a name="val-hubbletimegyr"></a>`hubbleTimeGyr`

```sml
val hubbleTimeGyr : t -> real
```

`hubbleTimeGyr c` returns `1 / H_0` in Gyr.

## Expansion History &amp; Density Parameters

### <a name="val-efunc"></a>`efunc`

```sml
val efunc : t -> real -> real
```

`efunc c z` evaluates dimensionless expansion factor `E(z) = H(z) / H_0`.

### <a name="val-invefunc"></a>`invEfunc`

```sml
val invEfunc : t -> real -> real
```

`invEfunc c z` evaluates `1 / E(z)`.

### <a name="val-hubblez"></a>`hubbleZ`

```sml
val hubbleZ : t -> real -> real
```

`hubbleZ c z` returns `H(z)` in km/s/Mpc.

### <a name="val-omegam"></a>`omegaM`

```sml
val omegaM : t -> real -> real
```

`omegaM c z` returns matter density parameter `Omega_m(z)`.

### <a name="val-omegade"></a>`omegaDe`

```sml
val omegaDe : t -> real -> real
```

`omegaDe c z` returns dark-energy density parameter `Omega_de(z)`.

### <a name="val-criticaldensitykgm3"></a>`criticalDensityKgM3`

```sml
val criticalDensityKgM3 : t -> real -> real
```

`criticalDensityKgM3 c z` returns critical density `rho_c(z) = 3 H(z)^2 / (8 pi G)` in kg/m^3.

## Distances, Volumes &amp; Times

### <a name="val-comovingdistancempc"></a>`comovingDistanceMpc`

```sml
val comovingDistanceMpc : t -> real -> real
```

`comovingDistanceMpc c z` returns line-of-sight comoving distance `D_C(z)` in Mpc.

### <a name="val-comovingtransversedistancempc"></a>`comovingTransverseDistanceMpc`

```sml
val comovingTransverseDistanceMpc : t -> real -> real
```

`comovingTransverseDistanceMpc c z` returns transverse comoving distance `D_M(z)` in Mpc.

### <a name="val-angulardiameterdistancempc"></a>`angularDiameterDistanceMpc`

```sml
val angularDiameterDistanceMpc : t -> real -> real
```

`angularDiameterDistanceMpc c z` returns `D_A(z) = D_M(z) / (1 + z)` in Mpc.

### <a name="val-angulardiameterdistancez1z2mpc"></a>`angularDiameterDistanceZ1Z2Mpc`

```sml
val angularDiameterDistanceZ1Z2Mpc : t -> real * real -> real
```

`angularDiameterDistanceZ1Z2Mpc c (z1, z2)` returns angular diameter distance between redshifts `z1` and `z2` in Mpc.

### <a name="val-luminositydistancempc"></a>`luminosityDistanceMpc`

```sml
val luminosityDistanceMpc : t -> real -> real
```

`luminosityDistanceMpc c z` returns `D_L(z) = (1 + z) * D_M(z)` in Mpc.

### <a name="val-distancemodulus"></a>`distanceModulus`

```sml
val distanceModulus : t -> real -> real
```

`distanceModulus c z` returns distance modulus `mu(z) = 5 log10(D_L / 10 pc)`.

### <a name="val-comovingvolumempc3"></a>`comovingVolumeMpc3`

```sml
val comovingVolumeMpc3 : t -> real -> real
```

`comovingVolumeMpc3 c z` returns total comoving volume out to `z` in Mpc^3.

### <a name="val-differentialcomovingvolumempc3sr"></a>`differentialComovingVolumeMpc3Sr`

```sml
val differentialComovingVolumeMpc3Sr : t -> real -> real
```

`differentialComovingVolumeMpc3Sr c z` returns `dV_c / (dz dOmega)` in Mpc^3 / sr.

### <a name="val-lookbacktimegyr"></a>`lookbackTimeGyr`

```sml
val lookbackTimeGyr : t -> real -> real
```

`lookbackTimeGyr c z` returns lookback time `t_L(z)` in Gyr.

### <a name="val-agegyr"></a>`ageGyr`

```sml
val ageGyr : t -> real -> real
```

`ageGyr c z` returns age of the universe at redshift `z` in Gyr.

### <a name="val-kpcproperperarcmin"></a>`kpcProperPerArcmin`

```sml
val kpcProperPerArcmin : t -> real -> real
```

`kpcProperPerArcmin c z` returns transverse proper scale in kpc/arcmin at `z`.

### <a name="val-arcsecperkpcproper"></a>`arcsecPerKpcProper`

```sml
val arcsecPerKpcProper : t -> real -> real
```

`arcsecPerKpcProper c z` returns apparent angular size in arcsec/kpc at `z`.

### <a name="val-zatvalue"></a>`zAtValue`

```sml
val zAtValue : {
  func : real -> real,
  target : real,
  zMin : real,
  zMax : real,
  tol : real
} -> real
```

`zAtValue {func, target, zMin, zMax, tol}` inverts monotonic cosmological quantity `func` for redshift `z in [zMin, zMax]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zatvalue.func"></a>`func` | `real -> real` |  |
| <a name="fld-zatvalue.target"></a>`target` | `real` |  |
| <a name="fld-zatvalue.zmin"></a>`zMin` | `real` |  |
| <a name="fld-zatvalue.zmax"></a>`zMax` | `real` |  |
| <a name="fld-zatvalue.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/astro/astro\_cosmo\_sig.sml; do not edit.</sub>
