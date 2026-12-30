# signature NAG_D04

[NAG Compatibility: Special Functions, Roots, Series, Differentiation &amp; Quadrature](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_D04**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/core/nag\_d04\_sig.sml](../../../../../lib/compat/nag/core/nag_d04_sig.sml) |

## Synopsis

```sml
signature NAG_D04
structure NagD04 :> NAG_D04
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagD04`](../str/NagD04.md) | NAG Mark 31.1 Chapter D04 numerical differentiation compatibility facade. | [lib/compat/nag/core/nag\_d04.sml](../../../../../lib/compat/nag/core/nag_d04.sml) |

NAG Mark 31.1 Chapter `D04` numerical differentiation compatibility facade.

Shallow delegation over [`NumDiff`](../../../math/float/str/NumDiff.md) exposing canonical NAG `D04` short name
[`d04aa`](#val-d04aa) and descriptive long-name aliases for high-order Neville derivatives,
Richardson gradient/Jacobian/Hessian, complex-step, and Savitzky-Golay.

**Equivalents** NAG Mark 31.1 `D04` ([`d04aa`](#val-d04aa)); [`NumDiff`](../../../math/float/str/NumDiff.md).

## Contents

[Re-exported result types](#re-exported-result-types) &middot;
[Canonical NAG D04 short name](#canonical-nag-d04-short-name) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_D04 =
sig
  type <a href="#type-deriv_result">deriv_result</a> = NumDiff.deriv_result
  type <a href="#type-scalar_deriv">scalar_deriv</a> = NumDiff.scalar_deriv
  type <a href="#type-grad_result">grad_result</a> = NumDiff.grad_result
  type <a href="#type-matrix_deriv">matrix_deriv</a> = NumDiff.matrix_deriv
  val <a href="#val-d04aa">d04aa</a> : {
    <a href="#fld-d04aa.f">f</a> : real -&gt; real,
    <a href="#fld-d04aa.x">x</a> : real,
    <a href="#fld-d04aa.maxorder">maxOrder</a> : int,
    <a href="#fld-d04aa.step">step</a> : real
  } -&gt; deriv_result
  val <a href="#val-nag_numdiff_1d_high_order">nag_numdiff_1d_high_order</a> : {
    <a href="#fld-nag_numdiff_1d_high_order.f">f</a> : real -&gt; real,
    <a href="#fld-nag_numdiff_1d_high_order.x">x</a> : real,
    <a href="#fld-nag_numdiff_1d_high_order.maxorder">maxOrder</a> : int,
    <a href="#fld-nag_numdiff_1d_high_order.step">step</a> : real
  } -&gt; deriv_result
  val <a href="#val-nag_numdiff_1d">nag_numdiff_1d</a> : {
    <a href="#fld-nag_numdiff_1d.f">f</a> : real -&gt; real,
    <a href="#fld-nag_numdiff_1d.x">x</a> : real,
    <a href="#fld-nag_numdiff_1d.step">step</a> : real option,
    <a href="#fld-nag_numdiff_1d.order">order</a> : int
  } -&gt; scalar_deriv
  val <a href="#val-nag_numdiff_grad">nag_numdiff_grad</a> : {
    <a href="#fld-nag_numdiff_grad.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_numdiff_grad.x">x</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_grad.step">step</a> : real option
  } -&gt; grad_result
  val <a href="#val-nag_numdiff_jacobian">nag_numdiff_jacobian</a> : {
    <a href="#fld-nag_numdiff_jacobian.f">f</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-nag_numdiff_jacobian.x">x</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_jacobian.step">step</a> : real option
  } -&gt; matrix_deriv
  val <a href="#val-nag_numdiff_hessian">nag_numdiff_hessian</a> : {
    <a href="#fld-nag_numdiff_hessian.f">f</a> : RealVector.vector -&gt; real,
    <a href="#fld-nag_numdiff_hessian.x">x</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_hessian.step">step</a> : real option
  } -&gt; matrix_deriv
  val <a href="#val-nag_numdiff_complex_step">nag_numdiff_complex_step</a> : {
    <a href="#fld-nag_numdiff_complex_step.f">f</a> : Complex.t -&gt; Complex.t,
    <a href="#fld-nag_numdiff_complex_step.x">x</a> : real,
    <a href="#fld-nag_numdiff_complex_step.step">step</a> : real option
  } -&gt; real
  val <a href="#val-nag_numdiff_savgol_weights">nag_numdiff_savgol_weights</a> : {
    <a href="#fld-nag_numdiff_savgol_weights.nodes">nodes</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_savgol_weights.evalat">evalAt</a> : real,
    <a href="#fld-nag_numdiff_savgol_weights.polyorder">polyOrder</a> : int,
    <a href="#fld-nag_numdiff_savgol_weights.derivorder">derivOrder</a> : int
  } -&gt; RealVector.vector
  val <a href="#val-nag_numdiff_savgol">nag_numdiff_savgol</a> : {
    <a href="#fld-nag_numdiff_savgol.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_savgol.windowlength">windowLength</a> : int,
    <a href="#fld-nag_numdiff_savgol.polyorder">polyOrder</a> : int,
    <a href="#fld-nag_numdiff_savgol.derivorder">derivOrder</a> : int,
    <a href="#fld-nag_numdiff_savgol.delta">delta</a> : real
  } -&gt; RealVector.vector
  val <a href="#val-nag_numdiff_savgol_nonuniform">nag_numdiff_savgol_nonuniform</a> : {
    <a href="#fld-nag_numdiff_savgol_nonuniform.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_savgol_nonuniform.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_numdiff_savgol_nonuniform.windowlength">windowLength</a> : int,
    <a href="#fld-nag_numdiff_savgol_nonuniform.polyorder">polyOrder</a> : int,
    <a href="#fld-nag_numdiff_savgol_nonuniform.derivorder">derivOrder</a> : int
  } -&gt; RealVector.vector
end
</pre>

## Re-exported result types

### <a name="type-deriv_result"></a>`deriv_result`

```sml
type deriv_result = NumDiff.deriv_result
```

High-order 1D derivative table ([`NumDiff.deriv_result`](../../../math/float/sig/NUM_DIFF.md#type-deriv_result)).

### <a name="type-scalar_deriv"></a>`scalar_deriv`

```sml
type scalar_deriv = NumDiff.scalar_deriv
```

Scalar derivative estimate ([`NumDiff.scalar_deriv`](../../../math/float/sig/NUM_DIFF.md#type-scalar_deriv)).

### <a name="type-grad_result"></a>`grad_result`

```sml
type grad_result = NumDiff.grad_result
```

Gradient estimate ([`NumDiff.grad_result`](../../../math/float/sig/NUM_DIFF.md#type-grad_result)).

### <a name="type-matrix_deriv"></a>`matrix_deriv`

```sml
type matrix_deriv = NumDiff.matrix_deriv
```

Row-major Jacobian or Hessian estimate ([`NumDiff.matrix_deriv`](../../../math/float/sig/NUM_DIFF.md#type-matrix_deriv)).

## Canonical NAG D04 short name

### <a name="val-d04aa"></a>`d04aa`

```sml
val d04aa : {
  f : real -> real,
  x : real,
  maxOrder : int,
  step : real
} -> deriv_result
```

`d04aa spec` computes 1D derivatives up to order `maxOrder <= 14` via Lyness-Moler Neville extrapolation.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `maxOrder` is outside `[1, 14]`, `step <= 0.0`, or values are non-finite.

**Equivalents** NAG [`d04aa`](#val-d04aa) ([`nag_numdiff_1d_high_order`](#val-nag_numdiff_1d_high_order)); [`NumDiff.derivHighOrder`](../../../math/float/sig/NUM_DIFF.md#val-derivhighorder).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-d04aa.f"></a>`f` | `real -> real` |  |
| <a name="fld-d04aa.x"></a>`x` | `real` |  |
| <a name="fld-d04aa.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-d04aa.step"></a>`step` | `real` |  |

## Descriptive long-name aliases

### <a name="val-nag_numdiff_1d_high_order"></a>`nag_numdiff_1d_high_order`

```sml
val nag_numdiff_1d_high_order : {
  f : real -> real,
  x : real,
  maxOrder : int,
  step : real
} -> deriv_result
```

`nag_numdiff_1d_high_order spec` computes high-order 1D derivatives up to order 14 ([`d04aa`](#val-d04aa)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid order, step, or non-finite values.

**Equivalents** NAG [`d04aa`](#val-d04aa); [`NumDiff.derivHighOrder`](../../../math/float/sig/NUM_DIFF.md#val-derivhighorder).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_1d_high_order.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_numdiff_1d_high_order.x"></a>`x` | `real` |  |
| <a name="fld-nag_numdiff_1d_high_order.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-nag_numdiff_1d_high_order.step"></a>`step` | `real` |  |

### <a name="val-nag_numdiff_1d"></a>`nag_numdiff_1d`

```sml
val nag_numdiff_1d : {
  f : real -> real,
  x : real,
  step : real option,
  order : int
} -> scalar_deriv
```

`nag_numdiff_1d spec` computes the 1st or 2nd derivative via Richardson central differences.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if [`order`](../../../basis/sig/GENERAL.md#type-order) is not `1` or `2`, or inputs/values are invalid.

**Equivalents** [`NumDiff.deriv1d`](../../../math/float/sig/NUM_DIFF.md#val-deriv1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_1d.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_numdiff_1d.x"></a>`x` | `real` |  |
| <a name="fld-nag_numdiff_1d.step"></a>`step` | `real option` |  |
| <a name="fld-nag_numdiff_1d.order"></a>`order` | `int` |  |

### <a name="val-nag_numdiff_grad"></a>`nag_numdiff_grad`

```sml
val nag_numdiff_grad : {
  f : RealVector.vector -> real,
  x : RealVector.vector,
  step : real option
} -> grad_result
```

`nag_numdiff_grad spec` computes the gradient of a scalar function via Richardson differences.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty/non-finite `x`, invalid `step`, or non-finite values.

**Equivalents** [`NumDiff.gradient`](../../../math/float/sig/NUM_DIFF.md#val-gradient).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_grad.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_numdiff_grad.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_grad.step"></a>`step` | `real option` |  |

### <a name="val-nag_numdiff_jacobian"></a>`nag_numdiff_jacobian`

```sml
val nag_numdiff_jacobian : {
  f : RealVector.vector -> RealVector.vector,
  x : RealVector.vector,
  step : real option
} -> matrix_deriv
```

`nag_numdiff_jacobian spec` computes the row-major Jacobian via Richardson differences.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid `x`, invalid `step`, or inconsistent output lengths.

**Equivalents** [`NumDiff.jacobian`](../../../math/float/sig/NUM_DIFF.md#val-jacobian).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_jacobian.f"></a>`f` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-nag_numdiff_jacobian.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_jacobian.step"></a>`step` | `real option` |  |

### <a name="val-nag_numdiff_hessian"></a>`nag_numdiff_hessian`

```sml
val nag_numdiff_hessian : {
  f : RealVector.vector -> real,
  x : RealVector.vector,
  step : real option
} -> matrix_deriv
```

`nag_numdiff_hessian spec` computes the symmetric Hessian matrix via Richardson differences.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on empty/non-finite `x`, invalid `step`, or non-finite values.

**Equivalents** [`NumDiff.hessian`](../../../math/float/sig/NUM_DIFF.md#val-hessian).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_hessian.f"></a>`f` | `RealVector.vector -> real` |  |
| <a name="fld-nag_numdiff_hessian.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_hessian.step"></a>`step` | `real option` |  |

### <a name="val-nag_numdiff_complex_step"></a>`nag_numdiff_complex_step`

```sml
val nag_numdiff_complex_step : {
  f : Complex.t -> Complex.t,
  x : real,
  step : real option
} -> real
```

`nag_numdiff_complex_step spec` computes `f'(x)` via cancellation-free complex-step differentiation.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on non-finite `x`, invalid `step`, or non-finite evaluations.

**Equivalents** [`NumDiff.complexStepDeriv`](../../../math/float/sig/NUM_DIFF.md#val-complexstepderiv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_complex_step.f"></a>`f` | `Complex.t -> Complex.t` |  |
| <a name="fld-nag_numdiff_complex_step.x"></a>`x` | `real` |  |
| <a name="fld-nag_numdiff_complex_step.step"></a>`step` | `real option` |  |

### <a name="val-nag_numdiff_savgol_weights"></a>`nag_numdiff_savgol_weights`

```sml
val nag_numdiff_savgol_weights : {
  nodes : RealVector.vector,
  evalAt : real,
  polyOrder : int,
  derivOrder : int
} -> RealVector.vector
```

`nag_numdiff_savgol_weights spec` computes local Savitzky-Golay polynomial weights over `nodes`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid orders, non-finite inputs, or degenerate nodes.

**Equivalents** [`NumDiff.savitzkyGolayWeights`](../../../math/float/sig/NUM_DIFF.md#val-savitzkygolayweights).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_savgol_weights.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_savgol_weights.evalat"></a>`evalAt` | `real` |  |
| <a name="fld-nag_numdiff_savgol_weights.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-nag_numdiff_savgol_weights.derivorder"></a>`derivOrder` | `int` |  |

### <a name="val-nag_numdiff_savgol"></a>`nag_numdiff_savgol`

```sml
val nag_numdiff_savgol : {
  ys : RealVector.vector,
  windowLength : int,
  polyOrder : int,
  derivOrder : int,
  delta : real
} -> RealVector.vector
```

`nag_numdiff_savgol spec` applies a uniform-grid Savitzky-Golay smoothing or derivative filter.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid window length, `delta <= 0.0`, orders, or non-finite values.

**Equivalents** [`NumDiff.savitzkyGolay`](../../../math/float/sig/NUM_DIFF.md#val-savitzkygolay).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_savgol.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_savgol.windowlength"></a>`windowLength` | `int` |  |
| <a name="fld-nag_numdiff_savgol.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-nag_numdiff_savgol.derivorder"></a>`derivOrder` | `int` |  |
| <a name="fld-nag_numdiff_savgol.delta"></a>`delta` | `real` |  |

### <a name="val-nag_numdiff_savgol_nonuniform"></a>`nag_numdiff_savgol_nonuniform`

```sml
val nag_numdiff_savgol_nonuniform : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  windowLength : int,
  polyOrder : int,
  derivOrder : int
} -> RealVector.vector
```

`nag_numdiff_savgol_nonuniform spec` applies a Savitzky-Golay filter on non-uniform abscissae.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid grid, window, orders, or non-finite values.

**Equivalents** [`NumDiff.savitzkyGolayNonUniform`](../../../math/float/sig/NUM_DIFF.md#val-savitzkygolaynonuniform).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_numdiff_savgol_nonuniform.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_savgol_nonuniform.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_numdiff_savgol_nonuniform.windowlength"></a>`windowLength` | `int` |  |
| <a name="fld-nag_numdiff_savgol_nonuniform.polyorder"></a>`polyOrder` | `int` |  |
| <a name="fld-nag_numdiff_savgol_nonuniform.derivorder"></a>`derivOrder` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/core/nag\_d04\_sig.sml; do not edit.</sub>
