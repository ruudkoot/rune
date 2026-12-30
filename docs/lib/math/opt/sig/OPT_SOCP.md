# signature OPT_SOCP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_SOCP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_socp\_sig.sml](../../../../../lib/math/opt/opt_socp_sig.sml) |

## Synopsis

```sml
signature OPT_SOCP
structure OptSocp :> OPT_SOCP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptSocp`](../str/OptSocp.md) | Sparse second-order cone programming (SOCP) and convex QCQP solver via Homogeneous Self-Dual Embedding (HSDE) primal-dual interior-point method with Nesterov-Todd scaling over `SparseLdlt`. | [lib/math/opt/opt\_socp.sml](../../../../../lib/math/opt/opt_socp.sml) |

Sparse second-order cone programming (SOCP) and convex quadratically
constrained quadratic programming (QCQP) solver using a homogeneous
self-dual embedding (HSDE) primal-dual interior-point method with
Nesterov-Todd scaling over [`SparseLdlt`](../../../sparse/str/SparseLdlt.md).

Supports zero (equality) cones, nonnegative orthants, standard Lorentz
second-order cones `Q_k`, and rotated quadratic cones `Q_k^r`, with exact
primal/dual infeasibility certificates and epigraph/SOC QCQP lifting.

**Equivalents** NAG Mark 31.1 `E04` (`e04pt` SOCP/QCQP); `ECOS`; `Clarabel`;
`CVXOPT` cone programming.

## Interface

<pre>
signature OPT_SOCP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-cone">cone</a> =
      <a href="#con-zero">Zero</a> of int
    | <a href="#con-nonneg">NonNeg</a> of int
    | <a href="#con-soc">Soc</a> of int
    | <a href="#con-rotatedsoc">RotatedSoc</a> of int
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.c">c</a> : RealVector.vector,
    <a href="#fld-problem.objoffset">objOffset</a> : real,
    <a href="#fld-problem.a">a</a> : SparseMat.f64 option,
    <a href="#fld-problem.b">b</a> : RealVector.vector option,
    <a href="#fld-problem.g">g</a> : SparseMat.f64,
    <a href="#fld-problem.h">h</a> : RealVector.vector,
    <a href="#fld-problem.cones">cones</a> : cone list
  }
  type <a href="#type-quad_ineq">quad_ineq</a> = {
    <a href="#fld-quad_ineq.p">p</a> : SparseMat.f64,
    <a href="#fld-quad_ineq.q">q</a> : RealVector.vector,
    <a href="#fld-quad_ineq.r">r</a> : real
  }
  type <a href="#type-qcqp_problem">qcqp_problem</a> = {
    <a href="#fld-qcqp_problem.sense">sense</a> : sense,
    <a href="#fld-qcqp_problem.p0">p0</a> : SparseMat.f64 option,
    <a href="#fld-qcqp_problem.c">c</a> : RealVector.vector,
    <a href="#fld-qcqp_problem.objoffset">objOffset</a> : real,
    <a href="#fld-qcqp_problem.quadcons">quadCons</a> : quad_ineq list,
    <a href="#fld-qcqp_problem.a">a</a> : SparseMat.f64 option,
    <a href="#fld-qcqp_problem.rowlower">rowLower</a> : RealVector.vector option,
    <a href="#fld-qcqp_problem.rowupper">rowUpper</a> : RealVector.vector option,
    <a href="#fld-qcqp_problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-qcqp_problem.colupper">colUpper</a> : RealVector.vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.tolinfeas">tolInfeas</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.dualobjval">dualObjVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.y">y</a> : RealVector.vector,
    <a href="#fld-solution.z">z</a> : RealVector.vector,
    <a href="#fld-solution.s">s</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.infeasiblecert">infeasibleCert</a> : RealVector.vector option,
    <a href="#fld-solution.unboundedcert">unboundedCert</a> : RealVector.vector option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solveqcqp">solveQcqp</a> : options -&gt; qcqp_problem -&gt; solution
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

### <a name="type-cone"></a>`cone`

```sml
datatype cone =
    Zero of int
  | NonNeg of int
  | Soc of int
  | RotatedSoc of int
```

Elementary symmetric cone block specification in `K = K_1 x ... x K_B`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zero"></a>`Zero` | `int` | Equality cone `{0}^k` (`k >= 1`). |
| <a name="con-nonneg"></a>`NonNeg` | `int` | Nonnegative orthant `R_+^k` (`k >= 1`). |
| <a name="con-soc"></a>`Soc` | `int` | Second-order cone `{(t, u) in R x R^{k-1} : t >= \|\|u\|\|_2}` (`k >= 2`). |
| <a name="con-rotatedsoc"></a>`RotatedSoc` | `int` | Rotated quadratic cone `{(u, v, w) : u >= 0, v >= 0, 2 u v >= \|\|w\|\|_2^2}` (`k >= 3`). |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  c : RealVector.vector,
  objOffset : real,
  a : SparseMat.f64 option,
  b : RealVector.vector option,
  g : SparseMat.f64,
  h : RealVector.vector,
  cones : cone list
}
```

Standard conic SOCP: `sense (c^T x + objOffset)` s.t. `A x = b`, `G x + s = h`, `s in K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.c"></a>`c` | `RealVector.vector` | Objective vector of length `n`. |
| <a name="fld-problem.objoffset"></a>`objOffset` | `real` | Constant additive objective offset. |
| <a name="fld-problem.a"></a>`a` | `SparseMat.f64 option` | Optional `[p, n]` linear equality matrix `A`. |
| <a name="fld-problem.b"></a>`b` | `RealVector.vector option` | Optional equality RHS vector `b` of length `p`. |
| <a name="fld-problem.g"></a>`g` | `SparseMat.f64` | Conic constraint matrix `G` of shape `[m, n]`. |
| <a name="fld-problem.h"></a>`h` | `RealVector.vector` | Conic RHS vector `h` of length `m` matching `sum(dim cones)`. |
| <a name="fld-problem.cones"></a>`cones` | `cone list` | Ordered cone partition summing to `m`. |

### <a name="type-quad_ineq"></a>`quad_ineq`

```sml
type quad_ineq = {
  p : SparseMat.f64,
  q : RealVector.vector,
  r : real
}
```

Convex quadratic constraint `0.5 x^T P x + q^T x + r <= 0` with PSD `P`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_ineq.p"></a>`p` | `SparseMat.f64` | Symmetric PSD `[n, n]` quadratic matrix. |
| <a name="fld-quad_ineq.q"></a>`q` | `RealVector.vector` | Linear coefficient vector of length `n`. |
| <a name="fld-quad_ineq.r"></a>`r` | `real` | Scalar constant term. |

### <a name="type-qcqp_problem"></a>`qcqp_problem`

```sml
type qcqp_problem = {
  sense : sense,
  p0 : SparseMat.f64 option,
  c : RealVector.vector,
  objOffset : real,
  quadCons : quad_ineq list,
  a : SparseMat.f64 option,
  rowLower : RealVector.vector option,
  rowUpper : RealVector.vector option,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
}
```

Convex QCQP specification lifted automatically to an exact rotated-SOCP.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qcqp_problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-qcqp_problem.p0"></a>`p0` | `SparseMat.f64 option` | Optional symmetric PSD `[n, n]` objective Hessian `P_0`. |
| <a name="fld-qcqp_problem.c"></a>`c` | `RealVector.vector` | Linear objective vector of length `n`. |
| <a name="fld-qcqp_problem.objoffset"></a>`objOffset` | `real` | Constant additive objective offset. |
| <a name="fld-qcqp_problem.quadcons"></a>`quadCons` | `quad_ineq list` | List of convex quadratic inequality constraints. |
| <a name="fld-qcqp_problem.a"></a>`a` | `SparseMat.f64 option` | Optional `[m, n]` linear constraint matrix `A`. |
| <a name="fld-qcqp_problem.rowlower"></a>`rowLower` | `RealVector.vector option` | Optional row lower bounds of length `m`. |
| <a name="fld-qcqp_problem.rowupper"></a>`rowUpper` | `RealVector.vector option` | Optional row upper bounds of length `m`. |
| <a name="fld-qcqp_problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-qcqp_problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  tolFeas : real,
  tolGap : real,
  tolInfeas : real,
  maxIter : int,
  limits : OptLimits.t
}
```

Configuration options for the HSDE Nesterov-Todd SOCP interior-point solver.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal and dual residual tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative duality gap tolerance (`> 0.0`). |
| <a name="fld-options.tolinfeas"></a>`tolInfeas` | `real` | Certificate tolerance for primal/dual infeasibility (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum interior-point iterations (`> 0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, and iteration limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  dualObjVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  z : RealVector.vector,
  s : RealVector.vector,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int,
  infeasibleCert : RealVector.vector option,
  unboundedCert : RealVector.vector option
}
```

Complete conic primal-dual solution with strong-duality diagnostics and certificates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Primal objective value `c^T x + objOffset`. |
| <a name="fld-solution.dualobjval"></a>`dualObjVal` | `real` | Dual objective value `-b^T y - h^T z + objOffset` (for `Minimize`). |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Primal decision vector of length `n`. |
| <a name="fld-solution.y"></a>`y` | `RealVector.vector` | Equality constraint dual vector of length `p`. |
| <a name="fld-solution.z"></a>`z` | `RealVector.vector` | Conic dual vector `z in K` of length `m`. |
| <a name="fld-solution.s"></a>`s` | `RealVector.vector` | Conic slack vector `s = h - G x in K` of length `m`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Relative primal feasibility residual. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Relative dual stationarity residual. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Relative primal-dual objective gap. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total interior-point iterations performed. |
| <a name="fld-solution.infeasiblecert"></a>`infeasibleCert` | `RealVector.vector option` | Dual Farkas certificate `z` when `Infeasible`. |
| <a name="fld-solution.unboundedcert"></a>`unboundedCert` | `RealVector.vector option` | Primal recession certificate `x` when `Unbounded`. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default SOCP options (`tolFeas = 1e~8`, `tolGap = 1e~8`, `tolInfeas = 1e~8`, `maxIter = 150`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves sparse conic SOCP `prob` via homogeneous self-dual Nesterov-Todd IPM.

**Equivalents** NAG `e04pt`; `ECOS`; `Clarabel`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-solveqcqp"></a>`solveQcqp`

```sml
val solveQcqp : options -> qcqp_problem -> solution
```

`solveQcqp opts prob` lifts convex QCQP `prob` into an exact SOCP and solves it via [`solve`](#val-solve).

Verifies positive semidefiniteness of `p0` and every quadratic constraint matrix via symmetric eigendecomposition.

**Equivalents** NAG `e04pt`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`NonConvexProblem`, `InvalidConfig`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_LP`](../sig/OPT_LP.md), [`OPT_QP`](../sig/OPT_QP.md), `SPARSE_LDLT`

---

<sub>Generated by runedoc from lib/math/opt/opt\_socp\_sig.sml; do not edit.</sub>
