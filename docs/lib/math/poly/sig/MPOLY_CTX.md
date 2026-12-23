# signature MPOLY_CTX

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MPOLY_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/mpoly\_sig.sml](../../../../../lib/math/poly/mpoly_sig.sml) |

## Synopsis

```sml
signature MPOLY_CTX
structure MPoly :> MPOLY_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MPoly`](../str/MPoly.md) |  | [lib/math/poly/mpoly.sml](../../../../../lib/math/poly/mpoly.sml) |

Sparse multivariate polynomials over any [`RingCtx`](../../algebra/str/RingCtx.md), multivariate
substitution, differential operators (`diffop`), and multivariate integer
factorization.

**Equivalents** PARI/GP `substvec`, `diffop`, [`variables`](#val-variables), `factor`
(multivariate); FLINT `fmpz_mpoly.h`, `fmpq_mpoly.h`; SageMath
`MPolynomialRing`.

## Interface

<pre>
signature MPOLY_CTX =
sig
  type 'a <a href="#type-mpoly">mpoly</a>
  type <a href="#type-mono">mono</a> = int vector
  type <a href="#type-ring_spec">ring_spec</a> = {<a href="#fld-ring_spec.vars">vars</a> : string vector}
  val <a href="#val-zero">zero</a> : ring_spec -&gt; 'a mpoly
  val <a href="#val-const">const</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * 'a -&gt; 'a mpoly
  val <a href="#val-var">var</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * int -&gt; 'a mpoly
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.ring_ctx -&gt; ring_spec * ('a * mono) list -&gt; 'a mpoly
  val <a href="#val-toterms">toTerms</a> : 'a mpoly -&gt; ('a * mono) list
  val <a href="#val-variables">variables</a> : 'a mpoly -&gt; string list
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a mpoly -&gt; 'a mpoly
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * int -&gt; 'a mpoly
  val <a href="#val-eval">eval</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * 'a vector -&gt; 'a
  val <a href="#val-substvec">substVec</a> : 'a RingCtx.ring_ctx -&gt; 'a mpoly * int vector * 'a mpoly vector -&gt; 'a mpoly
  val <a href="#val-diffop">diffOp</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-diffop.expr">expr</a> : 'a mpoly, <a href="#fld-diffop.derivs">derivs</a> : 'a mpoly vector, <a href="#fld-diffop.order">order</a> : int} -&gt; 'a mpoly
  val <a href="#val-factorintmpoly">factorIntMPoly</a> : IntInf.int mpoly -&gt; IntInf.int * (IntInf.int mpoly * int) list
end
</pre>

### <a name="type-mpoly"></a>`mpoly`

```sml
type 'a mpoly
```

Sparse canonical multivariate polynomial over coefficient type `'a`.

### <a name="type-mono"></a>`mono`

```sml
type mono = int vector
```

Monomial exponent tuple `[e_0, ..., e_{n-1}]`.

### <a name="type-ring_spec"></a>`ring_spec`

```sml
type ring_spec = {vars : string vector}
```

Variable ordering descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ring_spec.vars"></a>`vars` | `string vector` |  |

### <a name="val-zero"></a>`zero`

```sml
val zero : ring_spec -> 'a mpoly
```

`zero spec` returns the zero multivariate polynomial in `spec`.

### <a name="val-const"></a>`const`

```sml
val const : 'a RingCtx.ring_ctx -> ring_spec * 'a -> 'a mpoly
```

`const ctx (spec, c)` returns the constant polynomial `c`.

### <a name="val-var"></a>`var`

```sml
val var : 'a RingCtx.ring_ctx -> ring_spec * int -> 'a mpoly
```

`var ctx (spec, idx)` returns the `idx`\-th indeterminate `x_idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of bounds.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.ring_ctx -> ring_spec * ('a * mono) list -> 'a mpoly
```

`fromTerms ctx (spec, terms)` builds a canonical multivariate polynomial from `(coeff, mono)` terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid monomials.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'a mpoly -> ('a * mono) list
```

`toTerms p` extracts canonical sorted `(coeff, mono)` pairs.

### <a name="val-variables"></a>`variables`

```sml
val variables : 'a mpoly -> string list
```

`variables p` returns the list of variable names appearing with positive degree in `p`.

**Equivalents** PARI/GP [`variables`](#val-variables).

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`add ctx (a, b)` returns `a + b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`sub ctx (a, b)` returns `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly
```

`mul ctx (a, b)` returns `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if variable specs differ.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly
```

`deriv ctx (p, varIdx)` computes the partial derivative `dp / dx_{varIdx}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.ring_ctx -> 'a mpoly * 'a vector -> 'a
```

`eval ctx (p, vals)` evaluates `p` at point `vals`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `vals` length mismatches `p`.

### <a name="val-substvec"></a>`substVec`

```sml
val substVec : 'a RingCtx.ring_ctx -> 'a mpoly * int vector * 'a mpoly vector -> 'a mpoly
```

`substVec ctx (p, varIndices, replacements)` performs simultaneous parallel substitution of multiple variables.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `RingMismatch` on invalid inputs.

**Equivalents** PARI/GP `substvec`.

### <a name="val-diffop"></a>`diffOp`

```sml
val diffOp : 'a RingCtx.ring_ctx -> {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} -> 'a mpoly
```

`diffOp ctx {expr, derivs, order}` applies the derivation `D = sum derivs_i * d/dx_i` `order` times to `expr`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `RingMismatch` on invalid inputs.

**Equivalents** PARI/GP `diffop`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffop.expr"></a>`expr` | `'a mpoly` |  |
| <a name="fld-diffop.derivs"></a>`derivs` | `'a mpoly vector` |  |
| <a name="fld-diffop.order"></a>`order` | `int` |  |

### <a name="val-factorintmpoly"></a>`factorIntMPoly`

```sml
val factorIntMPoly : IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list
```

`factorIntMPoly p` completely factors a multivariate integer polynomial over `Z[x_1, ..., x_n]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor` on multivariate polynomials; FLINT `fmpz_mpoly_factor`.

---

<sub>Generated by runedoc from lib/math/poly/mpoly\_sig.sml; do not edit.</sub>
