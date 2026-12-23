# signature OPTIMIZE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **OPTIMIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/float/optimize\_sig.sml](../../../../../lib/math/float/optimize_sig.sml) |

## Synopsis

```sml
signature OPTIMIZE
structure Optimize :> OPTIMIZE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Optimize`](../str/Optimize.md) |  | [lib/math/float/optimize.sml](../../../../../lib/math/float/optimize.sml) |

1D root-finding and nonlinear optimization: Brent, Levenberg-Marquardt,
Nelder-Mead, L-BFGS, L-BFGS-B, OWL-QN, conjugate gradient, and Tensor.f64 solvers.

## Interface

<pre>
signature OPTIMIZE =
sig
  exception <a href="#exn-optimizationerror">OptimizationError</a> of string
  type <a href="#type-root_result">root_result</a> = {
    <a href="#fld-root_result.root">root</a> : real,
    <a href="#fld-root_result.value">value</a> : real,
    <a href="#fld-root_result.iterations">iterations</a> : int,
    <a href="#fld-root_result.converged">converged</a> : bool
  }
  type <a href="#type-opt_result">opt_result</a> = {
    <a href="#fld-opt_result.params">params</a> : real vector,
    <a href="#fld-opt_result.objective">objective</a> : real,
    <a href="#fld-opt_result.iterations">iterations</a> : int,
    <a href="#fld-opt_result.converged">converged</a> : bool
  }
  type <a href="#type-tensor_opt_result">tensor_opt_result</a> = {
    <a href="#fld-tensor_opt_result.params">params</a> : Tensor.f64,
    <a href="#fld-tensor_opt_result.objective">objective</a> : real,
    <a href="#fld-tensor_opt_result.iterations">iterations</a> : int,
    <a href="#fld-tensor_opt_result.converged">converged</a> : bool
  }
  val <a href="#val-brent">brent</a> : {
    <a href="#fld-brent.f">f</a> : real -&gt; real,
    <a href="#fld-brent.a">a</a> : real,
    <a href="#fld-brent.b">b</a> : real,
    <a href="#fld-brent.tol">tol</a> : real,
    <a href="#fld-brent.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-levenbergmarquardt">levenbergMarquardt</a> : {
    <a href="#fld-levenbergmarquardt.residuals">residuals</a> : real vector -&gt; real vector,
    <a href="#fld-levenbergmarquardt.initial">initial</a> : real vector,
    <a href="#fld-levenbergmarquardt.tol">tol</a> : real,
    <a href="#fld-levenbergmarquardt.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-neldermead">nelderMead</a> : {
    <a href="#fld-neldermead.objective">objective</a> : real vector -&gt; real,
    <a href="#fld-neldermead.initial">initial</a> : real vector,
    <a href="#fld-neldermead.step">step</a> : real vector,
    <a href="#fld-neldermead.tol">tol</a> : real,
    <a href="#fld-neldermead.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-lbfgs">lbfgs</a> : {
    <a href="#fld-lbfgs.objective">objective</a> : real vector -&gt; real,
    <a href="#fld-lbfgs.grad">grad</a> : real vector -&gt; real vector,
    <a href="#fld-lbfgs.initial">initial</a> : real vector,
    <a href="#fld-lbfgs.historysize">historySize</a> : int,
    <a href="#fld-lbfgs.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgs.steptol">stepTol</a> : real,
    <a href="#fld-lbfgs.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-conjugategradient">conjugateGradient</a> : {
    <a href="#fld-conjugategradient.objective">objective</a> : real vector -&gt; real,
    <a href="#fld-conjugategradient.grad">grad</a> : real vector -&gt; real vector,
    <a href="#fld-conjugategradient.initial">initial</a> : real vector,
    <a href="#fld-conjugategradient.gradtol">gradTol</a> : real,
    <a href="#fld-conjugategradient.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-lbfgsb">lbfgsB</a> : {
    <a href="#fld-lbfgsb.objective">objective</a> : real vector -&gt; real,
    <a href="#fld-lbfgsb.grad">grad</a> : real vector -&gt; real vector,
    <a href="#fld-lbfgsb.initial">initial</a> : real vector,
    <a href="#fld-lbfgsb.lower">lower</a> : real option vector,
    <a href="#fld-lbfgsb.upper">upper</a> : real option vector,
    <a href="#fld-lbfgsb.historysize">historySize</a> : int,
    <a href="#fld-lbfgsb.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgsb.steptol">stepTol</a> : real,
    <a href="#fld-lbfgsb.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-owlqn">owlqn</a> : {
    <a href="#fld-owlqn.objective">objective</a> : real vector -&gt; real,
    <a href="#fld-owlqn.grad">grad</a> : real vector -&gt; real vector,
    <a href="#fld-owlqn.initial">initial</a> : real vector,
    <a href="#fld-owlqn.l1weights">l1Weights</a> : real vector,
    <a href="#fld-owlqn.historysize">historySize</a> : int,
    <a href="#fld-owlqn.gradtol">gradTol</a> : real,
    <a href="#fld-owlqn.steptol">stepTol</a> : real,
    <a href="#fld-owlqn.maxiter">maxIter</a> : int
  } -&gt; opt_result
  val <a href="#val-lbfgstensor">lbfgsTensor</a> : {
    <a href="#fld-lbfgstensor.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-lbfgstensor.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-lbfgstensor.initial">initial</a> : Tensor.f64,
    <a href="#fld-lbfgstensor.historysize">historySize</a> : int,
    <a href="#fld-lbfgstensor.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgstensor.steptol">stepTol</a> : real,
    <a href="#fld-lbfgstensor.maxiter">maxIter</a> : int
  } -&gt; tensor_opt_result
  val <a href="#val-lbfgsbtensor">lbfgsBTensor</a> : {
    <a href="#fld-lbfgsbtensor.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-lbfgsbtensor.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-lbfgsbtensor.initial">initial</a> : Tensor.f64,
    <a href="#fld-lbfgsbtensor.lower">lower</a> : Tensor.f64 option,
    <a href="#fld-lbfgsbtensor.upper">upper</a> : Tensor.f64 option,
    <a href="#fld-lbfgsbtensor.historysize">historySize</a> : int,
    <a href="#fld-lbfgsbtensor.gradtol">gradTol</a> : real,
    <a href="#fld-lbfgsbtensor.steptol">stepTol</a> : real,
    <a href="#fld-lbfgsbtensor.maxiter">maxIter</a> : int
  } -&gt; tensor_opt_result
  val <a href="#val-owlqntensor">owlqnTensor</a> : {
    <a href="#fld-owlqntensor.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-owlqntensor.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-owlqntensor.initial">initial</a> : Tensor.f64,
    <a href="#fld-owlqntensor.l1weights">l1Weights</a> : Tensor.f64,
    <a href="#fld-owlqntensor.historysize">historySize</a> : int,
    <a href="#fld-owlqntensor.gradtol">gradTol</a> : real,
    <a href="#fld-owlqntensor.steptol">stepTol</a> : real,
    <a href="#fld-owlqntensor.maxiter">maxIter</a> : int
  } -&gt; tensor_opt_result
  val <a href="#val-conjugategradienttensor">conjugateGradientTensor</a> : {
    <a href="#fld-conjugategradienttensor.objective">objective</a> : Tensor.f64 -&gt; real,
    <a href="#fld-conjugategradienttensor.grad">grad</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-conjugategradienttensor.initial">initial</a> : Tensor.f64,
    <a href="#fld-conjugategradienttensor.gradtol">gradTol</a> : real,
    <a href="#fld-conjugategradienttensor.maxiter">maxIter</a> : int
  } -&gt; tensor_opt_result
end
</pre>

### <a name="exn-optimizationerror"></a>`OptimizationError`

```sml
exception OptimizationError of string
```

Raised when a bracket is invalid, an objective returns NaN/Inf, or iteration fails to converge.

### <a name="type-root_result"></a>`root_result`

```sml
type root_result = {
  root : real,
  value : real,
  iterations : int,
  converged : bool
}
```

Result of a safeguarded 1D root solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_result.root"></a>`root` | `real` |  |
| <a name="fld-root_result.value"></a>`value` | `real` |  |
| <a name="fld-root_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-root_result.converged"></a>`converged` | `bool` |  |

### <a name="type-opt_result"></a>`opt_result`

```sml
type opt_result = {
  params : real vector,
  objective : real,
  iterations : int,
  converged : bool
}
```

Result of a multivariate optimization solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opt_result.params"></a>`params` | `real vector` |  |
| <a name="fld-opt_result.objective"></a>`objective` | `real` |  |
| <a name="fld-opt_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-opt_result.converged"></a>`converged` | `bool` |  |

### <a name="type-tensor_opt_result"></a>`tensor_opt_result`

```sml
type tensor_opt_result = {
  params : Tensor.f64,
  objective : real,
  iterations : int,
  converged : bool
}
```

Result of a [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) optimization solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensor_opt_result.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-tensor_opt_result.objective"></a>`objective` | `real` |  |
| <a name="fld-tensor_opt_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-tensor_opt_result.converged"></a>`converged` | `bool` |  |

### <a name="val-brent"></a>`brent`

```sml
val brent : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> root_result
```

`brent spec` finds a root of `f` inside the sign-changing bracket `[a, b]` using Brent's method.

**Raises** [`OptimizationError`](#exn-optimizationerror) if `f a` and `f b` do not bracket a root or return non-finite values.

**Example** `Real.abs (#root (Optimize.brent {f = fn x => x * x - 2.0, a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}) - Math.sqrt 2.0) < 1.0e~11`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brent.f"></a>`f` | `real -> real` |  |
| <a name="fld-brent.a"></a>`a` | `real` |  |
| <a name="fld-brent.b"></a>`b` | `real` |  |
| <a name="fld-brent.tol"></a>`tol` | `real` |  |
| <a name="fld-brent.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-levenbergmarquardt"></a>`levenbergMarquardt`

```sml
val levenbergMarquardt : {
  residuals : real vector -> real vector,
  initial : real vector,
  tol : real,
  maxIter : int
} -> opt_result
```

`levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

**Raises** [`OptimizationError`](#exn-optimizationerror) on empty initial vector or non-finite residual evaluations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-levenbergmarquardt.residuals"></a>`residuals` | `real vector -> real vector` |  |
| <a name="fld-levenbergmarquardt.initial"></a>`initial` | `real vector` |  |
| <a name="fld-levenbergmarquardt.tol"></a>`tol` | `real` |  |
| <a name="fld-levenbergmarquardt.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-neldermead"></a>`nelderMead`

```sml
val nelderMead : {
  objective : real vector -> real,
  initial : real vector,
  step : real vector,
  tol : real,
  maxIter : int
} -> opt_result
```

`nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

**Raises** [`OptimizationError`](#exn-optimizationerror) on empty initial vector or non-finite objective evaluations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-neldermead.objective"></a>`objective` | `real vector -> real` |  |
| <a name="fld-neldermead.initial"></a>`initial` | `real vector` |  |
| <a name="fld-neldermead.step"></a>`step` | `real vector` |  |
| <a name="fld-neldermead.tol"></a>`tol` | `real` |  |
| <a name="fld-neldermead.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-lbfgs"></a>`lbfgs`

```sml
val lbfgs : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

Uses Nocedal-Wright two-loop recursion with `historySize` curvature pairs and stops when `||g||_inf <= gradTol` or `||s||_inf <= stepTol`.

**Raises** [`OptimizationError`](#exn-optimizationerror) on invalid parameters, empty initial vector, or non-finite objective/gradient values.

**Example** `#converged (Optimize.lbfgs {objective = fn v => let val x = Vector.sub (v, 0) - 2.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) - 2.0)], initial = Vector.fromList [0.0], historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 50})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgs.objective"></a>`objective` | `real vector -> real` |  |
| <a name="fld-lbfgs.grad"></a>`grad` | `real vector -> real vector` |  |
| <a name="fld-lbfgs.initial"></a>`initial` | `real vector` |  |
| <a name="fld-lbfgs.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgs.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgs.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgs.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-conjugategradient"></a>`conjugateGradient`

```sml
val conjugateGradient : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  gradTol : real,
  maxIter : int
} -> opt_result
```

`conjugateGradient spec` minimizes `objective` via Polak-Ribiere+ conjugate gradients and strong Wolfe line search.

Applies automatic Powell orthogonality restarts and stops when `||g||_inf <= gradTol`.

**Raises** [`OptimizationError`](#exn-optimizationerror) on invalid parameters, empty initial vector, or non-finite objective/gradient values.

**Example** `#converged (Optimize.conjugateGradient {objective = fn v => let val x = Vector.sub (v, 0) + 1.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) + 1.0)], initial = Vector.fromList [3.0], gradTol = 1.0e~10, maxIter = 50})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conjugategradient.objective"></a>`objective` | `real vector -> real` |  |
| <a name="fld-conjugategradient.grad"></a>`grad` | `real vector -> real vector` |  |
| <a name="fld-conjugategradient.initial"></a>`initial` | `real vector` |  |
| <a name="fld-conjugategradient.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-conjugategradient.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-lbfgsb"></a>`lbfgsB`

```sml
val lbfgsB : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  lower : real option vector,
  upper : real option vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

Uses Byrd-Lu-Nocedal-Zhu generalized Cauchy point and compact L-BFGS subspace minimization over the free variables.

**Raises** [`OptimizationError`](#exn-optimizationerror) on invalid bounds, empty initial vector, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgsb.objective"></a>`objective` | `real vector -> real` |  |
| <a name="fld-lbfgsb.grad"></a>`grad` | `real vector -> real vector` |  |
| <a name="fld-lbfgsb.initial"></a>`initial` | `real vector` |  |
| <a name="fld-lbfgsb.lower"></a>`lower` | `real option vector` |  |
| <a name="fld-lbfgsb.upper"></a>`upper` | `real option vector` |  |
| <a name="fld-lbfgsb.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgsb.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgsb.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgsb.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-owlqn"></a>`owlqn`

```sml
val owlqn : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  l1Weights : real vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result
```

`owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` via Orthant-Wise L-BFGS.

Uses Andrew-Gao (2007) pseudo-gradients and orthant-projected backtracking line search.

**Raises** [`OptimizationError`](#exn-optimizationerror) on negative or mismatched `l1Weights`, invalid parameters, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-owlqn.objective"></a>`objective` | `real vector -> real` |  |
| <a name="fld-owlqn.grad"></a>`grad` | `real vector -> real vector` |  |
| <a name="fld-owlqn.initial"></a>`initial` | `real vector` |  |
| <a name="fld-owlqn.l1weights"></a>`l1Weights` | `real vector` |  |
| <a name="fld-owlqn.historysize"></a>`historySize` | `int` |  |
| <a name="fld-owlqn.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-owlqn.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-owlqn.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-lbfgstensor"></a>`lbfgsTensor`

```sml
val lbfgsTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result
```

`lbfgsTensor spec` minimizes `objective` over unboxed [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) without boxing copies.

**Raises** [`OptimizationError`](#exn-optimizationerror) on empty initial tensor, invalid parameters, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgstensor.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-lbfgstensor.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-lbfgstensor.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-lbfgstensor.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgstensor.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgstensor.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgstensor.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-lbfgsbtensor"></a>`lbfgsBTensor`

```sml
val lbfgsBTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  lower : Tensor.f64 option,
  upper : Tensor.f64 option,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result
```

`lbfgsBTensor spec` minimizes `objective` over [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64) with optional box bounds.

Negative infinity in `lower` and positive infinity in `upper` denote unbounded coordinates.

**Raises** [`OptimizationError`](#exn-optimizationerror) on invalid bounds, shape mismatch, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgsbtensor.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-lbfgsbtensor.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-lbfgsbtensor.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-lbfgsbtensor.lower"></a>`lower` | `Tensor.f64 option` |  |
| <a name="fld-lbfgsbtensor.upper"></a>`upper` | `Tensor.f64 option` |  |
| <a name="fld-lbfgsbtensor.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgsbtensor.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-lbfgsbtensor.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-lbfgsbtensor.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-owlqntensor"></a>`owlqnTensor`

```sml
val owlqnTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  l1Weights : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result
```

`owlqnTensor spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over unboxed [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`OptimizationError`](#exn-optimizationerror) on negative or mismatched `l1Weights`, invalid parameters, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-owlqntensor.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-owlqntensor.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-owlqntensor.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-owlqntensor.l1weights"></a>`l1Weights` | `Tensor.f64` |  |
| <a name="fld-owlqntensor.historysize"></a>`historySize` | `int` |  |
| <a name="fld-owlqntensor.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-owlqntensor.steptol"></a>`stepTol` | `real` |  |
| <a name="fld-owlqntensor.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-conjugategradienttensor"></a>`conjugateGradientTensor`

```sml
val conjugateGradientTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  gradTol : real,
  maxIter : int
} -> tensor_opt_result
```

`conjugateGradientTensor spec` minimizes `objective` via Polak-Ribiere+ CG over unboxed [`Tensor.f64`](../../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`OptimizationError`](#exn-optimizationerror) on empty initial tensor, invalid parameters, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conjugategradienttensor.objective"></a>`objective` | `Tensor.f64 -> real` |  |
| <a name="fld-conjugategradienttensor.grad"></a>`grad` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-conjugategradienttensor.initial"></a>`initial` | `Tensor.f64` |  |
| <a name="fld-conjugategradienttensor.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-conjugategradienttensor.maxiter"></a>`maxIter` | `int` |  |

---

<sub>Generated by runedoc from lib/math/float/optimize\_sig.sml; do not edit.</sub>
