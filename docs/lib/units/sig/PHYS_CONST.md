# signature PHYS_CONST

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **PHYS_CONST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/units/phys\_const\_sig.sml](../../../../lib/units/phys_const_sig.sml) |

## Synopsis

```sml
signature PHYS_CONST
structure PhysConst :> PHYS_CONST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PhysConst`](../str/PhysConst.md) | Complete NIST CODATA 2022 fundamental physical constants and IAU 2012/2015 nominal astronomical constants, projected into [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t), [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t), and (when rational) [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t). | [lib/units/phys\_const.sml](../../../../lib/units/phys_const.sml) |

Complete NIST CODATA 2022 fundamental physical constants (\~354 entries with
exact 2019 SI defining values and measured standard uncertainties) plus
IAU 2015 nominal astronomical constants, exposed as typed [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t),
[`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t), and (where exact) [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t).

## Contents

[Table Lookup &amp; Projection](#table-lookup--projection) &middot;
[Exact 2019 SI Defining Constants](#exact-2019-si-defining-constants) &middot;
[Key CODATA 2022 Derived &amp; Measured Constants](#key-codata-2022-derived--measured-constants) &middot;
[IAU 2012 / 2015 Nominal Astronomical Constants](#iau-2012--2015-nominal-astronomical-constants)

## Interface

<pre>
signature PHYS_CONST =
sig
  type <a href="#type-const_entry">const_entry</a> = {
    <a href="#fld-const_entry.id">id</a> : string,
    <a href="#fld-const_entry.name">name</a> : string,
    <a href="#fld-const_entry.symbol">symbol</a> : string,
    <a href="#fld-const_entry.asciisymbol">asciiSymbol</a> : string,
    <a href="#fld-const_entry.value">value</a> : real,
    <a href="#fld-const_entry.stdunc">stdUnc</a> : real,
    <a href="#fld-const_entry.exactfactor">exactFactor</a> : Unit.factor option,
    <a href="#fld-const_entry.unit">unit</a> : Unit.t,
    <a href="#fld-const_entry.isexact">isExact</a> : bool,
    <a href="#fld-const_entry.source">source</a> : string
  }
  val <a href="#val-codataversion">codataVersion</a> : string
  val <a href="#val-lookup">lookup</a> : string -&gt; const_entry option
  val <a href="#val-search">search</a> : string -&gt; const_entry list
  val <a href="#val-all">all</a> : unit -&gt; const_entry list
  val <a href="#val-count">count</a> : unit -&gt; int
  val <a href="#val-asquantity">asQuantity</a> : const_entry -&gt; Quantity.t
  val <a href="#val-asuncertain">asUncertain</a> : const_entry -&gt; UncertainQuantity.t
  val <a href="#val-asexactopt">asExactOpt</a> : const_entry -&gt; ExactQuantity.t option
  val <a href="#val-c">c</a> : UncertainQuantity.t
  val <a href="#val-h">h</a> : UncertainQuantity.t
  val <a href="#val-hbar">hbar</a> : UncertainQuantity.t
  val <a href="#val-echarge">eCharge</a> : UncertainQuantity.t
  val <a href="#val-kb">kB</a> : UncertainQuantity.t
  val <a href="#val-na">nA</a> : UncertainQuantity.t
  val <a href="#val-kcd">kCd</a> : UncertainQuantity.t
  val <a href="#val-deltanucs">deltaNuCs</a> : UncertainQuantity.t
  val <a href="#val-gravg">gravG</a> : UncertainQuantity.t
  val <a href="#val-eps0">eps0</a> : UncertainQuantity.t
  val <a href="#val-mu0">mu0</a> : UncertainQuantity.t
  val <a href="#val-z0">z0</a> : UncertainQuantity.t
  val <a href="#val-alpha">alpha</a> : UncertainQuantity.t
  val <a href="#val-melectron">mElectron</a> : UncertainQuantity.t
  val <a href="#val-mproton">mProton</a> : UncertainQuantity.t
  val <a href="#val-mneutron">mNeutron</a> : UncertainQuantity.t
  val <a href="#val-mmuon">mMuon</a> : UncertainQuantity.t
  val <a href="#val-atomicmassunit">atomicMassUnit</a> : UncertainQuantity.t
  val <a href="#val-rydberg">rydberg</a> : UncertainQuantity.t
  val <a href="#val-bohrradius">bohrRadius</a> : UncertainQuantity.t
  val <a href="#val-hartreeenergy">hartreeEnergy</a> : UncertainQuantity.t
  val <a href="#val-stefanboltzmann">stefanBoltzmann</a> : UncertainQuantity.t
  val <a href="#val-gasconstantr">gasConstantR</a> : UncertainQuantity.t
  val <a href="#val-faraday">faraday</a> : UncertainQuantity.t
  val <a href="#val-bohrmagneton">bohrMagneton</a> : UncertainQuantity.t
  val <a href="#val-nuclearmagneton">nuclearMagneton</a> : UncertainQuantity.t
  val <a href="#val-g0">g0</a> : UncertainQuantity.t
  val <a href="#val-atmstd">atmStd</a> : UncertainQuantity.t
  val <a href="#val-au">au</a> : UncertainQuantity.t
  val <a href="#val-parsec">parsec</a> : UncertainQuantity.t
  val <a href="#val-lightyear">lightYear</a> : UncertainQuantity.t
  val <a href="#val-gmsun">gmSun</a> : UncertainQuantity.t
  val <a href="#val-gmearth">gmEarth</a> : UncertainQuantity.t
  val <a href="#val-solarradius">solarRadius</a> : UncertainQuantity.t
  val <a href="#val-solarluminosity">solarLuminosity</a> : UncertainQuantity.t
end
</pre>

### <a name="type-const_entry"></a>`const_entry`

```sml
type const_entry = {
  id : string,
  name : string,
  symbol : string,
  asciiSymbol : string,
  value : real,
  stdUnc : real,
  exactFactor : Unit.factor option,
  unit : Unit.t,
  isExact : bool,
  source : string
}
```

Metadata and metrological record for one physical constant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-const_entry.id"></a>`id` | `string` | Canonical lowercase snake\_case key (e.g., `"speed_of_light_in_vacuum"`). |
| <a name="fld-const_entry.name"></a>`name` | `string` | Official NIST CODATA 2022 or IAU 2015 display name. |
| <a name="fld-const_entry.symbol"></a>`symbol` | `string` | UTF-8 symbolic notation (e.g., `"c"`, `"h"`, `"k_B"`). |
| <a name="fld-const_entry.asciisymbol"></a>`asciiSymbol` | `string` | Strict 7-bit ASCII symbol. |
| <a name="fld-const_entry.value"></a>`value` | `real` | Central value in `unit`. |
| <a name="fld-const_entry.stdunc"></a>`stdUnc` | `real` | 1-sigma standard uncertainty in `unit` (`0.0` when exact). |
| <a name="fld-const_entry.exactfactor"></a>`exactFactor` | `Unit.factor option` | `SOME f` when defined exactly by rational/pi SI/IAU relation. |
| <a name="fld-const_entry.unit"></a>`unit` | `Unit.t` | Coherent physical unit of `value` and `stdUnc`. |
| <a name="fld-const_entry.isexact"></a>`isExact` | `bool` | `true` iff defined exact by 2019 SI or IAU 2012/2015. |
| <a name="fld-const_entry.source"></a>`source` | `string` | Provenance tag (`"CODATA-2022"` or `"IAU-2015"`). |

### <a name="val-codataversion"></a>`codataVersion`

```sml
val codataVersion : string
```

Official CODATA edition tag (`"CODATA 2022"`).

## Table Lookup &amp; Projection

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : string -> const_entry option
```

`lookup key` looks up a constant by canonical `id`, exact NIST name, or ASCII symbol.

### <a name="val-search"></a>`search`

```sml
val search : string -> const_entry list
```

`search query` returns all constants whose `id`, `name`, or symbol contains `query` (case-insensitive).

### <a name="val-all"></a>`all`

```sml
val all : unit -> const_entry list
```

`all ()` returns the complete sorted catalog of CODATA 2022 and IAU 2015 constants.

### <a name="val-count"></a>`count`

```sml
val count : unit -> int
```

`count ()` returns the total number of constants in the catalog.

### <a name="val-asquantity"></a>`asQuantity`

```sml
val asQuantity : const_entry -> Quantity.t
```

`asQuantity e` converts `e` to a nominal [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

### <a name="val-asuncertain"></a>`asUncertain`

```sml
val asUncertain : const_entry -> UncertainQuantity.t
```

`asUncertain e` converts `e` to a GUM [`UncertainQuantity.t`](../sig/UNCERTAIN_QUANTITY.md#type-t) carrying `#stdUnc e`.

### <a name="val-asexactopt"></a>`asExactOpt`

```sml
val asExactOpt : const_entry -> ExactQuantity.t option
```

`asExactOpt e` converts exact rational constant `e` to `SOME ExactQuantity.t`, or `NONE` if irrational or measured.

## Exact 2019 SI Defining Constants

### <a name="val-c"></a>`c`

```sml
val c : UncertainQuantity.t
```

Speed of light in vacuum `c = 299792458 m/s` (exact).

### <a name="val-h"></a>`h`

```sml
val h : UncertainQuantity.t
```

Planck constant `h = 6.62607015e-34 J*s` (exact).

### <a name="val-hbar"></a>`hbar`

```sml
val hbar : UncertainQuantity.t
```

Reduced Planck constant `hbar = h / (2*pi)`.

### <a name="val-echarge"></a>`eCharge`

```sml
val eCharge : UncertainQuantity.t
```

Elementary charge `e = 1.602176634e-19 C` (exact).

### <a name="val-kb"></a>`kB`

```sml
val kB : UncertainQuantity.t
```

Boltzmann constant `k_B = 1.380649e-23 J/K` (exact).

### <a name="val-na"></a>`nA`

```sml
val nA : UncertainQuantity.t
```

Avogadro constant `N_A = 6.02214076e23 mol^-1` (exact).

### <a name="val-kcd"></a>`kCd`

```sml
val kCd : UncertainQuantity.t
```

Luminous efficacy `K_cd = 683 lm/W` (exact).

### <a name="val-deltanucs"></a>`deltaNuCs`

```sml
val deltaNuCs : UncertainQuantity.t
```

Caesium-133 hyperfine transition frequency `Delta_nu_Cs = 9192631770 Hz` (exact).

## Key CODATA 2022 Derived &amp; Measured Constants

### <a name="val-gravg"></a>`gravG`

```sml
val gravG : UncertainQuantity.t
```

Newtonian constant of gravitation `G` (CODATA 2022, measured).

### <a name="val-eps0"></a>`eps0`

```sml
val eps0 : UncertainQuantity.t
```

Vacuum electric permittivity `eps_0` (CODATA 2022, measured).

### <a name="val-mu0"></a>`mu0`

```sml
val mu0 : UncertainQuantity.t
```

Vacuum magnetic permeability `mu_0` (CODATA 2022, measured).

### <a name="val-z0"></a>`z0`

```sml
val z0 : UncertainQuantity.t
```

Characteristic impedance of vacuum `Z_0 = mu_0 * c`.

### <a name="val-alpha"></a>`alpha`

```sml
val alpha : UncertainQuantity.t
```

Fine-structure constant [`alpha`](#val-alpha) (dimensionless, CODATA 2022).

### <a name="val-melectron"></a>`mElectron`

```sml
val mElectron : UncertainQuantity.t
```

Electron mass `m_e` (CODATA 2022).

### <a name="val-mproton"></a>`mProton`

```sml
val mProton : UncertainQuantity.t
```

Proton mass `m_p` (CODATA 2022).

### <a name="val-mneutron"></a>`mNeutron`

```sml
val mNeutron : UncertainQuantity.t
```

Neutron mass `m_n` (CODATA 2022).

### <a name="val-mmuon"></a>`mMuon`

```sml
val mMuon : UncertainQuantity.t
```

Muon mass `m_mu` (CODATA 2022).

### <a name="val-atomicmassunit"></a>`atomicMassUnit`

```sml
val atomicMassUnit : UncertainQuantity.t
```

Atomic mass constant `m_u = 1 Da` (CODATA 2022).

### <a name="val-rydberg"></a>`rydberg`

```sml
val rydberg : UncertainQuantity.t
```

Rydberg constant `R_inf` (CODATA 2022).

### <a name="val-bohrradius"></a>`bohrRadius`

```sml
val bohrRadius : UncertainQuantity.t
```

Bohr radius `a_0` (CODATA 2022).

### <a name="val-hartreeenergy"></a>`hartreeEnergy`

```sml
val hartreeEnergy : UncertainQuantity.t
```

Hartree energy `E_h` (CODATA 2022).

### <a name="val-stefanboltzmann"></a>`stefanBoltzmann`

```sml
val stefanBoltzmann : UncertainQuantity.t
```

Stefan-Boltzmann constant `sigma` (exact derived from 2019 SI).

### <a name="val-gasconstantr"></a>`gasConstantR`

```sml
val gasConstantR : UncertainQuantity.t
```

Molar gas constant `R = N_A * k_B` (exact).

### <a name="val-faraday"></a>`faraday`

```sml
val faraday : UncertainQuantity.t
```

Faraday constant `F = N_A * e` (exact).

### <a name="val-bohrmagneton"></a>`bohrMagneton`

```sml
val bohrMagneton : UncertainQuantity.t
```

Bohr magneton `mu_B` (CODATA 2022).

### <a name="val-nuclearmagneton"></a>`nuclearMagneton`

```sml
val nuclearMagneton : UncertainQuantity.t
```

Nuclear magneton `mu_N` (CODATA 2022).

### <a name="val-g0"></a>`g0`

```sml
val g0 : UncertainQuantity.t
```

Standard acceleration of gravity `g_0 = 9.80665 m/s^2` (exact).

### <a name="val-atmstd"></a>`atmStd`

```sml
val atmStd : UncertainQuantity.t
```

Standard atmosphere `atm = 101325 Pa` (exact).

## IAU 2012 / 2015 Nominal Astronomical Constants

### <a name="val-au"></a>`au`

```sml
val au : UncertainQuantity.t
```

Exact IAU 2012 Astronomical Unit (`149597870700 m`).

### <a name="val-parsec"></a>`parsec`

```sml
val parsec : UncertainQuantity.t
```

Exact parsec (`648000 / pi * AU`).

### <a name="val-lightyear"></a>`lightYear`

```sml
val lightYear : UncertainQuantity.t
```

Exact Julian light-year (`c * 365.25 d`).

### <a name="val-gmsun"></a>`gmSun`

```sml
val gmSun : UncertainQuantity.t
```

IAU 2015 nominal solar mass parameter `GM_sun`.

### <a name="val-gmearth"></a>`gmEarth`

```sml
val gmEarth : UncertainQuantity.t
```

IAU 2015 nominal terrestrial mass parameter `GM_earth`.

### <a name="val-solarradius"></a>`solarRadius`

```sml
val solarRadius : UncertainQuantity.t
```

IAU 2015 nominal solar equatorial radius `R_sun`.

### <a name="val-solarluminosity"></a>`solarLuminosity`

```sml
val solarLuminosity : UncertainQuantity.t
```

IAU 2015 nominal solar luminosity `L_sun`.

---

<sub>Generated by runedoc from lib/units/phys\_const\_sig.sml; do not edit.</sub>
