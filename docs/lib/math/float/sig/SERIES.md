# signature SERIES

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/float/series\_sig.sml](../../../../../lib/math/float/series_sig.sml) |

## Synopsis

```sml
signature SERIES
structure Series :> SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Series`](../str/Series.md) |  | [lib/math/float/series.sml](../../../../../lib/math/float/series.sml) |

Series convergence acceleration, Chebyshev summation, and inverse Laplace transforms.

Provides Wynn's epsilon-algorithm, Levin `u`/`t`/`d` convergence
acceleration, van Wijngaarden Euler summation for alternating series,
Clenshaw Chebyshev series evaluation, and numerical inverse Laplace
transforms via Fixed Talbot contour, de Hoog-Knight-Stokes Crump
quotient-difference, and Weeks Laguerre-FFT expansion.

**Equivalents** NAG Mark 31.1 `C06` (`c06ba`, `c06da`, `c06la`, `c06lb`);
`mpmath.invertlaplace`; GSL `gsl_sum_levin_u`.

## Contents

[Result types](#result-types) &middot;
[Sequence and series convergence acceleration (\`C06BA\`)](#sequence-and-series-convergence-acceleration-c06ba) &middot;
[Chebyshev series summation (\`C06DA\`)](#chebyshev-series-summation-c06da) &middot;
[Numerical inverse Laplace transform (\`C06LA\`, \`C06LB\`)](#numerical-inverse-laplace-transform-c06la-c06lb)

## Interface

<pre>
signature SERIES =
sig
  type <a href="#type-accel_result">accel_result</a> = {
    <a href="#fld-accel_result.value">value</a> : real,
    <a href="#fld-accel_result.abserror">absError</a> : real,
    <a href="#fld-accel_result.termsused">termsUsed</a> : int,
    <a href="#fld-accel_result.converged">converged</a> : bool
  }
  type <a href="#type-laplace_result">laplace_result</a> = {
    <a href="#fld-laplace_result.value">value</a> : real,
    <a href="#fld-laplace_result.abserror">absError</a> : real,
    <a href="#fld-laplace_result.evaluations">evaluations</a> : int,
    <a href="#fld-laplace_result.converged">converged</a> : bool
  }
  val <a href="#val-wynnepsilon">wynnEpsilon</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-levinu">levinU</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-levint">levinT</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-levind">levinD</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-euleralt">eulerAlt</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-chebevalunit">chebEvalUnit</a> : RealVector.vector * real -&gt; real
  val <a href="#val-chebeval">chebEval</a> : {
    <a href="#fld-chebeval.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-chebeval.a">a</a> : real,
    <a href="#fld-chebeval.b">b</a> : real,
    <a href="#fld-chebeval.x">x</a> : real
  } -&gt; real
  val <a href="#val-inverselaplacetalbot">inverseLaplaceTalbot</a> : {
    <a href="#fld-inverselaplacetalbot.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-inverselaplacetalbot.t">t</a> : real,
    <a href="#fld-inverselaplacetalbot.shift">shift</a> : real,
    <a href="#fld-inverselaplacetalbot.m">m</a> : int
  } -&gt; laplace_result
  val <a href="#val-inverselaplacecrump">inverseLaplaceCrump</a> : {
    <a href="#fld-inverselaplacecrump.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-inverselaplacecrump.t">t</a> : real,
    <a href="#fld-inverselaplacecrump.alpha">alpha</a> : real,
    <a href="#fld-inverselaplacecrump.tol">tol</a> : real,
    <a href="#fld-inverselaplacecrump.maxterms">maxTerms</a> : int
  } -&gt; laplace_result
  val <a href="#val-inverselaplaceweeks">inverseLaplaceWeeks</a> : {
    <a href="#fld-inverselaplaceweeks.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-inverselaplaceweeks.t">t</a> : real,
    <a href="#fld-inverselaplaceweeks.sigma">sigma</a> : real option,
    <a href="#fld-inverselaplaceweeks.b">b</a> : real option,
    <a href="#fld-inverselaplaceweeks.n">n</a> : int
  } -&gt; laplace_result
end
</pre>

## Result types

### <a name="type-accel_result"></a>`accel_result`

```sml
type accel_result = {
  value : real,
  absError : real,
  termsUsed : int,
  converged : bool
}
```

Result returned by sequence and series convergence accelerators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-accel_result.value"></a>`value` | `real` |  |
| <a name="fld-accel_result.abserror"></a>`absError` | `real` |  |
| <a name="fld-accel_result.termsused"></a>`termsUsed` | `int` |  |
| <a name="fld-accel_result.converged"></a>`converged` | `bool` |  |

### <a name="type-laplace_result"></a>`laplace_result`

```sml
type laplace_result = {
  value : real,
  absError : real,
  evaluations : int,
  converged : bool
}
```

Result returned by numerical inverse Laplace transform routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplace_result.value"></a>`value` | `real` |  |
| <a name="fld-laplace_result.abserror"></a>`absError` | `real` |  |
| <a name="fld-laplace_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-laplace_result.converged"></a>`converged` | `bool` |  |

## Sequence and series convergence acceleration (\`C06BA\`)

### <a name="val-wynnepsilon"></a>`wynnEpsilon`

```sml
val wynnEpsilon : RealVector.vector -> accel_result
```

`wynnEpsilon partialSums` accelerates convergence of a sequence of partial sums using Wynn's epsilon-table algorithm.

Detects stagnation or divergence cleanly without overflow or memory blowup.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `partialSums` is empty or contains non-finite values.

**Equivalents** QUADPACK `dqelg`; Wynn (1956) epsilon algorithm.

### <a name="val-levinu"></a>`levinU`

```sml
val levinU : RealVector.vector -> accel_result
```

`levinU terms` accelerates the series `sum_k terms[k]` using Levin's `u`\-transform with remainder estimate `omega_k = (k + 1) * terms[k]`.

Suited to slowly convergent monotone, logarithmic, and power-law series.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `terms` is empty or contains non-finite values.

**Equivalents** NAG `c06ba` (`nag_sum_levin_u`); GSL `gsl_sum_levin_u_accel`; ACM TOMS 602.

### <a name="val-levint"></a>`levinT`

```sml
val levinT : RealVector.vector -> accel_result
```

`levinT terms` accelerates the series `sum_k terms[k]` using Levin's `t`\-transform with remainder estimate `omega_k = terms[k]`.

Suited to alternating and linearly convergent geometric series.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `terms` is empty or contains non-finite values.

**Equivalents** Levin (1973) `t`\-transform.

### <a name="val-levind"></a>`levinD`

```sml
val levinD : RealVector.vector -> accel_result
```

`levinD terms` accelerates the series `sum_k terms[k]` using Levin's `d`\-transform with shifted remainder estimate `omega_k = terms[k + 1]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `terms` is empty or contains non-finite values.

**Equivalents** Levin (1973) `d`\-transform.

### <a name="val-euleralt"></a>`eulerAlt`

```sml
val eulerAlt : RealVector.vector -> accel_result
```

`eulerAlt terms` sums an alternating series `sum_k terms[k]` via van Wijngaarden's progressive Euler transformation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `terms` is empty or contains non-finite values.

**Equivalents** Numerical Recipes `eulsum` (van Wijngaarden Euler alternating series transform).

## Chebyshev series summation (\`C06DA\`)

### <a name="val-chebevalunit"></a>`chebEvalUnit`

```sml
val chebEvalUnit : RealVector.vector * real -> real
```

`chebEvalUnit (coeffs, t)` evaluates `sum_{k=0}^{n-1} coeffs[k] * T_k(t)` on `[-1, 1]` via Clenshaw's recurrence.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `t` or any coefficient is non-finite.

**Equivalents** NAG `c06da` (`nag_sum_chebyshev`); NumPy `numpy.polynomial.chebyshev.chebval`.

### <a name="val-chebeval"></a>`chebEval`

```sml
val chebEval : {
  coeffs : RealVector.vector,
  a : real,
  b : real,
  x : real
} -> real
```

`chebEval spec` maps `x` linearly from `[a, b]` to `[-1, 1]` and evaluates `sum_{k=0}^{n-1} coeffs[k] * T_k(t)` via Clenshaw's recurrence.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a >= b`, or `a`, `b`, `x`, or any coefficient is non-finite.

**Equivalents** NAG `c06da` (`nag_sum_chebyshev`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chebeval.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-chebeval.a"></a>`a` | `real` |  |
| <a name="fld-chebeval.b"></a>`b` | `real` |  |
| <a name="fld-chebeval.x"></a>`x` | `real` |  |

## Numerical inverse Laplace transform (\`C06LA\`, \`C06LB\`)

### <a name="val-inverselaplacetalbot"></a>`inverseLaplaceTalbot`

```sml
val inverseLaplaceTalbot : {
  f : Complex.t -> Complex.t,
  t : real,
  shift : real,
  m : int
} -> laplace_result
```

`inverseLaplaceTalbot spec` approximates `L^-1{f}(t)` for `t > 0` via the Abate-Valko Fixed Talbot contour with `m` quadrature nodes.

Set `shift` to a real abscissa exceeding all real parts of singularities of `f` (use `0.0` when all poles lie in `Re(s) <= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `t <= 0.0`, `m < 4`, `shift` is non-finite, or `f` returns non-finite values.

**Equivalents** Abate-Valko (2004) Fixed Talbot; `mpmath.invertlaplace(method="talbot")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverselaplacetalbot.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-inverselaplacetalbot.t"></a>`t` | `real` |  |
| <a name="fld-inverselaplacetalbot.shift"></a>`shift` | `real` |  |
| <a name="fld-inverselaplacetalbot.m"></a>`m` | `int` |  |

### <a name="val-inverselaplacecrump"></a>`inverseLaplaceCrump`

```sml
val inverseLaplaceCrump : {
  f : Complex.t -> Complex.t,
  t : real,
  alpha : real,
  tol : real,
  maxTerms : int
} -> laplace_result
```

`inverseLaplaceCrump spec` approximates `L^-1{f}(t)` for `t > 0` via the de Hoog-Knight-Stokes quotient-difference Fourier acceleration method.

Parameter `alpha` is an abscissa of convergence strictly to the right of all singularities of `f`, and `maxTerms` sets the half-series length `M`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `t <= 0.0`, `tol <= 0.0`, `maxTerms < 4`, `alpha` is non-finite, or `f` returns non-finite values.

**Equivalents** NAG `c06la` (`nag_inv_laplace_crump`); de Hoog-Knight-Stokes (1982); `mpmath.invertlaplace(method="dehoog")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverselaplacecrump.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-inverselaplacecrump.t"></a>`t` | `real` |  |
| <a name="fld-inverselaplacecrump.alpha"></a>`alpha` | `real` |  |
| <a name="fld-inverselaplacecrump.tol"></a>`tol` | `real` |  |
| <a name="fld-inverselaplacecrump.maxterms"></a>`maxTerms` | `int` |  |

### <a name="val-inverselaplaceweeks"></a>`inverseLaplaceWeeks`

```sml
val inverseLaplaceWeeks : {
  f : Complex.t -> Complex.t,
  t : real,
  sigma : real option,
  b : real option,
  n : int
} -> laplace_result
```

`inverseLaplaceWeeks spec` approximates `L^-1{f}(t)` for `t > 0` via Weeks' Laguerre-series FFT expansion with `n` terms.

Optional `sigma` (abscissa) and `b` (positive Laguerre scale) are chosen automatically when `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `t <= 0.0`, `n < 4`, supplied `b <= 0.0`, parameters are non-finite, or `f` returns non-finite values.

**Equivalents** NAG `c06lb` (`nag_inv_laplace_weeks`); ACM TOMS Algorithm 662; Weideman (1999).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverselaplaceweeks.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-inverselaplaceweeks.t"></a>`t` | `real` |  |
| <a name="fld-inverselaplaceweeks.sigma"></a>`sigma` | `real option` |  |
| <a name="fld-inverselaplaceweeks.b"></a>`b` | `real option` |  |
| <a name="fld-inverselaplaceweeks.n"></a>`n` | `int` |  |

---

<sub>Generated by runedoc from lib/math/float/series\_sig.sml; do not edit.</sub>
