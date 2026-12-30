# signature NAG_C02

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_C02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_c02\_sig.sml](../../../../../lib/compat/nag/core/nag_c02_sig.sml) |

## Synopsis

```sml
signature NAG_C02
structure NagC02 :> NAG_C02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagC02`](../str/NagC02.md) | NAG Mark 31.1 Chapter C02 polynomial zeros compatibility facade. | [lib/compat/nag/core/nag\_c02.sml](../../../../../lib/compat/nag/core/nag_c02.sml) |

NAG Mark 31.1 Chapter `C02` polynomial zeros compatibility facade.

Shallow delegation over [`PolyRoots`](../../../math/float/str/PolyRoots.md) exposing canonical NAG `C02` short
names ([`c02af`](#val-c02af), [`c02ag`](#val-c02ag), [`c02aj`](#val-c02aj), [`c02ak`](#val-c02ak), [`c02al`](#val-c02al)) and descriptive
long-name aliases.

**Equivalents** NAG Mark 31.1 `C02` ([`c02af`](#val-c02af), [`c02ag`](#val-c02ag), [`c02aj`](#val-c02aj), [`c02ak`](#val-c02ak),
[`c02al`](#val-c02al)); [`PolyRoots`](../../../math/float/str/PolyRoots.md).

## Contents

[Re-exported domain types](#re-exported-domain-types) &middot;
[Canonical NAG C02 short names](#canonical-nag-c02-short-names) &middot;
[Descriptive long-name aliases and certified variants](#descriptive-long-name-aliases-and-certified-variants)

## Interface

<pre>
signature NAG_C02 =
sig
  type <a href="#type-complex">complex</a> = Complex.t
  type <a href="#type-poly_opts">poly_opts</a> = PolyRoots.poly_opts
  type <a href="#type-root_cert">root_cert</a> = PolyRoots.root_cert
  type <a href="#type-roots_result">roots_result</a> = PolyRoots.roots_result
  val <a href="#val-defaultpolyopts">defaultPolyOpts</a> : poly_opts
  val <a href="#val-c02af">c02af</a> : complex vector -&gt; complex vector
  val <a href="#val-c02ag">c02ag</a> : RealVector.vector -&gt; complex vector
  val <a href="#val-c02aj">c02aj</a> : real * real * real -&gt; complex * complex
  val <a href="#val-c02ak">c02ak</a> : real * real * real * real -&gt; complex * complex * complex
  val <a href="#val-c02al">c02al</a> : real * real * real * real * real -&gt; complex * complex * complex * complex
  val <a href="#val-nag_zeros_poly_complex">nag_zeros_poly_complex</a> : complex vector -&gt; complex vector
  val <a href="#val-nag_zeros_poly_real">nag_zeros_poly_real</a> : RealVector.vector -&gt; complex vector
  val <a href="#val-nag_zeros_quadratic_real">nag_zeros_quadratic_real</a> : real * real * real -&gt; complex * complex
  val <a href="#val-nag_zeros_cubic_real">nag_zeros_cubic_real</a> : real * real * real * real -&gt; complex * complex * complex
  val <a href="#val-nag_zeros_quartic_real">nag_zeros_quartic_real</a> : real * real * real * real * real -&gt; complex * complex * complex * complex
  val <a href="#val-nag_zeros_poly_complex_with">nag_zeros_poly_complex_with</a> : poly_opts -&gt; complex vector -&gt; roots_result
  val <a href="#val-nag_zeros_poly_real_with">nag_zeros_poly_real_with</a> : poly_opts -&gt; RealVector.vector -&gt; roots_result
  val <a href="#val-nag_poly_eval_real">nag_poly_eval_real</a> : RealVector.vector * complex -&gt; complex
  val <a href="#val-nag_poly_eval_complex">nag_poly_eval_complex</a> : complex vector * complex -&gt; complex
  val <a href="#val-nag_poly_backward_error_real">nag_poly_backward_error_real</a> : RealVector.vector * complex -&gt; real
  val <a href="#val-nag_poly_backward_error_complex">nag_poly_backward_error_complex</a> : complex vector * complex -&gt; real
end
</pre>

## Re-exported domain types

### <a name="type-complex"></a>`complex`

```sml
type complex = Complex.t
```

Complex number in rectangular Cartesian form ([`Complex.t`](../../../math/float/sig/COMPLEX.md#type-t)).

### <a name="type-poly_opts"></a>`poly_opts`

```sml
type poly_opts = PolyRoots.poly_opts
```

Configuration for iterative polynomial root finding ([`PolyRoots.poly_opts`](../../../math/float/sig/POLY_ROOTS.md#type-poly_opts)).

### <a name="type-root_cert"></a>`root_cert`

```sml
type root_cert = PolyRoots.root_cert
```

Per-root residual and backward-error certificate ([`PolyRoots.root_cert`](../../../math/float/sig/POLY_ROOTS.md#type-root_cert)).

### <a name="type-roots_result"></a>`roots_result`

```sml
type roots_result = PolyRoots.roots_result
```

Complete polynomial root-finding outcome ([`PolyRoots.roots_result`](../../../math/float/sig/POLY_ROOTS.md#type-roots_result)).

### <a name="val-defaultpolyopts"></a>`defaultPolyOpts`

```sml
val defaultPolyOpts : poly_opts
```

Default iterative solver options ([`PolyRoots.defaultPolyOpts`](../../../math/float/sig/POLY_ROOTS.md#val-defaultpolyopts)).

## Canonical NAG C02 short names

### <a name="val-c02af"></a>`c02af`

```sml
val c02af : complex vector -> complex vector
```

`c02af coeffs` finds all complex zeros of a complex polynomial in descending powers.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty, identically zero, or non-finite.

**Equivalents** NAG [`c02af`](#val-c02af) ([`nag_zeros_poly_complex`](#val-nag_zeros_poly_complex)); [`PolyRoots.rootsComplex`](../../../math/float/sig/POLY_ROOTS.md#val-rootscomplex).

### <a name="val-c02ag"></a>`c02ag`

```sml
val c02ag : RealVector.vector -> complex vector
```

`c02ag coeffs` finds all complex zeros of a real polynomial in descending powers.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty, identically zero, or non-finite.

**Equivalents** NAG [`c02ag`](#val-c02ag) ([`nag_zeros_poly_real`](#val-nag_zeros_poly_real)); [`PolyRoots.rootsReal`](../../../math/float/sig/POLY_ROOTS.md#val-rootsreal).

### <a name="val-c02aj"></a>`c02aj`

```sml
val c02aj : real * real * real -> complex * complex
```

`c02aj (a, b, c)` solves real quadratic `a * z^2 + b * z + c = 0` safely.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02aj`](#val-c02aj) ([`nag_zeros_quadratic_real`](#val-nag_zeros_quadratic_real)); [`PolyRoots.solveQuadratic`](../../../math/float/sig/POLY_ROOTS.md#val-solvequadratic).

### <a name="val-c02ak"></a>`c02ak`

```sml
val c02ak : real * real * real * real -> complex * complex * complex
```

`c02ak (a, b, c, d)` solves real cubic `a * z^3 + b * z^2 + c * z + d = 0`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02ak`](#val-c02ak) ([`nag_zeros_cubic_real`](#val-nag_zeros_cubic_real)); [`PolyRoots.solveCubic`](../../../math/float/sig/POLY_ROOTS.md#val-solvecubic).

### <a name="val-c02al"></a>`c02al`

```sml
val c02al : real * real * real * real * real -> complex * complex * complex * complex
```

`c02al (a, b, c, d, e)` solves real quartic `a * z^4 + ... + e = 0`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02al`](#val-c02al) ([`nag_zeros_quartic_real`](#val-nag_zeros_quartic_real)); [`PolyRoots.solveQuartic`](../../../math/float/sig/POLY_ROOTS.md#val-solvequartic).

## Descriptive long-name aliases and certified variants

### <a name="val-nag_zeros_poly_complex"></a>`nag_zeros_poly_complex`

```sml
val nag_zeros_poly_complex : complex vector -> complex vector
```

`nag_zeros_poly_complex coeffs` finds all zeros of a complex polynomial ([`c02af`](#val-c02af)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty, identically zero, or non-finite.

**Equivalents** NAG [`c02af`](#val-c02af) ([`nag_zeros_poly_complex`](#val-nag_zeros_poly_complex)); [`PolyRoots.rootsComplex`](../../../math/float/sig/POLY_ROOTS.md#val-rootscomplex).

### <a name="val-nag_zeros_poly_real"></a>`nag_zeros_poly_real`

```sml
val nag_zeros_poly_real : RealVector.vector -> complex vector
```

`nag_zeros_poly_real coeffs` finds all zeros of a real polynomial ([`c02ag`](#val-c02ag)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty, identically zero, or non-finite.

**Equivalents** NAG [`c02ag`](#val-c02ag) ([`nag_zeros_poly_real`](#val-nag_zeros_poly_real)); [`PolyRoots.rootsReal`](../../../math/float/sig/POLY_ROOTS.md#val-rootsreal).

### <a name="val-nag_zeros_quadratic_real"></a>`nag_zeros_quadratic_real`

```sml
val nag_zeros_quadratic_real : real * real * real -> complex * complex
```

`nag_zeros_quadratic_real (a, b, c)` solves a real quadratic equation ([`c02aj`](#val-c02aj)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02aj`](#val-c02aj) ([`nag_zeros_quadratic_real`](#val-nag_zeros_quadratic_real)); [`PolyRoots.solveQuadratic`](../../../math/float/sig/POLY_ROOTS.md#val-solvequadratic).

### <a name="val-nag_zeros_cubic_real"></a>`nag_zeros_cubic_real`

```sml
val nag_zeros_cubic_real : real * real * real * real -> complex * complex * complex
```

`nag_zeros_cubic_real (a, b, c, d)` solves a real cubic equation ([`c02ak`](#val-c02ak)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02ak`](#val-c02ak) ([`nag_zeros_cubic_real`](#val-nag_zeros_cubic_real)); [`PolyRoots.solveCubic`](../../../math/float/sig/POLY_ROOTS.md#val-solvecubic).

### <a name="val-nag_zeros_quartic_real"></a>`nag_zeros_quartic_real`

```sml
val nag_zeros_quartic_real : real * real * real * real * real -> complex * complex * complex * complex
```

`nag_zeros_quartic_real (a, b, c, d, e)` solves a real quartic equation ([`c02al`](#val-c02al)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `a = 0.0` or any coefficient is non-finite.

**Equivalents** NAG [`c02al`](#val-c02al) ([`nag_zeros_quartic_real`](#val-nag_zeros_quartic_real)); [`PolyRoots.solveQuartic`](../../../math/float/sig/POLY_ROOTS.md#val-solvequartic).

### <a name="val-nag_zeros_poly_complex_with"></a>`nag_zeros_poly_complex_with`

```sml
val nag_zeros_poly_complex_with : poly_opts -> complex vector -> roots_result
```

`nag_zeros_poly_complex_with opts coeffs` returns complex polynomial zeros with backward-error certificates.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options or empty/zero/non-finite `coeffs`.

**Equivalents** NAG [`c02af`](#val-c02af); [`PolyRoots.rootsComplexWith`](../../../math/float/sig/POLY_ROOTS.md#val-rootscomplexwith).

### <a name="val-nag_zeros_poly_real_with"></a>`nag_zeros_poly_real_with`

```sml
val nag_zeros_poly_real_with : poly_opts -> RealVector.vector -> roots_result
```

`nag_zeros_poly_real_with opts coeffs` returns real polynomial zeros with backward-error certificates.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid options or empty/zero/non-finite `coeffs`.

**Equivalents** NAG [`c02ag`](#val-c02ag); [`PolyRoots.rootsRealWith`](../../../math/float/sig/POLY_ROOTS.md#val-rootsrealwith).

### <a name="val-nag_poly_eval_real"></a>`nag_poly_eval_real`

```sml
val nag_poly_eval_real : RealVector.vector * complex -> complex
```

`nag_poly_eval_real (coeffs, z)` evaluates a real polynomial at complex `z`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty or inputs are non-finite.

**Equivalents** [`PolyRoots.evalReal`](../../../math/float/sig/POLY_ROOTS.md#val-evalreal).

### <a name="val-nag_poly_eval_complex"></a>`nag_poly_eval_complex`

```sml
val nag_poly_eval_complex : complex vector * complex -> complex
```

`nag_poly_eval_complex (coeffs, z)` evaluates a complex polynomial at `z`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty or inputs are non-finite.

**Equivalents** [`PolyRoots.evalComplex`](../../../math/float/sig/POLY_ROOTS.md#val-evalcomplex).

### <a name="val-nag_poly_backward_error_real"></a>`nag_poly_backward_error_real`

```sml
val nag_poly_backward_error_real : RealVector.vector * complex -> real
```

`nag_poly_backward_error_real (coeffs, z)` computes the relative backward error of `z` for a real polynomial.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty or inputs are non-finite.

**Equivalents** [`PolyRoots.backwardErrorReal`](../../../math/float/sig/POLY_ROOTS.md#val-backwarderrorreal).

### <a name="val-nag_poly_backward_error_complex"></a>`nag_poly_backward_error_complex`

```sml
val nag_poly_backward_error_complex : complex vector * complex -> real
```

`nag_poly_backward_error_complex (coeffs, z)` computes the relative backward error of `z` for a complex polynomial.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `coeffs` is empty or inputs are non-finite.

**Equivalents** [`PolyRoots.backwardErrorComplex`](../../../math/float/sig/POLY_ROOTS.md#val-backwarderrorcomplex).

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_c02\_sig.sml; do not edit.</sub>
