# signature ELL_FUN

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **ELL_FUN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/ell\_fun\_sig.sml](../../../../../lib/math/curve/ell_fun_sig.sml) |

## Synopsis

```sml
signature ELL_FUN
structure EllFun :> ELL_FUN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`EllFun`](../str/EllFun.md) |  | [lib/math/curve/ell\_fun.sml](../../../../../lib/math/curve/ell_fun.sml) |

Elliptic curves over rational function fields `K(t)` and algebraic function
fields `F / K(t)` across all characteristics (including `2` and `3`).

Implements Weierstrass arithmetic, Tate's local reduction algorithm at all
finite and infinite places, conductor divisors, minimal models, exact
torsion subgroups, exact rational Shioda Neron-Tate height pairings,
2-Selmer rank bounds, and exact `L`\-function polynomials over `F_q(t)`.

**Equivalents** Magma V2.30 H134 `EllipticCurve`, `LocalInformation`,
`BadPlaces`, `Conductor`, `KodairaSymbol`, `TamagawaNumber`, `MinimalModel`,
`GeometricEulerCharacteristic`, `TorsionSubgroup`, `Height`,
`HeightPairing`, `TwoSelmerGroup`, `LFunction`, `AnalyticRank`.

## Contents

[Types](#types) &middot;
[Construction, invariants, and group law over \`K(t)\`](#construction-invariants-and-group-law-over-kt) &middot;
[Tate's algorithm, places, conductor, and surface invariants](#tates-algorithm-places-conductor-and-surface-invariants) &middot;
[Torsion, exact Shioda heights, 2-Selmer bound, and \`L\`-function](#torsion-exact-shioda-heights-2-selmer-bound-and-l-function) &middot;
[Elliptic curves over algebraic function fields \`F / K(x)\`](#elliptic-curves-over-algebraic-function-fields-f--kx)

## Interface

<pre>
signature ELL_FUN =
sig
  datatype <a href="#type-kodaira">kodaira</a> =
      <a href="#con-i0">I0</a>
    | <a href="#con-in">In</a> of int
    | <a href="#con-ii">II</a>
    | <a href="#con-iii">III</a>
    | <a href="#con-iv">IV</a>
    | <a href="#con-istar">Istar</a> of int
    | <a href="#con-ivstar">IVstar</a>
    | <a href="#con-iiistar">IIIstar</a>
    | <a href="#con-iistar">IIstar</a>
  datatype <a href="#type-reduction_type">reduction_type</a> =
      <a href="#con-good">Good</a>
    | <a href="#con-splitmultiplicative">SplitMultiplicative</a>
    | <a href="#con-nonsplitmultiplicative">NonSplitMultiplicative</a>
    | <a href="#con-additive">Additive</a>
  datatype 'a <a href="#type-place">place</a> =
      <a href="#con-finiteplace">FinitePlace</a> of 'a PolyCtx.poly
    | <a href="#con-infplace">InfPlace</a>
  type 'a <a href="#type-curve">curve</a>
  type 'a <a href="#type-local_info">local_info</a> = {
    <a href="#fld-local_info.place">place</a> : 'a place,
    <a href="#fld-local_info.kodairasymbol">kodairaSymbol</a> : kodaira,
    <a href="#fld-local_info.reduction">reduction</a> : reduction_type,
    <a href="#fld-local_info.condexp">condExp</a> : int,
    <a href="#fld-local_info.discval">discVal</a> : int,
    <a href="#fld-local_info.c4val">c4Val</a> : int option,
    <a href="#fld-local_info.c6val">c6Val</a> : int option,
    <a href="#fld-local_info.tamagawa">tamagawa</a> : int,
    <a href="#fld-local_info.minimalmodel">minimalModel</a> : 'a RatFunField.uni_elt Ell.weierstrass,
    <a href="#fld-local_info.change">change</a> : 'a RatFunField.uni_elt Ell.change
  }
  type 'a <a href="#type-conductor_divisor">conductor_divisor</a> = {
    <a href="#fld-conductor_divisor.terms">terms</a> : ('a place * int) list,
    <a href="#fld-conductor_divisor.degree">degree</a> : int
  }
  type 'a <a href="#type-torsion_info">torsion_info</a> = {
    <a href="#fld-torsion_info.group">group</a> : AbelianGroup.t,
    <a href="#fld-torsion_info.gens">gens</a> : 'a RatFunField.uni_elt Ell.point list,
    <a href="#fld-torsion_info.points">points</a> : 'a RatFunField.uni_elt Ell.point list
  }
  type <a href="#type-selmer_bound">selmer_bound</a> = {
    <a href="#fld-selmer_bound.twoselmerrank">twoSelmerRank</a> : int,
    <a href="#fld-selmer_bound.rankupperbound">rankUpperBound</a> : int,
    <a href="#fld-selmer_bound.shiodatatebound">shiodaTateBound</a> : int,
    <a href="#fld-selmer_bound.usedtwoisogeny">usedTwoIsogeny</a> : bool
  }
  type <a href="#type-l_function">l_function</a> = {
    <a href="#fld-l_function.poly">poly</a> : IntPoly.t,
    <a href="#fld-l_function.degree">degree</a> : int,
    <a href="#fld-l_function.rootnumber">rootNumber</a> : int,
    <a href="#fld-l_function.analyticrank">analyticRank</a> : int,
    <a href="#fld-l_function.functionaleqok">functionalEqOk</a> : bool
  }
  type 'a <a href="#type-alg_curve">alg_curve</a>
  type 'a <a href="#type-alg_local_info">alg_local_info</a> = {
    <a href="#fld-alg_local_info.place">place</a> : 'a Places.place,
    <a href="#fld-alg_local_info.kodairasymbol">kodairaSymbol</a> : kodaira,
    <a href="#fld-alg_local_info.reduction">reduction</a> : reduction_type,
    <a href="#fld-alg_local_info.condexp">condExp</a> : int,
    <a href="#fld-alg_local_info.discval">discVal</a> : int,
    <a href="#fld-alg_local_info.tamagawa">tamagawa</a> : int
  }
  val <a href="#val-initq">initQ</a> : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -&gt; Rational.t curve
  val <a href="#val-initff">initFf</a> :
      FiniteField.field * FiniteField.elt RatFunField.uni_field
      * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
      -&gt; FiniteField.elt curve
  val <a href="#val-field">field</a> : 'a curve -&gt; 'a RatFunField.uni_field
  val <a href="#val-model">model</a> : 'a curve -&gt; 'a RatFunField.uni_elt Ell.weierstrass
  val <a href="#val-discriminant">discriminant</a> : 'a curve -&gt; 'a RatFunField.uni_elt
  val <a href="#val-jinvariant">jInvariant</a> : 'a curve -&gt; 'a RatFunField.uni_elt
  val <a href="#val-isisotrivial">isIsotrivial</a> : 'a curve -&gt; bool
  val <a href="#val-isconstant">isConstant</a> : 'a curve -&gt; bool
  val <a href="#val-isoncurve">isOnCurve</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; bool
  val <a href="#val-pointequal">pointEqual</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; bool
  val <a href="#val-add">add</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-neg">neg</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-sub">sub</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-mul">mul</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-changecurve">changeCurve</a> : 'a curve * 'a RatFunField.uni_elt Ell.change -&gt; 'a curve
  val <a href="#val-changepoint">changePoint</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -&gt; 'a RatFunField.uni_elt Ell.point
  val <a href="#val-kodairatostring">kodairaToString</a> : kodaira -&gt; string
  val <a href="#val-placedegree">placeDegree</a> : 'a place -&gt; int
  val <a href="#val-localinformation">localInformation</a> : 'a curve * 'a place -&gt; 'a local_info
  val <a href="#val-badplaces">badPlaces</a> : 'a curve -&gt; 'a place list
  val <a href="#val-conductor">conductor</a> : 'a curve -&gt; 'a conductor_divisor
  val <a href="#val-kodairasymbol">kodairaSymbol</a> : 'a curve * 'a place -&gt; kodaira
  val <a href="#val-tamagawanumber">tamagawaNumber</a> : 'a curve * 'a place -&gt; int
  val <a href="#val-minimalmodel">minimalModel</a> : 'a curve -&gt; 'a curve * 'a RatFunField.uni_elt Ell.change
  val <a href="#val-geometriceulerchar">geometricEulerChar</a> : 'a curve -&gt; int
  val <a href="#val-torsionsubgroup">torsionSubgroup</a> : 'a curve -&gt; 'a torsion_info
  val <a href="#val-height">height</a> : 'a curve * 'a RatFunField.uni_elt Ell.point -&gt; Rational.t
  val <a href="#val-heightpairing">heightPairing</a> : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -&gt; Rational.t
  val <a href="#val-twoselmerrank">twoSelmerRank</a> : 'a curve -&gt; selmer_bound
  val <a href="#val-lfunction">lFunction</a> : FiniteField.elt curve -&gt; l_function
  val <a href="#val-initalgfun">initAlgFun</a> : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -&gt; 'a alg_curve
  val <a href="#val-algmodel">algModel</a> : 'a alg_curve -&gt; 'a AlgFunField.elt Ell.weierstrass
  val <a href="#val-algadd">algAdd</a> : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -&gt; 'a AlgFunField.elt Ell.point
  val <a href="#val-alglocalinformation">algLocalInformation</a> : 'a alg_curve * 'a Places.place -&gt; 'a alg_local_info
  val <a href="#val-algconductor">algConductor</a> : 'a alg_curve -&gt; 'a Divisor.divisor
end
</pre>

## Types

### <a name="type-kodaira"></a>`kodaira`

```sml
datatype kodaira =
    I0
  | In of int
  | II
  | III
  | IV
  | Istar of int
  | IVstar
  | IIIstar
  | IIstar
```

Kodaira fiber type classification at a place of a function field.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-i0"></a>`I0` |  | Good reduction (`I_0`). |
| <a name="con-in"></a>`In` | `int` | Multiplicative reduction (`I_n`, `n >= 1`). |
| <a name="con-ii"></a>`II` |  | Additive cuspidal fiber ([`II`](#con-ii)). |
| <a name="con-iii"></a>`III` |  | Additive two-component fiber ([`III`](#con-iii)). |
| <a name="con-iv"></a>`IV` |  | Additive three-component fiber ([`IV`](#con-iv)). |
| <a name="con-istar"></a>`Istar` | `int` | Additive `D_{n+4}` fiber (`I_n^*`, `n >= 0`). |
| <a name="con-ivstar"></a>`IVstar` |  | Additive `E_6` fiber (`IV^*`). |
| <a name="con-iiistar"></a>`IIIstar` |  | Additive `E_7` fiber (`III^*`). |
| <a name="con-iistar"></a>`IIstar` |  | Additive `E_8` fiber (`II^*`). |

### <a name="type-reduction_type"></a>`reduction_type`

```sml
datatype reduction_type =
    Good
  | SplitMultiplicative
  | NonSplitMultiplicative
  | Additive
```

Reduction type summary at a place.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-good"></a>`Good` |  | Good reduction. |
| <a name="con-splitmultiplicative"></a>`SplitMultiplicative` |  | Split multiplicative reduction (`a_v = +1`). |
| <a name="con-nonsplitmultiplicative"></a>`NonSplitMultiplicative` |  | Non-split multiplicative reduction (`a_v = -1`). |
| <a name="con-additive"></a>`Additive` |  | Additive reduction (`a_v = 0`). |

### <a name="type-place"></a>`place`

```sml
datatype 'a place =
    FinitePlace of 'a PolyCtx.poly
  | InfPlace
```

Finite or infinite place of univariate rational function field `K(t)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finiteplace"></a>`FinitePlace` | `'a PolyCtx.poly` | Monic irreducible polynomial `p(t)` in `K[t]`. |
| <a name="con-infplace"></a>`InfPlace` |  | Infinite place `1/t = 0`. |

### <a name="type-curve"></a>`curve`

```sml
type 'a curve
```

Elliptic curve over univariate rational function field `K(t)`.

### <a name="type-local_info"></a>`local_info`

```sml
type 'a local_info = {
  place : 'a place,
  kodairaSymbol : kodaira,
  reduction : reduction_type,
  condExp : int,
  discVal : int,
  c4Val : int option,
  c6Val : int option,
  tamagawa : int,
  minimalModel : 'a RatFunField.uni_elt Ell.weierstrass,
  change : 'a RatFunField.uni_elt Ell.change
}
```

Tate local reduction data at a place `v` of `K(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_info.place"></a>`place` | `'a place` | Place `v` of `K(t)`. |
| <a name="fld-local_info.kodairasymbol"></a>`kodairaSymbol` | `kodaira` | Kodaira symbol of the special fiber. |
| <a name="fld-local_info.reduction"></a>`reduction` | `reduction_type` | Good, split/non-split multiplicative, or additive. |
| <a name="fld-local_info.condexp"></a>`condExp` | `int` | Conductor exponent `f_v`. |
| <a name="fld-local_info.discval"></a>`discVal` | `int` | Minimal discriminant valuation `v(Delta_min)`. |
| <a name="fld-local_info.c4val"></a>`c4Val` | `int option` | Valuation `v(c4_min)` (`NONE` if `c4 = 0`). |
| <a name="fld-local_info.c6val"></a>`c6Val` | `int option` | Valuation `v(c6_min)` (`NONE` if `c6 = 0`). |
| <a name="fld-local_info.tamagawa"></a>`tamagawa` | `int` | Local Tamagawa number `c_v`. |
| <a name="fld-local_info.minimalmodel"></a>`minimalModel` | `'a RatFunField.uni_elt Ell.weierstrass` | Local `v`\-minimal model. |
| <a name="fld-local_info.change"></a>`change` | `'a RatFunField.uni_elt Ell.change` | Transform from input model to `v`\-minimal model. |

### <a name="type-conductor_divisor"></a>`conductor_divisor`

```sml
type 'a conductor_divisor = {
  terms : ('a place * int) list,
  degree : int
}
```

Conductor divisor `sum f_v * v` over `K(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conductor_divisor.terms"></a>`terms` | `('a place * int) list` | Places with positive conductor exponent `f_v`. |
| <a name="fld-conductor_divisor.degree"></a>`degree` | `int` | Total conductor degree `sum f_v * deg(v)`. |

### <a name="type-torsion_info"></a>`torsion_info`

```sml
type 'a torsion_info = {
  group : AbelianGroup.t,
  gens : 'a RatFunField.uni_elt Ell.point list,
  points : 'a RatFunField.uni_elt Ell.point list
}
```

Torsion subgroup structure and points of `E(K(t))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torsion_info.group"></a>`group` | `AbelianGroup.t` | Abstract finite abelian group structure. |
| <a name="fld-torsion_info.gens"></a>`gens` | `'a RatFunField.uni_elt Ell.point list` | Independent torsion generators. |
| <a name="fld-torsion_info.points"></a>`points` | `'a RatFunField.uni_elt Ell.point list` | Complete list of torsion points in `E(K(t))`. |

### <a name="type-selmer_bound"></a>`selmer_bound`

```sml
type selmer_bound = {
  twoSelmerRank : int,
  rankUpperBound : int,
  shiodaTateBound : int,
  usedTwoIsogeny : bool
}
```

Result of 2-Selmer / 2-isogeny rank bounding over `K(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-selmer_bound.twoselmerrank"></a>`twoSelmerRank` | `int` | Upper bound on `dim_{F_2} Sel^2(E/K(t))` or 2-isogeny Selmer sum. |
| <a name="fld-selmer_bound.rankupperbound"></a>`rankUpperBound` | `int` | Proven upper bound on Mordell-Weil rank `rank E(K(t))`. |
| <a name="fld-selmer_bound.shiodatatebound"></a>`shiodaTateBound` | `int` | Geometric Shioda-Tate upper bound on `rank E(Kbar(t))`. |
| <a name="fld-selmer_bound.usedtwoisogeny"></a>`usedTwoIsogeny` | `bool` | True when an explicit rational 2-isogeny descent was performed. |

### <a name="type-l_function"></a>`l_function`

```sml
type l_function = {
  poly : IntPoly.t,
  degree : int,
  rootNumber : int,
  analyticRank : int,
  functionalEqOk : bool
}
```

Exact `L`\-function polynomial `L(E / F_q(t), T)` in `Z[T]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-l_function.poly"></a>`poly` | `IntPoly.t` | Exact polynomial `L(E, T) = 1 + c_1*T + ... + c_D*T^D` in `Z[T]`. |
| <a name="fld-l_function.degree"></a>`degree` | `int` | Expected degree `deg(conductor) - 4`. |
| <a name="fld-l_function.rootnumber"></a>`rootNumber` | `int` | Global root number `eps` in `{~1, 1}`. |
| <a name="fld-l_function.analyticrank"></a>`analyticRank` | `int` | Multiplicity of `T = 1/q` as a root of `L(E, T)`. |
| <a name="fld-l_function.functionaleqok"></a>`functionalEqOk` | `bool` | True iff `L(T) = eps * (q*T)^D * L(1/(q^2*T))` holds identically. |

### <a name="type-alg_curve"></a>`alg_curve`

```sml
type 'a alg_curve
```

Elliptic curve over an algebraic function field `F = K(x)[y]/(f)`.

### <a name="type-alg_local_info"></a>`alg_local_info`

```sml
type 'a alg_local_info = {
  place : 'a Places.place,
  kodairaSymbol : kodaira,
  reduction : reduction_type,
  condExp : int,
  discVal : int,
  tamagawa : int
}
```

Tate local reduction data at a place `P` of algebraic function field `F`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alg_local_info.place"></a>`place` | `'a Places.place` |  |
| <a name="fld-alg_local_info.kodairasymbol"></a>`kodairaSymbol` | `kodaira` |  |
| <a name="fld-alg_local_info.reduction"></a>`reduction` | `reduction_type` |  |
| <a name="fld-alg_local_info.condexp"></a>`condExp` | `int` |  |
| <a name="fld-alg_local_info.discval"></a>`discVal` | `int` |  |
| <a name="fld-alg_local_info.tamagawa"></a>`tamagawa` | `int` |  |

## Construction, invariants, and group law over \`K(t)\`

### <a name="val-initq"></a>`initQ`

```sml
val initQ : Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt Ell.weierstrass -> Rational.t curve
```

`initQ (qt, w)` creates an elliptic curve over `Q(t)` with Weierstrass model `w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if discriminant is zero.

**Equivalents** Magma V2.30 H134 `EllipticCurve`.

### <a name="val-initff"></a>`initFf`

```sml
val initFf :
    FiniteField.field * FiniteField.elt RatFunField.uni_field
    * FiniteField.elt RatFunField.uni_elt Ell.weierstrass
    -> FiniteField.elt curve
```

`initFf (ff, kt, w)` creates an elliptic curve over `F_q(t)` (any characteristic including `2` and `3`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if discriminant is zero.

**Equivalents** Magma V2.30 H134 `EllipticCurve`.

### <a name="val-field"></a>`field`

```sml
val field : 'a curve -> 'a RatFunField.uni_field
```

`field e` returns the underlying rational function field `K(t)`.

### <a name="val-model"></a>`model`

```sml
val model : 'a curve -> 'a RatFunField.uni_elt Ell.weierstrass
```

`model e` returns the Weierstrass coefficients `[a1, a2, a3, a4, a6]` of `e`.

### <a name="val-discriminant"></a>`discriminant`

```sml
val discriminant : 'a curve -> 'a RatFunField.uni_elt
```

`discriminant e` returns the Weierstrass discriminant `Delta` in `K(t)`.

**Equivalents** Magma V2.30 H134 `Discriminant`.

### <a name="val-jinvariant"></a>`jInvariant`

```sml
val jInvariant : 'a curve -> 'a RatFunField.uni_elt
```

`jInvariant e` returns the `j`\-invariant of `e` in `K(t)`.

**Equivalents** Magma V2.30 H134 [`jInvariant`](#val-jinvariant).

### <a name="val-isisotrivial"></a>`isIsotrivial`

```sml
val isIsotrivial : 'a curve -> bool
```

`isIsotrivial e` returns `true` iff `jInvariant e` lies in the constant field `K`.

**Equivalents** Magma V2.30 H134 `IsIsotrivial`.

### <a name="val-isconstant"></a>`isConstant`

```sml
val isConstant : 'a curve -> bool
```

`isConstant e` returns `true` iff `e` is isomorphic over `K(t)` to a curve defined over `K`.

**Equivalents** Magma V2.30 H134 `IsConstantCurve`.

### <a name="val-isoncurve"></a>`isOnCurve`

```sml
val isOnCurve : 'a curve * 'a RatFunField.uni_elt Ell.point -> bool
```

`isOnCurve (e, pt)` returns `true` iff `pt` lies on `e`.

### <a name="val-pointequal"></a>`pointEqual`

```sml
val pointEqual : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool
```

`pointEqual (e, p, q)` tests exact equality of points `p` and `q` on `e`.

### <a name="val-add"></a>`add`

```sml
val add : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`add (e, p, q)` computes `p + q` in `E(K(t))`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`neg (e, p)` computes `-p` in `E(K(t))`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point
```

`sub (e, p, q)` computes `p - q` in `E(K(t))`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point
```

`mul (e, p, n)` computes `[n]p` in `E(K(t))` for signed integer `n`.

### <a name="val-changecurve"></a>`changeCurve`

```sml
val changeCurve : 'a curve * 'a RatFunField.uni_elt Ell.change -> 'a curve
```

`changeCurve (e, ch)` applies admissible Weierstrass change `ch = [u, r, s, t]` to `e`.

### <a name="val-changepoint"></a>`changePoint`

```sml
val changePoint : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.change -> 'a RatFunField.uni_elt Ell.point
```

`changePoint (e, pt, ch)` transforms point `pt` under coordinate change `ch`.

## Tate's algorithm, places, conductor, and surface invariants

### <a name="val-kodairatostring"></a>`kodairaToString`

```sml
val kodairaToString : kodaira -> string
```

`kodairaToString k` formats Kodaira symbol `k` in canonical ASCII (`"I0"`, `"I2"`, `"I2*"`, `"IV*"`, etc.).

### <a name="val-placedegree"></a>`placeDegree`

```sml
val placeDegree : 'a place -> int
```

`placeDegree v` returns the degree of place `v` over `K` (`1` for infinity, `deg p` for `FinitePlace p`).

### <a name="val-localinformation"></a>`localInformation`

```sml
val localInformation : 'a curve * 'a place -> 'a local_info
```

`localInformation (e, v)` runs Tate's algorithm at finite or infinite place `v` of `K(t)`.

**Equivalents** Magma V2.30 H134 `LocalInformation`.

### <a name="val-badplaces"></a>`badPlaces`

```sml
val badPlaces : 'a curve -> 'a place list
```

`badPlaces e` returns all places of `K(t)` where `e` has bad minimal reduction.

**Equivalents** Magma V2.30 H134 `BadPlaces`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : 'a curve -> 'a conductor_divisor
```

`conductor e` computes the exact conductor divisor and total conductor degree of `e / K(t)`.

**Equivalents** Magma V2.30 H134 `Conductor`.

### <a name="val-kodairasymbol"></a>`kodairaSymbol`

```sml
val kodairaSymbol : 'a curve * 'a place -> kodaira
```

`kodairaSymbol (e, v)` returns the Kodaira fiber symbol at place `v`.

**Equivalents** Magma V2.30 H134 `KodairaSymbol`.

### <a name="val-tamagawanumber"></a>`tamagawaNumber`

```sml
val tamagawaNumber : 'a curve * 'a place -> int
```

`tamagawaNumber (e, v)` returns the local Tamagawa number `c_v` at place `v`.

**Equivalents** Magma V2.30 H134 `TamagawaNumber`.

### <a name="val-minimalmodel"></a>`minimalModel`

```sml
val minimalModel : 'a curve -> 'a curve * 'a RatFunField.uni_elt Ell.change
```

`minimalModel e` returns `(minCurve, change)` minimal at all finite places of `K[t]` with minimal degree at infinity.

**Equivalents** Magma V2.30 H134 `MinimalModel`.

### <a name="val-geometriceulerchar"></a>`geometricEulerChar`

```sml
val geometricEulerChar : 'a curve -> int
```

`geometricEulerChar e` computes the exact geometric Euler characteristic `chi(S) = (1/12) * sum deg(v) * v(Delta_min)`.

**Equivalents** Magma V2.30 H134 `GeometricEulerCharacteristic`.

## Torsion, exact Shioda heights, 2-Selmer bound, and \`L\`-function

### <a name="val-torsionsubgroup"></a>`torsionSubgroup`

```sml
val torsionSubgroup : 'a curve -> 'a torsion_info
```

`torsionSubgroup e` computes the exact rational torsion subgroup `E(K(t))_tors` as an [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t) with generators and points.

**Equivalents** Magma V2.30 H134 `TorsionSubgroup`.

### <a name="val-height"></a>`height`

```sml
val height : 'a curve * 'a RatFunField.uni_elt Ell.point -> Rational.t
```

`height (e, pt)` computes the exact rational canonical Neron-Tate height `<pt, pt>` via Shioda's Mordell-Weil intersection formula.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` does not lie on `e`.

**Equivalents** Magma V2.30 H134 `Height`.

### <a name="val-heightpairing"></a>`heightPairing`

```sml
val heightPairing : 'a curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t
```

`heightPairing (e, p, q)` computes the exact rational Neron-Tate bilinear pairing `<p, q>` via polarization of Shioda's height.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` or `q` does not lie on `e`.

**Equivalents** Magma V2.30 H134 `HeightPairing`.

### <a name="val-twoselmerrank"></a>`twoSelmerRank`

```sml
val twoSelmerRank : 'a curve -> selmer_bound
```

`twoSelmerRank e` computes 2-isogeny/2-Selmer and Shioda-Tate rank bounds for `e / K(t)`.

**Equivalents** Magma V2.30 H134 `TwoSelmerGroup`, `RankBound`.

### <a name="val-lfunction"></a>`lFunction`

```sml
val lFunction : FiniteField.elt curve -> l_function
```

`lFunction e` computes the exact polynomial `L(E / F_q(t), T)` in `Z[T]`, root number, analytic rank, and functional equation check.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `e` is constant or not defined over a finite constant field.

**Equivalents** Magma V2.30 H134 `LFunction`, `AnalyticRank`.

## Elliptic curves over algebraic function fields \`F / K(x)\`

### <a name="val-initalgfun"></a>`initAlgFun`

```sml
val initAlgFun : 'a AlgFunField.field * 'a AlgFunField.elt Ell.weierstrass -> 'a alg_curve
```

`initAlgFun (f, w)` creates an elliptic curve over algebraic function field `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if discriminant is zero.

### <a name="val-algmodel"></a>`algModel`

```sml
val algModel : 'a alg_curve -> 'a AlgFunField.elt Ell.weierstrass
```

`algModel e` returns the Weierstrass model of `e` over `F`.

### <a name="val-algadd"></a>`algAdd`

```sml
val algAdd : 'a alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point
```

`algAdd (e, p, q)` computes `p + q` on `e / F`.

### <a name="val-alglocalinformation"></a>`algLocalInformation`

```sml
val algLocalInformation : 'a alg_curve * 'a Places.place -> 'a alg_local_info
```

`algLocalInformation (e, pl)` runs Tate's algorithm at place `pl` of algebraic function field `F`.

### <a name="val-algconductor"></a>`algConductor`

```sml
val algConductor : 'a alg_curve -> 'a Divisor.divisor
```

`algConductor e` computes the conductor [`Divisor.divisor`](../../funfield/sig/DIVISOR.md#type-divisor) supported on all bad places of `e / F`.

---

<sub>Generated by runedoc from lib/math/curve/ell\_fun\_sig.sml; do not edit.</sub>
