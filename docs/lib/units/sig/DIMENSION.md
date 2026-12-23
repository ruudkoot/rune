# signature DIMENSION

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **DIMENSION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 67 of 67 entries documented |
| Tests | not listed |
| Source | [lib/units/dimension\_sig.sml](../../../../lib/units/dimension_sig.sml) |

## Synopsis

```sml
signature DIMENSION
structure Dimension :> DIMENSION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dimension`](../str/Dimension.md) | Extensible physical dimensions over exact `Rational.t` exponents paired with safe-by-default ISO 80000 quantity-kind tags. | [lib/units/dimension.sml](../../../../lib/units/dimension.sml) |

Extensible physical dimensions over exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) exponents paired
with safe-by-default ISO 80000 quantity-kind tags.

Supports the seven SI base dimensions, [`Information`](#con-information), arbitrary user-defined
base dimensions, exact rational exponents (such as `Hz^(-1/2)` and
CGS-Gaussian fractional exponents), and quantity-kind discrimination
(e.g., `Torque` vs `Energy`, `Angle` vs `Plain`, `Frequency` vs `Activity`,
`AbsorbedDose` vs `EquivalentDose`).

## Contents

[Standard Base &amp; Derived Dimensions](#standard-base--derived-dimensions) &middot;
[Constructors &amp; Kind Tagging](#constructors--kind-tagging) &middot;
[Algebra](#algebra) &middot;
[Inspection, Comparison &amp; Formatting](#inspection-comparison--formatting)

## Interface

<pre>
signature DIMENSION =
sig
  datatype <a href="#type-base_dim">base_dim</a> =
      <a href="#con-length">Length</a>
    | <a href="#con-mass">Mass</a>
    | <a href="#con-time">Time</a>
    | <a href="#con-current">Current</a>
    | <a href="#con-temperature">Temperature</a>
    | <a href="#con-amount">Amount</a>
    | <a href="#con-luminousintensity">LuminousIntensity</a>
    | <a href="#con-information">Information</a>
    | <a href="#con-custom">Custom</a> of string
  datatype <a href="#type-quantity_kind">quantity_kind</a> =
      <a href="#con-kindplain">KindPlain</a>
    | <a href="#con-kindangle">KindAngle</a>
    | <a href="#con-kindsolidangle">KindSolidAngle</a>
    | <a href="#con-kindtorque">KindTorque</a>
    | <a href="#con-kindenergy">KindEnergy</a>
    | <a href="#con-kindfrequency">KindFrequency</a>
    | <a href="#con-kindangularvelocity">KindAngularVelocity</a>
    | <a href="#con-kindactivity">KindActivity</a>
    | <a href="#con-kindabsorbeddose">KindAbsorbedDose</a>
    | <a href="#con-kindequivalentdose">KindEquivalentDose</a>
    | <a href="#con-kindlogratio">KindLogRatio</a>
    | <a href="#con-kindcustom">KindCustom</a> of string
  datatype <a href="#type-kind_policy">kind_policy</a> =
      <a href="#con-strictkinds">StrictKinds</a>
    | <a href="#con-ignorekinds">IgnoreKinds</a>
  type <a href="#type-t">t</a>
  val <a href="#val-one">one</a> : t
  val <a href="#val-length">length</a> : t
  val <a href="#val-mass">mass</a> : t
  val <a href="#val-time">time</a> : t
  val <a href="#val-current">current</a> : t
  val <a href="#val-temperature">temperature</a> : t
  val <a href="#val-amount">amount</a> : t
  val <a href="#val-luminousintensity">luminousIntensity</a> : t
  val <a href="#val-information">information</a> : t
  val <a href="#val-angle">angle</a> : t
  val <a href="#val-solidangle">solidAngle</a> : t
  val <a href="#val-area">area</a> : t
  val <a href="#val-volume">volume</a> : t
  val <a href="#val-velocity">velocity</a> : t
  val <a href="#val-acceleration">acceleration</a> : t
  val <a href="#val-force">force</a> : t
  val <a href="#val-energy">energy</a> : t
  val <a href="#val-torque">torque</a> : t
  val <a href="#val-power">power</a> : t
  val <a href="#val-pressure">pressure</a> : t
  val <a href="#val-frequency">frequency</a> : t
  val <a href="#val-angularvelocity">angularVelocity</a> : t
  val <a href="#val-activity">activity</a> : t
  val <a href="#val-charge">charge</a> : t
  val <a href="#val-voltage">voltage</a> : t
  val <a href="#val-resistance">resistance</a> : t
  val <a href="#val-conductance">conductance</a> : t
  val <a href="#val-capacitance">capacitance</a> : t
  val <a href="#val-inductance">inductance</a> : t
  val <a href="#val-magneticflux">magneticFlux</a> : t
  val <a href="#val-magneticfield">magneticField</a> : t
  val <a href="#val-density">density</a> : t
  val <a href="#val-momentum">momentum</a> : t
  val <a href="#val-dynamicviscosity">dynamicViscosity</a> : t
  val <a href="#val-entropy">entropy</a> : t
  val <a href="#val-absorbeddose">absorbedDose</a> : t
  val <a href="#val-equivalentdose">equivalentDose</a> : t
  val <a href="#val-base">base</a> : base_dim -&gt; t
  val <a href="#val-fromexponents">fromExponents</a> : (base_dim * Rational.t) list -&gt; t
  val <a href="#val-withkind">withKind</a> : quantity_kind * t -&gt; t
  val <a href="#val-stripkind">stripKind</a> : t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-powrat">powRat</a> : t * Rational.t -&gt; t
  val <a href="#val-powratwith">powRatWith</a> : UnitLimits.t -&gt; t * Rational.t -&gt; t
  val <a href="#val-exponents">exponents</a> : t -&gt; (base_dim * Rational.t) list
  val <a href="#val-exponentof">exponentOf</a> : t * base_dim -&gt; Rational.t
  val <a href="#val-kind">kind</a> : t -&gt; quantity_kind
  val <a href="#val-isdimensionless">isDimensionless</a> : t -&gt; bool
  val <a href="#val-isplaindimensionless">isPlainDimensionless</a> : t -&gt; bool
  val <a href="#val-isangle">isAngle</a> : t -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-sameexponents">sameExponents</a> : t * t -&gt; bool
  val <a href="#val-compatible">compatible</a> : t * t -&gt; bool
  val <a href="#val-compatiblewith">compatibleWith</a> : kind_policy -&gt; t * t -&gt; bool
  val <a href="#val-comparebase">compareBase</a> : base_dim * base_dim -&gt; order
  val <a href="#val-comparekind">compareKind</a> : quantity_kind * quantity_kind -&gt; order
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-basetostring">baseToString</a> : base_dim -&gt; string
  val <a href="#val-kindtostring">kindToString</a> : quantity_kind -&gt; string
  val <a href="#val-tostring">toString</a> : t -&gt; string
end
</pre>

### <a name="type-base_dim"></a>`base_dim`

```sml
datatype base_dim =
    Length
  | Mass
  | Time
  | Current
  | Temperature
  | Amount
  | LuminousIntensity
  | Information
  | Custom of string
```

Fundamental orthogonal base dimension.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-length"></a>`Length` |  | SI length `L` (metre). |
| <a name="con-mass"></a>`Mass` |  | SI mass `M` (kilogram). |
| <a name="con-time"></a>`Time` |  | SI time `T` (second). |
| <a name="con-current"></a>`Current` |  | SI electric current `I` (ampere). |
| <a name="con-temperature"></a>`Temperature` |  | SI thermodynamic temperature `Theta` (kelvin). |
| <a name="con-amount"></a>`Amount` |  | SI amount of substance `N` (mole). |
| <a name="con-luminousintensity"></a>`LuminousIntensity` |  | SI luminous intensity `J` (candela). |
| <a name="con-information"></a>`Information` |  | Information entropy / data capacity `Info` (bit). |
| <a name="con-custom"></a>`Custom` | `string` | User-defined orthogonal base dimension (e.g., `"Currency"`, `"Pixel"`). |

### <a name="type-quantity_kind"></a>`quantity_kind`

```sml
datatype quantity_kind =
    KindPlain
  | KindAngle
  | KindSolidAngle
  | KindTorque
  | KindEnergy
  | KindFrequency
  | KindAngularVelocity
  | KindActivity
  | KindAbsorbedDose
  | KindEquivalentDose
  | KindLogRatio
  | KindCustom of string
```

ISO 80000 / VIM quantity-kind tag distinguishing dimensionally identical quantities.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kindplain"></a>`KindPlain` |  | Generic untagged dimension compatible with compound products such as `N*m -> J`. |
| <a name="con-kindangle"></a>`KindAngle` |  | Plane angle (`rad`, `deg`, `arcsec`, `turn`). |
| <a name="con-kindsolidangle"></a>`KindSolidAngle` |  | Solid angle (`sr`, `deg^2`). |
| <a name="con-kindtorque"></a>`KindTorque` |  | Moment of force / torque (`N*m`), distinct from [`KindEnergy`](#con-kindenergy). |
| <a name="con-kindenergy"></a>`KindEnergy` |  | Work, heat, or energy (`J`, `eV`, `cal`, `Btu`). |
| <a name="con-kindfrequency"></a>`KindFrequency` |  | Periodic frequency (`Hz`), distinct from [`KindAngularVelocity`](#con-kindangularvelocity) and [`KindActivity`](#con-kindactivity). |
| <a name="con-kindangularvelocity"></a>`KindAngularVelocity` |  | Angular rate (`rad/s`, `rpm`). |
| <a name="con-kindactivity"></a>`KindActivity` |  | Radionuclide activity (`Bq`, `Ci`). |
| <a name="con-kindabsorbeddose"></a>`KindAbsorbedDose` |  | Ionizing radiation absorbed dose (`Gy`, `rad_dose`). |
| <a name="con-kindequivalentdose"></a>`KindEquivalentDose` |  | Ionizing radiation equivalent/effective dose (`Sv`, `rem`). |
| <a name="con-kindlogratio"></a>`KindLogRatio` |  | Logarithmic level/ratio (`dB`, `Np`, `B`, `pH`). |
| <a name="con-kindcustom"></a>`KindCustom` | `string` | Domain-specific user quantity kind. |

### <a name="type-kind_policy"></a>`kind_policy`

```sml
datatype kind_policy =
    StrictKinds
  | IgnoreKinds
```

Enforcement policy for quantity-kind checks in comparisons and conversions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strictkinds"></a>`StrictKinds` |  | Reject operations mixing two distinct named kinds while allowing [`KindPlain`](#con-kindplain) interop. |
| <a name="con-ignorekinds"></a>`IgnoreKinds` |  | Compare underlying base-dimension exponent vectors only (UCUM / UDUNITS-2 mode). |

### <a name="type-t"></a>`t`

```sml
type t
```

Canonical physical dimension mapping each non-zero [`base_dim`](#type-base_dim) to a [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) exponent plus a [`quantity_kind`](#type-quantity_kind).

## Standard Base &amp; Derived Dimensions

### <a name="val-one"></a>`one`

```sml
val one : t
```

Dimensionless unity (`1`, [`KindPlain`](#con-kindplain)).

### <a name="val-length"></a>`length`

```sml
val length : t
```

SI base dimension of length (`L`).

### <a name="val-mass"></a>`mass`

```sml
val mass : t
```

SI base dimension of mass (`M`).

### <a name="val-time"></a>`time`

```sml
val time : t
```

SI base dimension of time (`T`).

### <a name="val-current"></a>`current`

```sml
val current : t
```

SI base dimension of electric current (`I`).

### <a name="val-temperature"></a>`temperature`

```sml
val temperature : t
```

SI base dimension of thermodynamic temperature (`Theta`).

### <a name="val-amount"></a>`amount`

```sml
val amount : t
```

SI base dimension of amount of substance (`N`).

### <a name="val-luminousintensity"></a>`luminousIntensity`

```sml
val luminousIntensity : t
```

SI base dimension of luminous intensity (`J`).

### <a name="val-information"></a>`information`

```sml
val information : t
```

Base dimension of information capacity (`Info`).

### <a name="val-angle"></a>`angle`

```sml
val angle : t
```

Dimensionless plane angle (`1`, [`KindAngle`](#con-kindangle)).

### <a name="val-solidangle"></a>`solidAngle`

```sml
val solidAngle : t
```

Dimensionless solid angle (`1`, [`KindSolidAngle`](#con-kindsolidangle)).

### <a name="val-area"></a>`area`

```sml
val area : t
```

Derived area (`L^2`).

### <a name="val-volume"></a>`volume`

```sml
val volume : t
```

Derived volume (`L^3`).

### <a name="val-velocity"></a>`velocity`

```sml
val velocity : t
```

Derived velocity (`L * T^-1`).

### <a name="val-acceleration"></a>`acceleration`

```sml
val acceleration : t
```

Derived acceleration (`L * T^-2`).

### <a name="val-force"></a>`force`

```sml
val force : t
```

Derived force (`M * L * T^-2`).

### <a name="val-energy"></a>`energy`

```sml
val energy : t
```

Derived energy (`M * L^2 * T^-2`, [`KindEnergy`](#con-kindenergy)).

### <a name="val-torque"></a>`torque`

```sml
val torque : t
```

Derived torque (`M * L^2 * T^-2`, [`KindTorque`](#con-kindtorque)).

### <a name="val-power"></a>`power`

```sml
val power : t
```

Derived power (`M * L^2 * T^-3`).

### <a name="val-pressure"></a>`pressure`

```sml
val pressure : t
```

Derived pressure or stress (`M * L^-1 * T^-2`).

### <a name="val-frequency"></a>`frequency`

```sml
val frequency : t
```

Derived periodic frequency (`T^-1`, [`KindFrequency`](#con-kindfrequency)).

### <a name="val-angularvelocity"></a>`angularVelocity`

```sml
val angularVelocity : t
```

Derived angular velocity (`T^-1`, [`KindAngularVelocity`](#con-kindangularvelocity)).

### <a name="val-activity"></a>`activity`

```sml
val activity : t
```

Derived radionuclide activity (`T^-1`, [`KindActivity`](#con-kindactivity)).

### <a name="val-charge"></a>`charge`

```sml
val charge : t
```

Derived electric charge (`I * T`).

### <a name="val-voltage"></a>`voltage`

```sml
val voltage : t
```

Derived electric potential / voltage (`M * L^2 * T^-3 * I^-1`).

### <a name="val-resistance"></a>`resistance`

```sml
val resistance : t
```

Derived electric resistance (`M * L^2 * T^-3 * I^-2`).

### <a name="val-conductance"></a>`conductance`

```sml
val conductance : t
```

Derived electric conductance (`M^-1 * L^-2 * T^3 * I^2`).

### <a name="val-capacitance"></a>`capacitance`

```sml
val capacitance : t
```

Derived electric capacitance (`M^-1 * L^-2 * T^4 * I^2`).

### <a name="val-inductance"></a>`inductance`

```sml
val inductance : t
```

Derived inductance (`M * L^2 * T^-2 * I^-2`).

### <a name="val-magneticflux"></a>`magneticFlux`

```sml
val magneticFlux : t
```

Derived magnetic flux (`M * L^2 * T^-2 * I^-1`).

### <a name="val-magneticfield"></a>`magneticField`

```sml
val magneticField : t
```

Derived magnetic flux density (`M * T^-2 * I^-1`).

### <a name="val-density"></a>`density`

```sml
val density : t
```

Derived mass density (`M * L^-3`).

### <a name="val-momentum"></a>`momentum`

```sml
val momentum : t
```

Derived linear momentum (`M * L * T^-1`).

### <a name="val-dynamicviscosity"></a>`dynamicViscosity`

```sml
val dynamicViscosity : t
```

Derived dynamic viscosity (`M * L^-1 * T^-1`).

### <a name="val-entropy"></a>`entropy`

```sml
val entropy : t
```

Derived entropy / heat capacity (`M * L^2 * T^-2 * Theta^-1`).

### <a name="val-absorbeddose"></a>`absorbedDose`

```sml
val absorbedDose : t
```

Derived absorbed radiation dose (`L^2 * T^-2`, [`KindAbsorbedDose`](#con-kindabsorbeddose)).

### <a name="val-equivalentdose"></a>`equivalentDose`

```sml
val equivalentDose : t
```

Derived equivalent radiation dose (`L^2 * T^-2`, [`KindEquivalentDose`](#con-kindequivalentdose)).

## Constructors &amp; Kind Tagging

### <a name="val-base"></a>`base`

```sml
val base : base_dim -> t
```

`base b` creates the unit-exponent dimension for base dimension `b` with [`KindPlain`](#con-kindplain).

### <a name="val-fromexponents"></a>`fromExponents`

```sml
val fromExponents : (base_dim * Rational.t) list -> t
```

`fromExponents exps` builds a dimension with [`KindPlain`](#con-kindplain) from `(base_dim, Rational.t)` pairs, summing duplicates and dropping zero exponents.

### <a name="val-withkind"></a>`withKind`

```sml
val withKind : quantity_kind * t -> t
```

`withKind (k, d)` returns `d` tagged with quantity kind `k`.

### <a name="val-stripkind"></a>`stripKind`

```sml
val stripKind : t -> t
```

`stripKind d` resets the quantity kind of `d` to [`KindPlain`](#con-kindplain).

## Algebra

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` multiplies dimensions `a` and `b` by adding base exponents and combining compatible kinds.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` divides dimension `a` by `b` by subtracting base exponents.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv d` negates every base exponent of `d`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (d, n)` raises `d` to integer power `n`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : t * Rational.t -> t
```

`powRat (d, q)` raises `d` to exact rational power `q`, checking [`UnitLimits.default`](../sig/UNIT_LIMITS.md#val-default) exponent bounds.

### <a name="val-powratwith"></a>`powRatWith`

```sml
val powRatWith : UnitLimits.t -> t * Rational.t -> t
```

`powRatWith lim (d, q)` raises `d` to exact rational power `q` enforcing `lim`.

## Inspection, Comparison &amp; Formatting

### <a name="val-exponents"></a>`exponents`

```sml
val exponents : t -> (base_dim * Rational.t) list
```

`exponents d` returns the canonically sorted list of non-zero `(base_dim, Rational.t)` exponents of `d`.

### <a name="val-exponentof"></a>`exponentOf`

```sml
val exponentOf : t * base_dim -> Rational.t
```

`exponentOf (d, b)` returns the exact rational exponent of `b` in `d` ([`Rational.zero`](../../rational/sig/RATIONAL.md#val-zero) if absent).

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> quantity_kind
```

`kind d` returns the [`quantity_kind`](#type-quantity_kind) tag of `d`.

### <a name="val-isdimensionless"></a>`isDimensionless`

```sml
val isDimensionless : t -> bool
```

`isDimensionless d` returns `true` iff all base exponents of `d` are zero (regardless of kind).

### <a name="val-isplaindimensionless"></a>`isPlainDimensionless`

```sml
val isPlainDimensionless : t -> bool
```

`isPlainDimensionless d` returns `true` iff `d` is dimensionless and has [`KindPlain`](#con-kindplain).

### <a name="val-isangle"></a>`isAngle`

```sml
val isAngle : t -> bool
```

`isAngle d` returns `true` iff `d` is dimensionless with [`KindAngle`](#con-kindangle) or [`KindPlain`](#con-kindplain).

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` tests exact equality of both exponent maps and [`quantity_kind`](#type-quantity_kind) tags.

### <a name="val-sameexponents"></a>`sameExponents`

```sml
val sameExponents : t * t -> bool
```

`sameExponents (a, b)` tests equality of base-dimension exponent maps ignoring [`quantity_kind`](#type-quantity_kind).

### <a name="val-compatible"></a>`compatible`

```sml
val compatible : t * t -> bool
```

`compatible (a, b)` tests whether `a` and `b` are compatible under [`StrictKinds`](#con-strictkinds).

### <a name="val-compatiblewith"></a>`compatibleWith`

```sml
val compatibleWith : kind_policy -> t * t -> bool
```

`compatibleWith policy (a, b)` tests dimensional and kind compatibility under `policy`.

### <a name="val-comparebase"></a>`compareBase`

```sml
val compareBase : base_dim * base_dim -> order
```

`compareBase (a, b)` gives a deterministic total order on [`base_dim`](#type-base_dim).

### <a name="val-comparekind"></a>`compareKind`

```sml
val compareKind : quantity_kind * quantity_kind -> order
```

`compareKind (a, b)` gives a deterministic total order on [`quantity_kind`](#type-quantity_kind).

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` gives a deterministic total order on [`Dimension.t`](#type-t).

### <a name="val-basetostring"></a>`baseToString`

```sml
val baseToString : base_dim -> string
```

`baseToString b` formats `b` in canonical ASCII (`"L"`, `"M"`, `"T"`, `"I"`, `"Theta"`, `"N"`, `"J"`, `"Info"`, or custom name).

### <a name="val-kindtostring"></a>`kindToString`

```sml
val kindToString : quantity_kind -> string
```

`kindToString k` formats `k` as a human-readable ASCII identifier.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString d` formats `d` in canonical ASCII dimensional notation (e.g., `"[M * L^2 * T^-2] (Energy)"`).

---

<sub>Generated by runedoc from lib/units/dimension\_sig.sml; do not edit.</sub>
