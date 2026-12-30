# signature ADMISSIBLE_GL2

[Modular Forms and Modular Symbols](../README.md) &rsaquo; Mathematics &rsaquo; **ADMISSIBLE_GL2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/modform/admissible\_gl2\_sig.sml](../../../../../lib/math/modform/admissible_gl2_sig.sml) |

## Synopsis

```sml
signature ADMISSIBLE_GL2
structure AdmissibleGL2 :> ADMISSIBLE_GL2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AdmissibleGL2`](../str/AdmissibleGL2.md) |  | [lib/math/modform/admissible\_gl2.sml](../../../../../lib/math/modform/admissible_gl2.sml) |

Loeffler-Weinstein smooth admissible representations of `GL_2(Q_p)` and
local components of classical newforms: principal series, Steinberg and
twisted special, dihedral and exceptional supercuspidal types, minimal twist
conductors, Euler factors, local root numbers, and [`LocalGalRep`](../../padic/str/LocalGalRep.md) bridge.

**Equivalents** Magma V2.30 H152 `LocalComponent`, [`PrincipalSeries`](#con-principalseries),
`SpecialRepresentation`, `SupercuspidalRepresentation`, `Conductor`,
`IsMinimal`, `EulerFactor`, `RootNumber`, `WeilDeligneRepresentation`.

## Contents

[Types](#types) &middot;
[Direct constructors](#direct-constructors) &middot;
[Local components of classical newforms](#local-components-of-classical-newforms) &middot;
[Predicates, invariants, Euler factors, root numbers, and Weil-Deligne bridge](#predicates-invariants-euler-factors-root-numbers-and-weil-deligne-bridge)

## Interface

<pre>
signature ADMISSIBLE_GL2 =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-rep_kind">rep_kind</a> =
      <a href="#con-principalseries">PrincipalSeries</a>
    | <a href="#con-special">Special</a>
    | <a href="#con-supercuspidal">Supercuspidal</a>
  datatype <a href="#type-supercuspidal_kind">supercuspidal_kind</a> =
      <a href="#con-dihedralunramified">DihedralUnramified</a>
    | <a href="#con-dihedralramified">DihedralRamified</a>
    | <a href="#con-exceptional">Exceptional</a>
  type <a href="#type-newform_data">newform_data</a> = {
    <a href="#fld-newform_data.prime">prime</a> : IntInf.int,
    <a href="#fld-newform_data.level">level</a> : IntInf.int,
    <a href="#fld-newform_data.weight">weight</a> : int,
    <a href="#fld-newform_data.nebentypusconductor">nebentypusConductor</a> : IntInf.int,
    <a href="#fld-newform_data.ap">ap</a> : Rational.t,
    <a href="#fld-newform_data.apcharpoly">apCharPoly</a> : RatPoly.t option,
    <a href="#fld-newform_data.atkinlehnersign">atkinLehnerSign</a> : int option,
    <a href="#fld-newform_data.minimaltwistlevel">minimalTwistLevel</a> : IntInf.int option
  }
  val <a href="#val-principalseries">principalSeries</a> : {
    <a href="#fld-principalseries.prime">prime</a> : IntInf.int,
    <a href="#fld-principalseries.chi1">chi1</a> : LocalGalRep.rep,
    <a href="#fld-principalseries.chi2">chi2</a> : LocalGalRep.rep
  } -&gt; t
  val <a href="#val-unramifiedprincipalseries">unramifiedPrincipalSeries</a> : {
    <a href="#fld-unramifiedprincipalseries.prime">prime</a> : IntInf.int,
    <a href="#fld-unramifiedprincipalseries.weight">weight</a> : int,
    <a href="#fld-unramifiedprincipalseries.ap">ap</a> : Rational.t,
    <a href="#fld-unramifiedprincipalseries.chiatp">chiAtP</a> : Rational.t
  } -&gt; t
  val <a href="#val-steinberg">steinberg</a> : {
    <a href="#fld-steinberg.prime">prime</a> : IntInf.int,
    <a href="#fld-steinberg.sign">sign</a> : int,
    <a href="#fld-steinberg.weight">weight</a> : int
  } -&gt; t
  val <a href="#val-special">special</a> : {
    <a href="#fld-special.prime">prime</a> : IntInf.int,
    <a href="#fld-special.twist">twist</a> : LocalGalRep.rep
  } -&gt; t
  val <a href="#val-dihedralsupercuspidal">dihedralSupercuspidal</a> : {
    <a href="#fld-dihedralsupercuspidal.prime">prime</a> : IntInf.int,
    <a href="#fld-dihedralsupercuspidal.quadfield">quadField</a> : LocalField.field,
    <a href="#fld-dihedralsupercuspidal.condexp">condExp</a> : int,
    <a href="#fld-dihedralsupercuspidal.centralcharcond">centralCharCond</a> : int,
    <a href="#fld-dihedralsupercuspidal.frobval">frobVal</a> : ComplexBall.t,
    <a href="#fld-dihedralsupercuspidal.unitphase">unitPhase</a> : PadicExt.elt -&gt; Rational.t
  } -&gt; t
  val <a href="#val-localcomponent">localComponent</a> : newform_data -&gt; t
  val <a href="#val-localcomponentfrommodform">localComponentFromModForm</a> : ModForm.space * ModForm.form * IntInf.int -&gt; t
  val <a href="#val-prime">prime</a> : t -&gt; IntInf.int
  val <a href="#val-kind">kind</a> : t -&gt; rep_kind
  val <a href="#val-supercuspidalkind">supercuspidalKind</a> : t -&gt; supercuspidal_kind option
  val <a href="#val-conductorexponent">conductorExponent</a> : t -&gt; int
  val <a href="#val-centralcharacterconductor">centralCharacterConductor</a> : t -&gt; int
  val <a href="#val-isunramified">isUnramified</a> : t -&gt; bool
  val <a href="#val-isprincipalseries">isPrincipalSeries</a> : t -&gt; bool
  val <a href="#val-isspecial">isSpecial</a> : t -&gt; bool
  val <a href="#val-issteinberg">isSteinberg</a> : t -&gt; bool
  val <a href="#val-issupercuspidal">isSupercuspidal</a> : t -&gt; bool
  val <a href="#val-istempered">isTempered</a> : t -&gt; bool
  val <a href="#val-isminimal">isMinimal</a> : t -&gt; bool
  val <a href="#val-minimaltwistconductor">minimalTwistConductor</a> : t -&gt; int
  val <a href="#val-hasnonzeromonodromy">hasNonzeroMonodromy</a> : t -&gt; bool
  val <a href="#val-eulerfactor">eulerFactor</a> : t -&gt; RatPoly.t
  val <a href="#val-localrootnumber">localRootNumber</a> : int -&gt; t -&gt; ComplexBall.t option
  val <a href="#val-weildeligne">weilDeligne</a> : t -&gt; LocalGalRep.rep option
  val <a href="#val-tostring">toString</a> : t -&gt; string
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Smooth irreducible admissible representation `pi` of `GL_2(Q_p)`.

### <a name="type-rep_kind"></a>`rep_kind`

```sml
datatype rep_kind =
    PrincipalSeries
  | Special
  | Supercuspidal
```

Langlands classification type of an admissible representation of `GL_2(Q_p)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-principalseries"></a>`PrincipalSeries` |  | Irreducible parabolic induction `PS(chi_1, chi_2)`. |
| <a name="con-special"></a>`Special` |  | Steinberg or twisted special representation `Sp(2) (x) chi`. |
| <a name="con-supercuspidal"></a>`Supercuspidal` |  | Irreducible supercuspidal representation (dihedral or exceptional). |

### <a name="type-supercuspidal_kind"></a>`supercuspidal_kind`

```sml
datatype supercuspidal_kind =
    DihedralUnramified
  | DihedralRamified
  | Exceptional
```

Fine subtype of a supercuspidal representation of `GL_2(Q_p)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dihedralunramified"></a>`DihedralUnramified` |  | Induced from a character of the unramified quadratic extension `Q_{p^2}`. |
| <a name="con-dihedralramified"></a>`DihedralRamified` |  | Induced from a character of a ramified quadratic extension of `Q_p`. |
| <a name="con-exceptional"></a>`Exceptional` |  | Non-dihedral (`p = 2`) tetrahedral or octahedral supercuspidal representation. |

### <a name="type-newform_data"></a>`newform_data`

```sml
type newform_data = {
  prime : IntInf.int,
  level : IntInf.int,
  weight : int,
  nebentypusConductor : IntInf.int,
  ap : Rational.t,
  apCharPoly : RatPoly.t option,
  atkinLehnerSign : int option,
  minimalTwistLevel : IntInf.int option
}
```

Explicit classical newform invariants used by Loeffler-Weinstein local classification at [`prime`](#val-prime).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newform_data.prime"></a>`prime` | `IntInf.int` | Local prime `p`. |
| <a name="fld-newform_data.level"></a>`level` | `IntInf.int` | Global newform level `N >= 1`. |
| <a name="fld-newform_data.weight"></a>`weight` | `int` | Modular weight `k >= 1`. |
| <a name="fld-newform_data.nebentypusconductor"></a>`nebentypusConductor` | `IntInf.int` | Conductor of the global Nebentypus character `chi` (`1` for `Gamma_0`). |
| <a name="fld-newform_data.ap"></a>`ap` | `Rational.t` | `p`\-th Fourier / Hecke eigenvalue `a_p` (or `0` when irrational/ramified). |
| <a name="fld-newform_data.apcharpoly"></a>`apCharPoly` | `RatPoly.t option` | Optional minimal polynomial of `a_p` over `Q` when non-rational. |
| <a name="fld-newform_data.atkinlehnersign"></a>`atkinLehnerSign` | `int option` | Optional Atkin-Lehner eigenvalue `w_p in {~1, 1}`. |
| <a name="fld-newform_data.minimaltwistlevel"></a>`minimalTwistLevel` | `IntInf.int option` | Optional minimal level over all Dirichlet character twists of the newform. |

## Direct constructors

### <a name="val-principalseries"></a>`principalSeries`

```sml
val principalSeries : {
  prime : IntInf.int,
  chi1 : LocalGalRep.rep,
  chi2 : LocalGalRep.rep
} -> t
```

`principalSeries {prime, chi1, chi2}` constructs `PS(chi1, chi2)` from two 1D [`LocalGalRep.rep`](../../padic/sig/LOCAL_GAL_REP.md#type-rep) characters at `prime`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid prime or non-1D characters.

**Equivalents** Magma V2.30 H152 [`PrincipalSeries`](#con-principalseries).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-principalseries.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-principalseries.chi1"></a>`chi1` | `LocalGalRep.rep` |  |
| <a name="fld-principalseries.chi2"></a>`chi2` | `LocalGalRep.rep` |  |

### <a name="val-unramifiedprincipalseries"></a>`unramifiedPrincipalSeries`

```sml
val unramifiedPrincipalSeries : {
  prime : IntInf.int,
  weight : int,
  ap : Rational.t,
  chiAtP : Rational.t
} -> t
```

`unramifiedPrincipalSeries {prime, weight, ap, chiAtP}` constructs an unramified `PS` with Euler factor `1 - ap*T + chiAtP*p^(weight-1)*T^2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prime` is not prime, `weight < 1`, or `chiAtP = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unramifiedprincipalseries.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-unramifiedprincipalseries.weight"></a>`weight` | `int` |  |
| <a name="fld-unramifiedprincipalseries.ap"></a>`ap` | `Rational.t` |  |
| <a name="fld-unramifiedprincipalseries.chiatp"></a>`chiAtP` | `Rational.t` |  |

### <a name="val-steinberg"></a>`steinberg`

```sml
val steinberg : {
  prime : IntInf.int,
  sign : int,
  weight : int
} -> t
```

`steinberg {prime, sign, weight}` constructs the unramified-twisted Steinberg representation `St_p` with `a_p = sign * p^((weight-2)/2)`.

Requires `sign in {~1, 1}` and even `weight >= 2`. Local root number is `~sign`, conductor exponent is `1`, and monodromy `N <> 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid parameters.

**Equivalents** Magma V2.30 H152 `SpecialRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-steinberg.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-steinberg.sign"></a>`sign` | `int` |  |
| <a name="fld-steinberg.weight"></a>`weight` | `int` |  |

### <a name="val-special"></a>`special`

```sml
val special : {
  prime : IntInf.int,
  twist : LocalGalRep.rep
} -> t
```

`special {prime, twist}` constructs the twisted special representation `Sp(2) (x) twist` from 1D character `twist`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid prime or non-1D `twist`.

**Equivalents** Magma V2.30 H152 `SpecialRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-special.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-special.twist"></a>`twist` | `LocalGalRep.rep` |  |

### <a name="val-dihedralsupercuspidal"></a>`dihedralSupercuspidal`

```sml
val dihedralSupercuspidal : {
  prime : IntInf.int,
  quadField : LocalField.field,
  condExp : int,
  centralCharCond : int,
  frobVal : ComplexBall.t,
  unitPhase : PadicExt.elt -> Rational.t
} -> t
```

`dihedralSupercuspidal {prime, quadField, condExp, centralCharCond, frobVal, unitPhase}` builds `Ind_{E/Q_p}(chi)` on quadratic `quadField`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid quadratic field or conductor.

**Equivalents** Magma V2.30 H152 `SupercuspidalRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dihedralsupercuspidal.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-dihedralsupercuspidal.quadfield"></a>`quadField` | `LocalField.field` |  |
| <a name="fld-dihedralsupercuspidal.condexp"></a>`condExp` | `int` |  |
| <a name="fld-dihedralsupercuspidal.centralcharcond"></a>`centralCharCond` | `int` |  |
| <a name="fld-dihedralsupercuspidal.frobval"></a>`frobVal` | `ComplexBall.t` |  |
| <a name="fld-dihedralsupercuspidal.unitphase"></a>`unitPhase` | `PadicExt.elt -> Rational.t` |  |

## Local components of classical newforms

### <a name="val-localcomponent"></a>`localComponent`

```sml
val localComponent : newform_data -> t
```

`localComponent data` classifies the local representation `pi_p(f)` at `#prime data` using Loeffler-Weinstein criteria.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on inconsistent level, weight, conductor, or Atkin-Lehner sign.

**Equivalents** Magma V2.30 H152 `LocalComponent`.

### <a name="val-localcomponentfrommodform"></a>`localComponentFromModForm`

```sml
val localComponentFromModForm : ModForm.space * ModForm.form * IntInf.int -> t
```

`localComponentFromModForm (space, form, prime)` computes the local component `pi_p(form)` of a [`ModForm.form`](../sig/MOD_FORM.md#type-form) newform at `prime`.

Uses [`ModForm.params`](../sig/MOD_FORM.md#val-params), [`ModForm.coef`](../sig/MOD_FORM.md#val-coef), [`ModForm.isCm`](../sig/MOD_FORM.md#val-iscm), and quadratic-twist conductor testing to determine the exact local type.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prime` is not prime or `form` is invalid.

**Equivalents** Magma V2.30 H152 `LocalComponent`.

## Predicates, invariants, Euler factors, root numbers, and Weil-Deligne bridge

### <a name="val-prime"></a>`prime`

```sml
val prime : t -> IntInf.int
```

`prime pi` returns the residue prime `p` of `pi`.

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> rep_kind
```

`kind pi` returns the Langlands classification type ([`PrincipalSeries`](#con-principalseries), [`Special`](#con-special), or [`Supercuspidal`](#con-supercuspidal)).

### <a name="val-supercuspidalkind"></a>`supercuspidalKind`

```sml
val supercuspidalKind : t -> supercuspidal_kind option
```

`supercuspidalKind pi` returns `SOME sk` if `pi` is supercuspidal, else `NONE`.

### <a name="val-conductorexponent"></a>`conductorExponent`

```sml
val conductorExponent : t -> int
```

`conductorExponent pi` returns the exact Artin conductor exponent `c(pi) >= 0` (`p^c || N`).

**Equivalents** Magma V2.30 H152 `Conductor`.

### <a name="val-centralcharacterconductor"></a>`centralCharacterConductor`

```sml
val centralCharacterConductor : t -> int
```

`centralCharacterConductor pi` returns the conductor exponent `c(omega_pi) >= 0` of the central character.

### <a name="val-isunramified"></a>`isUnramified`

```sml
val isUnramified : t -> bool
```

`isUnramified pi` returns `true` iff `conductorExponent pi = 0`.

### <a name="val-isprincipalseries"></a>`isPrincipalSeries`

```sml
val isPrincipalSeries : t -> bool
```

`isPrincipalSeries pi` returns `true` iff `kind pi = PrincipalSeries`.

### <a name="val-isspecial"></a>`isSpecial`

```sml
val isSpecial : t -> bool
```

`isSpecial pi` returns `true` iff `kind pi = Special`.

### <a name="val-issteinberg"></a>`isSteinberg`

```sml
val isSteinberg : t -> bool
```

`isSteinberg pi` returns `true` iff `pi` is an unramified-twisted Steinberg representation ([`Special`](#con-special) with `conductorExponent = 1`).

### <a name="val-issupercuspidal"></a>`isSupercuspidal`

```sml
val isSupercuspidal : t -> bool
```

`isSupercuspidal pi` returns `true` iff `kind pi = Supercuspidal`.

### <a name="val-istempered"></a>`isTempered`

```sml
val isTempered : t -> bool
```

`isTempered pi` returns `true` iff `pi` is tempered (always true for local components of classical newforms).

### <a name="val-isminimal"></a>`isMinimal`

```sml
val isMinimal : t -> bool
```

`isMinimal pi` returns `true` iff `conductorExponent pi = minimalTwistConductor pi`.

**Equivalents** Magma V2.30 H152 `IsMinimal`.

### <a name="val-minimaltwistconductor"></a>`minimalTwistConductor`

```sml
val minimalTwistConductor : t -> int
```

`minimalTwistConductor pi` returns the minimal conductor exponent over all 1D character twists `pi (x) chi`.

### <a name="val-hasnonzeromonodromy"></a>`hasNonzeroMonodromy`

```sml
val hasNonzeroMonodromy : t -> bool
```

`hasNonzeroMonodromy pi` returns `true` iff the attached Weil-Deligne monodromy operator `N` is nonzero (`isSpecial pi`).

### <a name="val-eulerfactor"></a>`eulerFactor`

```sml
val eulerFactor : t -> RatPoly.t
```

`eulerFactor pi` returns the exact local Euler polynomial `L_p(pi, T)^(-1)` in `Q[T]`.

Equals `1 - a_p*T + chi(p)*p^(k-1)*T^2` for unramified [`PrincipalSeries`](#con-principalseries), `1 - alpha*T` for unramified-twist `Steinberg`
and conductor-matching ramified [`PrincipalSeries`](#con-principalseries), and `1` for supercuspidal and totally ramified representations.

**Equivalents** Magma V2.30 H152 `EulerFactor`.

### <a name="val-localrootnumber"></a>`localRootNumber`

```sml
val localRootNumber : int -> t -> ComplexBall.t option
```

`localRootNumber prec pi` returns `SOME w_p` (local root number on the unit circle at `prec` bits) when determined, else `NONE`.

**Equivalents** Magma V2.30 H152 `RootNumber`.

### <a name="val-weildeligne"></a>`weilDeligne`

```sml
val weilDeligne : t -> LocalGalRep.rep option
```

`weilDeligne pi` returns `SOME wd` giving the attached 2-dimensional [`LocalGalRep.rep`](../../padic/sig/LOCAL_GAL_REP.md#type-rep) via local Langlands, or `NONE` if unspecified.

**Equivalents** Magma V2.30 H152 `WeilDeligneRepresentation`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString pi` returns a concise human-readable ASCII summary of `pi`.

---

<sub>Generated by runedoc from lib/math/modform/admissible\_gl2\_sig.sml; do not edit.</sub>
