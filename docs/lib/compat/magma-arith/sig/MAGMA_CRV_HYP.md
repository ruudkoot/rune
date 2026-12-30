# signature MAGMA_CRV_HYP

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_HYP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 67 of 67 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_HYP
structure MagmaCrvHyp :> MAGMA_CRV_HYP where type 'a divisor = 'a JacHyp.divisor
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvHyp`](../str/MagmaCrvHyp.md) | Magma V2.30 typed compatibility facades for Hyperelliptic Curves (`H137`), Modular Curves (`H140`), Small Modular Curves (`H141`), Congruence Subgroups of `PSL_2(R)` (`H142`), and Arithmetic Fuchsian Groups and Shimura Curves (`H143`). | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

Magma V2.30 Hyperelliptic Curves and Jacobians compatibility facade (`H137`).

**Equivalents** Magma V2.30 `H137` ([`HyperellipticCurve`](#val-hyperellipticcurve), `Jacobian`,
[`IgusaClebschInvariants`](#val-igusaclebschinvariants), [`IgusaInvariants`](#val-igusainvariants), [`ShiodaInvariants`](#val-shiodainvariants),
[`TwoSelmerGroup`](#val-twoselmergroup), [`TorsionSubgroup`](#val-torsionsubgroup), [`Chabauty0`](#val-chabauty0), [`Chabauty`](#val-chabauty),
[`KummerSurface`](#val-kummersurface), [`CanonicalHeight`](#val-canonicalheight), [`RichelotIsogenousSurfaces`](#val-richelotisogenoussurfaces)).

## Contents

[Curves, models, reduction, periods, and points (\`Hyperell\`)](#curves-models-reduction-periods-and-points-hyperell) &middot;
[Jacobians, Cantor arithmetic, invariants, 2-Selmer, Chabauty, Kummer, and Richelot (\`JacHyp\`)](#jacobians-cantor-arithmetic-invariants-2-selmer-chabauty-kummer-and-richelot-jachyp)

## Interface

<pre>
signature MAGMA_CRV_HYP =
sig
  type 'a <a href="#type-curve">curve</a> = 'a Hyperell.curve
  type 'a <a href="#type-point">point</a> = 'a Hyperell.point
  type 'a <a href="#type-change">change</a> = 'a Hyperell.change
  type <a href="#type-igusa_invs">igusa_invs</a> = Hyperell.igusa_invs
  type <a href="#type-genus2_red">genus2_red</a> = Hyperell.genus2_red
  type 'a <a href="#type-divisor">divisor</a>
  type <a href="#type-igusa_clebsch">igusa_clebsch</a> = JacHyp.igusa_clebsch
  type <a href="#type-shioda_invs">shioda_invs</a> = JacHyp.shioda_invs
  type <a href="#type-group_ff_result">group_ff_result</a> = JacHyp.group_ff_result
  type <a href="#type-two_selmer_result">two_selmer_result</a> = JacHyp.two_selmer_result
  type <a href="#type-torsion_result">torsion_result</a> = JacHyp.torsion_result
  type <a href="#type-chabauty_result">chabauty_result</a> = JacHyp.chabauty_result
  type <a href="#type-kummer_point">kummer_point</a> = JacHyp.kummer_point
  type <a href="#type-kummer_surface">kummer_surface</a> = JacHyp.kummer_surface
  type <a href="#type-richelot_result">richelot_result</a> = JacHyp.richelot_result
  val <a href="#val-hyperellipticcurve">HyperellipticCurve</a> : 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a curve
  val <a href="#val-discriminant">Discriminant</a> : Rational.t curve -&gt; Rational.t
  val <a href="#val-genus">Genus</a> : 'a curve -&gt; int
  val <a href="#val-isoncurve">IsOnCurve</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a point -&gt; bool
  val <a href="#val-ordinate">Ordinate</a> : Rational.t curve * Rational.t -&gt; Rational.t list
  val <a href="#val-changecurve">ChangeCurve</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a change -&gt; 'a curve
  val <a href="#val-changepoint">ChangePoint</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-changepointinv">ChangePointInv</a> : 'a RingCtx.field_ctx -&gt; 'a point * 'a change -&gt; 'a point
  val <a href="#val-composechange">ComposeChange</a> : 'a RingCtx.field_ctx -&gt; 'a change * 'a change -&gt; 'a change
  val <a href="#val-invertchange">InvertChange</a> : 'a RingCtx.field_ctx -&gt; 'a change -&gt; 'a change
  val <a href="#val-genus2reduction">Genus2Reduction</a> : Rational.t curve * IntInf.int option -&gt; genus2_red
  val <a href="#val-reducedmodel">ReducedModel</a> : Rational.t curve -&gt; Rational.t curve * Rational.t change
  val <a href="#val-minimalweierstrassmodel">MinimalWeierstrassModel</a> : Rational.t curve -&gt; Rational.t curve * Rational.t change
  val <a href="#val-minimaldiscriminant">MinimalDiscriminant</a> : Rational.t curve -&gt; IntInf.int
  val <a href="#val-extremalmodels">ExtremalModels</a> : Rational.t curve * IntInf.int -&gt; (Rational.t curve * Rational.t change) list
  val <a href="#val-padicfrobenius">PadicFrobenius</a> : Rational.t curve * IntInf.int * int -&gt; Padic.t vector vector
  val <a href="#val-frobeniuscharacteristicpolynomial">FrobeniusCharacteristicPolynomial</a> : Rational.t curve * IntInf.int -&gt; IntPoly.t
  val <a href="#val-genus2characteristicpolynomial">Genus2CharacteristicPolynomial</a> : Rational.t curve * IntInf.int -&gt; IntPoly.t
  val <a href="#val-bigperiodmatrix">BigPeriodMatrix</a> : int -&gt; ComplexBall.t curve -&gt; BallLinAlg.complex_mat
  val <a href="#val-rationalpoints">RationalPoints</a> : Rational.t curve * IntInf.int -&gt; Rational.t point list
  val <a href="#val-automorphisms">Automorphisms</a> : Rational.t curve -&gt; Rational.t change list
  val <a href="#val-isisomorphic">IsIsomorphic</a> : Rational.t curve * Rational.t curve -&gt; bool * Rational.t change list
  val <a href="#val-zerodivisor">ZeroDivisor</a> : 'a RingCtx.field_ctx -&gt; 'a divisor
  val <a href="#val-iszerodivisor">IsZeroDivisor</a> : 'a RingCtx.field_ctx -&gt; 'a divisor -&gt; bool
  val <a href="#val-mumfordu">MumfordU</a> : 'a divisor -&gt; 'a PolyCtx.poly
  val <a href="#val-mumfordv">MumfordV</a> : 'a divisor -&gt; 'a PolyCtx.poly
  val <a href="#val-jacobianelt">JacobianElt</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a divisor
  val <a href="#val-divisorfrompoint">DivisorFromPoint</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a point -&gt; 'a divisor
  val <a href="#val-divisorfrompointpair">DivisorFromPointPair</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a point * 'a point -&gt; 'a divisor
  val <a href="#val-divisorequal">DivisorEqual</a> : 'a RingCtx.field_ctx -&gt; 'a divisor * 'a divisor -&gt; bool
  val <a href="#val-divisorneg">DivisorNeg</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a divisor -&gt; 'a divisor
  val <a href="#val-divisoradd">DivisorAdd</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-divisorsub">DivisorSub</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-divisormul">DivisorMul</a> : 'a RingCtx.field_ctx -&gt; 'a curve * 'a divisor * IntInf.int -&gt; 'a divisor
  val <a href="#val-jacobianorderff">JacobianOrderFF</a> : FiniteField.field * FiniteField.elt curve -&gt; IntInf.int
  val <a href="#val-lpolynomialff">LPolynomialFF</a> : FiniteField.field * FiniteField.elt curve -&gt; IntPoly.t
  val <a href="#val-abeliangroupff">AbelianGroupFF</a> : FiniteField.field * FiniteField.elt curve -&gt; group_ff_result
  val <a href="#val-igusaclebschinvariants">IgusaClebschInvariants</a> : Rational.t curve -&gt; igusa_clebsch
  val <a href="#val-igusainvariants">IgusaInvariants</a> : Rational.t curve -&gt; igusa_invs
  val <a href="#val-absoluteinvariants">AbsoluteInvariants</a> : Rational.t curve -&gt; Rational.t * Rational.t * Rational.t
  val <a href="#val-shiodainvariants">ShiodaInvariants</a> : Rational.t curve -&gt; shioda_invs
  val <a href="#val-twoselmergroup">TwoSelmerGroup</a> : Rational.t curve -&gt; two_selmer_result
  val <a href="#val-torsionsubgroup">TorsionSubgroup</a> : Rational.t curve -&gt; torsion_result
  val <a href="#val-chabauty0">Chabauty0</a> : Rational.t curve -&gt; chabauty_result
  val <a href="#val-chabauty">Chabauty</a> : Rational.t curve * Rational.t divisor * IntInf.int option * int option -&gt; chabauty_result
  val <a href="#val-kummersurface">KummerSurface</a> : int * Rational.t curve -&gt; kummer_surface
  val <a href="#val-tokummer">ToKummer</a> : Rational.t curve * Rational.t divisor -&gt; kummer_point
  val <a href="#val-isonkummer">IsOnKummer</a> : kummer_surface * kummer_point -&gt; bool
  val <a href="#val-kummerdouble">KummerDouble</a> : kummer_surface * kummer_point -&gt; kummer_point
  val <a href="#val-naiveheight">NaiveHeight</a> : kummer_point -&gt; RealBall.t
  val <a href="#val-canonicalheight">CanonicalHeight</a> : int * Rational.t curve * Rational.t divisor -&gt; RealBall.t
  val <a href="#val-richelotisogenoussurfaces">RichelotIsogenousSurfaces</a> : Rational.t curve * (RatPoly.t * RatPoly.t * RatPoly.t) -&gt; richelot_result
end
</pre>

### <a name="type-curve"></a>`curve`

```sml
type 'a curve = 'a Hyperell.curve
```

Hyperelliptic curve `y^2 + q(x)*y = p(x)` (`'a Hyperell.curve`).

### <a name="type-point"></a>`point`

```sml
type 'a point = 'a Hyperell.point
```

Point on a hyperelliptic curve (`'a Hyperell.point`).

### <a name="type-change"></a>`change`

```sml
type 'a change = 'a Hyperell.change
```

Projective coordinate change (`'a Hyperell.change`).

### <a name="type-igusa_invs"></a>`igusa_invs`

```sml
type igusa_invs = Hyperell.igusa_invs
```

Igusa invariants `[J2, J4, J6, J8, J10]` ([`Hyperell.igusa_invs`](../../../math/curve/sig/HYPERELL.md#type-igusa_invs)).

### <a name="type-genus2_red"></a>`genus2_red`

```sml
type genus2_red = Hyperell.genus2_red
```

Liu genus-2 reduction report ([`Hyperell.genus2_red`](../../../math/curve/sig/HYPERELL.md#type-genus2_red)).

### <a name="type-divisor"></a>`divisor`

```sml
type 'a divisor
```

Mumford divisor class in `Jac(C)` (`'a JacHyp.divisor`, refined via `where type`).

### <a name="type-igusa_clebsch"></a>`igusa_clebsch`

```sml
type igusa_clebsch = JacHyp.igusa_clebsch
```

Igusa-Clebsch invariants `[I2, I4, I6, I10]` ([`JacHyp.igusa_clebsch`](../../../math/curve/sig/JAC_HYP.md#type-igusa_clebsch)).

### <a name="type-shioda_invs"></a>`shioda_invs`

```sml
type shioda_invs = JacHyp.shioda_invs
```

Shioda genus-3 invariants `[J2..J10]` ([`JacHyp.shioda_invs`](../../../math/curve/sig/JAC_HYP.md#type-shioda_invs)).

### <a name="type-group_ff_result"></a>`group_ff_result`

```sml
type group_ff_result = JacHyp.group_ff_result
```

Finite-field Jacobian order, L-polynomial, and group structure ([`JacHyp.group_ff_result`](../../../math/curve/sig/JAC_HYP.md#type-group_ff_result)).

### <a name="type-two_selmer_result"></a>`two_selmer_result`

```sml
type two_selmer_result = JacHyp.two_selmer_result
```

Stoll 2-Selmer group output ([`JacHyp.two_selmer_result`](../../../math/curve/sig/JAC_HYP.md#type-two_selmer_result)).

### <a name="type-torsion_result"></a>`torsion_result`

```sml
type torsion_result = JacHyp.torsion_result
```

Rational torsion subgroup output ([`JacHyp.torsion_result`](../../../math/curve/sig/JAC_HYP.md#type-torsion_result)).

### <a name="type-chabauty_result"></a>`chabauty_result`

```sml
type chabauty_result = JacHyp.chabauty_result
```

Chabauty0 / Chabauty-Coleman output ([`JacHyp.chabauty_result`](../../../math/curve/sig/JAC_HYP.md#type-chabauty_result)).

### <a name="type-kummer_point"></a>`kummer_point`

```sml
type kummer_point = JacHyp.kummer_point
```

Projective point on the Kummer surface ([`JacHyp.kummer_point`](../../../math/curve/sig/JAC_HYP.md#type-kummer_point)).

### <a name="type-kummer_surface"></a>`kummer_surface`

```sml
type kummer_surface = JacHyp.kummer_surface
```

Cassels-Flynn Kummer quartic surface ([`JacHyp.kummer_surface`](../../../math/curve/sig/JAC_HYP.md#type-kummer_surface)).

### <a name="type-richelot_result"></a>`richelot_result`

```sml
type richelot_result = JacHyp.richelot_result
```

Explicit Richelot `(2, 2)`\-isogeny result ([`JacHyp.richelot_result`](../../../math/curve/sig/JAC_HYP.md#type-richelot_result)).

## Curves, models, reduction, periods, and points (\`Hyperell\`)

### <a name="val-hyperellipticcurve"></a>`HyperellipticCurve`

```sml
val HyperellipticCurve : 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a curve
```

`HyperellipticCurve (p, q)` builds `y^2 + q(x)*y = p(x)`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : Rational.t curve -> Rational.t
```

`Discriminant c` computes the exact discriminant of `c / Q`.

### <a name="val-genus"></a>`Genus`

```sml
val Genus : 'a curve -> int
```

`Genus c` returns the arithmetic genus of `c`.

### <a name="val-isoncurve"></a>`IsOnCurve`

```sml
val IsOnCurve : 'a RingCtx.field_ctx -> 'a curve * 'a point -> bool
```

`IsOnCurve ctx (c, pt)` tests whether `pt` lies on `c`.

### <a name="val-ordinate"></a>`Ordinate`

```sml
val Ordinate : Rational.t curve * Rational.t -> Rational.t list
```

`Ordinate (c, x)` computes all rational `y` with `(x, y)` on `c / Q`.

### <a name="val-changecurve"></a>`ChangeCurve`

```sml
val ChangeCurve : 'a RingCtx.field_ctx -> 'a curve * 'a change -> 'a curve
```

`ChangeCurve ctx (c, ch)` transforms `c` under coordinate change `ch`.

### <a name="val-changepoint"></a>`ChangePoint`

```sml
val ChangePoint : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`ChangePoint ctx (pt, ch)` transforms point `pt` under `ch`.

### <a name="val-changepointinv"></a>`ChangePointInv`

```sml
val ChangePointInv : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point
```

`ChangePointInv ctx (pt, ch)` applies inverse of `ch` to `pt`.

### <a name="val-composechange"></a>`ComposeChange`

```sml
val ComposeChange : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change
```

`ComposeChange ctx (c1, c2)` composes two hyperelliptic coordinate changes.

### <a name="val-invertchange"></a>`InvertChange`

```sml
val InvertChange : 'a RingCtx.field_ctx -> 'a change -> 'a change
```

`InvertChange ctx ch` inverts coordinate change `ch`.

### <a name="val-genus2reduction"></a>`Genus2Reduction`

```sml
val Genus2Reduction : Rational.t curve * IntInf.int option -> genus2_red
```

`Genus2Reduction (c, primeOpt)` runs Liu's genus-2 reduction globally or at `primeOpt`.

### <a name="val-reducedmodel"></a>`ReducedModel`

```sml
val ReducedModel : Rational.t curve -> Rational.t curve * Rational.t change
```

`ReducedModel c` computes Stoll-Cremona reduction of `c / Q`.

### <a name="val-minimalweierstrassmodel"></a>`MinimalWeierstrassModel`

```sml
val MinimalWeierstrassModel : Rational.t curve -> Rational.t curve * Rational.t change
```

`MinimalWeierstrassModel c` computes a global minimal integral model of `c / Q`.

### <a name="val-minimaldiscriminant"></a>`MinimalDiscriminant`

```sml
val MinimalDiscriminant : Rational.t curve -> IntInf.int
```

`MinimalDiscriminant c` returns the minimal integral discriminant of `c / Q`.

### <a name="val-extremalmodels"></a>`ExtremalModels`

```sml
val ExtremalModels : Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list
```

`ExtremalModels (c, prime)` computes all extremal integral models of `c` at `prime`.

### <a name="val-padicfrobenius"></a>`PadicFrobenius`

```sml
val PadicFrobenius : Rational.t curve * IntInf.int * int -> Padic.t vector vector
```

`PadicFrobenius (c, p, relPrec)` computes the Kedlaya-Harvey `p`\-adic Frobenius matrix.

### <a name="val-frobeniuscharacteristicpolynomial"></a>`FrobeniusCharacteristicPolynomial`

```sml
val FrobeniusCharacteristicPolynomial : Rational.t curve * IntInf.int -> IntPoly.t
```

`FrobeniusCharacteristicPolynomial (c, p)` computes `L_p(T)` at good odd prime `p`.

### <a name="val-genus2characteristicpolynomial"></a>`Genus2CharacteristicPolynomial`

```sml
val Genus2CharacteristicPolynomial : Rational.t curve * IntInf.int -> IntPoly.t
```

`Genus2CharacteristicPolynomial (c, p)` computes the Frobenius polynomial of genus-2 `c` mod `p`.

### <a name="val-bigperiodmatrix"></a>`BigPeriodMatrix`

```sml
val BigPeriodMatrix : int -> ComplexBall.t curve -> BallLinAlg.complex_mat
```

`BigPeriodMatrix prec c` computes the `g x 2g` big period matrix of `c / C`.

### <a name="val-rationalpoints"></a>`RationalPoints`

```sml
val RationalPoints : Rational.t curve * IntInf.int -> Rational.t point list
```

`RationalPoints (c, heightBound)` searches rational points of naive `x`\-height `<= heightBound`.

### <a name="val-automorphisms"></a>`Automorphisms`

```sml
val Automorphisms : Rational.t curve -> Rational.t change list
```

`Automorphisms c` computes the rational automorphism group of `c`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : Rational.t curve * Rational.t curve -> bool * Rational.t change list
```

`IsIsomorphic (c1, c2)` returns `(true, isos)` if `c1 ~= c2` over `Q`, else `(false, [])`.

## Jacobians, Cantor arithmetic, invariants, 2-Selmer, Chabauty, Kummer, and Richelot (\`JacHyp\`)

### <a name="val-zerodivisor"></a>`ZeroDivisor`

```sml
val ZeroDivisor : 'a RingCtx.field_ctx -> 'a divisor
```

`ZeroDivisor ctx` returns the identity Mumford divisor `(1, 0)` in `Jac(C)`.

### <a name="val-iszerodivisor"></a>`IsZeroDivisor`

```sml
val IsZeroDivisor : 'a RingCtx.field_ctx -> 'a divisor -> bool
```

`IsZeroDivisor ctx d` tests whether `d` is the identity divisor.

### <a name="val-mumfordu"></a>`MumfordU`

```sml
val MumfordU : 'a divisor -> 'a PolyCtx.poly
```

`MumfordU d` returns the monic Mumford polynomial `u(x)` of `d`.

### <a name="val-mumfordv"></a>`MumfordV`

```sml
val MumfordV : 'a divisor -> 'a PolyCtx.poly
```

`MumfordV d` returns the Mumford polynomial `v(x)` of `d`.

### <a name="val-jacobianelt"></a>`JacobianElt`

```sml
val JacobianElt : 'a RingCtx.field_ctx -> 'a curve * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a divisor
```

`JacobianElt ctx (c, u, v)` validates and reduces Mumford representation `(u, v)` on `c`.

### <a name="val-divisorfrompoint"></a>`DivisorFromPoint`

```sml
val DivisorFromPoint : 'a RingCtx.field_ctx -> 'a curve * 'a point -> 'a divisor
```

`DivisorFromPoint ctx (c, pt)` embeds `pt` as `[pt - oo]` in `Jac(C)`.

### <a name="val-divisorfrompointpair"></a>`DivisorFromPointPair`

```sml
val DivisorFromPointPair : 'a RingCtx.field_ctx -> 'a curve * 'a point * 'a point -> 'a divisor
```

`DivisorFromPointPair ctx (c, p1, p2)` constructs `[p1 - p2]` in `Jac(C)`.

### <a name="val-divisorequal"></a>`DivisorEqual`

```sml
val DivisorEqual : 'a RingCtx.field_ctx -> 'a divisor * 'a divisor -> bool
```

`DivisorEqual ctx (d1, d2)` tests exact equality of two canonical Mumford divisors.

### <a name="val-divisorneg"></a>`DivisorNeg`

```sml
val DivisorNeg : 'a RingCtx.field_ctx -> 'a curve * 'a divisor -> 'a divisor
```

`DivisorNeg ctx (c, d)` computes `-d` in `Jac(C)`.

### <a name="val-divisoradd"></a>`DivisorAdd`

```sml
val DivisorAdd : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * 'a divisor -> 'a divisor
```

`DivisorAdd ctx (c, d1, d2)` computes `d1 + d2` via Cantor's algorithm.

### <a name="val-divisorsub"></a>`DivisorSub`

```sml
val DivisorSub : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * 'a divisor -> 'a divisor
```

`DivisorSub ctx (c, d1, d2)` computes `d1 - d2` in `Jac(C)`.

### <a name="val-divisormul"></a>`DivisorMul`

```sml
val DivisorMul : 'a RingCtx.field_ctx -> 'a curve * 'a divisor * IntInf.int -> 'a divisor
```

`DivisorMul ctx (c, d, n)` computes `[n]d` in `Jac(C)`.

### <a name="val-jacobianorderff"></a>`JacobianOrderFF`

```sml
val JacobianOrderFF : FiniteField.field * FiniteField.elt curve -> IntInf.int
```

`JacobianOrderFF (f, c)` computes `#Jac(C)(F_q)`.

### <a name="val-lpolynomialff"></a>`LPolynomialFF`

```sml
val LPolynomialFF : FiniteField.field * FiniteField.elt curve -> IntPoly.t
```

`LPolynomialFF (f, c)` computes the zeta numerator polynomial `L(T)` of `c / F_q`.

### <a name="val-abeliangroupff"></a>`AbelianGroupFF`

```sml
val AbelianGroupFF : FiniteField.field * FiniteField.elt curve -> group_ff_result
```

`AbelianGroupFF (f, c)` computes the finite abelian group structure of `Jac(C)(F_q)`.

### <a name="val-igusaclebschinvariants"></a>`IgusaClebschInvariants`

```sml
val IgusaClebschInvariants : Rational.t curve -> igusa_clebsch
```

`IgusaClebschInvariants c` computes `[I2, I4, I6, I10]` of genus-2 curve `c`.

### <a name="val-igusainvariants"></a>`IgusaInvariants`

```sml
val IgusaInvariants : Rational.t curve -> igusa_invs
```

`IgusaInvariants c` computes `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

### <a name="val-absoluteinvariants"></a>`AbsoluteInvariants`

```sml
val AbsoluteInvariants : Rational.t curve -> Rational.t * Rational.t * Rational.t
```

`AbsoluteInvariants c` returns `GL_2`\-invariant absolute ratios for genus-2 `c`.

### <a name="val-shiodainvariants"></a>`ShiodaInvariants`

```sml
val ShiodaInvariants : Rational.t curve -> shioda_invs
```

`ShiodaInvariants c` computes the nine Shioda invariants `J2..J10` of genus-3 `c`.

### <a name="val-twoselmergroup"></a>`TwoSelmerGroup`

```sml
val TwoSelmerGroup : Rational.t curve -> two_selmer_result
```

`TwoSelmerGroup c` computes Stoll's 2-Selmer group of `Jac(C) / Q`.

### <a name="val-torsionsubgroup"></a>`TorsionSubgroup`

```sml
val TorsionSubgroup : Rational.t curve -> torsion_result
```

`TorsionSubgroup c` computes `Jac(C)(Q)_tors` for genus-2 `c`.

### <a name="val-chabauty0"></a>`Chabauty0`

```sml
val Chabauty0 : Rational.t curve -> chabauty_result
```

`Chabauty0 c` certifies all rational points `C(Q)` when `rank Jac(C)(Q) = 0`.

### <a name="val-chabauty"></a>`Chabauty`

```sml
val Chabauty : Rational.t curve * Rational.t divisor * IntInf.int option * int option -> chabauty_result
```

`Chabauty (c, genDiv, primeOpt, precOpt)` runs rank-1 Chabauty-Coleman integration to certify `C(Q)`.

### <a name="val-kummersurface"></a>`KummerSurface`

```sml
val KummerSurface : int * Rational.t curve -> kummer_surface
```

`KummerSurface (prec, c)` builds the Cassels-Flynn Kummer surface and height constant.

### <a name="val-tokummer"></a>`ToKummer`

```sml
val ToKummer : Rational.t curve * Rational.t divisor -> kummer_point
```

`ToKummer (c, d)` maps Mumford divisor `d` to its projective Kummer point.

### <a name="val-isonkummer"></a>`IsOnKummer`

```sml
val IsOnKummer : kummer_surface * kummer_point -> bool
```

`IsOnKummer (ks, pt)` tests whether `pt` lies on Kummer surface `ks`.

### <a name="val-kummerdouble"></a>`KummerDouble`

```sml
val KummerDouble : kummer_surface * kummer_point -> kummer_point
```

`KummerDouble (ks, pt)` computes `[2]pt` on Kummer surface `ks`.

### <a name="val-naiveheight"></a>`NaiveHeight`

```sml
val NaiveHeight : kummer_point -> RealBall.t
```

`NaiveHeight pt` computes the naive logarithmic Kummer height of `pt`.

### <a name="val-canonicalheight"></a>`CanonicalHeight`

```sml
val CanonicalHeight : int * Rational.t curve * Rational.t divisor -> RealBall.t
```

`CanonicalHeight (prec, c, d)` computes the canonical height of divisor `d`.

### <a name="val-richelotisogenoussurfaces"></a>`RichelotIsogenousSurfaces`

```sml
val RichelotIsogenousSurfaces : Rational.t curve * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result
```

`RichelotIsogenousSurfaces (c, quads)` constructs the Richelot `(2, 2)`\-isogeny and dual map.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml; do not edit.</sub>
