# signature OPT_NLS

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_NLS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_nls\_sig.sml](../../../../../lib/math/opt/opt_nls_sig.sml) |

## Synopsis

```sml
signature OPT_NLS
structure OptNls :> OPT_NLS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptNls`](../str/OptNls.md) | Bound-constrained nonlinear least squares (TRF Coleman-Li &amp; Dogbox, `e04gg`) and general constrained robust data fitting ([`L2`](#con-l2), [`L1`](#con-l1), [`LInf`](#con-linf), [`Huber`](#con-huber), [`SoftL1`](#con-softl1), [`Cauchy`](#con-cauchy), [`Arctan`](#con-arctan), [`ElasticNet`](#con-elasticnet), `e04gn`). | [lib/math/opt/opt\_nls.sml](../../../../../lib/math/opt/opt_nls.sml) |

Bound-constrained nonlinear least squares ([`bxnl`](#val-bxnl), `e04gg`: Trust-Region
Reflective Coleman-Li and Dogbox with dense, sparse, or graph-colored
Jacobians) and general constrained robust data fitting ([`dataFit`](#val-datafit), `e04gn`)
supporting [`L2`](#con-l2), [`L1`](#con-l1), [`LInf`](#con-linf), [`Huber`](#con-huber), [`SoftL1`](#con-softl1), [`Cauchy`](#con-cauchy), [`Arctan`](#con-arctan), and
[`ElasticNet`](#con-elasticnet) losses with box, linear, and nonlinear constraints.

**Equivalents** NAG Mark 31.1 `E04` (`e04gg` BXNL, `e04gn` robust data
fitting); SciPy `scipy.optimize.least_squares` (`trf`, `dogbox`).

## Interface

<pre>
signature OPT_NLS =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-method">method</a> =
      <a href="#con-trf">Trf</a>
    | <a href="#con-dogbox">Dogbox</a>
    | <a href="#con-auto">Auto</a>
  datatype <a href="#type-loss">loss</a> =
      <a href="#con-l2">L2</a>
    | <a href="#con-l1">L1</a>
    | <a href="#con-linf">LInf</a>
    | <a href="#con-huber">Huber</a> of real
    | <a href="#con-softl1">SoftL1</a> of real
    | <a href="#con-cauchy">Cauchy</a> of real
    | <a href="#con-arctan">Arctan</a> of real
    | <a href="#con-elasticnet">ElasticNet</a> of {<a href="#fld-elasticnet.l1">l1</a> : real, <a href="#fld-elasticnet.l2">l2</a> : real}
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.n">n</a> : int,
    <a href="#fld-problem.m">m</a> : int,
    <a href="#fld-problem.x0">x0</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-problem.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-problem.evaljac">evalJac</a> : (RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-problem.evaljacsparse">evalJacSparse</a> : (RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-problem.jacpattern">jacPattern</a> : (int * int) list option
  }
  type <a href="#type-data_fit_problem">data_fit_problem</a> = {
    <a href="#fld-data_fit_problem.n">n</a> : int,
    <a href="#fld-data_fit_problem.m">m</a> : int,
    <a href="#fld-data_fit_problem.x0">x0</a> : RealVector.vector,
    <a href="#fld-data_fit_problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-data_fit_problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-data_fit_problem.evalres">evalRes</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-data_fit_problem.evaljac">evalJac</a> : (RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-data_fit_problem.loss">loss</a> : loss,
    <a href="#fld-data_fit_problem.lina">linA</a> : SparseMat.f64 option,
    <a href="#fld-data_fit_problem.linlower">linLower</a> : RealVector.vector option,
    <a href="#fld-data_fit_problem.linupper">linUpper</a> : RealVector.vector option,
    <a href="#fld-data_fit_problem.mcon">mCon</a> : int,
    <a href="#fld-data_fit_problem.conlower">conLower</a> : RealVector.vector,
    <a href="#fld-data_fit_problem.conupper">conUpper</a> : RealVector.vector,
    <a href="#fld-data_fit_problem.evalcon">evalCon</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-data_fit_problem.evalconjac">evalConJac</a> : (RealVector.vector -&gt; SparseMat.f64) option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.tolgrad">tolGrad</a> : real,
    <a href="#fld-options.tolstep">tolStep</a> : real,
    <a href="#fld-options.tolcost">tolCost</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.maxfuncevals">maxFuncEvals</a> : int,
    <a href="#fld-options.inittrustradius">initTrustRadius</a> : real,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.cost">cost</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-solution.gradnorm">gradNorm</a> : real,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.funcevals">funcEvals</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-bxnl">bxnl</a> : options -&gt; problem -&gt; solution
  val <a href="#val-datafit">dataFit</a> : options -&gt; data_fit_problem -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-method"></a>`method`

```sml
datatype method =
    Trf
  | Dogbox
  | Auto
```

Bound-constrained nonlinear least-squares algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trf"></a>`Trf` |  | Coleman-Li Trust-Region Reflective affine-scaling Gauss-Newton (`e04gg`). |
| <a name="con-dogbox"></a>`Dogbox` |  | Rectangular trust-region dogleg method. |
| <a name="con-auto"></a>`Auto` |  | Automatically selects [`Trf`](#con-trf) for general box-constrained NLLS. |

### <a name="type-loss"></a>`loss`

```sml
datatype loss =
    L2
  | L1
  | LInf
  | Huber of real
  | SoftL1 of real
  | Cauchy of real
  | Arctan of real
  | ElasticNet of {l1 : real, l2 : real}
```

Robust loss function and regularization selector for [`dataFit`](#val-datafit) (`e04gn`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-l2"></a>`L2` |  | Standard least squares `0.5 * sum r_i^2`. |
| <a name="con-l1"></a>`L1` |  | Exact robust L1 norm `sum \|r_i\|`. |
| <a name="con-linf"></a>`LInf` |  | Exact Chebyshev minimax norm `max_i \|r_i\|`. |
| <a name="con-huber"></a>`Huber` | `real` | Huber M-estimator with threshold `delta > 0`. |
| <a name="con-softl1"></a>`SoftL1` | `real` | Smooth L1 loss `c^2 * (sqrt(1 + (r/c)^2) - 1)` with scale `c > 0`. |
| <a name="con-cauchy"></a>`Cauchy` | `real` | Lorentzian / Cauchy loss `0.5 * c^2 * ln(1 + (r/c)^2)` with scale `c > 0`. |
| <a name="con-arctan"></a>`Arctan` | `real` | Redescending arctan loss `0.5 * c^2 * atan((r/c)^2)` with scale `c > 0`. |
| <a name="con-elasticnet"></a>`ElasticNet` | `{l1 : real, l2 : real}` | `0.5 * \|\|r\|\|_2^2 + l1 * \|\|x\|\|_1 + 0.5 * l2 * \|\|x\|\|_2^2`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elasticnet.l1"></a>`l1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-elasticnet.l2"></a>`l2` | `real` |  |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  n : int,
  m : int,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalRes : RealVector.vector -> RealVector.vector,
  evalJac : (RealVector.vector -> Tensor.f64) option,
  evalJacSparse : (RealVector.vector -> SparseMat.f64) option,
  jacPattern : (int * int) list option
}
```

Bound-constrained nonlinear least-squares problem `min 0.5 ||r(x)||_2^2` s.t. `colLower <= x <= colUpper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.n"></a>`n` | `int` | Number of parameters (`>= 0`). |
| <a name="fld-problem.m"></a>`m` | `int` | Number of residual components (`>= 0`). |
| <a name="fld-problem.x0"></a>`x0` | `RealVector.vector` | Initial parameter vector of length `n`. |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Parameter lower bounds of length `n`. |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Parameter upper bounds of length `n`. |
| <a name="fld-problem.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` | Residual vector callback `r(x)` of length `m`. |
| <a name="fld-problem.evaljac"></a>`evalJac` | `(RealVector.vector -> Tensor.f64) option` | Optional dense `[m, n]` Jacobian callback `J(x)`. |
| <a name="fld-problem.evaljacsparse"></a>`evalJacSparse` | `(RealVector.vector -> SparseMat.f64) option` | Optional sparse `[m, n]` Jacobian callback `J(x)`. |
| <a name="fld-problem.jacpattern"></a>`jacPattern` | `(int * int) list option` | Optional sparsity pattern for CPR colored FD Jacobian. |

### <a name="type-data_fit_problem"></a>`data_fit_problem`

```sml
type data_fit_problem = {
  n : int,
  m : int,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  evalRes : RealVector.vector -> RealVector.vector,
  evalJac : (RealVector.vector -> Tensor.f64) option,
  loss : loss,
  linA : SparseMat.f64 option,
  linLower : RealVector.vector option,
  linUpper : RealVector.vector option,
  mCon : int,
  conLower : RealVector.vector,
  conUpper : RealVector.vector,
  evalCon : (RealVector.vector -> RealVector.vector) option,
  evalConJac : (RealVector.vector -> SparseMat.f64) option
}
```

General constrained robust data-fitting problem (`e04gn`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-data_fit_problem.n"></a>`n` | `int` | Number of parameters (`>= 0`). |
| <a name="fld-data_fit_problem.m"></a>`m` | `int` | Number of residual observations (`>= 0`). |
| <a name="fld-data_fit_problem.x0"></a>`x0` | `RealVector.vector` | Initial parameter vector of length `n`. |
| <a name="fld-data_fit_problem.collower"></a>`colLower` | `RealVector.vector` | Parameter lower bounds of length `n`. |
| <a name="fld-data_fit_problem.colupper"></a>`colUpper` | `RealVector.vector` | Parameter upper bounds of length `n`. |
| <a name="fld-data_fit_problem.evalres"></a>`evalRes` | `RealVector.vector -> RealVector.vector` | Residual vector callback `r(x)` of length `m`. |
| <a name="fld-data_fit_problem.evaljac"></a>`evalJac` | `(RealVector.vector -> Tensor.f64) option` | Optional dense `[m, n]` Jacobian callback `J(x)`. |
| <a name="fld-data_fit_problem.loss"></a>`loss` | `loss` | Loss function ([`L2`](#con-l2), [`L1`](#con-l1), [`LInf`](#con-linf), [`Huber`](#con-huber), [`SoftL1`](#con-softl1), [`Cauchy`](#con-cauchy), [`Arctan`](#con-arctan), [`ElasticNet`](#con-elasticnet)). |
| <a name="fld-data_fit_problem.lina"></a>`linA` | `SparseMat.f64 option` | Optional `[mLin, n]` linear constraint matrix. |
| <a name="fld-data_fit_problem.linlower"></a>`linLower` | `RealVector.vector option` | Optional linear constraint lower bounds. |
| <a name="fld-data_fit_problem.linupper"></a>`linUpper` | `RealVector.vector option` | Optional linear constraint upper bounds. |
| <a name="fld-data_fit_problem.mcon"></a>`mCon` | `int` | Number of nonlinear constraints `c(x)` (`>= 0`). |
| <a name="fld-data_fit_problem.conlower"></a>`conLower` | `RealVector.vector` | Nonlinear constraint lower bounds of length `mCon`. |
| <a name="fld-data_fit_problem.conupper"></a>`conUpper` | `RealVector.vector` | Nonlinear constraint upper bounds of length `mCon`. |
| <a name="fld-data_fit_problem.evalcon"></a>`evalCon` | `(RealVector.vector -> RealVector.vector) option` | Optional nonlinear constraint map `c(x)`. |
| <a name="fld-data_fit_problem.evalconjac"></a>`evalConJac` | `(RealVector.vector -> SparseMat.f64) option` | Optional sparse `[mCon, n]` constraint Jacobian. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  tolGrad : real,
  tolStep : real,
  tolCost : real,
  maxIter : int,
  maxFuncEvals : int,
  initTrustRadius : real,
  limits : OptLimits.t
}
```

Configuration options for nonlinear least-squares and robust data-fitting solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Box-constrained NLLS engine ([`Trf`](#con-trf), [`Dogbox`](#con-dogbox), or [`Auto`](#con-auto)). |
| <a name="fld-options.tolgrad"></a>`tolGrad` | `real` | Projected / Coleman-Li gradient optimality tolerance (`> 0.0`). |
| <a name="fld-options.tolstep"></a>`tolStep` | `real` | Relative step-length convergence tolerance (`> 0.0`). |
| <a name="fld-options.tolcost"></a>`tolCost` | `real` | Relative cost-decrease convergence tolerance (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum trust-region or NLP iterations (`> 0`). |
| <a name="fld-options.maxfuncevals"></a>`maxFuncEvals` | `int` | Maximum residual evaluations (`> 0`). |
| <a name="fld-options.inittrustradius"></a>`initTrustRadius` | `real` | Initial trust-region radius (`> 0.0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, iteration, and evaluation limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  cost : real,
  x : RealVector.vector,
  residuals : RealVector.vector,
  gradNorm : real,
  primalRes : real,
  iterations : int,
  funcEvals : int
}
```

Solution record returned by [`bxnl`](#val-bxnl) and [`dataFit`](#val-datafit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.cost"></a>`cost` | `real` | Final scalar loss value at `x` (`0.5 * \|\|r\|\|_2^2` for [`L2`](#con-l2)). |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Optimal parameter vector of length `n`. |
| <a name="fld-solution.residuals"></a>`residuals` | `RealVector.vector` | Residual vector `r(x)` of length `m`. |
| <a name="fld-solution.gradnorm"></a>`gradNorm` | `real` | Final projected / scaled gradient infinity-norm optimality measure. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum bound or general constraint violation. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total iterations performed. |
| <a name="fld-solution.funcevals"></a>`funcEvals` | `int` | Total residual evaluations performed. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default NLLS options ([`Auto`](#con-auto), tolerances `1e~8`, `maxIter = 500`, `maxFuncEvals = 10000`, `initTrustRadius = 1.0`).

### <a name="val-bxnl"></a>`bxnl`

```sml
val bxnl : options -> problem -> solution
```

`bxnl opts prob` solves bound-constrained nonlinear least squares `prob` via TRF or Dogbox.

**Equivalents** NAG `e04gg` (`nag_opt_handle_solve_bxnl`); SciPy `scipy.optimize.least_squares`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-datafit"></a>`dataFit`

```sml
val dataFit : options -> data_fit_problem -> solution
```

`dataFit opts prob` solves general constrained robust data fitting `prob` under the configured loss.

**Equivalents** NAG `e04gn` (`nag_opt_handle_solve_nldf`); SciPy `scipy.optimize.least_squares(loss=...)`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_NLP`](../sig/OPT_NLP.md), [`OPT_AUTOGRAD`](../sig/OPT_AUTOGRAD.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_nls\_sig.sml; do not edit.</sub>
