# signature BVP

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BVP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/bvp\_sig.sml](../../../../../lib/math/diffeq/bvp_sig.sml) |

## Synopsis

```sml
signature BVP
structure Bvp :> BVP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bvp`](../str/Bvp.md) | Two-point nonlinear boundary-value problem (BVP) solvers: Kierzenka-Shampine 4th- and 6th-order Lobatto IIIA collocation with adaptive mesh refinement and sparse ABD LU (`SparseLu`), Pereyra-Lentini finite differences with iterated deferred correction, and single/multiple shooting over [`Ivp`](../str/Ivp.md). | [lib/math/diffeq/bvp.sml](../../../../../lib/math/diffeq/bvp.sml) |

Two-point nonlinear boundary-value problem (BVP) solvers: Lobatto IIIA
collocation (`bvp4c`/6th-order), deferred-correction finite differences,
and single/multiple shooting.

Supports unknown scalar parameters `p`, sparse almost-block-diagonal LU
solves via [`SparseLu`](../../../sparse/str/SparseLu.md), continuous residual estimation, and adaptive mesh
refinement.

**Equivalents** NAG Mark 31.1 `D02` (`d02ga`, `d02gb`, `d02ha`, `d02tk`,
`d02tv`, `d02tz`); SciPy `scipy.integrate.solve_bvp`; MATLAB `bvp4c`/`bvp5c`.

## Contents

[Order, status, options, and solution types](#order-status-options-and-solution-types)

## Interface

<pre>
signature BVP =
sig
  datatype <a href="#type-collocation_order">collocation_order</a> =
      <a href="#con-order4">Order4</a>
    | <a href="#con-order6">Order6</a>
  datatype <a href="#type-status">status</a> =
      <a href="#con-converged">Converged</a>
    | <a href="#con-maxmeshnodesreached">MaxMeshNodesReached</a>
    | <a href="#con-maxiterreached">MaxIterReached</a>
    | <a href="#con-singularsystem">SingularSystem</a>
  type <a href="#type-jacobians">jacobians</a> = {
    <a href="#fld-jacobians.dfdy">dfdy</a> : (real * RealVector.vector * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-jacobians.dfdp">dfdp</a> : (real * RealVector.vector * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-jacobians.dbcdya">dbcdya</a> : (RealVector.vector * RealVector.vector * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-jacobians.dbcdyb">dbcdyb</a> : (RealVector.vector * RealVector.vector * RealVector.vector -&gt; Tensor.f64) option,
    <a href="#fld-jacobians.dbcdp">dbcdp</a> : (RealVector.vector * RealVector.vector * RealVector.vector -&gt; Tensor.f64) option
  }
  val <a href="#val-nojacobians">noJacobians</a> : jacobians
  type <a href="#type-collocate_options">collocate_options</a> = {
    <a href="#fld-collocate_options.order">order</a> : collocation_order,
    <a href="#fld-collocate_options.tol">tol</a> : real,
    <a href="#fld-collocate_options.bctol">bcTol</a> : real,
    <a href="#fld-collocate_options.maxmeshnodes">maxMeshNodes</a> : int,
    <a href="#fld-collocate_options.maxmeshiter">maxMeshIter</a> : int,
    <a href="#fld-collocate_options.maxnewtoniter">maxNewtonIter</a> : int,
    <a href="#fld-collocate_options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-fd_options">fd_options</a> = {
    <a href="#fld-fd_options.tol">tol</a> : real,
    <a href="#fld-fd_options.maxmeshnodes">maxMeshNodes</a> : int,
    <a href="#fld-fd_options.maxcorrections">maxCorrections</a> : int,
    <a href="#fld-fd_options.maxnewtoniter">maxNewtonIter</a> : int,
    <a href="#fld-fd_options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-shooting_options">shooting_options</a> = {
    <a href="#fld-shooting_options.tol">tol</a> : real,
    <a href="#fld-shooting_options.ivpmethod">ivpMethod</a> : Ivp.method,
    <a href="#fld-shooting_options.ivprtol">ivpRtol</a> : real,
    <a href="#fld-shooting_options.ivpatol">ivpAtol</a> : real,
    <a href="#fld-shooting_options.maxnewtoniter">maxNewtonIter</a> : int,
    <a href="#fld-shooting_options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.method">method</a> : string,
    <a href="#fld-solution.xs">xs</a> : RealVector.vector,
    <a href="#fld-solution.ys">ys</a> : RealVector.vector vector,
    <a href="#fld-solution.params">params</a> : RealVector.vector,
    <a href="#fld-solution.eval">eval</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.evalderiv">evalDeriv</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.maxresidual">maxResidual</a> : real,
    <a href="#fld-solution.rmsresidual">rmsResidual</a> : real,
    <a href="#fld-solution.meshiterations">meshIterations</a> : int,
    <a href="#fld-solution.newtoniterations">newtonIterations</a> : int
  }
  val <a href="#val-defaultcollocateoptions">defaultCollocateOptions</a> : collocate_options
  val <a href="#val-defaultfdoptions">defaultFdOptions</a> : fd_options
  val <a href="#val-defaultshootingoptions">defaultShootingOptions</a> : shooting_options
  val <a href="#val-statusname">statusName</a> : status -&gt; string
  val <a href="#val-collocate">collocate</a> : collocate_options -&gt; {
    <a href="#fld-collocate.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-collocate.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-collocate.xs">xs</a> : RealVector.vector,
    <a href="#fld-collocate.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-collocate.pinit">pInit</a> : RealVector.vector,
    <a href="#fld-collocate.jacobians">jacobians</a> : jacobians
  } -&gt; solution
  val <a href="#val-deferredcorr">deferredCorr</a> : fd_options -&gt; {
    <a href="#fld-deferredcorr.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-deferredcorr.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-deferredcorr.xs">xs</a> : RealVector.vector,
    <a href="#fld-deferredcorr.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-deferredcorr.pinit">pInit</a> : RealVector.vector,
    <a href="#fld-deferredcorr.jacobians">jacobians</a> : jacobians
  } -&gt; solution
  val <a href="#val-shooting">shooting</a> : shooting_options -&gt; {
    <a href="#fld-shooting.rhs">rhs</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-shooting.bc">bc</a> : RealVector.vector * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-shooting.xs">xs</a> : RealVector.vector,
    <a href="#fld-shooting.yinit">yInit</a> : RealVector.vector vector,
    <a href="#fld-shooting.pinit">pInit</a> : RealVector.vector
  } -&gt; solution
end
</pre>

## Order, status, options, and solution types

### <a name="type-collocation_order"></a>`collocation_order`

```sml
datatype collocation_order =
    Order4
  | Order6
```

Collocation accuracy order for [`collocate`](#val-collocate).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-order4"></a>`Order4` |  | 3-point Lobatto IIIA cubic Hermite collocation (4th-order `bvp4c`). |
| <a name="con-order6"></a>`Order6` |  | 4-point Lobatto IIIA quintic collocation (6th-order superconvergent). |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Converged
  | MaxMeshNodesReached
  | MaxIterReached
  | SingularSystem
```

Termination status of a BVP solve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-converged"></a>`Converged` |  | Solution satisfied both boundary conditions and residual tolerances. |
| <a name="con-maxmeshnodesreached"></a>`MaxMeshNodesReached` |  | Adaptive mesh refinement hit `maxMeshNodes` before meeting tolerance. |
| <a name="con-maxiterreached"></a>`MaxIterReached` |  | Nonlinear Newton or shooting iteration reached its iteration budget. |
| <a name="con-singularsystem"></a>`SingularSystem` |  | Collocation, finite-difference, or shooting Jacobian became singular. |

### <a name="type-jacobians"></a>`jacobians`

```sml
type jacobians = {
  dfdy : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
  dfdp : (real * RealVector.vector * RealVector.vector -> Tensor.f64) option,
  dbcdya : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
  dbcdyb : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option,
  dbcdp : (RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option
}
```

Optional analytic Jacobian callbacks for `y' = rhs (x, y, p)` and `bc (ya, yb, p) = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobians.dfdy"></a>`dfdy` | `(real * RealVector.vector * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-jacobians.dfdp"></a>`dfdp` | `(real * RealVector.vector * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-jacobians.dbcdya"></a>`dbcdya` | `(RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-jacobians.dbcdyb"></a>`dbcdyb` | `(RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option` |  |
| <a name="fld-jacobians.dbcdp"></a>`dbcdp` | `(RealVector.vector * RealVector.vector * RealVector.vector -> Tensor.f64) option` |  |

### <a name="val-nojacobians"></a>`noJacobians`

```sml
val noJacobians : jacobians
```

All-`NONE` Jacobian callbacks triggering automatic finite differences.

### <a name="type-collocate_options"></a>`collocate_options`

```sml
type collocate_options = {
  order : collocation_order,
  tol : real,
  bcTol : real,
  maxMeshNodes : int,
  maxMeshIter : int,
  maxNewtonIter : int,
  limits : DiffEqLimits.t option
}
```

Configuration options for Lobatto IIIA collocation ([`collocate`](#val-collocate)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-collocate_options.order"></a>`order` | `collocation_order` |  |
| <a name="fld-collocate_options.tol"></a>`tol` | `real` |  |
| <a name="fld-collocate_options.bctol"></a>`bcTol` | `real` |  |
| <a name="fld-collocate_options.maxmeshnodes"></a>`maxMeshNodes` | `int` |  |
| <a name="fld-collocate_options.maxmeshiter"></a>`maxMeshIter` | `int` |  |
| <a name="fld-collocate_options.maxnewtoniter"></a>`maxNewtonIter` | `int` |  |
| <a name="fld-collocate_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-fd_options"></a>`fd_options`

```sml
type fd_options = {
  tol : real,
  maxMeshNodes : int,
  maxCorrections : int,
  maxNewtonIter : int,
  limits : DiffEqLimits.t option
}
```

Configuration options for deferred-correction finite differences ([`deferredCorr`](#val-deferredcorr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fd_options.tol"></a>`tol` | `real` |  |
| <a name="fld-fd_options.maxmeshnodes"></a>`maxMeshNodes` | `int` |  |
| <a name="fld-fd_options.maxcorrections"></a>`maxCorrections` | `int` |  |
| <a name="fld-fd_options.maxnewtoniter"></a>`maxNewtonIter` | `int` |  |
| <a name="fld-fd_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-shooting_options"></a>`shooting_options`

```sml
type shooting_options = {
  tol : real,
  ivpMethod : Ivp.method,
  ivpRtol : real,
  ivpAtol : real,
  maxNewtonIter : int,
  limits : DiffEqLimits.t option
}
```

Configuration options for single and multiple shooting ([`shooting`](#val-shooting)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shooting_options.tol"></a>`tol` | `real` |  |
| <a name="fld-shooting_options.ivpmethod"></a>`ivpMethod` | `Ivp.method` |  |
| <a name="fld-shooting_options.ivprtol"></a>`ivpRtol` | `real` |  |
| <a name="fld-shooting_options.ivpatol"></a>`ivpAtol` | `real` |  |
| <a name="fld-shooting_options.maxnewtoniter"></a>`maxNewtonIter` | `int` |  |
| <a name="fld-shooting_options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  method : string,
  xs : RealVector.vector,
  ys : RealVector.vector vector,
  params : RealVector.vector,
  eval : real -> RealVector.vector,
  evalDeriv : real -> RealVector.vector,
  maxResidual : real,
  rmsResidual : real,
  meshIterations : int,
  newtonIterations : int
}
```

Immutable BVP solution carrying mesh nodes, nodal states, parameters, and C1 interpolant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` |  |
| <a name="fld-solution.method"></a>`method` | `string` |  |
| <a name="fld-solution.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solution.ys"></a>`ys` | `RealVector.vector vector` |  |
| <a name="fld-solution.params"></a>`params` | `RealVector.vector` |  |
| <a name="fld-solution.eval"></a>`eval` | `real -> RealVector.vector` |  |
| <a name="fld-solution.evalderiv"></a>`evalDeriv` | `real -> RealVector.vector` |  |
| <a name="fld-solution.maxresidual"></a>`maxResidual` | `real` |  |
| <a name="fld-solution.rmsresidual"></a>`rmsResidual` | `real` |  |
| <a name="fld-solution.meshiterations"></a>`meshIterations` | `int` |  |
| <a name="fld-solution.newtoniterations"></a>`newtonIterations` | `int` |  |

### <a name="val-defaultcollocateoptions"></a>`defaultCollocateOptions`

```sml
val defaultCollocateOptions : collocate_options
```

Default collocation options ([`Order4`](#con-order4), `tol = 1e-6`, `bcTol = 1e-8`, `maxMeshNodes = 1000`).

### <a name="val-defaultfdoptions"></a>`defaultFdOptions`

```sml
val defaultFdOptions : fd_options
```

Default deferred-correction FD options (`tol = 1e-6`, `maxMeshNodes = 1000`, `maxCorrections = 3`).

### <a name="val-defaultshootingoptions"></a>`defaultShootingOptions`

```sml
val defaultShootingOptions : shooting_options
```

Default shooting options (`tol = 1e-8`, `ivpMethod = Ivp.DOP853`, `ivpRtol = 1e-10`, `ivpAtol = 1e-12`).

### <a name="val-statusname"></a>`statusName`

```sml
val statusName : status -> string
```

`statusName s` returns the canonical human-readable name of BVP status `s`.

### <a name="val-collocate"></a>`collocate`

```sml
val collocate : collocate_options -> {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector,
  jacobians : jacobians
} -> solution
```

`collocate opts prob` solves `y' = rhs (x, y, p)`, `bc (y(a), y(b), p) = 0` via Lobatto IIIA collocation.

Uses sparse ABD LU ([`SparseLu`](../../../sparse/str/SparseLu.md)), damped Newton, continuous residual error
estimation, and adaptive mesh insertion/redistribution.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid mesh, dimension mismatch,
non-finite values, or exceeded [`DiffEqLimits.t`](../sig/DIFFEQ_LIMITS.md#type-t) bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-collocate.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-collocate.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-collocate.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-collocate.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-collocate.pinit"></a>`pInit` | `RealVector.vector` |  |
| <a name="fld-collocate.jacobians"></a>`jacobians` | `jacobians` |  |

### <a name="val-deferredcorr"></a>`deferredCorr`

```sml
val deferredCorr : fd_options -> {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector,
  jacobians : jacobians
} -> solution
```

`deferredCorr opts prob` solves a two-point BVP via trapezoidal FD with iterated deferred correction.

Equidistributes mesh nodes from deferred-correction truncation estimates
and solves linear or nonlinear systems with optional unknown parameters.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid mesh, dimension mismatch,
non-finite values, or exceeded resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deferredcorr.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-deferredcorr.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-deferredcorr.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-deferredcorr.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-deferredcorr.pinit"></a>`pInit` | `RealVector.vector` |  |
| <a name="fld-deferredcorr.jacobians"></a>`jacobians` | `jacobians` |  |

### <a name="val-shooting"></a>`shooting`

```sml
val shooting : shooting_options -> {
  rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  yInit : RealVector.vector vector,
  pInit : RealVector.vector
} -> solution
```

`shooting opts prob` solves a two-point BVP via single or parallel multiple shooting over [`Ivp`](../str/Ivp.md).

Integrates each shooting subinterval `[xs[k], xs[k+1]]` independently and
solves the condensed cyclic block-bidiagonal boundary system via damped
Gauss-Newton.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid shooting nodes, dimension mismatch,
non-finite values, or exceeded resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shooting.rhs"></a>`rhs` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-shooting.bc"></a>`bc` | `RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-shooting.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-shooting.yinit"></a>`yInit` | `RealVector.vector vector` |  |
| <a name="fld-shooting.pinit"></a>`pInit` | `RealVector.vector` |  |

---

<sub>Generated by runedoc from lib/math/diffeq/bvp\_sig.sml; do not edit.</sub>
