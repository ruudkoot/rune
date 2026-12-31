# signature NUM_DIFF

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **NUM_DIFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/math/float/num\_diff\_sig.sml](../../../../../lib/math/float/num_diff_sig.sml) |

## Synopsis

```sml
signature NUM_DIFF
structure NumDiff :> NUM_DIFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NumDiff`](../str/NumDiff.md) |  | [lib/math/float/num\_diff.sml](../../../../../lib/math/float/num_diff.sml) |

High-order 1D numerical differentiation, multivariate Richardson derivatives,
complex-step differentiation, and Savitzky-Golay polynomial filters.

**Equivalents** NAG Mark 31.1 `D04` (`d04aa`); SciPy `scipy.signal.savgol_coeffs`
/ `savgol_filter`; Lyness-Moler (1966) Neville extrapolation.

## Contents

[Result types](#result-types) &middot;
[High-order 1D differentiation (\`D04AA\`)](#high-order-1d-differentiation-d04aa) &middot;
[Multivariate Richardson differentiation](#multivariate-richardson-differentiation) &middot;
[Complex-step differentiation](#complex-step-differentiation) &middot;
[Savitzky-Golay weights and filtering](#savitzky-golay-weights-and-filtering)

## Interface

<pre>
signature NUM_DIFF =
sig
  type <a href="#type-deriv_result">deriv_result</a> = {
    <a href="#fld-deriv_result.derivs">derivs</a> : RealVector.vector,
    <a href="#fld-deriv_result.errors">errors</a> : RealVector.vector,
    <a href="#fld-deriv_result.evaluations">evaluations</a> : int
  }
  type <a href="#type-scalar_deriv">scalar_deriv</a> = {
    <a href="#fld-scalar_deriv.value">value</a> : real,
    <a href="#fld-scalar_deriv.abserror">absError</a> : real,
    <a href="#fld-scalar_deriv.evaluations">evaluations</a> : int
  }
  type <a href="#type-grad_result">grad_result</a> = {
    <a href="#fld-grad_result.value">value</a> : RealVector.vector,
    <a href="#fld-grad_result.abserror">absError</a> : RealVector.vector,
    <a href="#fld-grad_result.evaluations">evaluations</a> : int
  }
  type <a href="#type-matrix_deriv">matrix_deriv</a> = {
    <a href="#fld-matrix_deriv.value">value</a> : RealVector.vector vector,
    <a href="#fld-matrix_deriv.abserror">absError</a> : RealVector.vector vector,
    <a href="#fld-matrix_deriv.evaluations">evaluations</a> : int
  }
  val <a href="#val-derivhighorder">derivHighOrder</a> : {
    <a href="#fld-derivhighorder.f">f</a> : real -&gt; real,
    <a href="#fld-derivhighorder.x">x</a> : real,
    <a href="#fld-derivhighorder.maxorder">maxOrder</a> : int,
    <a href="#fld-derivhighorder.step">step</a> : real
  } -&gt; deriv_result
  val <a href="#val-deriv1d">deriv1d</a> : {
    <a href="#fld-deriv1d.f">f</a> : real -&gt; real,
    <a href="#fld-deriv1d.x">x</a> : real,
    <a href="#fld-deriv1d.step">step</a> : real option,
    <a href="#fld-deriv1d.order">order</a> : int
  } -&gt; scalar_deriv
  val <a href="#val-gradient">gradient</a> : {
    <a href="#fld-gradient.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-gradient.x">x</a> : RealVector.vector,
    <a href="#fld-gradient.step">step</a> : real option
  } -&gt; grad_result
  val <a href="#val-jacobian">jacobian</a> : {
    <a href="#fld-jacobian.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-jacobian.x">x</a> : RealVector.vector,
    <a href="#fld-jacobian.step">step</a> : real option
  } -&gt; matrix_deriv
  val <a href="#val-hessian">hessian</a> : {
    <a href="#fld-hessian.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-hessian.x">x</a> : RealVector.vector,
    <a href="#fld-hessian.step">step</a> : real option
  } -&gt; matrix_deriv
  val <a href="#val-complexstepderiv">complexStepDeriv</a> : {
    <a href="#fld-complexstepderiv.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-complexstepderiv.x">x</a> : real,
    <a href="#fld-complexstepderiv.step">step</a> : real option
  } -&gt; real
  val <a href="#val-savitzkygolayweights">savitzkyGolayWeights</a> : {
    <a href="#fld-savitzkygolayweights.nodes">nodes</a> : RealVector.vector,
    <a href="#fld-savitzkygolayweights.evalat">evalAt</a> : real,
    <a href="#fld-savitzkygolayweights.polyorder">polyOrder</a> : int,
    <a href="#fld-savitzkygolayweights.derivorder">derivOrder</a> : int
  } -&gt; RealVector.vector
  val <a href="#val-savitzkygolay">savitzkyGolay</a> : {
    <a href="#fld-savitzkygolay.ys">ys</a> : RealVector.vector,
    <a href="#fld-savitzkygolay.windowlength">windowLength</a> : int,
    <a href="#fld-savitzkygolay.polyorder">polyOrder</a> : int,
    <a href="#fld-savitzkygolay.derivorder">derivOrder</a> : int,
    <a href="#fld-savitzkygolay.delta">delta</a> : real
  } -&gt; RealVector.vector
  val <a href="#val-savitzkygolaynonuniform">savitzkyGolayNonUniform</a> : {
    <a href="#fld-savitzkygolaynonuniform.xs">xs</a> : RealVector.vector,
    <a href="#fld-savitzkygolaynonuniform.ys">ys</a> : RealVector.vector,
    <a href="#fld-savitzkygolaynonuniform.windowlength">windowLength</a> : int,
    <a href="#fld-savitzkygolaynonuniform.polyorder">polyOrder</a> : int,
    <a href="#fld-savitzkygolaynonuniform.derivorder">derivOrder</a> : int
  } -&gt; RealVector.vector
end
</pre>

## Result types

### <a name="type-deriv_result"></a>`deriv_result`

```sml
type deriv_result = {
  derivs : RealVector.vector,
  errors : RealVector.vector,
  evaluations : int
}
```

High-order 1D derivative table returned by [`derivHighOrder`](#val-derivhighorder) (`derivs[k-1] = f^(k)(x)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriv_result.derivs"></a>`derivs` | `RealVector.vector` |  |
| <a name="fld-deriv_result.errors"></a>`errors` | `RealVector.vector` |  |
| <a name="fld-deriv_result.evaluations"></a>`evaluations` | `int` |  |

### <a name="type-scalar_deriv"></a>`scalar_deriv`

```sml
type scalar_deriv = {
  value : real,
  absError : real,
  evaluations : int
}
```

Scalar derivative estimate with error bound and evaluation count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scalar_deriv.value"></a>`value` | `real` |  |
| <a name="fld-scalar_deriv.abserror"></a>`absError` | `real` |  |
| <a name="fld-scalar_deriv.evaluations"></a>`evaluations` | `int` |  |

### <a name="type-grad_result"></a>`grad_result`

```sml
type grad_result = {
  value : RealVector.vector,
  absError : RealVector.vector,
  evaluations : int
}
```

Gradient estimate with componentwise error bounds and evaluation count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grad_result.value"></a>`value` | `RealVector.vector` |  |
| <a name="fld-grad_result.abserror"></a>`absError` | `RealVector.vector` |  |
| <a name="fld-grad_result.evaluations"></a>`evaluations` | `int` |  |

### <a name="type-matrix_deriv"></a>`matrix_deriv`

```sml
type matrix_deriv = {
  value : RealVector.vector vector,
  absError : RealVector.vector vector,
  evaluations : int
}
```

Row-major Jacobian or Hessian estimate with elementwise error bounds and evaluation count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrix_deriv.value"></a>`value` | `RealVector.vector vector` |  |
| <a name="fld-matrix_deriv.abserror"></a>`absError` | `RealVector.vector vector` |  |
| <a name="fld-matrix_deriv.evaluations"></a>`evaluations` | `int` |  |

## High-order 1D differentiation (\`D04AA\`)

### <a name="val-derivhighorder"></a>`derivHighOrder`

```sml
val derivHighOrder : {
  f : real -> real,
  x : real,
  maxOrder : int,
  step : real
} -> deriv_result
```

`derivHighOrder spec` computes derivatives `f'(x)` through `f^(maxOrder)(x)` (`1 <= maxOrder <= 14`) via Lyness-Moler Neville extrapolation.

Parameter `step > 0.0` sets the half-width of the symmetric smooth neighborhood `[x - step, x + step]` around `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `maxOrder < 1`, `maxOrder > 14`, `step <= 0.0`, `x` is non-finite, or `f` returns non-finite values.

**Equivalents** NAG `d04aa` (`nag_deriv_1d_high_order`); Lyness-Moler (1966).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivhighorder.f"></a>`f` | `real -> real` |  |
| <a name="fld-derivhighorder.x"></a>`x` | `real` |  |
| <a name="fld-derivhighorder.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-derivhighorder.step"></a>`step` | `real` |  |

### <a name="val-deriv1d"></a>`deriv1d`

```sml
val deriv1d : {
  f : real -> real,
  x : real,
  step : real option,
  order : int
} -> scalar_deriv
```

`deriv1d spec` computes the 1st or 2nd derivative (`order = 1` or `2`) of `f` at `x` via Richardson-extrapolated central differences.

Uses automatic optimal step scaling when `step = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if [`order`](../../../basis/sig/GENERAL.md#type-order) is not `1` or `2`, `x` or `step` is invalid, or `f` returns non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriv1d.f"></a>`f` | `real -> real` |  |
| <a name="fld-deriv1d.x"></a>`x` | `real` |  |
| <a name="fld-deriv1d.step"></a>`step` | `real option` |  |
| <a name="fld-deriv1d.order"></a>`order` | `int` |  |

## Multivariate Richardson differentiation

### <a name="val-gradient"></a>`gradient`

```sml
val gradient : {
  f : RealVector.vector -> real,
  x : RealVector.vector,
  step : real option
} -> grad_result
```

`gradient spec` computes the gradient of scalar `f` at `x` via Richardson-extrapolated central differences with automatic step scaling.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `x` is empty or non-finite, `step` is non-positive/non-finite, or `f` returns non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradient.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-gradient.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-gradient.step"></a>`step` | `real option` |  |

### <a name="val-jacobian"></a>`jacobian`

```sml
val jacobian : {
  f : RealVector.vector -> RealVector.vector,
  x : RealVector.vector,
  step : real option
} -> matrix_deriv
```

`jacobian spec` computes the row-major Jacobian `J[i][j] = dF_i/dx_j` of `f` at `x` via Richardson-extrapolated central differences.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on empty/non-finite `x`, invalid `step`, or inconsistent output lengths.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobian.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-jacobian.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-jacobian.step"></a>`step` | `real option` |  |

### <a name="val-hessian"></a>`hessian`

```sml
val hessian : {
  f : RealVector.vector -> real,
  x : RealVector.vector,
  step : real option
} -> matrix_deriv
```

`hessian spec` computes the symmetric Hessian matrix `H[i][j] = d^2f/(dx_i dx_j)` of `f` at `x` via Richardson-extrapolated central differences.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `x` is empty or non-finite, `step` is invalid, or `f` returns non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hessian.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-hessian.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-hessian.step"></a>`step` | `real option` |  |

## Complex-step differentiation

### <a name="val-complexstepderiv"></a>`complexStepDeriv`

```sml
val complexStepDeriv : {
  f : Complex.t -> Complex.t,
  x : real,
  step : real option
} -> real
```

`complexStepDeriv spec` computes `f'(x) = Im(f(x + i * h)) / h` without subtractive cancellation error.

Defaults to `h = 1.0e~30 * max(|x|, 1.0)` when `step = NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `x` is non-finite, `step` is non-positive/non-finite, or `f` returns a non-finite result.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexstepderiv.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-complexstepderiv.x"></a>`x` | `real` |  |
| <a name="fld-complexstepderiv.step"></a>`step` | `real option` |  |

## Savitzky-Golay weights and filtering

### <a name="val-savitzkygolayweights"></a>`savitzkyGolayWeights`

```sml
val savitzkyGolayWeights : {
  nodes : RealVector.vector,
  evalAt : real,
  polyOrder : int,
  derivOrder : int
} -> RealVector.vector
```

`savitzkyGolayWeights spec` computes local polynomial smoothing or derivative weights at `evalAt` over arbitrary distinct `nodes`.

Solves the shifted Vandermonde least-squares system via Householder QR for `0 <= derivOrder <= polyOrder < length nodes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.Singular`](../../algebra/sig/MATH_ERROR.md#con-singular) on invalid orders, non-finite inputs, or degenerate nodes.

**Equivalents** SciPy `scipy.signal.savgol_coeffs` (generalized to non-uniform grids).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-savitzkygolayweights.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-savitzkygolayweights.evalat"></a>`evalAt` | `real` |  |
| <a name="fld-savitzkygolayweights.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-savitzkygolayweights.derivorder"></a>`derivOrder` | `int` |  |

### <a name="val-savitzkygolay"></a>`savitzkyGolay`

```sml
val savitzkyGolay : {
  ys : RealVector.vector,
  windowLength : int,
  polyOrder : int,
  derivOrder : int,
  delta : real
} -> RealVector.vector
```

`savitzkyGolay spec` applies a uniform-grid Savitzky-Golay polynomial smoothing or derivative filter of odd `windowLength` and spacing `delta`.

Boundary samples use exact polynomial interpolation on the first and last windows (matching `mode="interp"`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `windowLength` is even or out of range, `delta <= 0.0`, orders are invalid, or `ys` is non-finite.

**Equivalents** SciPy `scipy.signal.savgol_filter`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-savitzkygolay.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-savitzkygolay.windowlength"></a>`windowLength` | `int` |  |
| <a name="fld-savitzkygolay.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-savitzkygolay.derivorder"></a>`derivOrder` | `int` |  |
| <a name="fld-savitzkygolay.delta"></a>`delta` | `real` |  |

### <a name="val-savitzkygolaynonuniform"></a>`savitzkyGolayNonUniform`

```sml
val savitzkyGolayNonUniform : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  windowLength : int,
  polyOrder : int,
  derivOrder : int
} -> RealVector.vector
```

`savitzkyGolayNonUniform spec` applies a moving-window Savitzky-Golay filter on strictly monotonic non-uniform abscissae `xs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain), [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch), or [`MathError.Singular`](../../algebra/sig/MATH_ERROR.md#con-singular) on invalid grid, window, or polynomial orders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-savitzkygolaynonuniform.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-savitzkygolaynonuniform.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-savitzkygolaynonuniform.windowlength"></a>`windowLength` | `int` |  |
| <a name="fld-savitzkygolaynonuniform.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-savitzkygolaynonuniform.derivorder"></a>`derivOrder` | `int` |  |

---

<sub>Generated by runedoc from lib/math/float/num\_diff\_sig.sml; do not edit.</sub>
