# signature TENSOR_OPTIMIZE

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_OPTIMIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/tensor/tensor\_optimize\_sig.sml](../../../../lib/tensor/tensor_optimize_sig.sml) |

## Synopsis

```sml
signature TENSOR_OPTIMIZE
structure TensorOptimize :> TENSOR_OPTIMIZE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorOptimize`](../str/TensorOptimize.md) | Continuous nonlinear optimization over [`Tensor.f64`](../sig/TENSOR.md#type-f64) parameter tensors wrapping `Optimize.{lbfgs,lbfgsB,owlqn,conjugateGradient}` over [`Tensor.toRealVector`](../sig/TENSOR.md#val-torealvector) and [`Tensor.fromRealVector`](../sig/TENSOR.md#val-fromrealvector). | [lib/tensor/tensor\_optimize.sml](../../../../lib/tensor/tensor_optimize.sml) |

Continuous nonlinear optimization over [`Tensor.f64`](../sig/TENSOR.md#type-f64) parameter tensors:
L-BFGS, box-constrained L-BFGS-B, orthant-wise L1-regularized OWL-QN, and
Polak-Ribiere+ conjugate gradients, built over `lib/math/float` [`Optimize`](../../math/float/str/Optimize.md).

**Equivalents** SciPy `scipy.optimize.minimize` (`L-BFGS-B`, `CG`);
PyTorch `torch.optim.LBFGS`; Julia `Optim.jl`.

## Interface

<pre>
signature TENSOR_OPTIMIZE =
sig
  type <a href="#type-opt_result">opt_result</a> = {
    <a href="#fld-opt_result.params">params</a> : Tensor.f64,
    <a href="#fld-opt_result.objective">objective</a> : real,
    <a href="#fld-opt_result.iterations">iterations</a> : int,
    <a href="#fld-opt_result.converged">converged</a> : bool
  }
  val <a href="#val-lbfgs">lbfgs</a> : {
    <a href="#fld-lbfgs.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-lbfgs.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-lbfgs.initial">initial</a> : Tensor.f64,
    <a href="#fld-lbfgs.historysize">historySize</a> : int,
    <a href="#fld-lbfgs.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgs.steptol">stepTol</a> : real,
    <a href="#fld-lbfgs.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-lbfgsb">lbfgsB</a> : {
    <a href="#fld-lbfgsb.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-lbfgsb.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-lbfgsb.initial">initial</a> : Tensor.f64,
    <a href="#fld-lbfgsb.lower">lower</a> : real option vector,
    <a href="#fld-lbfgsb.upper">upper</a> : real option vector,
    <a href="#fld-lbfgsb.historysize">historySize</a> : int,
    <a href="#fld-lbfgsb.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgsb.steptol">stepTol</a> : real,
    <a href="#fld-lbfgsb.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-owlqn">owlqn</a> : {
    <a href="#fld-owlqn.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-owlqn.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-owlqn.initial">initial</a> : Tensor.f64,
    <a href="#fld-owlqn.l1weights">l1Weights</a> : Tensor.f64,
    <a href="#fld-owlqn.historysize">historySize</a> : int,
    <a href="#fld-owlqn.gradtol">gradTol</a> : real,
    <a href="#fld-owlqn.steptol">stepTol</a> : real,
    <a href="#fld-owlqn.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-conjugategradient">conjugateGradient</a> : {
    <a href="#fld-conjugategradient.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-conjugategradient.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-conjugategradient.initial">initial</a> : Tensor.f64,
    <a href="#fld-conjugategradient.gradtol">gradTol</a> : real,
    <a href="#fld-conjugategradient.maxiter">maxIter</a> : int
  } -&gt; opt_result
end
</pre>

### <a name="type-opt_result"></a>`opt_result`

```sml
type opt_result = {
  params : Tensor.f64,
  objective : real,
  iterations : int,
  converged : bool
}
```

Outcome of a [`Tensor.f64`](../sig/TENSOR.md#type-f64) optimization solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opt_result.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-opt_result.objective"></a>`objective` | `real` |  |
| <a name="fld-opt_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-opt_result.converged"></a>`converged` | `bool` |  |

### <a name="val-lbfgs"></a>`lbfgs`

```sml
val lbfgs : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`lbfgs spec` minimizes `objective` over [`Tensor.f64`](../sig/TENSOR.md#type-f64) parameters via limited-memory BFGS with strong Wolfe line search.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) on shape/finiteness mismatch or [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid solver parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgs.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-lbfgs.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-lbfgs.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-lbfgs.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgs.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgs.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgs.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-lbfgsb"></a>`lbfgsB`

```sml
val lbfgsB : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  lower : real option vector,
  upper : real option vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`lbfgsB spec` minimizes `objective` over [`Tensor.f64`](../sig/TENSOR.md#type-f64) subject to elementwise box bounds `lower <= x <= upper`.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) or [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, shape mismatch, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgsb.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-lbfgsb.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-lbfgsb.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-lbfgsb.lower"></a>`lower` | `real option vector` |  |
| <a name="fld-lbfgsb.upper"></a>`upper` | `real option vector` |  |
| <a name="fld-lbfgsb.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgsb.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgsb.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgsb.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-owlqn"></a>`owlqn`

```sml
val owlqn : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  l1Weights : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over [`Tensor.f64`](../sig/TENSOR.md#type-f64) via Orthant-Wise L-BFGS.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) or [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid weights, shape mismatch, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-owlqn.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-owlqn.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-owlqn.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-owlqn.l1weights"></a>`l1Weights` | `Tensor.f64` |  |
| <a name="fld-owlqn.historysize"></a>`historySize` | `int` |  |
| <a name="fld-owlqn.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-owlqn.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-owlqn.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-conjugategradient"></a>`conjugateGradient`

```sml
val conjugateGradient : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  gradTol : real,
  maxIter : int
} -> opt_result
```

`conjugateGradient spec` minimizes `objective` over [`Tensor.f64`](../sig/TENSOR.md#type-f64) via Polak-Ribiere+ conjugate gradients with Powell restarts.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) or [`MathError.Error`](../../math/algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conjugategradient.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-conjugategradient.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-conjugategradient.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-conjugategradient.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-conjugategradient.maxiter"></a>`maxIter` | `int` |  |

---

<sub>Generated by runedoc from lib/tensor/tensor\_optimize\_sig.sml; do not edit.</sub>
