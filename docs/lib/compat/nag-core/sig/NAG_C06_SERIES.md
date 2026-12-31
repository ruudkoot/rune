# signature NAG_C06_SERIES

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_C06_SERIES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_c06\_series\_sig.sml](../../../../../lib/compat/nag/core/nag_c06_series_sig.sml) |

## Synopsis

```sml
signature NAG_C06_SERIES
structure NagC06Series :> NAG_C06_SERIES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagC06Series`](../str/NagC06Series.md) | NAG Mark 31.1 Chapter C06 series acceleration and inverse Laplace facade. | [lib/compat/nag/core/nag\_c06\_series.sml](../../../../../lib/compat/nag/core/nag_c06_series.sml) |

NAG Mark 31.1 Chapter `C06` series acceleration and inverse Laplace facade.

Shallow delegation over [`Series`](../../../math/float/str/Series.md) exposing canonical NAG `C06` series short
names ([`c06ba`](#val-c06ba), [`c06da`](#val-c06da), [`c06la`](#val-c06la), [`c06lb`](#val-c06lb)) and descriptive long-name aliases
for Levin, Wynn, Euler, Chebyshev, Crump, Weeks, and Talbot routines.

**Equivalents** NAG Mark 31.1 `C06` ([`c06ba`](#val-c06ba), [`c06da`](#val-c06da), [`c06la`](#val-c06la), [`c06lb`](#val-c06lb));
[`Series`](../../../math/float/str/Series.md).

## Contents

[Re-exported result types](#re-exported-result-types) &middot;
[Canonical NAG C06 series short names](#canonical-nag-c06-series-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_C06_SERIES =
sig
  type <a href="#type-accel_result">accel_result</a> = Series.accel_result
  type <a href="#type-laplace_result">laplace_result</a> = Series.laplace_result
  val <a href="#val-c06ba">c06ba</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-c06da">c06da</a> : {
    <a href="#fld-c06da.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-c06da.a">a</a> : real,
    <a href="#fld-c06da.b">b</a> : real,
    <a href="#fld-c06da.x">x</a> : real
  } -&gt; real
  val <a href="#val-c06la">c06la</a> : {
    <a href="#fld-c06la.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-c06la.t">t</a> : real,
    <a href="#fld-c06la.alpha">alpha</a> : real,
    <a href="#fld-c06la.tol">tol</a> : real,
    <a href="#fld-c06la.maxterms">maxTerms</a> : int
  } -&gt; laplace_result
  val <a href="#val-c06lb">c06lb</a> : {
    <a href="#fld-c06lb.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-c06lb.t">t</a> : real,
    <a href="#fld-c06lb.sigma">sigma</a> : real option,
    <a href="#fld-c06lb.b">b</a> : real option,
    <a href="#fld-c06lb.n">n</a> : int
  } -&gt; laplace_result
  val <a href="#val-nag_sum_accelerate_levin">nag_sum_accelerate_levin</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-nag_sum_accelerate_levin_t">nag_sum_accelerate_levin_t</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-nag_sum_accelerate_levin_d">nag_sum_accelerate_levin_d</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-nag_sum_wynn">nag_sum_wynn</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-nag_sum_euler_alt">nag_sum_euler_alt</a> : RealVector.vector -&gt; accel_result
  val <a href="#val-nag_sum_chebyshev">nag_sum_chebyshev</a> : {
    <a href="#fld-nag_sum_chebyshev.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-nag_sum_chebyshev.a">a</a> : real,
    <a href="#fld-nag_sum_chebyshev.b">b</a> : real,
    <a href="#fld-nag_sum_chebyshev.x">x</a> : real
  } -&gt; real
  val <a href="#val-nag_sum_chebyshev_unit">nag_sum_chebyshev_unit</a> : RealVector.vector * real -&gt; real
  val <a href="#val-nag_invlaplace_crump">nag_invlaplace_crump</a> : {
    <a href="#fld-nag_invlaplace_crump.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-nag_invlaplace_crump.t">t</a> : real,
    <a href="#fld-nag_invlaplace_crump.alpha">alpha</a> : real,
    <a href="#fld-nag_invlaplace_crump.tol">tol</a> : real,
    <a href="#fld-nag_invlaplace_crump.maxterms">maxTerms</a> : int
  } -&gt; laplace_result
  val <a href="#val-nag_invlaplace_weeks">nag_invlaplace_weeks</a> : {
    <a href="#fld-nag_invlaplace_weeks.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-nag_invlaplace_weeks.t">t</a> : real,
    <a href="#fld-nag_invlaplace_weeks.sigma">sigma</a> : real option,
    <a href="#fld-nag_invlaplace_weeks.b">b</a> : real option,
    <a href="#fld-nag_invlaplace_weeks.n">n</a> : int
  } -&gt; laplace_result
  val <a href="#val-nag_invlaplace_talbot">nag_invlaplace_talbot</a> : {
    <a href="#fld-nag_invlaplace_talbot.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-nag_invlaplace_talbot.t">t</a> : real,
    <a href="#fld-nag_invlaplace_talbot.shift">shift</a> : real,
    <a href="#fld-nag_invlaplace_talbot.m">m</a> : int
  } -&gt; laplace_result
end
</pre>

## Re-exported result types

### <a name="type-accel_result"></a>`accel_result`

```sml
type accel_result = Series.accel_result
```

Convergence acceleration result ([`Series.accel_result`](../../../math/float/sig/SERIES.md#type-accel_result)).

### <a name="type-laplace_result"></a>`laplace_result`

```sml
type laplace_result = Series.laplace_result
```

Numerical inverse Laplace transform result ([`Series.laplace_result`](../../../math/float/sig/SERIES.md#type-laplace_result)).

## Canonical NAG C06 series short names

### <a name="val-c06ba"></a>`c06ba`

```sml
val c06ba : RealVector.vector -> accel_result
```

`c06ba terms` accelerates `sum_k terms[k]` via Levin's u-transform.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `terms` is empty or contains non-finite values.

**Equivalents** NAG [`c06ba`](#val-c06ba) ([`nag_sum_accelerate_levin`](#val-nag_sum_accelerate_levin)); [`Series.levinU`](../../../math/float/sig/SERIES.md#val-levinu).

### <a name="val-c06da"></a>`c06da`

```sml
val c06da : {
  coeffs : RealVector.vector,
  a : real,
  b : real,
  x : real
} -> real
```

`c06da spec` evaluates a Chebyshev series on `[a, b]` via Clenshaw's recurrence.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a >= b` or inputs are non-finite.

**Equivalents** NAG [`c06da`](#val-c06da) ([`nag_sum_chebyshev`](#val-nag_sum_chebyshev)); [`Series.chebEval`](../../../math/float/sig/SERIES.md#val-chebeval).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06da.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-c06da.a"></a>`a` | `real` |  |
| <a name="fld-c06da.b"></a>`b` | `real` |  |
| <a name="fld-c06da.x"></a>`x` | `real` |  |

### <a name="val-c06la"></a>`c06la`

```sml
val c06la : {
  f : Complex.t -> Complex.t,
  t : real,
  alpha : real,
  tol : real,
  maxTerms : int
} -> laplace_result
```

`c06la spec` computes the inverse Laplace transform via Crump / de Hoog-Knight-Stokes qd acceleration.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite evaluations.

**Equivalents** NAG [`c06la`](#val-c06la) ([`nag_invlaplace_crump`](#val-nag_invlaplace_crump)); [`Series.inverseLaplaceCrump`](../../../math/float/sig/SERIES.md#val-inverselaplacecrump).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06la.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-c06la.t"></a>`t` | `real` |  |
| <a name="fld-c06la.alpha"></a>`alpha` | `real` |  |
| <a name="fld-c06la.tol"></a>`tol` | `real` |  |
| <a name="fld-c06la.maxterms"></a>`maxTerms` | `int` |  |

### <a name="val-c06lb"></a>`c06lb`

```sml
val c06lb : {
  f : Complex.t -> Complex.t,
  t : real,
  sigma : real option,
  b : real option,
  n : int
} -> laplace_result
```

`c06lb spec` computes the inverse Laplace transform via Weeks' Laguerre-series FFT expansion.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite evaluations.

**Equivalents** NAG [`c06lb`](#val-c06lb) ([`nag_invlaplace_weeks`](#val-nag_invlaplace_weeks)); [`Series.inverseLaplaceWeeks`](../../../math/float/sig/SERIES.md#val-inverselaplaceweeks).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c06lb.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-c06lb.t"></a>`t` | `real` |  |
| <a name="fld-c06lb.sigma"></a>`sigma` | `real option` |  |
| <a name="fld-c06lb.b"></a>`b` | `real option` |  |
| <a name="fld-c06lb.n"></a>`n` | `int` |  |

## Descriptive long-name aliases

### <a name="val-nag_sum_accelerate_levin"></a>`nag_sum_accelerate_levin`

```sml
val nag_sum_accelerate_levin : RealVector.vector -> accel_result
```

`nag_sum_accelerate_levin terms` accelerates a series via Levin's u-transform ([`c06ba`](#val-c06ba)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `terms` is empty or contains non-finite values.

**Equivalents** NAG [`c06ba`](#val-c06ba); [`Series.levinU`](../../../math/float/sig/SERIES.md#val-levinu).

### <a name="val-nag_sum_accelerate_levin_t"></a>`nag_sum_accelerate_levin_t`

```sml
val nag_sum_accelerate_levin_t : RealVector.vector -> accel_result
```

`nag_sum_accelerate_levin_t terms` accelerates a series via Levin's t-transform.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `terms` is empty or contains non-finite values.

**Equivalents** [`Series.levinT`](../../../math/float/sig/SERIES.md#val-levint).

### <a name="val-nag_sum_accelerate_levin_d"></a>`nag_sum_accelerate_levin_d`

```sml
val nag_sum_accelerate_levin_d : RealVector.vector -> accel_result
```

`nag_sum_accelerate_levin_d terms` accelerates a series via Levin's d-transform.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `terms` is empty or contains non-finite values.

**Equivalents** [`Series.levinD`](../../../math/float/sig/SERIES.md#val-levind).

### <a name="val-nag_sum_wynn"></a>`nag_sum_wynn`

```sml
val nag_sum_wynn : RealVector.vector -> accel_result
```

`nag_sum_wynn partialSums` accelerates a sequence of partial sums via Wynn's epsilon algorithm.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `partialSums` is empty or contains non-finite values.

**Equivalents** [`Series.wynnEpsilon`](../../../math/float/sig/SERIES.md#val-wynnepsilon).

### <a name="val-nag_sum_euler_alt"></a>`nag_sum_euler_alt`

```sml
val nag_sum_euler_alt : RealVector.vector -> accel_result
```

`nag_sum_euler_alt terms` sums an alternating series via van Wijngaarden's Euler transform.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `terms` is empty or contains non-finite values.

**Equivalents** [`Series.eulerAlt`](../../../math/float/sig/SERIES.md#val-euleralt).

### <a name="val-nag_sum_chebyshev"></a>`nag_sum_chebyshev`

```sml
val nag_sum_chebyshev : {
  coeffs : RealVector.vector,
  a : real,
  b : real,
  x : real
} -> real
```

`nag_sum_chebyshev spec` evaluates a Chebyshev series on `[a, b]` ([`c06da`](#val-c06da)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a >= b` or inputs are non-finite.

**Equivalents** NAG [`c06da`](#val-c06da); [`Series.chebEval`](../../../math/float/sig/SERIES.md#val-chebeval).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sum_chebyshev.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-nag_sum_chebyshev.a"></a>`a` | `real` |  |
| <a name="fld-nag_sum_chebyshev.b"></a>`b` | `real` |  |
| <a name="fld-nag_sum_chebyshev.x"></a>`x` | `real` |  |

### <a name="val-nag_sum_chebyshev_unit"></a>`nag_sum_chebyshev_unit`

```sml
val nag_sum_chebyshev_unit : RealVector.vector * real -> real
```

`nag_sum_chebyshev_unit (coeffs, t)` evaluates a Chebyshev series on `[-1, 1]`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `t` or any coefficient is non-finite.

**Equivalents** NAG [`c06da`](#val-c06da); [`Series.chebEvalUnit`](../../../math/float/sig/SERIES.md#val-chebevalunit).

### <a name="val-nag_invlaplace_crump"></a>`nag_invlaplace_crump`

```sml
val nag_invlaplace_crump : {
  f : Complex.t -> Complex.t,
  t : real,
  alpha : real,
  tol : real,
  maxTerms : int
} -> laplace_result
```

`nag_invlaplace_crump spec` computes the inverse Laplace transform via Crump's method ([`c06la`](#val-c06la)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite evaluations.

**Equivalents** NAG [`c06la`](#val-c06la); [`Series.inverseLaplaceCrump`](../../../math/float/sig/SERIES.md#val-inverselaplacecrump).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_invlaplace_crump.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-nag_invlaplace_crump.t"></a>`t` | `real` |  |
| <a name="fld-nag_invlaplace_crump.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_invlaplace_crump.tol"></a>`tol` | `real` |  |
| <a name="fld-nag_invlaplace_crump.maxterms"></a>`maxTerms` | `int` |  |

### <a name="val-nag_invlaplace_weeks"></a>`nag_invlaplace_weeks`

```sml
val nag_invlaplace_weeks : {
  f : Complex.t -> Complex.t,
  t : real,
  sigma : real option,
  b : real option,
  n : int
} -> laplace_result
```

`nag_invlaplace_weeks spec` computes the inverse Laplace transform via Weeks' method ([`c06lb`](#val-c06lb)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite evaluations.

**Equivalents** NAG [`c06lb`](#val-c06lb); [`Series.inverseLaplaceWeeks`](../../../math/float/sig/SERIES.md#val-inverselaplaceweeks).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_invlaplace_weeks.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-nag_invlaplace_weeks.t"></a>`t` | `real` |  |
| <a name="fld-nag_invlaplace_weeks.sigma"></a>`sigma` | `real option` |  |
| <a name="fld-nag_invlaplace_weeks.b"></a>`b` | `real option` |  |
| <a name="fld-nag_invlaplace_weeks.n"></a>`n` | `int` |  |

### <a name="val-nag_invlaplace_talbot"></a>`nag_invlaplace_talbot`

```sml
val nag_invlaplace_talbot : {
  f : Complex.t -> Complex.t,
  t : real,
  shift : real,
  m : int
} -> laplace_result
```

`nag_invlaplace_talbot spec` computes the inverse Laplace transform via the Fixed Talbot contour.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite evaluations.

**Equivalents** [`Series.inverseLaplaceTalbot`](../../../math/float/sig/SERIES.md#val-inverselaplacetalbot).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_invlaplace_talbot.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-nag_invlaplace_talbot.t"></a>`t` | `real` |  |
| <a name="fld-nag_invlaplace_talbot.shift"></a>`shift` | `real` |  |
| <a name="fld-nag_invlaplace_talbot.m"></a>`m` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_c06\_series\_sig.sml; do not edit.</sub>
