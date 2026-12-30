# signature ALG_SERIES_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_SERIES_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/alg\_series\_sig.sml](../../../../../lib/math/poly/alg_series_sig.sml) |

## Synopsis

```sml
signature ALG_SERIES_CTX
structure AlgSeries :> ALG_SERIES_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgSeries`](../str/AlgSeries.md) |  | [lib/math/poly/alg\_series.sml](../../../../../lib/math/poly/alg_series.sml) |

Exact algebraic formal power series in `K[[x_1, ..., x_n]]_alg` using the
Alonso-Castro-Jimenez / Duval representation: a square-free implicit
defining polynomial `F(x_1, ..., x_n, y) = 0` paired with a root-separating
Hensel-liftable truncation.

Supports exact arithmetic ([`add`](#val-add), [`sub`](#val-sub), [`neg`](#val-neg), [`mul`](#val-mul), [`inv`](#val-inv), [`divF`](#val-divf)) via
multivariate resultants and square-free reduction, arbitrary-degree
quadratic and singular Hensel expansion, exact equality testing, `n`\-th
roots, substitution, and conversion to [`LazySeries.mser`](../sig/LAZY_SERIES_CTX.md#type-mser).

**Equivalents** Magma `AlgebraicPowerSeries`, `DefiningPolynomial`, `Expand`,
`IsEqual`, `SimplifyRep`, `Evaluate`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Expansion, lazy view, and exact equality](#expansion-lazy-view-and-exact-equality) &middot;
[Exact algebraic arithmetic and roots](#exact-algebraic-arithmetic-and-roots)

## Interface

<pre>
signature ALG_SERIES_CTX =
sig
  type 'a <a href="#type-aser">aser</a>
  val <a href="#val-zero">zero</a> : 'a RingCtx.field_ctx -&gt; MPoly.ring_spec -&gt; 'a aser
  val <a href="#val-const">const</a> : 'a RingCtx.field_ctx -&gt; MPoly.ring_spec * 'a -&gt; 'a aser
  val <a href="#val-frompoly">fromPoly</a> : 'a RingCtx.field_ctx -&gt; 'a MPoly.mpoly -&gt; 'a aser
  val <a href="#val-fromimplicitregular">fromImplicitRegular</a> :
      'a RingCtx.field_ctx
      -&gt; {<a href="#fld-fromimplicitregular.spec">spec</a> : MPoly.ring_spec, <a href="#fld-fromimplicitregular.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-fromimplicitregular.constterm">constTerm</a> : 'a}
      -&gt; 'a aser
  val <a href="#val-fromimplicit">fromImplicit</a> :
      'a RingCtx.field_ctx
      -&gt; {<a href="#fld-fromimplicit.spec">spec</a> : MPoly.ring_spec, <a href="#fld-fromimplicit.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-fromimplicit.initapprox">initApprox</a> : 'a MPoly.mpoly, <a href="#fld-fromimplicit.initprec">initPrec</a> : int}
      -&gt; 'a aser
  val <a href="#val-spec">spec</a> : 'a aser -&gt; MPoly.ring_spec
  val <a href="#val-definingpoly">definingPoly</a> : 'a aser -&gt; 'a MPoly.mpoly
  val <a href="#val-currentapprox">currentApprox</a> : 'a aser -&gt; 'a MPoly.mpoly * int
  val <a href="#val-isregular">isRegular</a> : 'a aser -&gt; bool
  val <a href="#val-expand">expand</a> : 'a RingCtx.field_ctx -&gt; 'a aser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-expandwithstate">expandWithState</a> : 'a RingCtx.field_ctx -&gt; 'a aser * int -&gt; 'a aser * 'a MPoly.mpoly
  val <a href="#val-tolazyseries">toLazySeries</a> : 'a RingCtx.field_ctx -&gt; 'a aser -&gt; 'a LazySeries.mser
  val <a href="#val-iszero">isZero</a> : 'a RingCtx.field_ctx -&gt; 'a aser -&gt; bool
  val <a href="#val-equal">equal</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a aser -&gt; bool
  val <a href="#val-neg">neg</a> : 'a RingCtx.field_ctx -&gt; 'a aser -&gt; 'a aser
  val <a href="#val-add">add</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a aser -&gt; 'a aser
  val <a href="#val-sub">sub</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a aser -&gt; 'a aser
  val <a href="#val-mul">mul</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a aser -&gt; 'a aser
  val <a href="#val-inv">inv</a> : 'a RingCtx.field_ctx -&gt; 'a aser -&gt; 'a aser
  val <a href="#val-divf">divF</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a aser -&gt; 'a aser
  val <a href="#val-nthroot">nthRoot</a> : 'a RingCtx.field_ctx -&gt; 'a aser * int * 'a -&gt; 'a aser
  val <a href="#val-subst">subst</a> : 'a RingCtx.field_ctx -&gt; 'a aser * 'a MPoly.mpoly vector -&gt; 'a aser
end
</pre>

### <a name="type-aser"></a>`aser`

```sml
type 'a aser
```

Exact algebraic power series over coefficient type `'a`.

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : 'a RingCtx.field_ctx -> MPoly.ring_spec -> 'a aser
```

`zero ctx spec` returns the exact algebraic zero series in `spec`.

### <a name="val-const"></a>`const`

```sml
val const : 'a RingCtx.field_ctx -> MPoly.ring_spec * 'a -> 'a aser
```

`const ctx (spec, c)` returns the exact constant algebraic series `c`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : 'a RingCtx.field_ctx -> 'a MPoly.mpoly -> 'a aser
```

`fromPoly ctx p` embeds multivariate polynomial `p` as exact algebraic series `y - p(x) = 0`.

### <a name="val-fromimplicitregular"></a>`fromImplicitRegular`

```sml
val fromImplicitRegular :
    'a RingCtx.field_ctx
    -> {spec : MPoly.ring_spec, poly : 'a MPoly.mpoly, constTerm : 'a}
    -> 'a aser
```

`fromImplicitRegular ctx {spec, poly, constTerm}` builds an algebraic series for regular root `constTerm` of `poly(x, y) = 0`.

Requires `poly(0, constTerm) = 0` and `(d poly / dy)(0, constTerm) <> 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if `constTerm` is not a simple root at the origin.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromimplicitregular.spec"></a>`spec` | `MPoly.ring_spec` |  |
| <a name="fld-fromimplicitregular.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-fromimplicitregular.constterm"></a>`constTerm` | `'a` |  |

### <a name="val-fromimplicit"></a>`fromImplicit`

```sml
val fromImplicit :
    'a RingCtx.field_ctx
    -> {spec : MPoly.ring_spec, poly : 'a MPoly.mpoly, initApprox : 'a MPoly.mpoly, initPrec : int}
    -> 'a aser
```

`fromImplicit ctx {spec, poly, initApprox, initPrec}` builds an algebraic series from `poly(x, y) = 0` and separating truncation `initApprox`.

Requires `initApprox` to satisfy `poly(x, initApprox) = 0` modulo `m^{initPrec + 1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Precision` if `initApprox` does not satisfy `poly = 0` or fails to separate the branch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromimplicit.spec"></a>`spec` | `MPoly.ring_spec` |  |
| <a name="fld-fromimplicit.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-fromimplicit.initapprox"></a>`initApprox` | `'a MPoly.mpoly` |  |
| <a name="fld-fromimplicit.initprec"></a>`initPrec` | `int` |  |

### <a name="val-spec"></a>`spec`

```sml
val spec : 'a aser -> MPoly.ring_spec
```

`spec s` returns the base variable descriptor of `s`.

### <a name="val-definingpoly"></a>`definingPoly`

```sml
val definingPoly : 'a aser -> 'a MPoly.mpoly
```

`definingPoly s` returns the square-free implicit defining polynomial `F(x_0, ..., x_{n-1}, y)` (with `y` as the last variable).

**Equivalents** Magma `DefiningPolynomial`.

### <a name="val-currentapprox"></a>`currentApprox`

```sml
val currentApprox : 'a aser -> 'a MPoly.mpoly * int
```

`currentApprox s` returns the currently lifted truncation and its validated precision.

### <a name="val-isregular"></a>`isRegular`

```sml
val isRegular : 'a aser -> bool
```

`isRegular s` returns `true` iff `(dF/dy)(0, s(0)) <> 0`.

## Expansion, lazy view, and exact equality

### <a name="val-expand"></a>`expand`

```sml
val expand : 'a RingCtx.field_ctx -> 'a aser * int -> 'a MPoly.mpoly
```

`expand ctx (s, deg)` Hensel-lifts `s` and returns its exact truncation up to total degree `deg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0`.

**Equivalents** Magma `Expand`.

### <a name="val-expandwithstate"></a>`expandWithState`

```sml
val expandWithState : 'a RingCtx.field_ctx -> 'a aser * int -> 'a aser * 'a MPoly.mpoly
```

`expandWithState ctx (s, deg)` returns `(s', trunc)` where `s'` carries the lifted immutable approximation at precision `>= deg`.

### <a name="val-tolazyseries"></a>`toLazySeries`

```sml
val toLazySeries : 'a RingCtx.field_ctx -> 'a aser -> 'a LazySeries.mser
```

`toLazySeries ctx s` views exact algebraic series `s` as an on-demand [`LazySeries.mser`](../sig/LAZY_SERIES_CTX.md#type-mser).

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a RingCtx.field_ctx -> 'a aser -> bool
```

`isZero ctx s` decides exact zero-equivalence of `s`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> bool
```

`equal ctx (a, b)` decides exact equality `a = b` in `K[[x_1, ..., x_n]]_alg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

**Equivalents** Magma `IsEqual`.

## Exact algebraic arithmetic and roots

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.field_ctx -> 'a aser -> 'a aser
```

`neg ctx a` returns `-a`.

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser
```

`add ctx (a, b)` computes exact algebraic sum `a + b` via multivariate resultant and square-free reduction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser
```

`sub ctx (a, b)` computes exact algebraic difference `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser
```

`mul ctx (a, b)` computes exact algebraic product `a * b` via homogenized multivariate resultant.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a RingCtx.field_ctx -> 'a aser -> 'a aser
```

`inv ctx a` computes exact algebraic inverse `1 / a` (requiring nonzero constant term).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if constant term of `a` is zero.

### <a name="val-divf"></a>`divF`

```sml
val divF : 'a RingCtx.field_ctx -> 'a aser * 'a aser -> 'a aser
```

`divF ctx (a, b)` computes exact algebraic quotient `a / b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `DivByZero`.

### <a name="val-nthroot"></a>`nthRoot`

```sml
val nthRoot : 'a RingCtx.field_ctx -> 'a aser * int * 'a -> 'a aser
```

`nthRoot ctx (a, n, rootConst)` computes the exact algebraic `n`\-th root of `a` with constant term `rootConst` (`rootConst^n = a(0)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`, `rootConst^n <> a(0)`, or `n * rootConst^(n-1) = 0`.

### <a name="val-subst"></a>`subst`

```sml
val subst : 'a RingCtx.field_ctx -> 'a aser * 'a MPoly.mpoly vector -> 'a aser
```

`subst ctx (s, replacements)` substitutes polynomials `replacements` (each with zero constant term) for base variables in `s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

---

<sub>Generated by runedoc from lib/math/poly/alg\_series\_sig.sml; do not edit.</sub>
