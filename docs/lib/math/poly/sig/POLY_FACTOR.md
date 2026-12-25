# signature POLY_FACTOR

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **POLY_FACTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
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
counting, VCA real root isolation, and complex root certification.

Uses Hensel lifting and van Hoeij LLL recombination for factorization,
Vincent-Collins-Akritas (VCA) for real root isolation, and Schonhage /
Aberth-Ehrlich / Krawczyk certification for complex roots.

**Equivalents** PARI/GP `factor`, `polisirreducible`, `polrootsbound`,
`polsturm`, `polrootsreal`, `polroots`; FLINT `fmpz_poly_factor`,
`arb_fmpz_poly`; SageMath `Polynomial.factor`, `Polynomial.roots`.

## Contents

[Factorization over \`Z\[x\]\` and \`Q\[x\]\`](#factorization-over-zx-and-qx) &middot;
[Root bounds, Sturm sequences, real and complex roots](#root-bounds-sturm-sequences-real-and-complex-roots)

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

---

<sub>Generated by runedoc from lib/math/poly/poly\_factor\_sig.sml; do not edit.</sub>
