# signature POLY_ROOTS

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **POLY_ROOTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/float/poly\_roots\_sig.sml](../../../../../lib/math/float/poly_roots_sig.sml) |

## Synopsis

```sml
signature POLY_ROOTS
structure PolyRoots :> POLY_ROOTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyRoots`](../str/PolyRoots.md) |  | [lib/math/float/poly\_roots.sml](../../../../../lib/math/float/poly_roots.sml) |

Real and complex polynomial zero finders and overflow-safe low-degree solvers.

Implements overflow-safe closed forms for degrees 2 to 4 (Kahan discriminant
guard and Descartes resolvent cubic) and Cauchy-scaled Aberth-Ehrlich /
Laguerre simultaneous root finding with compensated Horner Newton polishing
and backward error certificates. Coefficients are ordered in descending powers
(`a_0 * z^n + a_1 * z^(n-1) + ... + a_n = 0`).

**Equivalents** NAG Mark 31.1 `C02` (`c02af`, `c02ag`, `c02aj`, `c02ak`,
`c02al`); NumPy `numpy.roots`; MPSolve Aberth-Ehrlich.

## Contents

[Options and result types](#options-and-result-types) &middot;
[Overflow-safe low-degree solvers (\`C02AJ\`-\`C02AL\`)](#overflow-safe-low-degree-solvers-c02aj-c02al) &middot;
[General-degree polynomial root finders (\`C02AF\`, \`C02AG\`)](#general-degree-polynomial-root-finders-c02af-c02ag) &middot;
[Evaluation and backward-error certificates](#evaluation-and-backward-error-certificates)

## Interface

<pre>
signature POLY_ROOTS =
sig
  type <a href="#type-poly_opts">poly_opts</a> = {
    <a href="#fld-poly_opts.maxiter">maxIter</a> : int,
    <a href="#fld-poly_opts.tol">tol</a> : real
  }
  type <a href="#type-root_cert">root_cert</a> = {
    <a href="#fld-root_cert.root">root</a> : Complex.t,
    <a href="#fld-root_cert.residual">residual</a> : real,
    <a href="#fld-root_cert.backwarderror">backwardError</a> : real
  }
  type <a href="#type-roots_result">roots_result</a> = {
    <a href="#fld-roots_result.roots">roots</a> : Complex.t vector,
    <a href="#fld-roots_result.certificates">certificates</a> : root_cert vector,
    <a href="#fld-roots_result.maxbackwarderror">maxBackwardError</a> : real,
    <a href="#fld-roots_result.iterations">iterations</a> : int,
    <a href="#fld-roots_result.converged">converged</a> : bool
  }
  val <a href="#val-defaultpolyopts">defaultPolyOpts</a> : poly_opts
  val <a href="#val-solvequadratic">solveQuadratic</a> : real * real * real -&gt; Complex.t * Complex.t
  val <a href="#val-solvecubic">solveCubic</a> : real * real * real * real -&gt; Complex.t * Complex.t * Complex.t
  val <a href="#val-solvequartic">solveQuartic</a> : real * real * real * real * real -&gt; Complex.t * Complex.t * Complex.t * Complex.t
  val <a href="#val-rootsreal">rootsReal</a> : RealVector.vector -&gt; Complex.t vector
  val <a href="#val-rootscomplex">rootsComplex</a> : Complex.t vector -&gt; Complex.t vector
  val <a href="#val-rootsrealwith">rootsRealWith</a> : poly_opts -&gt; RealVector.vector -&gt; roots_result
  val <a href="#val-rootscomplexwith">rootsComplexWith</a> : poly_opts -&gt; Complex.t vector -&gt; roots_result
  val <a href="#val-evalreal">evalReal</a> : RealVector.vector * Complex.t -&gt; Complex.t
  val <a href="#val-evalcomplex">evalComplex</a> : Complex.t vector * Complex.t -&gt; Complex.t
  val <a href="#val-backwarderrorreal">backwardErrorReal</a> : RealVector.vector * Complex.t -&gt; real
  val <a href="#val-backwarderrorcomplex">backwardErrorComplex</a> : Complex.t vector * Complex.t -&gt; real
end
</pre>

## Options and result types

### <a name="type-poly_opts"></a>`poly_opts`

```sml
type poly_opts = {
  maxIter : int,
  tol : real
}
```

Configuration for iterative polynomial root finding ([`rootsRealWith`](#val-rootsrealwith), [`rootsComplexWith`](#val-rootscomplexwith)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poly_opts.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-poly_opts.tol"></a>`tol` | `real` |  |

### <a name="type-root_cert"></a>`root_cert`

```sml
type root_cert = {
  root : Complex.t,
  residual : real,
  backwardError : real
}
```

Per-root residual and relative backward-error certificate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_cert.root"></a>`root` | `Complex.t` |  |
| <a name="fld-root_cert.residual"></a>`residual` | `real` |  |
| <a name="fld-root_cert.backwarderror"></a>`backwardError` | `real` |  |

### <a name="type-roots_result"></a>`roots_result`

```sml
type roots_result = {
  roots : Complex.t vector,
  certificates : root_cert vector,
  maxBackwardError : real,
  iterations : int,
  converged : bool
}
```

Complete polynomial root-finding outcome including backward-error certificates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roots_result.roots"></a>`roots` | `Complex.t vector` |  |
| <a name="fld-roots_result.certificates"></a>`certificates` | `root_cert vector` |  |
| <a name="fld-roots_result.maxbackwarderror"></a>`maxBackwardError` | `real` |  |
| <a name="fld-roots_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-roots_result.converged"></a>`converged` | `bool` |  |

### <a name="val-defaultpolyopts"></a>`defaultPolyOpts`

```sml
val defaultPolyOpts : poly_opts
```

Default iterative solver options (`maxIter = 500`, `tol = 1.0e~14`).

## Overflow-safe low-degree solvers (\`C02AJ\`-\`C02AL\`)

### <a name="val-solvequadratic"></a>`solveQuadratic`

```sml
val solveQuadratic : real * real * real -> Complex.t * Complex.t
```

`solveQuadratic (a, b, c)` solves `a * z^2 + b * z + c = 0` using power-of-two scaling and Kahan's compensated discriminant.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG `c02aj` (`nag_zeros_quad_real`).

### <a name="val-solvecubic"></a>`solveCubic`

```sml
val solveCubic : real * real * real * real -> Complex.t * Complex.t * Complex.t
```

`solveCubic (a, b, c, d)` solves `a * z^3 + b * z^2 + c * z + d = 0` via scaled Cardano/Viete formulas, deflation, and Newton polishing.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG `c02ak` (`nag_zeros_cubic_real`).

### <a name="val-solvequartic"></a>`solveQuartic`

```sml
val solveQuartic : real * real * real * real * real -> Complex.t * Complex.t * Complex.t * Complex.t
```

`solveQuartic (a, b, c, d, e)` solves `a * z^4 + b * z^3 + c * z^2 + d * z + e = 0` via Descartes' resolvent cubic and Newton polishing.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG `c02al` (`nag_zeros_quartic_real`).

## General-degree polynomial root finders (\`C02AF\`, \`C02AG\`)

### <a name="val-rootsreal"></a>`rootsReal`

```sml
val rootsReal : RealVector.vector -> Complex.t vector
```

`rootsReal coeffs` finds all complex zeros of the real polynomial `sum_{k=0}^n coeffs[k] * z^(n-k)`.

Leading zeros are stripped; constant nonzero polynomials yield an empty vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty, identically zero, or contains non-finite values.

**Equivalents** NAG `c02ag` (`nag_zeros_poly_real`); NumPy `numpy.roots`.

### <a name="val-rootscomplex"></a>`rootsComplex`

```sml
val rootsComplex : Complex.t vector -> Complex.t vector
```

`rootsComplex coeffs` finds all complex zeros of the complex polynomial `sum_{k=0}^n coeffs[k] * z^(n-k)`.

Leading zeros are stripped; constant nonzero polynomials yield an empty vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty, identically zero, or contains non-finite values.

**Equivalents** NAG `c02af` (`nag_zeros_poly_complex`); NumPy `numpy.roots`.

### <a name="val-rootsrealwith"></a>`rootsRealWith`

```sml
val rootsRealWith : poly_opts -> RealVector.vector -> roots_result
```

`rootsRealWith opts coeffs` finds all zeros of a real polynomial and returns residual and backward-error certificates.

Uses Cauchy/Newton-polygon radius initialization, Aberth-Ehrlich simultaneous iteration, Laguerre fallback, and compensated Horner Newton polishing.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, empty/zero polynomial, or non-finite coefficients.

**Equivalents** NAG `c02ag` (`nag_zeros_poly_real`).

### <a name="val-rootscomplexwith"></a>`rootsComplexWith`

```sml
val rootsComplexWith : poly_opts -> Complex.t vector -> roots_result
```

`rootsComplexWith opts coeffs` finds all zeros of a complex polynomial and returns residual and backward-error certificates.

Uses Cauchy/Newton-polygon radius initialization, Aberth-Ehrlich simultaneous iteration, Laguerre fallback, and compensated Horner Newton polishing.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid options, empty/zero polynomial, or non-finite coefficients.

**Equivalents** NAG `c02af` (`nag_zeros_poly_complex`).

## Evaluation and backward-error certificates

### <a name="val-evalreal"></a>`evalReal`

```sml
val evalReal : RealVector.vector * Complex.t -> Complex.t
```

`evalReal (coeffs, z)` evaluates the real polynomial `coeffs` (descending powers) at complex `z` via Horner's rule.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty or contains non-finite values, or if `z` is non-finite.

### <a name="val-evalcomplex"></a>`evalComplex`

```sml
val evalComplex : Complex.t vector * Complex.t -> Complex.t
```

`evalComplex (coeffs, z)` evaluates the complex polynomial `coeffs` (descending powers) at complex `z` via Horner's rule.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty or contains non-finite values, or if `z` is non-finite.

### <a name="val-backwarderrorreal"></a>`backwardErrorReal`

```sml
val backwardErrorReal : RealVector.vector * Complex.t -> real
```

`backwardErrorReal (coeffs, z)` computes the relative backward error `|p(z)| / sum_k |coeffs[k]| * |z|^(n-k)`.

Uses reversal scaling when `|z| > 1` so evaluation never overflows.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty or non-finite, or if `z` is non-finite.

### <a name="val-backwarderrorcomplex"></a>`backwardErrorComplex`

```sml
val backwardErrorComplex : Complex.t vector * Complex.t -> real
```

`backwardErrorComplex (coeffs, z)` computes the relative backward error `|p(z)| / sum_k |coeffs[k]| * |z|^(n-k)`.

Uses reversal scaling when `|z| > 1` so evaluation never overflows.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `coeffs` is empty or non-finite, or if `z` is non-finite.

---

<sub>Generated by runedoc from lib/math/float/poly\_roots\_sig.sml; do not edit.</sub>
