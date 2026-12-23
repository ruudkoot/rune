# signature RAT_POLY

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RAT_POLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/rat\_poly\_sig.sml](../../../../../lib/math/poly/rat_poly_sig.sml) |

## Synopsis

```sml
signature RAT_POLY
structure RatPoly :> RAT_POLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RatPoly`](../str/RatPoly.md) |  | [lib/math/poly/rat\_poly.sml](../../../../../lib/math/poly/rat_poly.sml) |

Dense univariate polynomials over `Q` ([`Rational.t`](../../../rational/sig/RATIONAL.md#type-t)) forming a Euclidean
domain with Lagrange interpolation, formal integration/summation, half-GCD,
and exact `Z[x]` primitive-part conversions.

**Equivalents** PARI/GP `Pol`, `divrem`, [`gcd`](#val-gcd), `gcdext`, `halfgcd`,
`intformal`, `sumformal`, `polinterpolate`, `polfromroots`, `numerator`,
`denominator`; FLINT `fmpq_poly.h`; SageMath `QQ[x]`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Euclidean arithmetic](#euclidean-arithmetic) &middot;
[Calculus, interpolation, and evaluation](#calculus-interpolation-and-evaluation)

## Interface

<pre>
signature RAT_POLY =
sig
  eqtype <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-x">x</a> : t
  val <a href="#val-const">const</a> : Rational.t -&gt; t
  val <a href="#val-fromcoeffs">fromCoeffs</a> : Rational.t vector -&gt; t
  val <a href="#val-fromintpoly">fromIntPoly</a> : IntPoly.t -&gt; t
  val <a href="#val-tocoeffs">toCoeffs</a> : t -&gt; Rational.t vector
  val <a href="#val-cleardenom">clearDenom</a> : t -&gt; IntPoly.t * IntInf.int
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-lead">lead</a> : t -&gt; Rational.t
  val <a href="#val-coeff">coeff</a> : t * int -&gt; Rational.t
  val <a href="#val-makemonic">makeMonic</a> : t -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : Rational.t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-divrem">divRem</a> : t * t -&gt; t * t
  val <a href="#val-gcd">gcd</a> : t * t -&gt; t
  val <a href="#val-gcdext">gcdExt</a> : t * t -&gt; {<a href="#fld-gcdext.g">g</a> : t, <a href="#fld-gcdext.u">u</a> : t, <a href="#fld-gcdext.v">v</a> : t}
  val <a href="#val-halfgcd">halfGcd</a> : t * t -&gt; {<a href="#fld-halfgcd.m00">m00</a> : t, <a href="#fld-halfgcd.m01">m01</a> : t, <a href="#fld-halfgcd.m10">m10</a> : t, <a href="#fld-halfgcd.m11">m11</a> : t, <a href="#fld-halfgcd.a">a</a> : t, <a href="#fld-halfgcd.b">b</a> : t}
  val <a href="#val-lcm">lcm</a> : t * t -&gt; t
  val <a href="#val-resultant">resultant</a> : t * t -&gt; Rational.t
  val <a href="#val-disc">disc</a> : t -&gt; Rational.t
  val <a href="#val-deriv">deriv</a> : t -&gt; t
  val <a href="#val-derivn">derivN</a> : t * int -&gt; t
  val <a href="#val-intformal">intFormal</a> : t -&gt; t
  val <a href="#val-sumformal">sumFormal</a> : t -&gt; t
  val <a href="#val-eval">eval</a> : t * Rational.t -&gt; Rational.t
  val <a href="#val-subst">subst</a> : t * t -&gt; t
  val <a href="#val-interpolate">interpolate</a> : Rational.t vector * Rational.t vector -&gt; t
  val <a href="#val-fromroots">fromRoots</a> : Rational.t list -&gt; t
  val <a href="#val-tostring">toString</a> : string * t -&gt; string
  val <a href="#val-euclideanctx">euclideanCtx</a> : t RingCtx.euclidean_ctx
end
</pre>

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Dense univariate rational polynomial `sum_{k=0}^d c_k x^k`.

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Zero polynomial.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Constant polynomial `1`.

### <a name="val-x"></a>`x`

```sml
val x : t
```

Indeterminate polynomial [`x`](#val-x).

### <a name="val-const"></a>`const`

```sml
val const : Rational.t -> t
```

`const c` constructs the constant rational polynomial `c`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : Rational.t vector -> t
```

`fromCoeffs cs` constructs a canonical polynomial from ascending rational coefficients.

### <a name="val-fromintpoly"></a>`fromIntPoly`

```sml
val fromIntPoly : IntPoly.t -> t
```

`fromIntPoly p` embeds [`IntPoly.t`](../sig/INT_POLY.md#type-t) into `Q[x]`.

### <a name="val-tocoeffs"></a>`toCoeffs`

```sml
val toCoeffs : t -> Rational.t vector
```

`toCoeffs p` returns ascending coefficients (empty for [`zero`](#val-zero)).

### <a name="val-cleardenom"></a>`clearDenom`

```sml
val clearDenom : t -> IntPoly.t * IntInf.int
```

`clearDenom p` returns `(prim, denom)` with `p = (1/denom) * prim`, `denom > 0`, `prim in Z[x]`.

**Equivalents** PARI/GP `numerator`, `denominator`, `content`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero p` tests `p = zero`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree p` returns `deg p` (`~1` for [`zero`](#val-zero)).

### <a name="val-lead"></a>`lead`

```sml
val lead : t -> Rational.t
```

`lead p` returns the leading coefficient ([`Rational.zero`](../../../rational/sig/RATIONAL.md#val-zero) for [`zero`](#val-zero)).

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : t * int -> Rational.t
```

`coeff (p, k)` returns coefficient `c_k`.

### <a name="val-makemonic"></a>`makeMonic`

```sml
val makeMonic : t -> t
```

`makeMonic p` divides nonzero `p` by `lead p`.

## Euclidean arithmetic

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` returns `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` returns `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : Rational.t * t -> t
```

`scale (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns `a * b`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (a, n)` returns `a^n` (`n >= 0`).

### <a name="val-divrem"></a>`divRem`

```sml
val divRem : t * t -> t * t
```

`divRem (a, b)` returns `(q, r)` with `a = q * b + r`, `deg r < deg b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : t * t -> t
```

`gcd (a, b)` returns the canonical monic GCD of `a` and `b`.

### <a name="val-gcdext"></a>`gcdExt`

```sml
val gcdExt : t * t -> {g : t, u : t, v : t}
```

`gcdExt (a, b)` returns `{g, u, v}` with `u * a + v * b = g = gcd (a, b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcdext.g"></a>`g` | `t` |  |
| <a name="fld-gcdext.u"></a>`u` | `t` |  |
| <a name="fld-gcdext.v"></a>`v` | `t` |  |

### <a name="val-halfgcd"></a>`halfGcd`

```sml
val halfGcd : t * t -> {m00 : t, m01 : t, m10 : t, m11 : t, a : t, b : t}
```

`halfGcd (a, b)` performs one half-GCD step on `(a, b)` in `Q[x]`.

**Equivalents** PARI/GP `halfgcd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfgcd.m00"></a>`m00` | `t` |  |
| <a name="fld-halfgcd.m01"></a>`m01` | `t` |  |
| <a name="fld-halfgcd.m10"></a>`m10` | `t` |  |
| <a name="fld-halfgcd.m11"></a>`m11` | `t` |  |
| <a name="fld-halfgcd.a"></a>`a` | `t` |  |
| <a name="fld-halfgcd.b"></a>`b` | `t` |  |

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : t * t -> t
```

`lcm (a, b)` returns the monic LCM of `a` and `b`.

### <a name="val-resultant"></a>`resultant`

```sml
val resultant : t * t -> Rational.t
```

`resultant (a, b)` computes `Res(a, b)` in `Q`.

### <a name="val-disc"></a>`disc`

```sml
val disc : t -> Rational.t
```

`disc p` computes `Disc(p)` in `Q`.

## Calculus, interpolation, and evaluation

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t -> t
```

`deriv p` computes `p'`.

### <a name="val-derivn"></a>`derivN`

```sml
val derivN : t * int -> t
```

`derivN (p, k)` computes `p^(k)`.

### <a name="val-intformal"></a>`intFormal`

```sml
val intFormal : t -> t
```

`intFormal p` computes the formal antiderivative `integral_0^x p(t) dt`.

**Equivalents** PARI/GP `intformal`; FLINT `fmpq_poly_integral`.

### <a name="val-sumformal"></a>`sumFormal`

```sml
val sumFormal : t -> t
```

`sumFormal p` computes the polynomial `S(x)` satisfying `S(n) - S(n - 1) = p(n)` with `S(0) = 0`.

**Equivalents** PARI/GP `sumformal`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * Rational.t -> Rational.t
```

`eval (p, v)` evaluates `p(v)` at rational `v`.

### <a name="val-subst"></a>`subst`

```sml
val subst : t * t -> t
```

`subst (p, q)` computes `p(q(x))`.

### <a name="val-interpolate"></a>`interpolate`

```sml
val interpolate : Rational.t vector * Rational.t vector -> t
```

`interpolate (xs, ys)` computes the unique Lagrange interpolating polynomial of degree `< n` through `(xs_i, ys_i)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if lengths differ or `xs` has duplicates.

**Equivalents** PARI/GP `polinterpolate`.

### <a name="val-fromroots"></a>`fromRoots`

```sml
val fromRoots : Rational.t list -> t
```

`fromRoots rs` returns `prod (x - r_i)`.

**Equivalents** PARI/GP `polfromroots`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : string * t -> string
```

`toString (varName, p)` formats `p` in canonical ASCII notation.

### <a name="val-euclideanctx"></a>`euclideanCtx`

```sml
val euclideanCtx : t RingCtx.euclidean_ctx
```

[`euclideanCtx`](#val-euclideanctx) exposes `Q[x]` as a first-class [`RingCtx.euclidean_ctx`](../../algebra/sig/RING_CTX.md#type-euclidean_ctx).

---

<sub>Generated by runedoc from lib/math/poly/rat\_poly\_sig.sml; do not edit.</sub>
