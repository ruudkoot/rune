# signature OPTIMIZE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **OPTIMIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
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

Zero-tensor 1D root-finding, bounded 1D scalar minimization, and multivariate
nonlinear optimization over [`real`](../../../basis/sig/REAL.md#val-fromint) and `real vector`, unified on [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error).

**Equivalents** SciPy `scipy.optimize` (`brentq`, `minimize_scalar`, `least_squares`,
`minimize`); GSL `gsl_root` / `gsl_min` / `gsl_multimin`; R `uniroot`, `optimize`, `optim`.

## Interface

<pre>
signature OPTIMIZE =
sig
  type <a href="#type-root_result">root_result</a> = {
    <a href="#fld-root_result.root">root</a> : real,
    <a href="#fld-root_result.value">value</a> : real,
    <a href="#fld-root_result.iterations">iterations</a> : int,
    <a href="#fld-root_result.converged">converged</a> : bool
  }
  type <a href="#type-min1d_result">min1d_result</a> = {
    <a href="#fld-min1d_result.argmin">argMin</a> : real,
    <a href="#fld-min1d_result.value">value</a> : real,
    <a href="#fld-min1d_result.iterations">iterations</a> : int,
    <a href="#fld-min1d_result.converged">converged</a> : bool
  }
  type <a href="#type-opt_result">opt_result</a> = {
    <a href="#fld-opt_result.params">params</a> : real vector,
    <a href="#fld-opt_result.objective">objective</a> : real,
    <a href="#fld-opt_result.iterations">iterations</a> : int,
    <a href="#fld-opt_result.converged">converged</a> : bool
  }
  val <a href="#val-brent">brent</a> : {
    <a href="#fld-brent.f">f</a> : real -&gt; real,
    <a href="#fld-brent.a">a</a> : real,
    <a href="#fld-brent.b">b</a> : real,
    <a href="#fld-brent.tol">tol</a> : real,
    <a href="#fld-brent.maxiter">maxIter</a> : int
  } -&gt; root_result
  val <a href="#val-brentmin">brentMin</a> : {
    <a href="#fld-brentmin.f">f</a> : real -&gt; real,
    <a href="#fld-brentmin.a">a</a> : real,
    <a href="#fld-brentmin.b">b</a> : real,
    <a href="#fld-brentmin.tol">tol</a> : real,
    <a href="#fld-brentmin.maxiter">maxIter</a> : int
  } -&gt; min1d_result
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
end
</pre>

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

### <a name="type-min1d_result"></a>`min1d_result`

```sml
type min1d_result = {
  argMin : real,
  value : real,
  iterations : int,
  converged : bool
}
```

Result of a safeguarded 1D bounded scalar minimization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-min1d_result.argmin"></a>`argMin` | `real` |  |
| <a name="fld-min1d_result.value"></a>`value` | `real` |  |
| <a name="fld-min1d_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-min1d_result.converged"></a>`converged` | `bool` |  |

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

`brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` using Brent's method.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `f a` and `f b` do not bracket a root or return non-finite values.

**Example** `Real.abs (#root (brent {f = fn x => x * x - 2.0, a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}) - Math.sqrt 2.0) < 1.0e~11`

**Equivalents** SciPy `scipy.optimize.brentq`; R `uniroot`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brent.f"></a>`f` | `real -> real` |  |
| <a name="fld-brent.a"></a>`a` | `real` |  |
| <a name="fld-brent.b"></a>`b` | `real` |  |
| <a name="fld-brent.tol"></a>`tol` | `real` |  |
| <a name="fld-brent.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-brentmin"></a>`brentMin`

```sml
val brentMin : {
  f : real -> real,
  a : real,
  b : real,
  tol : real,
  maxIter : int
} -> min1d_result
```

`brentMin spec` minimizes scalar `f` on closed interval `[a, b]` using Brent's golden-section / parabolic interpolation method (Brent 1973, Ch. 5).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a >= b`, `tol <= 0.0`, `maxIter <= 0`, or `f` returns non-finite values.

**Example** `let val r = brentMin {f = fn x => (x - 1.5) * (x - 1.5), a = 0.0, b = 3.0, tol = 1.0e~12, maxIter = 100} in #converged r andalso Real.abs (#argMin r - 1.5) < 1.0e~10 end`

**Equivalents** SciPy `scipy.optimize.minimize_scalar(method="bounded")`; R `optimize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brentmin.f"></a>`f` | `real -> real` |  |
| <a name="fld-brentmin.a"></a>`a` | `real` |  |
| <a name="fld-brentmin.b"></a>`b` | `real` |  |
| <a name="fld-brentmin.tol"></a>`tol` | `real` |  |
| <a name="fld-brentmin.maxiter"></a>`maxIter` | `int` |  |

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on empty initial vector, inconsistent residual lengths, or non-finite residual evaluations.

**Equivalents** SciPy `scipy.optimize.least_squares(method="lm")`; MINPACK `lmdif`.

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on empty initial vector, mismatched `step` length, or non-finite objective evaluations.

**Equivalents** SciPy `scipy.optimize.minimize(method="Nelder-Mead")`; R `optim(method="Nelder-Mead")`.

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

**Example** `#converged (lbfgs {objective = fn v => let val x = Vector.sub (v, 0) - 2.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) - 2.0)], initial = Vector.fromList [0.0], historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 50})`

**Equivalents** SciPy `scipy.optimize.minimize(method="L-BFGS-B")`; Nocedal-Wright `L-BFGS`.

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

**Example** `#converged (conjugateGradient {objective = fn v => let val x = Vector.sub (v, 0) + 1.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) + 1.0)], initial = Vector.fromList [3.0], gradTol = 1.0e~10, maxIter = 50})`

**Equivalents** SciPy `scipy.optimize.minimize(method="CG")`.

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on invalid bounds, mismatched bound/gradient lengths, empty initial vector, or non-finite values.

**Equivalents** SciPy `scipy.optimize.minimize(method="L-BFGS-B")`.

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

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) on negative or mismatched `l1Weights`, invalid parameters, or non-finite values.

**Equivalents** Andrew-Gao (2007) OWL-QN; `liblbfgs` orthant-wise mode.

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

---

<sub>Generated by runedoc from lib/math/float/optimize\_sig.sml; do not edit.</sub>
