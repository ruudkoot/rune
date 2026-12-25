# signature BALL_SERIES

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BALL_SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_series\_sig.sml](../../../../../lib/math/realinf/ball_series_sig.sml) |

## Synopsis

```sml
signature BALL_SERIES
structure BallSeries :> BALL_SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BallSeries`](../str/BallSeries.md) |  | [lib/math/realinf/ball\_series.sml](../../../../../lib/math/realinf/ball_series.sml) |

Truncated power series (automatic differentiation jets) and dense polynomials
over [`RealBall.t`](../sig/REAL_BALL.md#type-t) and [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t).

**Equivalents** FLINT `arb_poly_t`, `acb_poly_t`.

## Contents

[Types](#types) &middot;
[Real power series and polynomials](#real-power-series-and-polynomials) &middot;
[Complex power series and polynomials](#complex-power-series-and-polynomials)

## Interface

<pre>
signature BALL_SERIES =
sig
  type <a href="#type-real_series">real_series</a>
  type <a href="#type-complex_series">complex_series</a>
  val <a href="#val-realzero">realZero</a> : real_series
  val <a href="#val-realconst">realConst</a> : RealBall.t -&gt; real_series
  val <a href="#val-realvar">realVar</a> : RealBall.t -&gt; real_series
  val <a href="#val-realfromlist">realFromList</a> : RealBall.t list -&gt; real_series
  val <a href="#val-realtolist">realToList</a> : real_series -&gt; RealBall.t list
  val <a href="#val-reallength">realLength</a> : real_series -&gt; int
  val <a href="#val-realcoeff">realCoeff</a> : real_series * int -&gt; RealBall.t
  val <a href="#val-realtruncate">realTruncate</a> : int * real_series -&gt; real_series
  val <a href="#val-realadd">realAdd</a> : int -&gt; real_series * real_series -&gt; real_series
  val <a href="#val-realsub">realSub</a> : int -&gt; real_series * real_series -&gt; real_series
  val <a href="#val-realneg">realNeg</a> : real_series -&gt; real_series
  val <a href="#val-realscale">realScale</a> : int -&gt; RealBall.t * real_series -&gt; real_series
  val <a href="#val-realmul">realMul</a> : int -&gt; int * real_series * real_series -&gt; real_series
  val <a href="#val-realinv">realInv</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realdivide">realDivide</a> : int -&gt; int * real_series * real_series -&gt; real_series
  val <a href="#val-realderiv">realDeriv</a> : int -&gt; real_series -&gt; real_series
  val <a href="#val-realintegral">realIntegral</a> : int -&gt; real_series -&gt; real_series
  val <a href="#val-realcompose">realCompose</a> : int -&gt; int * real_series * real_series -&gt; real_series
  val <a href="#val-realrevert">realRevert</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realsqrt">realSqrt</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realexp">realExp</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realln">realLn</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realsincos">realSinCos</a> : int -&gt; int * real_series -&gt; real_series * real_series
  val <a href="#val-realatan">realAtan</a> : int -&gt; int * real_series -&gt; real_series
  val <a href="#val-realeval">realEval</a> : int -&gt; real_series * RealBall.t -&gt; RealBall.t
  val <a href="#val-realevalderiv">realEvalDeriv</a> : int -&gt; real_series * RealBall.t -&gt; RealBall.t * RealBall.t
  val <a href="#val-complexzero">complexZero</a> : complex_series
  val <a href="#val-complexconst">complexConst</a> : ComplexBall.t -&gt; complex_series
  val <a href="#val-complexvar">complexVar</a> : ComplexBall.t -&gt; complex_series
  val <a href="#val-complexfromlist">complexFromList</a> : ComplexBall.t list -&gt; complex_series
  val <a href="#val-complextolist">complexToList</a> : complex_series -&gt; ComplexBall.t list
  val <a href="#val-complexlength">complexLength</a> : complex_series -&gt; int
  val <a href="#val-complexcoeff">complexCoeff</a> : complex_series * int -&gt; ComplexBall.t
  val <a href="#val-complextruncate">complexTruncate</a> : int * complex_series -&gt; complex_series
  val <a href="#val-complexadd">complexAdd</a> : int -&gt; complex_series * complex_series -&gt; complex_series
  val <a href="#val-complexsub">complexSub</a> : int -&gt; complex_series * complex_series -&gt; complex_series
  val <a href="#val-complexneg">complexNeg</a> : complex_series -&gt; complex_series
  val <a href="#val-complexscale">complexScale</a> : int -&gt; ComplexBall.t * complex_series -&gt; complex_series
  val <a href="#val-complexmul">complexMul</a> : int -&gt; int * complex_series * complex_series -&gt; complex_series
  val <a href="#val-complexinv">complexInv</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexdivide">complexDivide</a> : int -&gt; int * complex_series * complex_series -&gt; complex_series
  val <a href="#val-complexderiv">complexDeriv</a> : int -&gt; complex_series -&gt; complex_series
  val <a href="#val-complexintegral">complexIntegral</a> : int -&gt; complex_series -&gt; complex_series
  val <a href="#val-complexcompose">complexCompose</a> : int -&gt; int * complex_series * complex_series -&gt; complex_series
  val <a href="#val-complexrevert">complexRevert</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexsqrt">complexSqrt</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexexp">complexExp</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexln">complexLn</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexsincos">complexSinCos</a> : int -&gt; int * complex_series -&gt; complex_series * complex_series
  val <a href="#val-complexatan">complexAtan</a> : int -&gt; int * complex_series -&gt; complex_series
  val <a href="#val-complexeval">complexEval</a> : int -&gt; complex_series * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-complexevalderiv">complexEvalDeriv</a> : int -&gt; complex_series * ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t
end
</pre>

## Types

### <a name="type-real_series"></a>`real_series`

```sml
type real_series
```

Truncated real power series `sum_{k = 0}^{n - 1} a_k x^k mod x^n`.

### <a name="type-complex_series"></a>`complex_series`

```sml
type complex_series
```

Truncated complex power series `sum_{k = 0}^{n - 1} a_k z^k mod z^n`.

## Real power series and polynomials

### <a name="val-realzero"></a>`realZero`

```sml
val realZero : real_series
```

Zero real series of truncation length `0`.

### <a name="val-realconst"></a>`realConst`

```sml
val realConst : RealBall.t -> real_series
```

`realConst c` builds the degree-0 real series `c`.

### <a name="val-realvar"></a>`realVar`

```sml
val realVar : RealBall.t -> real_series
```

`realVar x0` builds the linear jet `x0 + 1*t` for automatic differentiation at `x0`.

### <a name="val-realfromlist"></a>`realFromList`

```sml
val realFromList : RealBall.t list -> real_series
```

`realFromList coeffs` builds a real series `[a_0, a_1, ..., a_{n-1}]`.

**Example** `realLength (realFromList [RealBall.one, RealBall.zero]) = 2`

### <a name="val-realtolist"></a>`realToList`

```sml
val realToList : real_series -> RealBall.t list
```

`realToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`.

### <a name="val-reallength"></a>`realLength`

```sml
val realLength : real_series -> int
```

`realLength s` returns the truncation length `n` of `s`.

### <a name="val-realcoeff"></a>`realCoeff`

```sml
val realCoeff : real_series * int -> RealBall.t
```

`realCoeff (s, k)` returns coefficient `a_k`, or [`RealBall.zero`](../sig/REAL_BALL.md#val-zero) if `k >= realLength s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-realtruncate"></a>`realTruncate`

```sml
val realTruncate : int * real_series -> real_series
```

`realTruncate (n, s)` truncates `s` to length `min (n, realLength s)`.

### <a name="val-realadd"></a>`realAdd`

```sml
val realAdd : int -> real_series * real_series -> real_series
```

`realAdd prec (a, b)` computes `a + b` over [`RealBall.t`](../sig/REAL_BALL.md#type-t).

### <a name="val-realsub"></a>`realSub`

```sml
val realSub : int -> real_series * real_series -> real_series
```

`realSub prec (a, b)` computes `a - b` over [`RealBall.t`](../sig/REAL_BALL.md#type-t).

### <a name="val-realneg"></a>`realNeg`

```sml
val realNeg : real_series -> real_series
```

`realNeg a` negates every coefficient of `a`.

### <a name="val-realscale"></a>`realScale`

```sml
val realScale : int -> RealBall.t * real_series -> real_series
```

`realScale prec (c, a)` scales every coefficient of `a` by `c`.

### <a name="val-realmul"></a>`realMul`

```sml
val realMul : int -> int * real_series * real_series -> real_series
```

`realMul prec (n, a, b)` computes `a * b mod x^n` using schoolbook/Karatsuba multiplication.

### <a name="val-realinv"></a>`realInv`

```sml
val realInv : int -> int * real_series -> real_series
```

`realInv prec (n, a)` computes `1 / a mod x^n` via Newton series inversion.

### <a name="val-realdivide"></a>`realDivide`

```sml
val realDivide : int -> int * real_series * real_series -> real_series
```

`realDivide prec (n, a, b)` computes `a / b mod x^n`.

### <a name="val-realderiv"></a>`realDeriv`

```sml
val realDeriv : int -> real_series -> real_series
```

`realDeriv prec a` computes the formal derivative `a'(x)`.

### <a name="val-realintegral"></a>`realIntegral`

```sml
val realIntegral : int -> real_series -> real_series
```

`realIntegral prec a` computes the formal antiderivative `integral_0^x a(t) dt`.

### <a name="val-realcompose"></a>`realCompose`

```sml
val realCompose : int -> int * real_series * real_series -> real_series
```

`realCompose prec (n, f, g)` computes `f (g (x)) mod x^n` (requires `g(0) = 0` or finite `f`).

### <a name="val-realrevert"></a>`realRevert`

```sml
val realRevert : int -> int * real_series -> real_series
```

`realRevert prec (n, f)` computes the compositional inverse `f^(-1)(x) mod x^n` (`f(0)=0`, `f'(0)<>0`).

### <a name="val-realsqrt"></a>`realSqrt`

```sml
val realSqrt : int -> int * real_series -> real_series
```

`realSqrt prec (n, a)` computes `sqrt (a(x)) mod x^n` via Newton iteration.

### <a name="val-realexp"></a>`realExp`

```sml
val realExp : int -> int * real_series -> real_series
```

`realExp prec (n, a)` computes `exp (a(x)) mod x^n` via Newton iteration.

### <a name="val-realln"></a>`realLn`

```sml
val realLn : int -> int * real_series -> real_series
```

`realLn prec (n, a)` computes `ln (a(x)) mod x^n`.

### <a name="val-realsincos"></a>`realSinCos`

```sml
val realSinCos : int -> int * real_series -> real_series * real_series
```

`realSinCos prec (n, a)` computes `(sin (a(x)), cos (a(x))) mod x^n`.

### <a name="val-realatan"></a>`realAtan`

```sml
val realAtan : int -> int * real_series -> real_series
```

`realAtan prec (n, a)` computes `atan (a(x)) mod x^n`.

### <a name="val-realeval"></a>`realEval`

```sml
val realEval : int -> real_series * RealBall.t -> RealBall.t
```

`realEval prec (p, x)` evaluates polynomial `p` at `x` via Horner / Paterson-Stockmeyer splitting.

### <a name="val-realevalderiv"></a>`realEvalDeriv`

```sml
val realEvalDeriv : int -> real_series * RealBall.t -> RealBall.t * RealBall.t
```

`realEvalDeriv prec (p, x)` evaluates `(p(x), p'(x))` simultaneously.

## Complex power series and polynomials

### <a name="val-complexzero"></a>`complexZero`

```sml
val complexZero : complex_series
```

Zero complex series of truncation length `0`.

### <a name="val-complexconst"></a>`complexConst`

```sml
val complexConst : ComplexBall.t -> complex_series
```

`complexConst c` builds the degree-0 complex series `c`.

### <a name="val-complexvar"></a>`complexVar`

```sml
val complexVar : ComplexBall.t -> complex_series
```

`complexVar z0` builds the linear jet `z0 + 1*t` for complex automatic differentiation at `z0`.

### <a name="val-complexfromlist"></a>`complexFromList`

```sml
val complexFromList : ComplexBall.t list -> complex_series
```

`complexFromList coeffs` builds a complex series `[a_0, a_1, ..., a_{n-1}]`.

### <a name="val-complextolist"></a>`complexToList`

```sml
val complexToList : complex_series -> ComplexBall.t list
```

`complexToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`.

### <a name="val-complexlength"></a>`complexLength`

```sml
val complexLength : complex_series -> int
```

`complexLength s` returns the truncation length `n` of `s`.

### <a name="val-complexcoeff"></a>`complexCoeff`

```sml
val complexCoeff : complex_series * int -> ComplexBall.t
```

`complexCoeff (s, k)` returns coefficient `a_k`, or [`ComplexBall.zero`](../sig/COMPLEX_BALL.md#val-zero) if `k >= complexLength s`.

### <a name="val-complextruncate"></a>`complexTruncate`

```sml
val complexTruncate : int * complex_series -> complex_series
```

`complexTruncate (n, s)` truncates `s` to length `min (n, complexLength s)`.

### <a name="val-complexadd"></a>`complexAdd`

```sml
val complexAdd : int -> complex_series * complex_series -> complex_series
```

`complexAdd prec (a, b)` computes `a + b` over [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t).

### <a name="val-complexsub"></a>`complexSub`

```sml
val complexSub : int -> complex_series * complex_series -> complex_series
```

`complexSub prec (a, b)` computes `a - b` over [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t).

### <a name="val-complexneg"></a>`complexNeg`

```sml
val complexNeg : complex_series -> complex_series
```

`complexNeg a` negates every coefficient of `a`.

### <a name="val-complexscale"></a>`complexScale`

```sml
val complexScale : int -> ComplexBall.t * complex_series -> complex_series
```

`complexScale prec (c, a)` scales every coefficient of `a` by `c`.

### <a name="val-complexmul"></a>`complexMul`

```sml
val complexMul : int -> int * complex_series * complex_series -> complex_series
```

`complexMul prec (n, a, b)` computes `a * b mod z^n`.

### <a name="val-complexinv"></a>`complexInv`

```sml
val complexInv : int -> int * complex_series -> complex_series
```

`complexInv prec (n, a)` computes `1 / a mod z^n` via Newton iteration.

### <a name="val-complexdivide"></a>`complexDivide`

```sml
val complexDivide : int -> int * complex_series * complex_series -> complex_series
```

`complexDivide prec (n, a, b)` computes `a / b mod z^n`.

### <a name="val-complexderiv"></a>`complexDeriv`

```sml
val complexDeriv : int -> complex_series -> complex_series
```

`complexDeriv prec a` computes the formal derivative `a'(z)`.

### <a name="val-complexintegral"></a>`complexIntegral`

```sml
val complexIntegral : int -> complex_series -> complex_series
```

`complexIntegral prec a` computes the formal antiderivative `integral_0^z a(t) dt`.

### <a name="val-complexcompose"></a>`complexCompose`

```sml
val complexCompose : int -> int * complex_series * complex_series -> complex_series
```

`complexCompose prec (n, f, g)` computes `f (g (z)) mod z^n`.

### <a name="val-complexrevert"></a>`complexRevert`

```sml
val complexRevert : int -> int * complex_series -> complex_series
```

`complexRevert prec (n, f)` computes the compositional inverse `f^(-1)(z) mod z^n`.

### <a name="val-complexsqrt"></a>`complexSqrt`

```sml
val complexSqrt : int -> int * complex_series -> complex_series
```

`complexSqrt prec (n, a)` computes `sqrt (a(z)) mod z^n`.

### <a name="val-complexexp"></a>`complexExp`

```sml
val complexExp : int -> int * complex_series -> complex_series
```

`complexExp prec (n, a)` computes `exp (a(z)) mod z^n`.

### <a name="val-complexln"></a>`complexLn`

```sml
val complexLn : int -> int * complex_series -> complex_series
```

`complexLn prec (n, a)` computes `ln (a(z)) mod z^n`.

### <a name="val-complexsincos"></a>`complexSinCos`

```sml
val complexSinCos : int -> int * complex_series -> complex_series * complex_series
```

`complexSinCos prec (n, a)` computes `(sin (a(z)), cos (a(z))) mod z^n`.

### <a name="val-complexatan"></a>`complexAtan`

```sml
val complexAtan : int -> int * complex_series -> complex_series
```

`complexAtan prec (n, a)` computes `atan (a(z)) mod z^n`.

### <a name="val-complexeval"></a>`complexEval`

```sml
val complexEval : int -> complex_series * ComplexBall.t -> ComplexBall.t
```

`complexEval prec (p, z)` evaluates complex polynomial `p` at `z`.

### <a name="val-complexevalderiv"></a>`complexEvalDeriv`

```sml
val complexEvalDeriv : int -> complex_series * ComplexBall.t -> ComplexBall.t * ComplexBall.t
```

`complexEvalDeriv prec (p, z)` evaluates `(p(z), p'(z))` simultaneously.

---

<sub>Generated by runedoc from lib/math/realinf/ball\_series\_sig.sml; do not edit.</sub>
