# signature OPT_QP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_QP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_qp\_sig.sml](../../../../../lib/math/opt/opt_qp_sig.sml) |

## Synopsis

```sml
signature OPT_QP
structure OptQp :> OPT_QP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptQp`](../str/OptQp.md) | Convex and indefinite quadratic programming (QP) solvers and constrained linear least-squares solvers: null-space active-set QP, sparse Mehrotra primal-dual QP IPM, OSQP-style ADMM, Lawson-Hanson NNLS, Stark-Parker BVLS, and equality/inequality constrained LSEI. | [lib/math/opt/opt\_qp.sml](../../../../../lib/math/opt/opt_qp.sml) |

Convex and indefinite quadratic programming (QP) solvers and constrained
linear least-squares solvers: null-space active-set QP over [`Lapack`](../../../tensor/str/Lapack.md),
sparse Mehrotra primal-dual QP IPM over [`SparseLdlt`](../../../sparse/str/SparseLdlt.md), OSQP-style ADMM for
large-scale sparse convex QPs, Lawson-Hanson NNLS, Stark-Parker BVLS, and
equality/inequality constrained LSEI.

**Equivalents** NAG Mark 31.1 `E04` (`e04nf`/`e04nk` QP, `e04nc` constrained
linear least squares, `e04nq` sparse QP); `OSQP`; `qpOASES`; SciPy
`scipy.optimize.nnls` / `lsq_linear`.

## Interface

<pre>
signature OPT_QP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-method">method</a> =
      <a href="#con-activeset">ActiveSet</a>
    | <a href="#con-ipm">Ipm</a>
    | <a href="#con-admm">Admm</a>
    | <a href="#con-auto">Auto</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.h">h</a> : SparseMat.f64,
    <a href="#fld-problem.c">c</a> : RealVector.vector,
    <a href="#fld-problem.objoffset">objOffset</a> : real,
    <a href="#fld-problem.a">a</a> : SparseMat.f64,
    <a href="#fld-problem.rowlower">rowLower</a> : RealVector.vector,
    <a href="#fld-problem.rowupper">rowUpper</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolopt">tolOpt</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.rho">rho</a> : real,
    <a href="#fld-options.alpha">alpha</a> : real,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.y">y</a> : RealVector.vector,
    <a href="#fld-solution.z">z</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-lsq_solution">lsq_solution</a> = {
    <a href="#fld-lsq_solution.status">status</a> : status,
    <a href="#fld-lsq_solution.x">x</a> : RealVector.vector,
    <a href="#fld-lsq_solution.dual">dual</a> : RealVector.vector,
    <a href="#fld-lsq_solution.residualnorm">residualNorm</a> : real,
    <a href="#fld-lsq_solution.iterations">iterations</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-nnls">nnls</a> : {
    <a href="#fld-nnls.a">a</a> : Tensor.f64,
    <a href="#fld-nnls.b">b</a> : RealVector.vector,
    <a href="#fld-nnls.tol">tol</a> : real option,
    <a href="#fld-nnls.maxiter">maxIter</a> : int option,
    <a href="#fld-nnls.limits">limits</a> : OptLimits.t option
  } -&gt; lsq_solution
  val <a href="#val-bvls">bvls</a> : {
    <a href="#fld-bvls.a">a</a> : Tensor.f64,
    <a href="#fld-bvls.b">b</a> : RealVector.vector,
    <a href="#fld-bvls.lower">lower</a> : RealVector.vector,
    <a href="#fld-bvls.upper">upper</a> : RealVector.vector,
    <a href="#fld-bvls.tol">tol</a> : real option,
    <a href="#fld-bvls.maxiter">maxIter</a> : int option,
    <a href="#fld-bvls.limits">limits</a> : OptLimits.t option
  } -&gt; lsq_solution
  val <a href="#val-lsei">lsei</a> : {
    <a href="#fld-lsei.c">c</a> : Tensor.f64,
    <a href="#fld-lsei.d">d</a> : RealVector.vector,
    <a href="#fld-lsei.e">e</a> : Tensor.f64,
    <a href="#fld-lsei.f">f</a> : RealVector.vector,
    <a href="#fld-lsei.g">g</a> : Tensor.f64,
    <a href="#fld-lsei.h">h</a> : RealVector.vector,
    <a href="#fld-lsei.tol">tol</a> : real option,
    <a href="#fld-lsei.maxiter">maxIter</a> : int option,
    <a href="#fld-lsei.limits">limits</a> : OptLimits.t option
  } -&gt; lsq_solution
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

Optimization sense shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-method"></a>`method`

```sml
datatype method =
    ActiveSet
  | Ipm
  | Admm
  | Auto
```

Quadratic programming algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-activeset"></a>`ActiveSet` |  | Null-space active-set QP supporting convex and indefinite Hessians. |
| <a name="con-ipm"></a>`Ipm` |  | Sparse Mehrotra predictor-corrector primal-dual IPM over `SparseLdlt`. |
| <a name="con-admm"></a>`Admm` |  | OSQP-style over-relaxed ADMM over `SparseLdlt` for sparse convex QPs. |
| <a name="con-auto"></a>`Auto` |  | Automatically selects [`ActiveSet`](#con-activeset), [`Ipm`](#con-ipm), or [`Admm`](#con-admm) by size and sparsity. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  h : SparseMat.f64,
  c : RealVector.vector,
  objOffset : real,
  a : SparseMat.f64,
  rowLower : RealVector.vector,
  rowUpper : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
}
```

Two-sided bounded QP: `sense (0.5 x^T H x + c^T x + objOffset)` s.t. `rowLower <= A x <= rowUpper`, `colLower <= x <= colUpper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.h"></a>`h` | `SparseMat.f64` | Symmetric `[n, n]` quadratic Hessian matrix `H`. |
| <a name="fld-problem.c"></a>`c` | `RealVector.vector` | Linear objective coefficients of length `n`. |
| <a name="fld-problem.objoffset"></a>`objOffset` | `real` | Constant additive objective term. |
| <a name="fld-problem.a"></a>`a` | `SparseMat.f64` | Sparse `[m, n]` linear constraint matrix. |
| <a name="fld-problem.rowlower"></a>`rowLower` | `RealVector.vector` | Row lower bounds of length `m`. |
| <a name="fld-problem.rowupper"></a>`rowUpper` | `RealVector.vector` | Row upper bounds of length `m`. |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  tolFeas : real,
  tolOpt : real,
  tolGap : real,
  maxIter : int,
  rho : real,
  alpha : real,
  limits : OptLimits.t
}
```

Configuration options for QP solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Algorithm selector ([`ActiveSet`](#con-activeset), [`Ipm`](#con-ipm), [`Admm`](#con-admm), or [`Auto`](#con-auto)). |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolopt"></a>`tolOpt` | `real` | Dual KKT stationarity tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative duality gap tolerance (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum iterations (`> 0`). |
| <a name="fld-options.rho"></a>`rho` | `real` | Initial ADMM penalty parameter (`> 0.0`). |
| <a name="fld-options.alpha"></a>`alpha` | `real` | ADMM over-relaxation parameter in `(0.0, 2.0)`. |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, and iteration limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  z : RealVector.vector,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int
}
```

Primal-dual QP solution record with KKT residuals.

For `Minimize`, KKT stationarity satisfies `H x + c - A^T y - z = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Objective value `0.5 x^T H x + c^T x + objOffset` at `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Optimal primal vector of length `n`. |
| <a name="fld-solution.y"></a>`y` | `RealVector.vector` | Row Lagrange multipliers of length `m`. |
| <a name="fld-solution.z"></a>`z` | `RealVector.vector` | Variable bound multipliers of length `n`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum primal constraint or bound violation. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Maximum KKT stationarity residual `\|\|H x + c - A^T y - z\|\|_inf`. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Complementarity / duality gap measure. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total iterations performed. |

### <a name="type-lsq_solution"></a>`lsq_solution`

```sml
type lsq_solution = {
  status : status,
  x : RealVector.vector,
  dual : RealVector.vector,
  residualNorm : real,
  iterations : int
}
```

Constrained linear least-squares solution returned by [`nnls`](#val-nnls), [`bvls`](#val-bvls), and [`lsei`](#val-lsei).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lsq_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-lsq_solution.x"></a>`x` | `RealVector.vector` | Optimal least-squares parameter vector of length `n`. |
| <a name="fld-lsq_solution.dual"></a>`dual` | `RealVector.vector` | Bound gradient / multiplier vector `A^T (A x - b)` of length `n`. |
| <a name="fld-lsq_solution.residualnorm"></a>`residualNorm` | `real` | Euclidean residual norm `\|\|A x - b\|\|_2`. |
| <a name="fld-lsq_solution.iterations"></a>`iterations` | `int` | Total active-set iterations performed. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default QP options ([`Auto`](#con-auto), tolerances `1e~8`, `maxIter = 2000`, `rho = 0.1`, `alpha = 1.6`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves sparse or dense quadratic program `prob` under options `opts`.

**Equivalents** NAG `e04nf` / `e04nk` / `e04nq`; `OSQP`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
`NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`).

### <a name="val-nnls"></a>`nnls`

```sml
val nnls : {
  a : Tensor.f64,
  b : RealVector.vector,
  tol : real option,
  maxIter : int option,
  limits : OptLimits.t option
} -> lsq_solution
```

`nnls spec` solves non-negative least squares `min 0.5 ||A x - b||_2^2` s.t. `x >= 0` via Lawson-Hanson.

**Equivalents** SciPy `scipy.optimize.nnls`; Lawson &amp; Hanson (1974) Chapter 23.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, non-finite inputs, options, or limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nnls.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-nnls.b"></a>`b` | `RealVector.vector` |  |
| <a name="fld-nnls.tol"></a>`tol` | `real option` |  |
| <a name="fld-nnls.maxiter"></a>`maxIter` | `int option` |  |
| <a name="fld-nnls.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-bvls"></a>`bvls`

```sml
val bvls : {
  a : Tensor.f64,
  b : RealVector.vector,
  lower : RealVector.vector,
  upper : RealVector.vector,
  tol : real option,
  maxIter : int option,
  limits : OptLimits.t option
} -> lsq_solution
```

`bvls spec` solves bounded-variable least squares `min 0.5 ||A x - b||_2^2` s.t. `lower <= x <= upper` via Stark-Parker.

**Equivalents** NAG `e04nc`; SciPy `scipy.optimize.lsq_linear`; Stark &amp; Parker (1995).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, bounds, non-finite inputs, or limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bvls.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-bvls.b"></a>`b` | `RealVector.vector` |  |
| <a name="fld-bvls.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-bvls.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-bvls.tol"></a>`tol` | `real option` |  |
| <a name="fld-bvls.maxiter"></a>`maxIter` | `int option` |  |
| <a name="fld-bvls.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-lsei"></a>`lsei`

```sml
val lsei : {
  c : Tensor.f64,
  d : RealVector.vector,
  e : Tensor.f64,
  f : RealVector.vector,
  g : Tensor.f64,
  h : RealVector.vector,
  tol : real option,
  maxIter : int option,
  limits : OptLimits.t option
} -> lsq_solution
```

`lsei spec` solves `min 0.5 ||C x - d||_2^2` subject to `E x = f` and `G x >= h`.

**Equivalents** NAG `e04nc`; Lawson &amp; Hanson (1974) `LSEI`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, non-finite inputs, or limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lsei.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-lsei.d"></a>`d` | `RealVector.vector` |  |
| <a name="fld-lsei.e"></a>`e` | `Tensor.f64` |  |
| <a name="fld-lsei.f"></a>`f` | `RealVector.vector` |  |
| <a name="fld-lsei.g"></a>`g` | `Tensor.f64` |  |
| <a name="fld-lsei.h"></a>`h` | `RealVector.vector` |  |
| <a name="fld-lsei.tol"></a>`tol` | `real option` |  |
| <a name="fld-lsei.maxiter"></a>`maxIter` | `int option` |  |
| <a name="fld-lsei.limits"></a>`limits` | `OptLimits.t option` |  |

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_LP`](../sig/OPT_LP.md), `SPARSE_LDLT`, `LAPACK`

---

<sub>Generated by runedoc from lib/math/opt/opt\_qp\_sig.sml; do not edit.</sub>
