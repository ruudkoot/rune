# signature VAL_RING

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **VAL_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/val\_ring\_sig.sml](../../../../../lib/math/algebra/val_ring_sig.sml) |

## Synopsis

```sml
signature VAL_RING
structure ValRing :> VAL_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ValRing`](../str/ValRing.md) |  | [lib/math/algebra/val\_ring.sml](../../../../../lib/math/algebra/val_ring.sml) |

Discrete valuation rings `Z_(p)` (localization of `Z` at prime `p`) and
`K[t]_(f)` / `K[t]_(oo)` (localizations of univariate rational function
fields), supporting exact valuations, uniformizers, Euclidean arithmetic,
and `EuclideanCtx` adapters.

**Equivalents** Magma `ValuationRing`, `Valuation`, `UniformizingElement`,
`EuclideanNorm`.

## Contents

[Types](#types) &middot;
[Rational valuation rings \`Z\_(p)\`](#rational-valuation-rings-zp) &middot;
[Function-field valuation rings \`K\[t\]\_(f)\` and \`K\[t\]\_(oo)\`](#function-field-valuation-rings-ktf-and-ktoo)

## Interface

<pre>
signature VAL_RING =
sig
  type <a href="#type-rat_vr">rat_vr</a>
  eqtype <a href="#type-rat_elt">rat_elt</a>
  type 'k <a href="#type-fun_vr">fun_vr</a>
  type 'k <a href="#type-fun_elt">fun_elt</a> = 'k vector * 'k vector
  val <a href="#val-ratinit">ratInit</a> : IntInf.int -&gt; rat_vr
  val <a href="#val-ratprime">ratPrime</a> : rat_vr -&gt; IntInf.int
  val <a href="#val-ratuniformizer">ratUniformizer</a> : rat_vr -&gt; rat_elt
  val <a href="#val-ratembed">ratEmbed</a> : rat_vr * Rational.t -&gt; rat_elt
  val <a href="#val-rattorational">ratToRational</a> : rat_elt -&gt; Rational.t
  val <a href="#val-ratvaluation">ratValuation</a> : rat_vr * rat_elt -&gt; int option
  val <a href="#val-ratdivrem">ratDivRem</a> : rat_vr * rat_elt * rat_elt -&gt; rat_elt * rat_elt
  val <a href="#val-rateuclideanctx">ratEuclideanCtx</a> : rat_vr -&gt; rat_elt RingCtx.euclidean_ctx
  val <a href="#val-funinitatpoly">funInitAtPoly</a> : 'k RingCtx.field_ctx * 'k vector -&gt; 'k fun_vr
  val <a href="#val-funinitatinf">funInitAtInf</a> : 'k RingCtx.field_ctx -&gt; 'k fun_vr
  val <a href="#val-fununiformizer">funUniformizer</a> : 'k fun_vr -&gt; 'k fun_elt
  val <a href="#val-funvaluation">funValuation</a> : 'k fun_vr * 'k fun_elt -&gt; int option
  val <a href="#val-funeuclideanctx">funEuclideanCtx</a> : 'k fun_vr -&gt; 'k fun_elt RingCtx.euclidean_ctx
end
</pre>

## Types

### <a name="type-rat_vr"></a>`rat_vr`

```sml
type rat_vr
```

Discrete valuation ring over `Q` at finite prime `p`.

### <a name="type-rat_elt"></a>`rat_elt`

```sml
eqtype rat_elt
```

Element of `Z_(p)` (exact rational with `v_p(x) >= 0`).

### <a name="type-fun_vr"></a>`fun_vr`

```sml
type 'k fun_vr
```

Discrete valuation ring of `K(t)` at irreducible `f(t)` or at infinity (`1/t`).

### <a name="type-fun_elt"></a>`fun_elt`

```sml
type 'k fun_elt = 'k vector * 'k vector
```

Element of a function-field valuation ring (numerator, denominator pair in lowest terms with `v >= 0`).

## Rational valuation rings \`Z\_(p)\`

### <a name="val-ratinit"></a>`ratInit`

```sml
val ratInit : IntInf.int -> rat_vr
```

`ratInit p` constructs the localization `Z_(p) = {a/b in Q : p does not divide b}`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma `ValuationRing(Rationals(), p)`.

### <a name="val-ratprime"></a>`ratPrime`

```sml
val ratPrime : rat_vr -> IntInf.int
```

`ratPrime vr` returns the defining prime `p`.

### <a name="val-ratuniformizer"></a>`ratUniformizer`

```sml
val ratUniformizer : rat_vr -> rat_elt
```

`ratUniformizer vr` returns the uniformizer `p` in `Z_(p)`.

### <a name="val-ratembed"></a>`ratEmbed`

```sml
val ratEmbed : rat_vr * Rational.t -> rat_elt
```

`ratEmbed (vr, q)` embeds `q in Q` into `Z_(p)` if `v_p(q) >= 0`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v_p(q) < 0`.

### <a name="val-rattorational"></a>`ratToRational`

```sml
val ratToRational : rat_elt -> Rational.t
```

`ratToRational x` returns the underlying exact rational of `x`.

### <a name="val-ratvaluation"></a>`ratValuation`

```sml
val ratValuation : rat_vr * rat_elt -> int option
```

`ratValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`.

### <a name="val-ratdivrem"></a>`ratDivRem`

```sml
val ratDivRem : rat_vr * rat_elt * rat_elt -> rat_elt * rat_elt
```

`ratDivRem (vr, a, b)` computes Euclidean `(q, r)` in `Z_(p)` with `a = q*b + r` and `r = 0` or `v_p(r) < v_p(b)`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b = 0`.

### <a name="val-rateuclideanctx"></a>`ratEuclideanCtx`

```sml
val ratEuclideanCtx : rat_vr -> rat_elt RingCtx.euclidean_ctx
```

`ratEuclideanCtx vr` exposes `Z_(p)` as a first-class [`RingCtx.euclidean_ctx`](../sig/RING_CTX.md#type-euclidean_ctx).

## Function-field valuation rings \`K\[t\]\_(f)\` and \`K\[t\]\_(oo)\`

### <a name="val-funinitatpoly"></a>`funInitAtPoly`

```sml
val funInitAtPoly : 'k RingCtx.field_ctx * 'k vector -> 'k fun_vr
```

`funInitAtPoly (kCtx, irredPoly)` constructs `K[t]_(irredPoly)`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `NotIrreducible` if `irredPoly` is not irreducible over `kCtx`.

**Equivalents** Magma `ValuationRing(K(t), f)`.

### <a name="val-funinitatinf"></a>`funInitAtInf`

```sml
val funInitAtInf : 'k RingCtx.field_ctx -> 'k fun_vr
```

`funInitAtInf kCtx` constructs the valuation ring at infinity `{f/g in K(t) : deg f <= deg g}`.

**Equivalents** Magma `ValuationRing(K(t))`.

### <a name="val-fununiformizer"></a>`funUniformizer`

```sml
val funUniformizer : 'k fun_vr -> 'k fun_elt
```

`funUniformizer vr` returns the canonical uniformizer of `vr` (`f` or `1/t`).

### <a name="val-funvaluation"></a>`funValuation`

```sml
val funValuation : 'k fun_vr * 'k fun_elt -> int option
```

`funValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`.

### <a name="val-funeuclideanctx"></a>`funEuclideanCtx`

```sml
val funEuclideanCtx : 'k fun_vr -> 'k fun_elt RingCtx.euclidean_ctx
```

`funEuclideanCtx vr` exposes `vr` as a first-class [`RingCtx.euclidean_ctx`](../sig/RING_CTX.md#type-euclidean_ctx).

---

<sub>Generated by runedoc from lib/math/algebra/val\_ring\_sig.sml; do not edit.</sub>
