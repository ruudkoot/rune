# signature OPT_NLP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_NLP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_nlp\_sig.sml](../../../../../lib/math/opt/opt_nlp_sig.sml) |

## Synopsis

```sml
signature OPT_NLP
structure OptNlp :> OPT_NLP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptNlp`](../str/OptNlp.md) | Smooth nonlinear programming (NLP) solvers: IPOPT-class filter-line-search interior-point method over `SparseLdlt` with exact Sylvester inertia regularization, SNOPT-class active-set SQP over [`OptQp`](../str/OptQp.md), PHR augmented Lagrangian, Trust-Region Newton-CG (Steihaug-Toint) / SR1, and FOAS box-constrained L-BFGS-B. | [lib/math/opt/opt\_nlp.sml](../../../../../lib/math/opt/opt_nlp.sml) |

Smooth nonlinear programming (NLP) solvers supporting general equality,
inequality, linear, and box constraints:
\- IPOPT-class filter-line-search primal-dual interior-point method ([`Ipm`](#con-ipm))
  over [`SparseLdlt`](../../../sparse/str/SparseLdlt.md) with exact Sylvester inertia regularization,
  second-order corrections, and feasibility restoration,
\- SNOPT-class active-set sequential quadratic programming ([`Sqp`](#con-sqp)) with
  Powell-damped BFGS or exact Lagrangian Hessian, elastic-mode QP
  subproblems over [`OptQp`](../str/OptQp.md), and L1 merit line search,
\- Powell-Hestenes-Rockafellar augmented Lagrangian ([`Alm`](#con-alm)),
\- Trust-Region Newton-CG (Steihaug-Toint) and SR1 ([`TrustRegion`](#con-trustregion)), and
\- First-order active-set box-constrained L-BFGS-B ([`Foas`](#con-foas), `e04kf`).

Sign convention for `Minimize`: the Lagrangian is
`L(x, yCon, yLin, zLower, zUpper) = f(x) + yCon^T c(x) + yLin^T (A x) - zLower^T (x - colLower) + zUpper^T (colUpper - x)`
with `zLower >= 0`, `zUpper >= 0`, `y_i >= 0` at active upper bounds,
`y_i <= 0` at active lower bounds, and stationarity
`grad f(x) + J(x)^T yCon + A^T yLin - zLower + zUpper = 0`.

**Equivalents** NAG Mark 31.1 `E04` (`e04st` IPOPT, `e04sr`/`e04wd`/`e04uc`/
`e04uf` SQP, `e04kf` FOAS); `IPOPT`; `SNOPT`; SciPy
`scipy.optimize.minimize` (`trust-constr`, `SLSQP`, `L-BFGS-B`, `trust-ncg`).

## Interface

<pre>
signature OPT_NLP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-method">method</a> =
      <a href="#con-ipm">Ipm</a>
    | <a href="#con-sqp">Sqp</a>
    | <a href="#con-alm">Alm</a>
    | <a href="#con-trustregion">TrustRegion</a>
    | <a href="#con-foas">Foas</a>
    | <a href="#con-auto">Auto</a>
  datatype <a href="#type-hessian_mode">hessian_mode</a> =
      <a href="#con-exacthessian">ExactHessian</a>
    | <a href="#con-lbfgs">Lbfgs</a>
    | <a href="#con-sr1">Sr1</a>
    | <a href="#con-finitediff">FiniteDiff</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.n">n</a> : int,
    <a href="#fld-problem.m">m</a> : int,
    <a href="#fld-problem.x0">x0</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-problem.conlower">conLower</a> : RealVector.vector,
    <a href="#fld-problem.conupper">conUpper</a> : RealVector.vector,
    <a href="#fld-problem.evalobj">evalObj</a> : RealVector.vector -&gt; real,
    <a href="#fld-problem.evalgrad">evalGrad</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-problem.evalcon">evalCon</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-problem.evaljac">evalJac</a> : (RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-problem.evalhesslag">evalHessLag</a> : (RealVector.vector * real * RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-problem.lina">linA</a> : SparseMat.f64 option,
    <a href="#fld-problem.linlower">linLower</a> : RealVector.vector option,
    <a href="#fld-problem.linupper">linUpper</a> : RealVector.vector option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.hessianmode">hessianMode</a> : hessian_mode,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolopt">tolOpt</a> : real,
    <a href="#fld-options.tolcomp">tolComp</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-options.initmu">initMu</a> : real,
    <a href="#fld-options.inittrustradius">initTrustRadius</a> : real,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.ycon">yCon</a> : RealVector.vector,
    <a href="#fld-solution.ylin">yLin</a> : RealVector.vector,
    <a href="#fld-solution.zlower">zLower</a> : RealVector.vector,
    <a href="#fld-solution.zupper">zUpper</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.compres">compRes</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.funcevals">funcEvals</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-ipm">ipm</a> : options -&gt; problem -&gt; solution
  val <a href="#val-sqp">sqp</a> : options -&gt; problem -&gt; solution
  val <a href="#val-alm">alm</a> : options -&gt; problem -&gt; solution
  val <a href="#val-trustregion">trustRegion</a> : options -&gt; problem -&gt; solution
  val <a href="#val-foas">foas</a> : options -&gt; problem -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-method"></a>`method`

```sml
datatype method =
    Ipm
  | Sqp
  | Alm
  | TrustRegion
  | Foas
  | Auto
```

Nonlinear programming solver algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ipm"></a>`Ipm` |  | IPOPT-class filter-line-search primal-dual interior-point method over `SparseLdlt`. |
| <a name="con-sqp"></a>`Sqp` |  | SNOPT-class active-set sequential quadratic programming over [`OptQp`](../str/OptQp.md). |
| <a name="con-alm"></a>`Alm` |  | Powell-Hestenes-Rockafellar augmented Lagrangian with box-constrained subproblems. |
| <a name="con-trustregion"></a>`TrustRegion` |  | Trust-Region Newton-CG (Steihaug-Toint) and SR1 solver. |
| <a name="con-foas"></a>`Foas` |  | First-order active-set box-constrained solver (`e04kf`, L-BFGS-B). |
| <a name="con-auto"></a>`Auto` |  | Automatically selects [`Foas`](#con-foas), [`Ipm`](#con-ipm), or [`Sqp`](#con-sqp) based on problem structure. |

### <a name="type-hessian_mode"></a>`hessian_mode`

```sml
datatype hessian_mode =
    ExactHessian
  | Lbfgs
  | Sr1
  | FiniteDiff
```

Hessian approximation or exact Lagrangian Hessian mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exacthessian"></a>`ExactHessian` |  | Use analytic `evalHessLag` callback when provided, falling back to [`Lbfgs`](#con-lbfgs). |
| <a name="con-lbfgs"></a>`Lbfgs` |  | Powell-damped BFGS / limited-memory BFGS Hessian approximation. |
| <a name="con-sr1"></a>`Sr1` |  | Symmetric Rank-1 quasi-Newton approximation supporting negative curvature. |
| <a name="con-finitediff"></a>`FiniteDiff` |  | Central finite-difference approximation of the Lagrangian Hessian. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  n : int,
  m : int,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  conLower : RealVector.vector,
  conUpper : RealVector.vector,
  evalObj : RealVector.vector -> real,
  evalGrad : (RealVector.vector -> RealVector.vector) option,
  evalCon : (RealVector.vector -> RealVector.vector) option,
  evalJac : (RealVector.vector -> SparseMat.f64) option,
  evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
  linA : SparseMat.f64 option,
  linLower : RealVector.vector option,
  linUpper : RealVector.vector option
}
```

Smooth nonlinear programming problem specification.

`sense f(x)` subject to `conLower <= c(x) <= conUpper`,
`linLower <= linA x <= linUpper`, and `colLower <= x <= colUpper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.n"></a>`n` | `int` | Number of decision variables (`>= 0`). |
| <a name="fld-problem.m"></a>`m` | `int` | Number of nonlinear constraints `c(x)` (`>= 0`). |
| <a name="fld-problem.x0"></a>`x0` | `RealVector.vector` | Starting point of length `n`. |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |
| <a name="fld-problem.conlower"></a>`conLower` | `RealVector.vector` | Nonlinear constraint lower bounds of length `m`. |
| <a name="fld-problem.conupper"></a>`conUpper` | `RealVector.vector` | Nonlinear constraint upper bounds of length `m`. |
| <a name="fld-problem.evalobj"></a>`evalObj` | `RealVector.vector -> real` | Objective function `f(x)`. |
| <a name="fld-problem.evalgrad"></a>`evalGrad` | `(RealVector.vector -> RealVector.vector) option` | Optional analytic gradient `grad f(x)`. |
| <a name="fld-problem.evalcon"></a>`evalCon` | `(RealVector.vector -> RealVector.vector) option` | Nonlinear constraint map `c(x)` (required when `m > 0`). |
| <a name="fld-problem.evaljac"></a>`evalJac` | `(RealVector.vector -> SparseMat.f64) option` | Optional sparse `[m, n]` Jacobian callback `J(x)`. |
| <a name="fld-problem.evalhesslag"></a>`evalHessLag` | `(RealVector.vector * real * RealVector.vector -> SparseMat.f64) option` |  |
| <a name="fld-problem.lina"></a>`linA` | `SparseMat.f64 option` | Optional sparse `[n, n]` Hessian `sigma * H_f(x) + sum_i lam_i H_{c_i}(x)`.<br><br>Optional sparse `[mLin, n]` linear constraint matrix. |
| <a name="fld-problem.linlower"></a>`linLower` | `RealVector.vector option` | Optional lower bounds of length `mLin` for `linA x`. |
| <a name="fld-problem.linupper"></a>`linUpper` | `RealVector.vector option` | Optional upper bounds of length `mLin` for `linA x`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  hessianMode : hessian_mode,
  tolFeas : real,
  tolOpt : real,
  tolComp : real,
  maxIter : int,
  maxFuncEvals : int,
  initMu : real,
  initTrustRadius : real,
  limits : OptLimits.t
}
```

Configuration options for nonlinear programming solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Solver engine ([`Ipm`](#con-ipm), [`Sqp`](#con-sqp), [`Alm`](#con-alm), [`TrustRegion`](#con-trustregion), [`Foas`](#con-foas), or [`Auto`](#con-auto)). |
| <a name="fld-options.hessianmode"></a>`hessianMode` | `hessian_mode` | Hessian computation strategy ([`ExactHessian`](#con-exacthessian), [`Lbfgs`](#con-lbfgs), [`Sr1`](#con-sr1), or [`FiniteDiff`](#con-finitediff)). |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal constraint/bound feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolopt"></a>`tolOpt` | `real` | KKT dual stationarity tolerance (`> 0.0`). |
| <a name="fld-options.tolcomp"></a>`tolComp` | `real` | KKT complementarity tolerance (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum major iterations (`> 0`). |
| <a name="fld-options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum objective/constraint evaluations (`> 0`). |
| <a name="fld-options.initmu"></a>`initMu` | `real` | Initial log-barrier parameter for [`Ipm`](#con-ipm) (`> 0.0`). |
| <a name="fld-options.inittrustradius"></a>`initTrustRadius` | `real` | Initial trust-region radius for [`TrustRegion`](#con-trustregion) (`> 0.0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, iteration, and evaluation limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  yCon : RealVector.vector,
  yLin : RealVector.vector,
  zLower : RealVector.vector,
  zUpper : RealVector.vector,
  primalRes : real,
  dualRes : real,
  compRes : real,
  iterations : int,
  funcEvals : int
}
```

Primal-dual NLP solution record with exact KKT stationarity and complementarity diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination outcome. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Objective value `f(x)` at returned iterate `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Decision vector of length `n`. |
| <a name="fld-solution.ycon"></a>`yCon` | `RealVector.vector` | Lagrange multipliers for nonlinear constraints `c(x)` (length `m`). |
| <a name="fld-solution.ylin"></a>`yLin` | `RealVector.vector` | Lagrange multipliers for linear constraints `linA x` (length `mLin`). |
| <a name="fld-solution.zlower"></a>`zLower` | `RealVector.vector` | Nonnegative lower-bound multipliers for `x >= colLower` (length `n`). |
| <a name="fld-solution.zupper"></a>`zUpper` | `RealVector.vector` | Nonnegative upper-bound multipliers for `x <= colUpper` (length `n`). |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum primal bound or constraint violation. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Maximum KKT stationarity residual `\|\|grad L\|\|_inf`. |
| <a name="fld-solution.compres"></a>`compRes` | `real` | Maximum KKT complementarity residual. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Major iterations performed. |
| <a name="fld-solution.funcevals"></a>`funcEvals` | `int` | Total objective function evaluations performed. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default NLP options ([`Auto`](#con-auto), [`ExactHessian`](#con-exacthessian), tolerances `1e~7`, `maxIter = 500`, `maxFuncEvals = 10000`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves nonlinear program `prob` using the engine selected in `opts`.

**Equivalents** NAG `e04st` / `e04sr` / `e04wd` / `e04uc` / `e04kf`; SciPy `scipy.optimize.minimize`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
`NonFiniteInput`, `UnsupportedProblemClass`, or `LimitExceeded`).

### <a name="val-ipm"></a>`ipm`

```sml
val ipm : options -> problem -> solution
```

`ipm opts prob` solves `prob` using the IPOPT-class filter-line-search interior-point method.

**Equivalents** NAG `e04st` (`nag_opt_handle_solve_ipopt`); `IPOPT`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

### <a name="val-sqp"></a>`sqp`

```sml
val sqp : options -> problem -> solution
```

`sqp opts prob` solves `prob` using SNOPT-class active-set sequential quadratic programming.

**Equivalents** NAG `e04sr` / `e04wd` / `e04uc` / `e04uf`; `SNOPT`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

### <a name="val-alm"></a>`alm`

```sml
val alm : options -> problem -> solution
```

`alm opts prob` solves `prob` using the Powell-Hestenes-Rockafellar augmented Lagrangian method.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

### <a name="val-trustregion"></a>`trustRegion`

```sml
val trustRegion : options -> problem -> solution
```

`trustRegion opts prob` solves `prob` using Trust-Region Newton-CG (Steihaug-Toint) or SR1.

**Equivalents** SciPy `scipy.optimize.minimize` (`trust-ncg` / `trust-exact`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

### <a name="val-foas"></a>`foas`

```sml
val foas : options -> problem -> solution
```

`foas opts prob` solves box-constrained `prob` using first-order active-set L-BFGS-B.

**Equivalents** NAG `e04kf` (`nag_opt_handle_solve_bounds_foas`); SciPy `L-BFGS-B`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`UnsupportedProblemClass` if general constraints are present, or validation errors).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_QP`](../sig/OPT_QP.md), [`OPT_AUTOGRAD`](../sig/OPT_AUTOGRAD.md), `SPARSE_LDLT`

---

<sub>Generated by runedoc from lib/math/opt/opt\_nlp\_sig.sml; do not edit.</sub>
