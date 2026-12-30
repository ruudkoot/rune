# signature MAGMA_CRV_ELL_FUN

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_ELL_FUN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_ell_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_ELL_FUN
structure MagmaCrvEllFun :> MAGMA_CRV_ELL_FUN where type 'a curve = 'a EllFun.curve and type 'a alg_curve = 'a EllFun.alg_curve
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvEllFun`](../str/MagmaCrvEllFun.md) | Magma V2.30 typed Elliptic Curves over Function Fields compatibility facade (`H134`). | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

Magma V2.30 Elliptic Curves over Function Fields compatibility facade (`H134`).

**Equivalents** Magma V2.30 `H134` (`EllipticCurve`, [`LocalInformation`](#val-localinformation),
[`BadPlaces`](#val-badplaces), [`Conductor`](#val-conductor), [`KodairaSymbol`](#val-kodairasymbol), [`TamagawaNumber`](#val-tamagawanumber), [`MinimalModel`](#val-minimalmodel),
[`GeometricEulerCharacteristic`](#val-geometriceulercharacteristic), [`TorsionSubgroup`](#val-torsionsubgroup), [`Height`](#val-height),
[`HeightPairing`](#val-heightpairing), [`TwoSelmerGroup`](#val-twoselmergroup), [`LFunction`](#val-lfunction), `AnalyticRank`).

## Interface

<pre>
signature MAGMA_CRV_ELL_FUN =
sig
  type 'a <a href="#type-curve">curve</a>
  type 'a <a href="#type-alg_curve">alg_curve</a>
  type <a href="#type-kodaira">kodaira</a> = EllFun.kodaira
  type <a href="#type-reduction_type">reduction_type</a> = EllFun.reduction_type
  type 'a <a href="#type-place">place</a> = 'a EllFun.place
  type 'a <a href="#type-local_info">local_info</a> = 'a EllFun.local_info
  type 'a <a href="#type-conductor_divisor">conductor_divisor</a> = 'a EllFun.conductor_divisor
  type 'a <a href="#type-torsion_info">torsion_info</a> = 'a EllFun.torsion_info
  type <a href="#type-selmer_bound">selmer_bound</a> = EllFun.selmer_bound
  type <a href="#type-l_function">l_function</a> = EllFun.l_function
  type 'a <a href="#type-alg_local_info">alg_local_info</a> = 'a EllFun.alg_local_info
  val <a href="#val-ellipticcurveq">EllipticCurveQ</a> : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -&gt; Rational.t curve
  val <a href="#val-ellipticcurveff">EllipticCurveFF</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field
      * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
      -&gt; FiniteField.elt curve
  val <a href="#val-basefield">BaseField</a> : 'a curve -&gt; 'a RatFunField.uni_field
  val <a href="#val-weierstrassmodel">WeierstrassModel</a> : 'a curve -&gt; 'a RatFunField.uni_elt Ell.weierstrass
  val <a href="#val-discriminant">Discriminant</a> : 'a curve -&gt; 'a RatFunField.uni_elt
  val <a href="#val-jinvariant">jInvariant</a> : 'a curve -&gt; 'a RatFunField.uni_elt
  val <a href="#val-isisotrivial">IsIsotrivial</a> : 'a curve -&gt; bool
  val <a href="#val-isconstantcurve">IsConstantCurve</a> : 'a curve -&gt; bool
  val <a href="#val-isoncurve">IsOnCurve</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; bool
  val <a href="#val-pointequal">PointEqual</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; bool
  val <a href="#val-add">Add</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-neg">Neg</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-sub">Sub</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-scalarmul">ScalarMul</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-changecurve">ChangeCurve</a> : 'a curve * 'a RatFunField.uni_elt Ell.change -&gt; 'a curve
  val <a href="#val-changepoint">ChangePoint</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-kodairatostring">KodairaToString</a> : kodaira -&gt; string
  val <a href="#val-placedegree">PlaceDegree</a> : 'a place -&gt; int
  val <a href="#val-localinformation">LocalInformation</a> : 'a curve * 'a place -&gt; 'a local_info
  val <a href="#val-badplaces">BadPlaces</a> : 'a curve -&gt; 'a place list
  val <a href="#val-conductor">Conductor</a> : 'a curve -&gt; 'a conductor_divisor
  val <a href="#val-kodairasymbol">KodairaSymbol</a> : 'a curve * 'a place -&gt; kodaira
  val <a href="#val-tamagawanumber">TamagawaNumber</a> : 'a curve * 'a place -&gt; int
  val <a href="#val-minimalmodel">MinimalModel</a> : 'a curve -&gt; 'a curve * 'a RatFunField.uni_elt Ell.change
  val <a href="#val-geometriceulercharacteristic">GeometricEulerCharacteristic</a> : 'a curve -&gt; int
  val <a href="#val-torsionsubgroup">TorsionSubgroup</a> : 'a curve -&gt; 'a torsion_info
  val <a href="#val-height">Height</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; Rational.t
  val <a href="#val-heightpairing">HeightPairing</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; Rational.t
  val <a href="#val-twoselmergroup">TwoSelmerGroup</a> : 'a curve -&gt; selmer_bound
  val <a href="#val-lfunction">LFunction</a> : FiniteField.elt curve -&gt; l_function
  val <a href="#val-ellipticcurvealgfun">EllipticCurveAlgFun</a> : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -&gt; 'a alg_curve
  val <a href="#val-algmodel">AlgModel</a> : 'a alg_curve -&gt; 'a AlgFunField.elt Ell.weierstrass
  val <a href="#val-algadd">AlgAdd</a> : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -&gt; 'a AlgFunField.elt Ell.point
  val <a href="#val-alglocalinformation">AlgLocalInformation</a> : 'a alg_curve * 'a Places.place -&gt; 'a alg_local_info
  val <a href="#val-algconductor">AlgConductor</a> : 'a alg_curve -&gt; 'a Divisor.divisor
end
</pre>

### <a name="type-curve"></a>`curve`

```sml
type 'a curve
```

Elliptic curve over univariate rational function field `K(t)` (`'a EllFun.curve`, refined via `where type`).

### <a name="type-alg_curve"></a>`alg_curve`

```sml
type 'a alg_curve
```

Elliptic curve over algebraic function field `F / K(x)` (`'a EllFun.alg_curve`, refined via `where type`).

### <a name="type-kodaira"></a>`kodaira`

```sml
type kodaira = EllFun.kodaira
```

Kodaira fiber type classification ([`EllFun.kodaira`](../../../math/curve/sig/ELL_FUN.md#type-kodaira)).

### <a name="type-reduction_type"></a>`reduction_type`

```sml
type reduction_type = EllFun.reduction_type
```

Reduction type summary ([`EllFun.reduction_type`](../../../math/curve/sig/ELL_FUN.md#type-reduction_type)).

### <a name="type-place"></a>`place`

```sml
type 'a place = 'a EllFun.place
```

Place of rational function field `K(t)` (`'a EllFun.place`).

### <a name="type-local_info"></a>`local_info`

```sml
type 'a local_info = 'a EllFun.local_info
```

Local Tate reduction data over `K(t)` (`'a EllFun.local_info`).

### <a name="type-conductor_divisor"></a>`conductor_divisor`

```sml
type 'a conductor_divisor = 'a EllFun.conductor_divisor
```

Conductor divisor over `K(t)` (`'a EllFun.conductor_divisor`).

### <a name="type-torsion_info"></a>`torsion_info`

```sml
type 'a torsion_info = 'a EllFun.torsion_info
```

Torsion subgroup data over `K(t)` (`'a EllFun.torsion_info`).

### <a name="type-selmer_bound"></a>`selmer_bound`

```sml
type selmer_bound = EllFun.selmer_bound
```

Result of 2-Selmer / Shioda-Tate rank bounding ([`EllFun.selmer_bound`](../../../math/curve/sig/ELL_FUN.md#type-selmer_bound)).

### <a name="type-l_function"></a>`l_function`

```sml
type l_function = EllFun.l_function
```

Exact `L`\-function polynomial over `F_q(t)` ([`EllFun.l_function`](../../../math/curve/sig/ELL_FUN.md#type-l_function)).

### <a name="type-alg_local_info"></a>`alg_local_info`

```sml
type 'a alg_local_info = 'a EllFun.alg_local_info
```

Local Tate reduction data over algebraic function field `F` (`'a EllFun.alg_local_info`).

### <a name="val-ellipticcurveq"></a>`EllipticCurveQ`

```sml
val EllipticCurveQ : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -> Rational.t curve
```

`EllipticCurveQ (qt, w)` creates an elliptic curve over `Q(t)`.

### <a name="val-ellipticcurveff"></a>`EllipticCurveFF`

```sml
val EllipticCurveFF :
    FiniteField.field * FiniteField.elt RatFunField.uni_field
    * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
    -> FiniteField.elt curve
```

`EllipticCurveFF (ff, kt, w)` creates an elliptic curve over `F_q(t)`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'a curve -> 'a RatFunField.uni_field
```

`BaseField e` returns the underlying rational function field `K(t)`.

### <a name="val-weierstrassmodel"></a>`WeierstrassModel`

```sml
val WeierstrassModel : 'a curve -> 'a RatFunField.uni_elt Ell.weierstrass
```

`WeierstrassModel e` returns the Weierstrass coefficients of `e`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a curve -> 'a RatFunField.uni_elt
```

`Discriminant e` returns the Weierstrass discriminant in `K(t)`.

### <a name="val-jinvariant"></a>`jInvariant`

```sml
val jInvariant : 'a curve -> 'a RatFunField.uni_elt
```

`jInvariant e` returns the `j`\-invariant in `K(t)`.

### <a name="val-isisotrivial"></a>`IsIsotrivial`

```sml
val IsIsotrivial : 'a curve -> bool
```

`IsIsotrivial e` tests whether `jInvariant e` lies in the constant field `K`.

### <a name="val-isconstantcurve"></a>`IsConstantCurve`

```sml
val IsConstantCurve : 'a curve -> bool
```

`IsConstantCurve e` tests whether `e` is isomorphic to a constant curve over `K`.

### <a name="val-isoncurve"></a>`IsOnCurve`

```sml
val IsOnCurve : 'a curve * 'a RatFunField.uni_elt Ell.point -> bool
```

`IsOnCurve (e, pt)` tests whether `pt` lies on `e`.

### <a name="val-pointequal"></a>`PointEqual`

```sml
val PointEqual : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool
```

`PointEqual (e, p, q)` tests exact point equality on `e`.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`Add (e, p, q)` computes `p + q` in `E(K(t))`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : 'a curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`Neg (e, p)` computes `-p` in `E(K(t))`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`Sub (e, p, q)` computes `p - q` in `E(K(t))`.

### <a name="val-scalarmul"></a>`ScalarMul`

```sml
val ScalarMul : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point
```

`ScalarMul (e, p, n)` computes `[n]p` in `E(K(t))`.

### <a name="val-changecurve"></a>`ChangeCurve`

```sml
val ChangeCurve : 'a curve * 'a RatFunField.uni_elt Ell.change -> 'a curve
```

`ChangeCurve (e, ch)` applies coordinate change `ch` to `e`.

### <a name="val-changepoint"></a>`ChangePoint`

```sml
val ChangePoint : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -> 'a RatFunField.uni_elt Ell.point
```

`ChangePoint (e, pt, ch)` transforms point `pt` under `ch`.

### <a name="val-kodairatostring"></a>`KodairaToString`

```sml
val KodairaToString : kodaira -> string
```

`KodairaToString k` formats Kodaira symbol `k` as ASCII text.

### <a name="val-placedegree"></a>`PlaceDegree`

```sml
val PlaceDegree : 'a place -> int
```

`PlaceDegree v` returns the degree of place `v` over `K`.

### <a name="val-localinformation"></a>`LocalInformation`

```sml
val LocalInformation : 'a curve * 'a place -> 'a local_info
```

`LocalInformation (e, v)` runs Tate's algorithm at place `v`.

### <a name="val-badplaces"></a>`BadPlaces`

```sml
val BadPlaces : 'a curve -> 'a place list
```

`BadPlaces e` returns all places of bad minimal reduction of `e`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : 'a curve -> 'a conductor_divisor
```

`Conductor e` computes the conductor divisor and degree of `e`.

### <a name="val-kodairasymbol"></a>`KodairaSymbol`

```sml
val KodairaSymbol : 'a curve * 'a place -> kodaira
```

`KodairaSymbol (e, v)` returns the Kodaira symbol at place `v`.

### <a name="val-tamagawanumber"></a>`TamagawaNumber`

```sml
val TamagawaNumber : 'a curve * 'a place -> int
```

`TamagawaNumber (e, v)` returns the local Tamagawa number `c_v`.

### <a name="val-minimalmodel"></a>`MinimalModel`

```sml
val MinimalModel : 'a curve -> 'a curve * 'a RatFunField.uni_elt Ell.change
```

`MinimalModel e` computes a minimal model over `K(t)` and coordinate change.

### <a name="val-geometriceulercharacteristic"></a>`GeometricEulerCharacteristic`

```sml
val GeometricEulerCharacteristic : 'a curve -> int
```

`GeometricEulerCharacteristic e` computes the geometric Euler characteristic `chi(S)`.

### <a name="val-torsionsubgroup"></a>`TorsionSubgroup`

```sml
val TorsionSubgroup : 'a curve -> 'a torsion_info
```

`TorsionSubgroup e` computes the exact torsion subgroup `E(K(t))_tors`.

### <a name="val-height"></a>`Height`

```sml
val Height : 'a curve * 'a RatFunField.uni_elt Ell.point -> Rational.t
```

`Height (e, pt)` computes the exact rational Shioda Neron-Tate height `<pt, pt>`.

### <a name="val-heightpairing"></a>`HeightPairing`

```sml
val HeightPairing : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t
```

`HeightPairing (e, p, q)` computes the exact rational height pairing `<p, q>`.

### <a name="val-twoselmergroup"></a>`TwoSelmerGroup`

```sml
val TwoSelmerGroup : 'a curve -> selmer_bound
```

`TwoSelmerGroup e` computes 2-Selmer and Shioda-Tate rank bounds for `e`.

### <a name="val-lfunction"></a>`LFunction`

```sml
val LFunction : FiniteField.elt curve -> l_function
```

`LFunction e` computes the exact polynomial `L(E / F_q(t), T)` and invariants.

### <a name="val-ellipticcurvealgfun"></a>`EllipticCurveAlgFun`

```sml
val EllipticCurveAlgFun : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -> 'a alg_curve
```

`EllipticCurveAlgFun (f, w)` creates an elliptic curve over algebraic function field `f`.

### <a name="val-algmodel"></a>`AlgModel`

```sml
val AlgModel : 'a alg_curve -> 'a AlgFunField.elt Ell.weierstrass
```

`AlgModel e` returns the Weierstrass model of `e / F`.

### <a name="val-algadd"></a>`AlgAdd`

```sml
val AlgAdd : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point
```

`AlgAdd (e, p, q)` computes `p + q` on `e / F`.

### <a name="val-alglocalinformation"></a>`AlgLocalInformation`

```sml
val AlgLocalInformation : 'a alg_curve * 'a Places.place -> 'a alg_local_info
```

`AlgLocalInformation (e, pl)` runs Tate's algorithm at place `pl` of `F`.

### <a name="val-algconductor"></a>`AlgConductor`

```sml
val AlgConductor : 'a alg_curve -> 'a Divisor.divisor
```

`AlgConductor e` computes the conductor divisor of `e / F`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell\_sig.sml; do not edit.</sub>
