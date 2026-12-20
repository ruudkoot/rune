# signature POLY_FACTOR

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **POLY_FACTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/poly\_factor\_sig.sml](../../../../../lib/math/poly/poly_factor_sig.sml) |

## Synopsis

```sml
signature POLY_FACTOR
structure PolyFactor :> POLY_FACTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyFactor`](../str/PolyFactor.md) |  | [lib/math/poly/poly\_factor.sml](../../../../../lib/math/poly/poly_factor.sml) |

Exact univariate factorization over `Z[x]` and `Q[x]`, root bounds, Sturm
counting, VCA real root isolation, complex root certification, and Pade/CF.

Uses Hensel lifting and van Hoeij LLL recombination for factorization,
Vincent-Collins-Akritas (VCA) for real root isolation, Schonhage /
Aberth-Ehrlich / Krawczyk certification for complex roots, and continued
fractions / Pade rational approximation.

**Equivalents** PARI/GP `factor`, `polisirreducible`, `polrootsbound`,
`polsturm`, `polrootsreal`, `polroots`, `contfrac`, `contfracpnqn`,
`bestappr`, `bestapprPade`; FLINT `fmpz_poly_factor`, `arb_fmpz_poly`;
SageMath `Polynomial.factor`, `Polynomial.roots`.

## Contents

[Factorization over \`Z\[x\]\` and \`Q\[x\]\`](#factorization-over-zx-and-qx) &middot;
[Root bounds, Sturm sequences, real and complex roots](#root-bounds-sturm-sequences-real-and-complex-roots) &middot;
[Continued fractions and Pade / rational approximation](#continued-fractions-and-pade--rational-approximation)

## Interface

<pre>
signature POLY_FACTOR =
sig
  val <a href="#val-factorintpoly">factorIntPoly</a> : IntPoly.t -&gt; IntInf.int * (IntPoly.t * int) list
  val <a href="#val-factorratpoly">factorRatPoly</a> : RatPoly.t -&gt; Rational.t * (RatPoly.t * int) list
  val <a href="#val-isirreducibleint">isIrreducibleInt</a> : IntPoly.t -&gt; bool
  val <a href="#val-isirreduciblerat">isIrreducibleRat</a> : RatPoly.t -&gt; bool
  val <a href="#val-rootsbound">rootsBound</a> : int -&gt; RatPoly.t -&gt; RealBall.t
  val <a href="#val-sturmcount">sturmCount</a> : RatPoly.t * (Rational.t * Rational.t) option -&gt; int
  val <a href="#val-rootsreal">rootsReal</a> : int -&gt; RatPoly.t * (Rational.t * Rational.t) option -&gt; (RealBall.t * int) list
  val <a href="#val-rootscomplex">rootsComplex</a> : int -&gt; RatPoly.t -&gt; (ComplexBall.t * int) list
  val <a href="#val-rootscomplexball">rootsComplexBall</a> : int -&gt; ComplexBall.t vector -&gt; ComplexBall.t list
  val <a href="#val-contfracrat">contFracRat</a> : Rational.t -&gt; IntInf.int list
  val <a href="#val-contfracball">contFracBall</a> : RealBall.t * int -&gt; IntInf.int list
  val <a href="#val-contfracpnqn">contFracPnqn</a> : IntInf.int list * bool -&gt; (IntInf.int * IntInf.int) list
  val <a href="#val-bestappr">bestAppr</a> : RealBall.t * IntInf.int -&gt; Rational.t
  val <a href="#val-bestapprpade">bestApprPade</a> : {<a href="#fld-bestapprpade.series">series</a> : Rational.t vector, <a href="#fld-bestapprpade.numdeg">numDeg</a> : int, <a href="#fld-bestapprpade.dendeg">denDeg</a> : int} -&gt; RatPoly.t * RatPoly.t
end
</pre>

## Factorization over \`Z\[x\]\` and \`Q\[x\]\`

### <a name="val-factorintpoly"></a>`factorIntPoly`

```sml
val factorIntPoly : IntPoly.t -> IntInf.int * (IntPoly.t * int) list
```

`factorIntPoly p` factors `p in Z[x]` into `(content, [(irredPrimitive, mult)])` via Hensel + van Hoeij LLL.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor(P)`; FLINT `fmpz_poly_factor`; SymPy `factor_list`.

### <a name="val-factorratpoly"></a>`factorRatPoly`

```sml
val factorRatPoly : RatPoly.t -> Rational.t * (RatPoly.t * int) list
```

`factorRatPoly p` factors `p in Q[x]` into `(leadCoeff, [(irredMonic, mult)])`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `factor(P)`; FLINT `fmpq_poly_factor`.

### <a name="val-isirreducibleint"></a>`isIrreducibleInt`

```sml
val isIrreducibleInt : IntPoly.t -> bool
```

`isIrreducibleInt p` tests irreducibility of primitive `p in Z[x]`.

**Equivalents** PARI/GP `polisirreducible`.

### <a name="val-isirreduciblerat"></a>`isIrreducibleRat`

```sml
val isIrreducibleRat : RatPoly.t -> bool
```

`isIrreducibleRat p` tests irreducibility of `p in Q[x]`.

## Root bounds, Sturm sequences, real and complex roots

### <a name="val-rootsbound"></a>`rootsBound`

```sml
val rootsBound : int -> RatPoly.t -> RealBall.t
```

`rootsBound prec p` computes a sharp certified upper bound (Fujiwara/Cauchy/Graeffe) on `max |z|` over roots of `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polrootsbound`.

### <a name="val-sturmcount"></a>`sturmCount`

```sml
val sturmCount : RatPoly.t * (Rational.t * Rational.t) option -> int
```

`sturmCount (p, rangeOpt)` returns the exact number of distinct real roots of `p` in `(a, b]` (or `(-oo, +oo)` when `NONE`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polsturm`; SymPy `count_roots`.

### <a name="val-rootsreal"></a>`rootsReal`

```sml
val rootsReal : int -> RatPoly.t * (Rational.t * Rational.t) option -> (RealBall.t * int) list
```

`rootsReal prec (p, rangeOpt)` computes certified ascending [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) enclosures of all real roots of `p` in `[a, b]` (with multiplicities).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polrootsreal`; FLINT `arb_fmpz_poly_complex_roots`.

### <a name="val-rootscomplex"></a>`rootsComplex`

```sml
val rootsComplex : int -> RatPoly.t -> (ComplexBall.t * int) list
```

`rootsComplex prec p` computes certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) enclosures of all complex roots of `p` with multiplicities.

Uses square-free decomposition, Aberth-Ehrlich iteration, and Krawczyk / Smith disk certification.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is zero.

**Equivalents** PARI/GP `polroots`; FLINT `arb_fmpz_poly_complex_roots`.

### <a name="val-rootscomplexball"></a>`rootsComplexBall`

```sml
val rootsComplexBall : int -> ComplexBall.t vector -> ComplexBall.t list
```

`rootsComplexBall prec coeffs` computes certified roots of an arbitrary-precision complex ball polynomial `sum c_k z^k`.

**Equivalents** PARI/GP `polroots` on `t_REAL`/`t_COMPLEX` polynomials.

## Continued fractions and Pade / rational approximation

### <a name="val-contfracrat"></a>`contFracRat`

```sml
val contFracRat : Rational.t -> IntInf.int list
```

`contFracRat r` returns the exact canonical finite simple continued fraction `[a_0, a_1, ..., a_k]` of rational `r`.

**Equivalents** PARI/GP `contfrac`.

### <a name="val-contfracball"></a>`contFracBall`

```sml
val contFracBall : RealBall.t * int -> IntInf.int list
```

`contFracBall (x, maxTerms)` extracts provably determined simple continued fraction quotients of `x`.

**Equivalents** PARI/GP `contfrac`.

### <a name="val-contfracpnqn"></a>`contFracPnqn`

```sml
val contFracPnqn : IntInf.int list * bool -> (IntInf.int * IntInf.int) list
```

`contFracPnqn (terms, keepAll)` computes convergents `(p_k, q_k)` from partial quotients `terms`.

**Equivalents** PARI/GP `contfracpnqn`.

### <a name="val-bestappr"></a>`bestAppr`

```sml
val bestAppr : RealBall.t * IntInf.int -> Rational.t
```

`bestAppr (x, maxDenom)` finds the best rational approximation `p/q` (`1 <= q <= maxDenom`) to `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxDenom < 1` or `x` is non-finite.

**Equivalents** PARI/GP `bestappr`.

### <a name="val-bestapprpade"></a>`bestApprPade`

```sml
val bestApprPade : {series : Rational.t vector, numDeg : int, denDeg : int} -> RatPoly.t * RatPoly.t
```

`bestApprPade {series, numDeg, denDeg}` computes the `[numDeg / denDeg]` Pade rational approximant `(P, Q)` of `series`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if degrees are negative or `Precision` if `series` is too short.

**Equivalents** PARI/GP `bestapprPade`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bestapprpade.series"></a>`series` | `Rational.t vector` |  |
| <a name="fld-bestapprpade.numdeg"></a>`numDeg` | `int` |  |
| <a name="fld-bestapprpade.dendeg"></a>`denDeg` | `int` |  |

---

<sub>Generated by runedoc from lib/math/poly/poly\_factor\_sig.sml; do not edit.</sub>
