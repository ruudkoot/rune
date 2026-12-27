# signature BIJECTOR

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BIJECTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/stats/bijector\_sig.sml](../../../../lib/stats/bijector_sig.sml) |

## Synopsis

```sml
signature BIJECTOR
structure Bijector :> BIJECTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bijector`](../str/Bijector.md) | Differentiable unconstrained-to-constrained bijectors with exact log-abs-det Jacobians over `Tensor.f64` and `Autograd.f64`. | [lib/stats/bijector.sml](../../../../lib/stats/bijector.sml) |

Differentiable unconstrained-to-constrained bijectors with exact log-abs-det
Jacobians over [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) and [`Autograd.f64`](../../autograd/sig/AUTOGRAD.md#type-f64).

## Contents

[Primitive &amp; Multivariate Bijectors](#primitive--multivariate-bijectors) &middot;
[Queries &amp; Transformations](#queries--transformations)

## Interface

<pre>
signature BIJECTOR =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-identity">identity</a> : int -&gt; t
  val <a href="#val-exp">exp</a> : int -&gt; t
  val <a href="#val-lowerbounded">lowerBounded</a> : real * int -&gt; t
  val <a href="#val-upperbounded">upperBounded</a> : real * int -&gt; t
  val <a href="#val-interval">interval</a> : real * real * int -&gt; t
  val <a href="#val-stickbreaking">stickBreaking</a> : int -&gt; t
  val <a href="#val-ordered">ordered</a> : int -&gt; t
  val <a href="#val-positiveordered">positiveOrdered</a> : int -&gt; t
  val <a href="#val-unitvector">unitVector</a> : int -&gt; t
  val <a href="#val-corrcholesky">corrCholesky</a> : int -&gt; t
  val <a href="#val-choleskycov">choleskyCov</a> : int -&gt; t
  val <a href="#val-affine">affine</a> : {<a href="#fld-affine.shift">shift</a> : Tensor.f64, <a href="#fld-affine.scale">scale</a> : Tensor.f64} -&gt; t
  val <a href="#val-compose">compose</a> : t * t -&gt; t
  val <a href="#val-block">block</a> : (string * t) list -&gt; t
  val <a href="#val-unconstraineddim">unconstrainedDim</a> : t -&gt; int
  val <a href="#val-constrainedshape">constrainedShape</a> : t -&gt; int list
  val <a href="#val-forward">forward</a> : t -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inverse">inverse</a> : t -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-logabsdetjacobian">logAbsDetJacobian</a> : t -&gt; Tensor.f64 -&gt; real
  val <a href="#val-forwardvar">forwardVar</a> : t -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-logabsdetjacobianvar">logAbsDetJacobianVar</a> : t -&gt; Autograd.f64 -&gt; Autograd.f64
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Composable differentiable bijection between `R^d` and a constrained domain.

## Primitive &amp; Multivariate Bijectors

### <a name="val-identity"></a>`identity`

```sml
val identity : int -> t
```

`identity d` constructs the identity bijection on `R^d`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d < 1`.

**Example** `unconstrainedDim (identity 3) = 3`

### <a name="val-exp"></a>`exp`

```sml
val exp : int -> t
```

`exp d` maps `R^d` onto `(0, +inf)^d` via elementwise [`exp`](#val-exp).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `d < 1`.

**Example** `Real.abs (logAbsDetJacobian (exp 2) (Tensor.fromList TensorDtype.f64 ([2], [1.0, 2.0])) - 3.0) < 1.0e~14`

### <a name="val-lowerbounded"></a>`lowerBounded`

```sml
val lowerBounded : real * int -> t
```

`lowerBounded (lo, d)` maps `R^d` onto `(lo, +inf)^d` via `lo + exp(u)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `lo` is non-finite or `d < 1`.

### <a name="val-upperbounded"></a>`upperBounded`

```sml
val upperBounded : real * int -> t
```

`upperBounded (hi, d)` maps `R^d` onto `(-inf, hi)^d` via `hi - exp(u)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `hi` is non-finite or `d < 1`.

### <a name="val-interval"></a>`interval`

```sml
val interval : real * real * int -> t
```

`interval (lo, hi, d)` maps `R^d` onto `(lo, hi)^d` via scaled logistic sigmoid.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `lo >= hi`, bounds are non-finite, or `d < 1`.

### <a name="val-stickbreaking"></a>`stickBreaking`

```sml
val stickBreaking : int -> t
```

`stickBreaking k` maps `R^(k - 1)` onto the `k`\-simplex using Stan's stick-breaking transform.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`.

**Example** `constrainedShape (stickBreaking 4) = [4] andalso unconstrainedDim (stickBreaking 4) = 3`

### <a name="val-ordered"></a>`ordered`

```sml
val ordered : int -> t
```

`ordered k` maps `R^k` onto strictly increasing vectors `x_0 < ... < x_{k-1}`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 1`.

### <a name="val-positiveordered"></a>`positiveOrdered`

```sml
val positiveOrdered : int -> t
```

`positiveOrdered k` maps `R^k` onto positive increasing vectors `0 < x_0 < ... < x_{k-1}`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 1`.

### <a name="val-unitvector"></a>`unitVector`

```sml
val unitVector : int -> t
```

`unitVector k` maps `R^k` onto the unit sphere `S^(k - 1)` with Stan's radial Jacobian `-0.5 * ||u||^2`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`.

### <a name="val-corrcholesky"></a>`corrCholesky`

```sml
val corrCholesky : int -> t
```

`corrCholesky k` maps `R^(k*(k-1)/2)` onto `k x k` lower-triangular correlation Cholesky factors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`.

**Example** `unconstrainedDim (corrCholesky 3) = 3 andalso constrainedShape (corrCholesky 3) = [3, 3]`

### <a name="val-choleskycov"></a>`choleskyCov`

```sml
val choleskyCov : int -> t
```

`choleskyCov k` maps `R^(k*(k+1)/2)` onto `k x k` lower-triangular covariance Cholesky factors.

Applies [`exp`](#val-exp) on the diagonal and identity strictly below the diagonal.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 1`.

**Example** `unconstrainedDim (choleskyCov 3) = 6 andalso constrainedShape (choleskyCov 3) = [3, 3]`

### <a name="val-affine"></a>`affine`

```sml
val affine : {shift : Tensor.f64, scale : Tensor.f64} -> t
```

`affine {shift, scale}` maps `u` to `shift + scale * u` on `R^d`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if shapes mismatch, entries are non-finite, or any scale is zero.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine.shift"></a>`shift` | `Tensor.f64` |  |
| <a name="fld-affine.scale"></a>`scale` | `Tensor.f64` |  |

### <a name="val-compose"></a>`compose`

```sml
val compose : t * t -> t
```

`compose (outer, inner)` applies `inner` followed by `outer`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `constrainedShape inner <> [unconstrainedDim outer]`.

### <a name="val-block"></a>`block`

```sml
val block : (string * t) list -> t
```

`block named` combines named bijectors in parallel into a single flat vector bijection.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `named` is empty or contains empty or duplicate names.

## Queries &amp; Transformations

### <a name="val-unconstraineddim"></a>`unconstrainedDim`

```sml
val unconstrainedDim : t -> int
```

`unconstrainedDim b` returns the expected unconstrained vector length of `b`.

### <a name="val-constrainedshape"></a>`constrainedShape`

```sml
val constrainedShape : t -> int list
```

`constrainedShape b` returns the constrained tensor shape produced by `b`.

### <a name="val-forward"></a>`forward`

```sml
val forward : t -> Tensor.f64 -> Tensor.f64
```

`forward b u` maps unconstrained `[d]` tensor `u` to the constrained domain of `b`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite input, or domain violation.

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : t -> Tensor.f64 -> Tensor.f64
```

`inverse b x` maps constrained tensor `x` back to the unconstrained space of `b`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite input, or constrained support violation.

### <a name="val-logabsdetjacobian"></a>`logAbsDetJacobian`

```sml
val logAbsDetJacobian : t -> Tensor.f64 -> real
```

`logAbsDetJacobian b u` computes `ln |det J_b(u)|` at unconstrained tensor `u`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite input.

### <a name="val-forwardvar"></a>`forwardVar`

```sml
val forwardVar : t -> Autograd.f64 -> Autograd.f64
```

`forwardVar b u` computes the differentiable forward map `b(u)` over [`Autograd.f64`](../../autograd/sig/AUTOGRAD.md#type-f64).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite input.

### <a name="val-logabsdetjacobianvar"></a>`logAbsDetJacobianVar`

```sml
val logAbsDetJacobianVar : t -> Autograd.f64 -> Autograd.f64
```

`logAbsDetJacobianVar b u` computes differentiable `ln |det J_b(u)|` over [`Autograd.f64`](../../autograd/sig/AUTOGRAD.md#type-f64).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite input.

---

<sub>Generated by runedoc from lib/stats/bijector\_sig.sml; do not edit.</sub>
