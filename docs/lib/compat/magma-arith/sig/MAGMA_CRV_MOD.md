# signature MAGMA_CRV_MOD

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CRV_MOD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_CRV_MOD
structure MagmaCrvMod :> MAGMA_CRV_MOD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCrvMod`](../str/MagmaCrvMod.md) | Magma V2.30 typed Modular Curves compatibility facade (`H140`). | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

Magma V2.30 Modular Curves compatibility facade (`H140`).

**Equivalents** Magma V2.30 `H140` ([`ClassicalModularPolynomial`](#val-classicalmodularpolynomial),
[`AtkinModularPolynomial`](#val-atkinmodularpolynomial), [`CanonicalModularPolynomial`](#val-canonicalmodularpolynomial), `ModularCurve`,
[`AtkinLehnerInvolution`](#val-atkinlehnerinvolution), [`jInvariant`](#val-jinvariant), `ModuliPoints`).

## Interface

<pre>
signature MAGMA_CRV_MOD =
sig
  type <a href="#type-poly_kind">poly_kind</a> = ModCurve.poly_kind
  type <a href="#type-modular_poly">modular_poly</a> = ModCurve.modular_poly
  type <a href="#type-curve_model">curve_model</a> = ModCurve.curve_model
  type <a href="#type-x0_curve">x0_curve</a> = ModCurve.x0_curve
  type <a href="#type-lmfdb_hook">lmfdb_hook</a> = ModCurve.lmfdb_hook
  val <a href="#val-jinvariantseries">jInvariantSeries</a> : int -&gt; IntInf.int PowerSeries.ser
  val <a href="#val-etaquotientseries">EtaQuotientSeries</a> : (int * int) list * int -&gt; IntInf.int PowerSeries.ser
  val <a href="#val-modularpolynomial">ModularPolynomial</a> : poly_kind * int -&gt; modular_poly
  val <a href="#val-classicalmodularpolynomial">ClassicalModularPolynomial</a> : int -&gt; modular_poly
  val <a href="#val-atkinmodularpolynomial">AtkinModularPolynomial</a> : int -&gt; modular_poly
  val <a href="#val-canonicalmodularpolynomial">CanonicalModularPolynomial</a> : int -&gt; modular_poly
  val <a href="#val-evaluatemodularpolynomial">EvaluateModularPolynomial</a> : 'a RingCtx.ring_ctx -&gt; modular_poly * 'a * 'a -&gt; 'a
  val <a href="#val-evaluatemodularpolynomialq">EvaluateModularPolynomialQ</a> : modular_poly * Rational.t * Rational.t -&gt; Rational.t
  val <a href="#val-specializex">SpecializeX</a> : modular_poly * Rational.t -&gt; RatPoly.t
  val <a href="#val-x0genus">X0Genus</a> : int -&gt; int
  val <a href="#val-x0invariants">X0Invariants</a> : int -&gt; {<a href="#fld-x0invariants.index">index</a> : IntInf.int, <a href="#fld-x0invariants.cusps">cusps</a> : int, <a href="#fld-x0invariants.nu2">nu2</a> : int, <a href="#fld-x0invariants.nu3">nu3</a> : int, <a href="#fld-x0invariants.genus">genus</a> : int}
  val <a href="#val-jinvariant">jInvariant</a> : x0_curve * Rational.t -&gt; Rational.t option
  val <a href="#val-atkinlehnerinvolution">AtkinLehnerInvolution</a> : x0_curve * int * Rational.t -&gt; Rational.t option
  val <a href="#val-atkinlehnerinvolutionell">AtkinLehnerInvolutionEll</a> : x0_curve * int * Rational.t Ell.point -&gt; Rational.t Ell.point
  val <a href="#val-modulicurves">ModuliCurves</a> : x0_curve * Rational.t -&gt; (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
end
</pre>

### <a name="type-poly_kind"></a>`poly_kind`

```sml
type poly_kind = ModCurve.poly_kind
```

Modular polynomial family tag ([`ModCurve.poly_kind`](../../../math/curve/sig/MOD_CURVE.md#type-poly_kind)).

### <a name="type-modular_poly"></a>`modular_poly`

```sml
type modular_poly = ModCurve.modular_poly
```

Exact bivariate modular polynomial ([`ModCurve.modular_poly`](../../../math/curve/sig/MOD_CURVE.md#type-modular_poly)).

### <a name="type-curve_model"></a>`curve_model`

```sml
type curve_model = ModCurve.curve_model
```

Explicit geometric model of `X_0(N)` ([`ModCurve.curve_model`](../../../math/curve/sig/MOD_CURVE.md#type-curve_model)).

### <a name="type-x0_curve"></a>`x0_curve`

```sml
type x0_curve = ModCurve.x0_curve
```

Modular curve `X_0(N)` with topological invariants ([`ModCurve.x0_curve`](../../../math/curve/sig/MOD_CURVE.md#type-x0_curve)).

### <a name="type-lmfdb_hook"></a>`lmfdb_hook`

```sml
type lmfdb_hook = ModCurve.lmfdb_hook
```

Pure external LMFDB lookup hook ([`ModCurve.lmfdb_hook`](../../../math/curve/sig/MOD_CURVE.md#type-lmfdb_hook)).

### <a name="val-jinvariantseries"></a>`jInvariantSeries`

```sml
val jInvariantSeries : int -> IntInf.int PowerSeries.ser
```

`jInvariantSeries numTerms` computes the exact `q`\-expansion of `j(q)` to `numTerms` terms.

### <a name="val-etaquotientseries"></a>`EtaQuotientSeries`

```sml
val EtaQuotientSeries : (int * int) list * int -> IntInf.int PowerSeries.ser
```

`EtaQuotientSeries (exponents, numTerms)` computes the eta-quotient `q`\-expansion to `numTerms` terms.

### <a name="val-modularpolynomial"></a>`ModularPolynomial`

```sml
val ModularPolynomial : poly_kind * int -> modular_poly
```

`ModularPolynomial (kind, level)` computes `Phi_level(X, Y)` of family `kind`.

### <a name="val-classicalmodularpolynomial"></a>`ClassicalModularPolynomial`

```sml
val ClassicalModularPolynomial : int -> modular_poly
```

`ClassicalModularPolynomial level` computes the classical `j`\-invariant modular polynomial `Phi_level(X, Y)`.

### <a name="val-atkinmodularpolynomial"></a>`AtkinModularPolynomial`

```sml
val AtkinModularPolynomial : int -> modular_poly
```

`AtkinModularPolynomial level` computes the Fricke-invariant Atkin modular polynomial of level `level`.

### <a name="val-canonicalmodularpolynomial"></a>`CanonicalModularPolynomial`

```sml
val CanonicalModularPolynomial : int -> modular_poly
```

`CanonicalModularPolynomial level` computes the canonical Dedekind eta-quotient modular polynomial.

### <a name="val-evaluatemodularpolynomial"></a>`EvaluateModularPolynomial`

```sml
val EvaluateModularPolynomial : 'a RingCtx.ring_ctx -> modular_poly * 'a * 'a -> 'a
```

`EvaluateModularPolynomial ctx (mp, xVal, yVal)` evaluates `mp` over any [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-evaluatemodularpolynomialq"></a>`EvaluateModularPolynomialQ`

```sml
val EvaluateModularPolynomialQ : modular_poly * Rational.t * Rational.t -> Rational.t
```

`EvaluateModularPolynomialQ (mp, xVal, yVal)` evaluates `mp` at rational `(xVal, yVal)`.

### <a name="val-specializex"></a>`SpecializeX`

```sml
val SpecializeX : modular_poly * Rational.t -> RatPoly.t
```

`SpecializeX (mp, xVal)` specializes `Phi_N(xVal, Y)` in `Q[Y]`.

### <a name="val-x0genus"></a>`X0Genus`

```sml
val X0Genus : int -> int
```

`X0Genus level` computes the exact genus `g(X_0(level))`.

### <a name="val-x0invariants"></a>`X0Invariants`

```sml
val X0Invariants : int -> {index : IntInf.int, cusps : int, nu2 : int, nu3 : int, genus : int}
```

`X0Invariants level` computes `{index, cusps, nu2, nu3, genus}` for `X_0(level)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-x0invariants.index"></a>`index` | `IntInf.int` |  |
| <a name="fld-x0invariants.cusps"></a>`cusps` | `int` |  |
| <a name="fld-x0invariants.nu2"></a>`nu2` | `int` |  |
| <a name="fld-x0invariants.nu3"></a>`nu3` | `int` |  |
| <a name="fld-x0invariants.genus"></a>`genus` | `int` |  |

### <a name="val-jinvariant"></a>`jInvariant`

```sml
val jInvariant : x0_curve * Rational.t -> Rational.t option
```

`jInvariant (crv, t)` evaluates the genus-0 `j`\-map at parameter `t`.

### <a name="val-atkinlehnerinvolution"></a>`AtkinLehnerInvolution`

```sml
val AtkinLehnerInvolution : x0_curve * int * Rational.t -> Rational.t option
```

`AtkinLehnerInvolution (crv, d, t)` evaluates `w_d` on genus-0 `crv` at `t`.

### <a name="val-atkinlehnerinvolutionell"></a>`AtkinLehnerInvolutionEll`

```sml
val AtkinLehnerInvolutionEll : x0_curve * int * Rational.t Ell.point -> Rational.t Ell.point
```

`AtkinLehnerInvolutionEll (crv, d, pt)` evaluates `w_d` on genus-1 elliptic `crv` at `pt`.

### <a name="val-modulicurves"></a>`ModuliCurves`

```sml
val ModuliCurves : x0_curve * Rational.t -> (Rational.t Ell.weierstrass * Rational.t Ell.weierstrass) option
```

`ModuliCurves (crv, t)` constructs the `N`\-isogenous elliptic pair `(E, E')` for parameter `t`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_hyp\_mod\_sig.sml; do not edit.</sub>
