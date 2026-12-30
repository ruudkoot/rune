# signature DIVISOR

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **DIVISOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 51 of 51 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/divisor\_sig.sml](../../../../../lib/math/funfield/divisor_sig.sml) |

## Synopsis

```sml
signature DIVISOR
structure Divisor :> DIVISOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Divisor`](../str/Divisor.md) |  | [lib/math/funfield/divisor.sml](../../../../../lib/math/funfield/divisor.sml) |

Divisors `Div(F)` and differentials `Omega_F` of algebraic function fields:
free abelian divisor group arithmetic, principal/zero/pole/different/
canonical divisors, differentials, exact local residues via series expansion
(satisfying the Residue Theorem), and the Cartier operator in char `p`.

**Equivalents** Magma V2.30 H46 [`Divisor`](../str/Divisor.md), `Degree`, `Support`, `Valuation`,
`GCD`, `LCM`, `CanonicalDivisor`, `DifferentDivisor`, `Differential`,
`Residue`, `Cartier`.

## Contents

[Types](#types) &middot;
[Divisor construction and inspection](#divisor-construction-and-inspection) &middot;
[Divisor arithmetic](#divisor-arithmetic) &middot;
[Principal, different, and canonical divisors](#principal-different-and-canonical-divisors) &middot;
[Differentials \`Omega\_F\`, residues, and Cartier operator](#differentials-omegaf-residues-and-cartier-operator)

## Interface

<pre>
signature DIVISOR =
sig
  type 'a <a href="#type-divisor">divisor</a>
  type 'a <a href="#type-differential">differential</a>
  val <a href="#val-zero">zero</a> : 'a AlgFunField.field -&gt; 'a divisor
  val <a href="#val-fromplace">fromPlace</a> : 'a Places.place -&gt; 'a divisor
  val <a href="#val-fromlist">fromList</a> : 'a AlgFunField.field * ('a Places.place * int) list -&gt; 'a divisor
  val <a href="#val-tolist">toList</a> : 'a divisor -&gt; ('a Places.place * int) list
  val <a href="#val-field">field</a> : 'a divisor -&gt; 'a AlgFunField.field
  val <a href="#val-support">support</a> : 'a divisor -&gt; 'a Places.place list
  val <a href="#val-valuation">valuation</a> : 'a divisor * 'a Places.place -&gt; int
  val <a href="#val-degree">degree</a> : 'a divisor -&gt; int
  val <a href="#val-degreeoverbase">degreeOverBase</a> : 'a divisor -&gt; int
  val <a href="#val-iszero">isZero</a> : 'a divisor -&gt; bool
  val <a href="#val-iseffective">isEffective</a> : 'a divisor -&gt; bool
  val <a href="#val-equal">equal</a> : 'a divisor * 'a divisor -&gt; bool
  val <a href="#val-compare">compare</a> : 'a divisor * 'a divisor -&gt; order
  val <a href="#val-leq">leq</a> : 'a divisor * 'a divisor -&gt; bool
  val <a href="#val-tostring">toString</a> : 'a divisor -&gt; string
  val <a href="#val-add">add</a> : 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-sub">sub</a> : 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-neg">neg</a> : 'a divisor -&gt; 'a divisor
  val <a href="#val-scale">scale</a> : int * 'a divisor -&gt; 'a divisor
  val <a href="#val-gcd">gcd</a> : 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-lcm">lcm</a> : 'a divisor * 'a divisor -&gt; 'a divisor
  val <a href="#val-effectivepart">effectivePart</a> : 'a divisor -&gt; 'a divisor
  val <a href="#val-polepart">polePart</a> : 'a divisor -&gt; 'a divisor
  val <a href="#val-finitepart">finitePart</a> : 'a divisor -&gt; 'a divisor
  val <a href="#val-infinitepart">infinitePart</a> : 'a divisor -&gt; 'a divisor
  val <a href="#val-principaldivisor">principalDivisor</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; 'a divisor
  val <a href="#val-zerodivisor">zeroDivisor</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; 'a divisor
  val <a href="#val-poledivisor">poleDivisor</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; 'a divisor
  val <a href="#val-differentdivisor">differentDivisor</a> : 'a AlgFunField.field -&gt; 'a divisor
  val <a href="#val-canonicaldivisor">canonicalDivisor</a> : 'a AlgFunField.field -&gt; 'a divisor
  val <a href="#val-divisorfromideals">divisorFromIdeals</a> : 'a AlgFunField.field * 'a FunOrder.ideal * 'a FunOrder.ideal -&gt; 'a divisor
  val <a href="#val-differential">differential</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; 'a differential
  val <a href="#val-exactdifferential">exactDifferential</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; 'a differential
  val <a href="#val-differentialfrompair">differentialFromPair</a> : 'a AlgFunField.field * 'a AlgFunField.elt * 'a AlgFunField.elt -&gt; 'a differential
  val <a href="#val-differentialfield">differentialField</a> : 'a differential -&gt; 'a AlgFunField.field
  val <a href="#val-differentialcoeff">differentialCoeff</a> : 'a differential -&gt; 'a AlgFunField.elt
  val <a href="#val-differentialiszero">differentialIsZero</a> : 'a differential -&gt; bool
  val <a href="#val-differentialequal">differentialEqual</a> : 'a differential * 'a differential -&gt; bool
  val <a href="#val-differentialadd">differentialAdd</a> : 'a differential * 'a differential -&gt; 'a differential
  val <a href="#val-differentialsub">differentialSub</a> : 'a differential * 'a differential -&gt; 'a differential
  val <a href="#val-differentialneg">differentialNeg</a> : 'a differential -&gt; 'a differential
  val <a href="#val-differentialscale">differentialScale</a> : 'a AlgFunField.elt * 'a differential -&gt; 'a differential
  val <a href="#val-differentialratio">differentialRatio</a> : 'a differential * 'a differential -&gt; 'a AlgFunField.elt
  val <a href="#val-divisorofdifferential">divisorOfDifferential</a> : 'a differential -&gt; 'a divisor
  val <a href="#val-differentialvaluation">differentialValuation</a> : 'a differential * 'a Places.place -&gt; int
  val <a href="#val-residue">residue</a> : 'a differential * 'a Places.place -&gt; 'a Places.res_elt
  val <a href="#val-residuetrace">residueTrace</a> : 'a differential * 'a Places.place -&gt; 'a
  val <a href="#val-cartier">cartier</a> : 'a differential -&gt; 'a differential
  val <a href="#val-cartierpower">cartierPower</a> : 'a differential * int -&gt; 'a differential
end
</pre>

## Types

### <a name="type-divisor"></a>`divisor`

```sml
type 'a divisor
```

Element `sum n_P * P` of the free abelian divisor group `Div(F)`.

### <a name="type-differential"></a>`differential`

```sml
type 'a differential
```

Algebraic differential `w = f * dx` in `Omega_F`.

## Divisor construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a AlgFunField.field -> 'a divisor
```

`zero f` returns the zero divisor of `f`.

### <a name="val-fromplace"></a>`fromPlace`

```sml
val fromPlace : 'a Places.place -> 'a divisor
```

`fromPlace p` returns the prime divisor `1 * p`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : 'a AlgFunField.field * ('a Places.place * int) list -> 'a divisor
```

`fromList (f, terms)` constructs a canonical divisor by combining duplicate places and dropping zero coefficients.

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a divisor -> ('a Places.place * int) list
```

`toList d` returns the canonical sorted list of `(place, multiplicity)` pairs with nonzero multiplicity.

### <a name="val-field"></a>`field`

```sml
val field : 'a divisor -> 'a AlgFunField.field
```

`field d` returns the parent algebraic function field of `d`.

### <a name="val-support"></a>`support`

```sml
val support : 'a divisor -> 'a Places.place list
```

`support d` returns the sorted list of places appearing with nonzero coefficient in `d`.

**Equivalents** Magma V2.30 H46 `Support`.

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : 'a divisor * 'a Places.place -> int
```

`valuation (d, p)` returns the coefficient `v_P(d)` of place `p` in `d`.

**Equivalents** Magma V2.30 H46 `Valuation`.

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a divisor -> int
```

`degree d` returns `sum n_P * deg(P)` over the exact constant field.

**Equivalents** Magma V2.30 H46 `Degree`.

### <a name="val-degreeoverbase"></a>`degreeOverBase`

```sml
val degreeOverBase : 'a divisor -> int
```

`degreeOverBase d` returns `sum n_P * deg_K(P)` over the defining base field `K`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a divisor -> bool
```

`isZero d` returns `true` iff `d` has empty support.

### <a name="val-iseffective"></a>`isEffective`

```sml
val isEffective : 'a divisor -> bool
```

`isEffective d` returns `true` iff `v_P(d) >= 0` for every place `P`.

**Equivalents** Magma V2.30 H46 `IsEffective`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a divisor * 'a divisor -> bool
```

`equal (d1, d2)` tests exact equality `d1 = d2`.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'a divisor * 'a divisor -> order
```

`compare (d1, d2)` returns a canonical total ordering on divisors.

### <a name="val-leq"></a>`leq`

```sml
val leq : 'a divisor * 'a divisor -> bool
```

`leq (d1, d2)` returns `true` iff `v_P(d1) <= v_P(d2)` for every place `P`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a divisor -> string
```

`toString d` formats `d` in concise ASCII notation.

## Divisor arithmetic

### <a name="val-add"></a>`add`

```sml
val add : 'a divisor * 'a divisor -> 'a divisor
```

`add (d1, d2)` returns `d1 + d2`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a divisor * 'a divisor -> 'a divisor
```

`sub (d1, d2)` returns `d1 - d2`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a divisor -> 'a divisor
```

`neg d` returns `-d`.

### <a name="val-scale"></a>`scale`

```sml
val scale : int * 'a divisor -> 'a divisor
```

`scale (k, d)` returns `k * d`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : 'a divisor * 'a divisor -> 'a divisor
```

`gcd (d1, d2)` returns the pointwise minimum divisor `sum min(v_P(d1), v_P(d2)) * P`.

**Equivalents** Magma V2.30 H46 `GCD`.

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : 'a divisor * 'a divisor -> 'a divisor
```

`lcm (d1, d2)` returns the pointwise maximum divisor `sum max(v_P(d1), v_P(d2)) * P`.

**Equivalents** Magma V2.30 H46 `LCM`.

### <a name="val-effectivepart"></a>`effectivePart`

```sml
val effectivePart : 'a divisor -> 'a divisor
```

`effectivePart d` returns the positive part `d_+ = sum max(v_P(d), 0) * P`.

**Equivalents** Magma V2.30 H46 `Numerator`.

### <a name="val-polepart"></a>`polePart`

```sml
val polePart : 'a divisor -> 'a divisor
```

`polePart d` returns the effective pole divisor `d_- = sum max(-v_P(d), 0) * P` satisfying `d = d_+ - d_-`.

**Equivalents** Magma V2.30 H46 `Denominator`.

### <a name="val-finitepart"></a>`finitePart`

```sml
val finitePart : 'a divisor -> 'a divisor
```

`finitePart d` restricts `d` to finite places.

### <a name="val-infinitepart"></a>`infinitePart`

```sml
val infinitePart : 'a divisor -> 'a divisor
```

`infinitePart d` restricts `d` to infinite places.

## Principal, different, and canonical divisors

### <a name="val-principaldivisor"></a>`principalDivisor`

```sml
val principalDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor
```

`principalDivisor (f, a)` computes `div(a) = sum v_P(a) * P` for nonzero `a in F` (always of degree `0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `Divisor(a)`.

### <a name="val-zerodivisor"></a>`zeroDivisor`

```sml
val zeroDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor
```

`zeroDivisor (f, a)` computes the effective zero divisor `div_0(a)` of nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `ZeroDivisor`.

### <a name="val-poledivisor"></a>`poleDivisor`

```sml
val poleDivisor : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor
```

`poleDivisor (f, a)` computes the effective pole divisor `div_oo(a)` of nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `PoleDivisor`.

### <a name="val-differentdivisor"></a>`differentDivisor`

```sml
val differentDivisor : 'a AlgFunField.field -> 'a divisor
```

`differentDivisor f` computes the ramification different divisor `Diff(F / K(x))` from the finite and infinite maximal order differents.

**Equivalents** Magma V2.30 H46 `DifferentDivisor`.

### <a name="val-canonicaldivisor"></a>`canonicalDivisor`

```sml
val canonicalDivisor : 'a AlgFunField.field -> 'a divisor
```

`canonicalDivisor f` computes the canonical divisor `K_F = div(dx) = Diff(F / K(x)) - 2 * div_oo(x)` (of degree `2*g - 2`).

**Equivalents** Magma V2.30 H46 `CanonicalDivisor`.

### <a name="val-divisorfromideals"></a>`divisorFromIdeals`

```sml
val divisorFromIdeals : 'a AlgFunField.field * 'a FunOrder.ideal * 'a FunOrder.ideal -> 'a divisor
```

`divisorFromIdeals (f, idlFin, idlInf)` constructs the divisor whose finite part comes from `idlFin` and infinite part from `idlInf`.

**Equivalents** Magma V2.30 H46 `Divisor(I, J)`.

## Differentials \`Omega\_F\`, residues, and Cartier operator

### <a name="val-differential"></a>`differential`

```sml
val differential : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential
```

`differential (f, a)` constructs the differential `a * dx` in `Omega_F`.

**Equivalents** Magma V2.30 H46 `Differential`.

### <a name="val-exactdifferential"></a>`exactDifferential`

```sml
val exactDifferential : 'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential
```

`exactDifferential (f, a)` constructs the exact differential `da = (da/dx) * dx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `f` is inseparable over `K(x)`.

**Equivalents** Magma V2.30 H46 `Differential(a)`.

### <a name="val-differentialfrompair"></a>`differentialFromPair`

```sml
val differentialFromPair : 'a AlgFunField.field * 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a differential
```

`differentialFromPair (f, a, b)` constructs `a * db = (a * db/dx) * dx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `f` is inseparable over `K(x)`.

### <a name="val-differentialfield"></a>`differentialField`

```sml
val differentialField : 'a differential -> 'a AlgFunField.field
```

`differentialField w` returns the parent function field of `w`.

### <a name="val-differentialcoeff"></a>`differentialCoeff`

```sml
val differentialCoeff : 'a differential -> 'a AlgFunField.elt
```

`differentialCoeff w` returns `a in F` such that `w = a * dx`.

### <a name="val-differentialiszero"></a>`differentialIsZero`

```sml
val differentialIsZero : 'a differential -> bool
```

`differentialIsZero w` returns `true` iff `w = 0`.

### <a name="val-differentialequal"></a>`differentialEqual`

```sml
val differentialEqual : 'a differential * 'a differential -> bool
```

`differentialEqual (w1, w2)` tests exact equality `w1 = w2`.

### <a name="val-differentialadd"></a>`differentialAdd`

```sml
val differentialAdd : 'a differential * 'a differential -> 'a differential
```

`differentialAdd (w1, w2)` returns `w1 + w2`.

### <a name="val-differentialsub"></a>`differentialSub`

```sml
val differentialSub : 'a differential * 'a differential -> 'a differential
```

`differentialSub (w1, w2)` returns `w1 - w2`.

### <a name="val-differentialneg"></a>`differentialNeg`

```sml
val differentialNeg : 'a differential -> 'a differential
```

`differentialNeg w` returns `-w`.

### <a name="val-differentialscale"></a>`differentialScale`

```sml
val differentialScale : 'a AlgFunField.elt * 'a differential -> 'a differential
```

`differentialScale (a, w)` returns `a * w` for `a in F`.

### <a name="val-differentialratio"></a>`differentialRatio`

```sml
val differentialRatio : 'a differential * 'a differential -> 'a AlgFunField.elt
```

`differentialRatio (w1, w2)` returns `a in F` such that `w1 = a * w2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `w2 = 0`.

### <a name="val-divisorofdifferential"></a>`divisorOfDifferential`

```sml
val divisorOfDifferential : 'a differential -> 'a divisor
```

`divisorOfDifferential w` computes `div(w) = div(a) + div(dx)` for nonzero `w = a * dx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `w = 0`.

**Equivalents** Magma V2.30 H46 `Divisor(w)`.

### <a name="val-differentialvaluation"></a>`differentialValuation`

```sml
val differentialValuation : 'a differential * 'a Places.place -> int
```

`differentialValuation (w, p)` computes `v_P(w)` for nonzero `w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `w = 0`.

**Equivalents** Magma V2.30 H46 `Valuation(w, P)`.

### <a name="val-residue"></a>`residue`

```sml
val residue : 'a differential * 'a Places.place -> 'a Places.res_elt
```

`residue (w, p)` computes the exact local residue `res_P(w) in kappa(P)` via local Laurent series expansion.

**Equivalents** Magma V2.30 H46 `Residue`.

### <a name="val-residuetrace"></a>`residueTrace`

```sml
val residueTrace : 'a differential * 'a Places.place -> 'a
```

`residueTrace (w, p)` computes `Tr_{kappa(P)/K}(res_P(w)) in K` (summing to `0` over all places by the Residue Theorem).

### <a name="val-cartier"></a>`cartier`

```sml
val cartier : 'a differential -> 'a differential
```

`cartier w` applies the Cartier operator `C(w)` in positive characteristic `p > 0` over a perfect finite constant field.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `char(K) = 0`, `F` is inseparable, or base field lacks Frobenius.

**Equivalents** Magma V2.30 H46 `Cartier`.

### <a name="val-cartierpower"></a>`cartierPower`

```sml
val cartierPower : 'a differential * int -> 'a differential
```

`cartierPower (w, r)` computes the `r`\-fold Cartier iterate `C^r(w)` (`r >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0` or `Unsupported` when [`cartier`](#val-cartier) is unavailable.

**Equivalents** Magma V2.30 H46 `Cartier(w, r)`.

---

<sub>Generated by runedoc from lib/math/funfield/divisor\_sig.sml; do not edit.</sub>
