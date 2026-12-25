# signature RAT_FUNC_CTX

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RAT_FUNC_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/rat\_func\_sig.sml](../../../../../lib/math/poly/rat_func_sig.sml) |

## Synopsis

```sml
signature RAT_FUNC_CTX
structure RatFunc :> RAT_FUNC_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RatFunc`](../str/RatFunc.md) |  | [lib/math/poly/rat\_func.sml](../../../../../lib/math/poly/rat_func.sml) |

Univariate rational function fields `K(x)` in canonical reduced form over
any `FieldCtx`, plus rational Pade approximation.

**Equivalents** PARI/GP `t_RFRAC`, [`numerator`](#val-numerator), [`denominator`](#val-denominator), [`deriv`](#val-deriv), [`eval`](#val-eval),
`subst`, `bestapprPade`; FLINT `fmpz_poly_q.h`; SageMath `FractionField(K[x])`.

## Interface

<pre>
signature RAT_FUNC_CTX =
sig
  type 'a <a href="#type-rfrac">rfrac</a>
  val <a href="#val-make">make</a> : 'a RingCtx.field_ctx -&gt; 'a PolyCtx.poly * 'a PolyCtx.poly -&gt; 'a rfrac
  val <a href="#val-numerator">numerator</a> : 'a rfrac -&gt; 'a PolyCtx.poly
  val <a href="#val-denominator">denominator</a> : 'a rfrac -&gt; 'a PolyCtx.poly
  val <a href="#val-add">add</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac * 'a rfrac -&gt; 'a rfrac
  val <a href="#val-sub">sub</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac * 'a rfrac -&gt; 'a rfrac
  val <a href="#val-neg">neg</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac -&gt; 'a rfrac
  val <a href="#val-mul">mul</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac * 'a rfrac -&gt; 'a rfrac
  val <a href="#val-inv">inv</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac -&gt; 'a rfrac
  val <a href="#val-divf">divF</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac * 'a rfrac -&gt; 'a rfrac
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac -&gt; 'a rfrac
  val <a href="#val-eval">eval</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac * 'a -&gt; 'a
  val <a href="#val-fieldctx">fieldCtx</a> : 'a RingCtx.field_ctx -&gt; 'a rfrac RingCtx.field_ctx
  val <a href="#val-bestapprpade">bestApprPade</a> : {<a href="#fld-bestapprpade.series">series</a> : Rational.t vector, <a href="#fld-bestapprpade.numdeg">numDeg</a> : int, <a href="#fld-bestapprpade.dendeg">denDeg</a> : int} -&gt; RatPoly.t * RatPoly.t
end
</pre>

### <a name="type-rfrac"></a>`rfrac`

```sml
type 'a rfrac
```

Reduced rational function `num / den` with monic nonzero `den` and `gcd (num, den) = 1`.

### <a name="val-make"></a>`make`

```sml
val make : 'a RingCtx.field_ctx -> 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a rfrac
```

`make ctx (num, den)` builds the canonical reduced fraction `num / den`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `den` is zero.

### <a name="val-numerator"></a>`numerator`

```sml
val numerator : 'a rfrac -> 'a PolyCtx.poly
```

`numerator f` returns the reduced numerator polynomial.

**Equivalents** PARI/GP [`numerator`](#val-numerator).

### <a name="val-denominator"></a>`denominator`

```sml
val denominator : 'a rfrac -> 'a PolyCtx.poly
```

`denominator f` returns the canonical monic denominator polynomial.

**Equivalents** PARI/GP [`denominator`](#val-denominator).

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac
```

`add ctx (a, b)` computes `a + b` in `K(x)`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac
```

`sub ctx (a, b)` computes `a - b` in `K(x)`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac
```

`neg ctx a` computes `-a` in `K(x)`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac
```

`mul ctx (a, b)` computes `a * b` in `K(x)`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac
```

`inv ctx a` computes `1 / a` in `K(x)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a` is zero.

### <a name="val-divf"></a>`divF`

```sml
val divF : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac
```

`divF ctx (a, b)` computes `a / b` in `K(x)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b` is zero.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac
```

`deriv ctx f` computes the formal derivative `f'(x)` in `K(x)`.

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a RingCtx.field_ctx -> 'a rfrac * 'a -> 'a
```

`eval ctx (f, v)` evaluates `f(v)` in `K`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `denominator f` vanishes at `v`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : 'a RingCtx.field_ctx -> 'a rfrac RingCtx.field_ctx
```

`fieldCtx ctx` exposes `K(x)` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-bestapprpade"></a>`bestApprPade`

```sml
val bestApprPade : {series : Rational.t vector, numDeg : int, denDeg : int} -> RatPoly.t * RatPoly.t
```

`bestApprPade {series, numDeg, denDeg}` computes the `[numDeg / denDeg]` Pade rational approximant `(P, Q)` of `series`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if degrees are negative, `Precision` if `series` is too short, or `Singular` on degenerate blocks.

**Equivalents** PARI/GP `bestapprPade`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bestapprpade.series"></a>`series` | `Rational.t vector` |  |
| <a name="fld-bestapprpade.numdeg"></a>`numDeg` | `int` |  |
| <a name="fld-bestapprpade.dendeg"></a>`denDeg` | `int` |  |

---

<sub>Generated by runedoc from lib/math/poly/rat\_func\_sig.sml; do not edit.</sub>
