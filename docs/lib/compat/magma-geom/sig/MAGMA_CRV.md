# signature MAGMA_CRV

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_crv\_sig.sml](../../../../../lib/compat/magma/geom/magma_crv_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV
structure MagmaCrv :> MAGMA_CRV where type 'a amb = 'a Scheme.ambient and type 'a crv = 'a AlgCurve.curve and type 'a map_sch = 'a SchemeMap.scheme_map
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrv`](../str/MagmaCrv.md) | Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), dispatching directly to `AlgCurve`. | [lib/compat/magma/geom/magma\_crv.sml](../../../../../lib/compat/magma/geom/magma_crv.sml) |

Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), wrapping
[`ALG_CURVE`](../../../math/scheme/sig/ALG_CURVE.md) genera, places, divisors, Riemann-Roch, canonical maps, and more.

**Equivalents** Magma V2.30 Handbook Chapter H124 (`Crv`).

## Contents

[Types](#types) &middot;
[Construction and invariants](#construction-and-invariants)

## Interface

<pre>
signature MAGMA_CRV =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-budget.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-budget.maxpoints">maxPoints</a> : int,
    <a href="#fld-budget.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-budget.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-budget.maxfancones">maxFanCones</a> : int
  }
  type 'a <a href="#type-amb">amb</a>
  type 'a <a href="#type-crv">crv</a>
  type 'a <a href="#type-map_sch">map_sch</a>
  type 'a <a href="#type-sing_pt">sing_pt</a> = {
    <a href="#fld-sing_pt.point">point</a> : 'a vector,
    <a href="#fld-sing_pt.multiplicity">multiplicity</a> : int,
    <a href="#fld-sing_pt.isnode">isNode</a> : bool,
    <a href="#fld-sing_pt.iscusp">isCusp</a> : bool,
    <a href="#fld-sing_pt.deltainvariant">deltaInvariant</a> : int
  }
  type 'a <a href="#type-weierstrass_pt">weierstrass_pt</a> = {
    <a href="#fld-weierstrass_pt.place">place</a> : 'a Places.place,
    <a href="#fld-weierstrass_pt.weight">weight</a> : int,
    <a href="#fld-weierstrass_pt.gaps">gaps</a> : int list
  }
  val <a href="#val-curve">Curve</a> : 'a amb * 'a MPoly.mpoly -&gt; 'a crv
  val <a href="#val-functionfield">FunctionField</a> :
      budget * 'a crv -&gt; ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-degree">Degree</a> : budget * 'a crv -&gt; (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-genus">Genus</a> : budget * 'a crv -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-arithmeticgenus">ArithmeticGenus</a> : budget * 'a crv -&gt; (int, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-singularpoints">SingularPoints</a> :
      budget * ('a PolyCtx.poly -&gt; 'a * ('a PolyCtx.poly * int) list) * 'a crv
      -&gt; ('a sing_pt list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-places">Places</a> :
      budget * 'a crv * int -&gt; ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-riemannrochspace">RiemannRochSpace</a> :
      budget * 'a crv * 'a Divisor.divisor
      -&gt; (int * 'a AlgFunField.elt vector * ('a vector, 'a AlgFunField.elt) MathMap.hom,
          'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalmap">CanonicalMap</a> : budget * 'a crv -&gt; ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-canonicalimage">CanonicalImage</a> :
      budget * 'a crv -&gt; ('a crv * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-ishyperelliptic">IsHyperelliptic</a> :
      budget * 'a crv -&gt; (bool * ('a crv * 'a map_sch) option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-weierstrasspoints">WeierstrassPoints</a> :
      budget * 'a crv -&gt; ('a weierstrass_pt list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> :
      budget * 'a crv
      -&gt; (IntInf.int * Perm.t list * 'a map_sch list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-isisomorphic">IsIsomorphic</a> :
      budget * 'a crv * 'a crv -&gt; (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-parametrization">Parametrization</a> :
      budget * 'a crv * 'a vector option
      -&gt; ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-rationalpoints">RationalPoints</a> :
      budget * 'a RingCtx.finite_field_ctx * 'a crv
      -&gt; ('a vector list, 'a vector list) MathError.decision
  val <a href="#val-lpolynomial">LPolynomial</a> :
      budget * 'a RingCtx.finite_field_ctx * 'a crv -&gt; (IntPoly.t, 'a vector list) MathError.decision
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAmbientDim : int,
  maxDegree : int,
  maxBasisSize : int,
  maxBlowupSteps : int,
  maxTwistRange : int,
  maxPoints : int,
  maxPrecisionBits : int,
  maxQuadratureNodes : int,
  maxFanCones : int
}
```

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../../../math/scheme/sig/SCHEME_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxambientdim"></a>`maxAmbientDim` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxblowupsteps"></a>`maxBlowupSteps` | `int` |  |
| <a name="fld-budget.maxtwistrange"></a>`maxTwistRange` | `int` |  |
| <a name="fld-budget.maxpoints"></a>`maxPoints` | `int` |  |
| <a name="fld-budget.maxprecisionbits"></a>`maxPrecisionBits` | `int` |  |
| <a name="fld-budget.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` |  |
| <a name="fld-budget.maxfancones"></a>`maxFanCones` | `int` |  |

### <a name="type-amb"></a>`amb`

```sml
type 'a amb
```

Ambient space handle ([`SCHEME.ambient`](../../../math/scheme/sig/SCHEME.md#type-ambient), refined via `where type`).

### <a name="type-crv"></a>`crv`

```sml
type 'a crv
```

Algebraic curve handle ([`ALG_CURVE.curve`](../../../math/scheme/sig/ALG_CURVE.md#type-curve), refined via `where type`).

### <a name="type-map_sch"></a>`map_sch`

```sml
type 'a map_sch
```

Scheme map handle ([`SCHEME_MAP.scheme_map`](../../../math/scheme/sig/SCHEME_MAP.md#type-scheme_map), refined via `where type`).

### <a name="type-sing_pt"></a>`sing_pt`

```sml
type 'a sing_pt = {
  point : 'a vector,
  multiplicity : int,
  isNode : bool,
  isCusp : bool,
  deltaInvariant : int
}
```

Singular point summary matching [`ALG_CURVE.singular_point`](../../../math/scheme/sig/ALG_CURVE.md#type-singular_point).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sing_pt.point"></a>`point` | `'a vector` |  |
| <a name="fld-sing_pt.multiplicity"></a>`multiplicity` | `int` |  |
| <a name="fld-sing_pt.isnode"></a>`isNode` | `bool` |  |
| <a name="fld-sing_pt.iscusp"></a>`isCusp` | `bool` |  |
| <a name="fld-sing_pt.deltainvariant"></a>`deltaInvariant` | `int` |  |

### <a name="type-weierstrass_pt"></a>`weierstrass_pt`

```sml
type 'a weierstrass_pt = {
  place : 'a Places.place,
  weight : int,
  gaps : int list
}
```

Weierstrass place summary matching [`ALG_CURVE.weierstrass_point`](../../../math/scheme/sig/ALG_CURVE.md#type-weierstrass_point).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrass_pt.place"></a>`place` | `'a Places.place` |  |
| <a name="fld-weierstrass_pt.weight"></a>`weight` | `int` |  |
| <a name="fld-weierstrass_pt.gaps"></a>`gaps` | `int list` |  |

## Construction and invariants

### <a name="val-curve"></a>`Curve`

```sml
val Curve : 'a amb * 'a MPoly.mpoly -> 'a crv
```

`Curve (amb, f)` builds the plane algebraic curve `{f = 0}` in 2-dimensional ambient `amb`.

**Equivalents** Magma V2.30 H124 [`Curve`](#val-curve).

### <a name="val-functionfield"></a>`FunctionField`

```sml
val FunctionField :
    budget * 'a crv -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision
```

`FunctionField (bdg, c)` returns the algebraic function field `K(c)` of curve `c`.

**Equivalents** Magma V2.30 H124 [`FunctionField`](#val-functionfield).

### <a name="val-degree"></a>`Degree`

```sml
val Degree : budget * 'a crv -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision
```

`Degree (bdg, c)` returns the projective degree of curve `c`.

**Equivalents** Magma V2.30 H124 [`Degree`](#val-degree).

### <a name="val-genus"></a>`Genus`

```sml
val Genus : budget * 'a crv -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`Genus (bdg, c)` returns the exact geometric genus `g(c)`.

**Equivalents** Magma V2.30 H124 [`Genus`](#val-genus).

### <a name="val-arithmeticgenus"></a>`ArithmeticGenus`

```sml
val ArithmeticGenus : budget * 'a crv -> (int, 'a GroebnerCtx.poly list) MathError.decision
```

`ArithmeticGenus (bdg, c)` returns the arithmetic genus `p_a(c)`.

**Equivalents** Magma V2.30 H124 [`ArithmeticGenus`](#val-arithmeticgenus).

### <a name="val-singularpoints"></a>`SingularPoints`

```sml
val SingularPoints :
    budget * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) * 'a crv
    -> ('a sing_pt list, 'a GroebnerCtx.poly list) MathError.decision
```

`SingularPoints (bdg, factorUni, c)` returns all `K`\-rational singular points of `c`.

**Equivalents** Magma V2.30 H124 [`SingularPoints`](#val-singularpoints).

### <a name="val-places"></a>`Places`

```sml
val Places :
    budget * 'a crv * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision
```

`Places (bdg, c, d)` returns all places of degree `d` on `c` over a finite field.

**Equivalents** Magma V2.30 H124 [`Places`](#val-places).

### <a name="val-riemannrochspace"></a>`RiemannRochSpace`

```sml
val RiemannRochSpace :
    budget * 'a crv * 'a Divisor.divisor
    -> (int * 'a AlgFunField.elt vector * ('a vector, 'a AlgFunField.elt) MathMap.hom,
        'a GroebnerCtx.poly list) MathError.decision
```

`RiemannRochSpace (bdg, c, d)` returns `(dim, basis, map)` for `L(d)` on curve `c`.

**Equivalents** Magma V2.30 H124 [`RiemannRochSpace`](#val-riemannrochspace).

### <a name="val-canonicalmap"></a>`CanonicalMap`

```sml
val CanonicalMap : budget * 'a crv -> ('a map_sch, 'a GroebnerCtx.poly list) MathError.decision
```

`CanonicalMap (bdg, c)` computes the canonical map `c -> P^{g-1}`.

**Equivalents** Magma V2.30 H124 [`CanonicalMap`](#val-canonicalmap).

### <a name="val-canonicalimage"></a>`CanonicalImage`

```sml
val CanonicalImage :
    budget * 'a crv -> ('a crv * 'a map_sch, 'a GroebnerCtx.poly list) MathError.decision
```

`CanonicalImage (bdg, c)` computes the canonical image curve and map of `c`.

**Equivalents** Magma V2.30 H124 [`CanonicalImage`](#val-canonicalimage).

### <a name="val-ishyperelliptic"></a>`IsHyperelliptic`

```sml
val IsHyperelliptic :
    budget * 'a crv -> (bool * ('a crv * 'a map_sch) option, 'a GroebnerCtx.poly list) MathError.decision
```

`IsHyperelliptic (bdg, c)` tests whether `c` is hyperelliptic and returns an optional Weierstrass model and map.

**Equivalents** Magma V2.30 H124 [`IsHyperelliptic`](#val-ishyperelliptic).

### <a name="val-weierstrasspoints"></a>`WeierstrassPoints`

```sml
val WeierstrassPoints :
    budget * 'a crv -> ('a weierstrass_pt list, 'a GroebnerCtx.poly list) MathError.decision
```

`WeierstrassPoints (bdg, c)` computes all Weierstrass places of curve `c` (`g >= 2`).

**Equivalents** Magma V2.30 H124 [`WeierstrassPoints`](#val-weierstrasspoints).

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup :
    budget * 'a crv
    -> (IntInf.int * Perm.t list * 'a map_sch list, 'a GroebnerCtx.poly list) MathError.decision
```

`AutomorphismGroup (bdg, c)` returns `(order, permGens, mapGens)` for `Aut_K(c)`.

**Equivalents** Magma V2.30 H124 [`AutomorphismGroup`](#val-automorphismgroup).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic :
    budget * 'a crv * 'a crv -> (bool * 'a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
```

`IsIsomorphic (bdg, c1, c2)` tests whether `c1` and `c2` are `K`\-isomorphic.

**Equivalents** Magma V2.30 H124 [`IsIsomorphic`](#val-isisomorphic).

### <a name="val-parametrization"></a>`Parametrization`

```sml
val Parametrization :
    budget * 'a crv * 'a vector option
    -> ('a map_sch option, 'a GroebnerCtx.poly list) MathError.decision
```

`Parametrization (bdg, c, basePtOpt)` parametrizes genus-0 curve `c` by `P^1`.

**Equivalents** Magma V2.30 H124 [`Parametrization`](#val-parametrization).

### <a name="val-rationalpoints"></a>`RationalPoints`

```sml
val RationalPoints :
    budget * 'a RingCtx.finite_field_ctx * 'a crv
    -> ('a vector list, 'a vector list) MathError.decision
```

`RationalPoints (bdg, ffCtx, c)` enumerates `F_q`\-rational points on `c`.

**Equivalents** Magma V2.30 H124 [`RationalPoints`](#val-rationalpoints).

### <a name="val-lpolynomial"></a>`LPolynomial`

```sml
val LPolynomial :
    budget * 'a RingCtx.finite_field_ctx * 'a crv -> (IntPoly.t, 'a vector list) MathError.decision
```

`LPolynomial (bdg, ffCtx, c)` computes the zeta-function L-polynomial of `c / F_q`.

**Equivalents** Magma V2.30 H124 [`LPolynomial`](#val-lpolynomial).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_crv\_sig.sml; do not edit.</sub>
