# signature PDE_ELLIPTIC

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_ELLIPTIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_elliptic\_sig.sml](../../../../../lib/math/pde/pde_elliptic_sig.sml) |

## Synopsis

```sml
signature PDE_ELLIPTIC
structure PdeElliptic :> PDE_ELLIPTIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdeElliptic`](../str/PdeElliptic.md) | 2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP) for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` \+ `SparseKrylov`). | [lib/math/pde/pde\_elliptic.sml](../../../../../lib/math/pde/pde_elliptic.sml) |

2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast
Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP)
for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel
V/W-cycle multigrid, and Algebraic Multigrid ([`SparsePrecond`](../../../sparse/str/SparsePrecond.md) \+ [`SparseKrylov`](../../../sparse/str/SparseKrylov.md)).

**Equivalents** NAG Mark 31.1 `D03` (`d03ea`, `d03eb`, `d03ec`, `d03ed`,
`d03ee`, `d03ef`, `d03fa`, `d03ua`).

## Contents

[Boundary, cycle, and solver method types](#boundary-cycle-and-solver-method-types) &middot;
[Default configurations](#default-configurations) &middot;
[2D and 3D O(N log N) FFT/DCT/DST Fast Poisson &amp; Helmholtz](#2d-and-3d-on-log-n-fftdctdst-fast-poisson--helmholtz) &middot;
[Stone's Strongly Implicit Procedure (\`SIP\`)](#stones-strongly-implicit-procedure-sip) &middot;
[General Variable-Coefficient 2D/3D Assembly, Multigrid &amp; AMG](#general-variable-coefficient-2d3d-assembly-multigrid--amg)

## Interface

<pre>
signature PDE_ELLIPTIC =
sig
  datatype <a href="#type-fast_bc">fast_bc</a> =
      <a href="#con-fastdirichlet">FastDirichlet</a>
    | <a href="#con-fastneumann">FastNeumann</a>
    | <a href="#con-fastperiodic">FastPeriodic</a>
  datatype <a href="#type-bc_2d">bc_2d</a> =
      <a href="#con-dirichlet2d">Dirichlet2d</a> of real * real -&gt; real
    | <a href="#con-neumann2d">Neumann2d</a> of real * real -&gt; real
    | <a href="#con-robin2d">Robin2d</a> of real * real -&gt; {alpha : real, beta : real, gamma : real}
  datatype <a href="#type-bc_3d">bc_3d</a> =
      <a href="#con-dirichlet3d">Dirichlet3d</a> of real * real * real -&gt; real
    | <a href="#con-neumann3d">Neumann3d</a> of real * real * real -&gt; real
    | <a href="#con-robin3d">Robin3d</a> of real * real * real -&gt; {alpha : real, beta : real, gamma : real}
  datatype <a href="#type-mg_cycle">mg_cycle</a> =
      <a href="#con-vcycle">VCycle</a>
    | <a href="#con-wcycle">WCycle</a>
  datatype <a href="#type-elliptic_solver">elliptic_solver</a> =
      <a href="#con-geometricmg">GeometricMg</a> of mg_cycle
    | <a href="#con-algebraicmg">AlgebraicMg</a>
    | <a href="#con-stonesip">StoneSip</a>
    | <a href="#con-directsparse">DirectSparse</a>
  type <a href="#type-sip_options">sip_options</a> = {
    <a href="#fld-sip_options.alpha">alpha</a> : real,
    <a href="#fld-sip_options.cyclicalpha">cyclicAlpha</a> : bool,
    <a href="#fld-sip_options.omega">omega</a> : real,
    <a href="#fld-sip_options.tol">tol</a> : real,
    <a href="#fld-sip_options.maxiter">maxIter</a> : int,
    <a href="#fld-sip_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-mg_options">mg_options</a> = {
    <a href="#fld-mg_options.solver">solver</a> : elliptic_solver,
    <a href="#fld-mg_options.presmooth">preSmooth</a> : int,
    <a href="#fld-mg_options.postsmooth">postSmooth</a> : int,
    <a href="#fld-mg_options.tol">tol</a> : real,
    <a href="#fld-mg_options.maxiter">maxIter</a> : int,
    <a href="#fld-mg_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-stencil_2d">stencil_2d</a> = {
    <a href="#fld-stencil_2d.nx">nx</a> : int,
    <a href="#fld-stencil_2d.ny">ny</a> : int,
    <a href="#fld-stencil_2d.as">aS</a> : Tensor.f64,
    <a href="#fld-stencil_2d.aw">aW</a> : Tensor.f64,
    <a href="#fld-stencil_2d.ap">aP</a> : Tensor.f64,
    <a href="#fld-stencil_2d.ae">aE</a> : Tensor.f64,
    <a href="#fld-stencil_2d.an">aN</a> : Tensor.f64,
    <a href="#fld-stencil_2d.rhs">rhs</a> : Tensor.f64
  }
  type <a href="#type-stencil_3d">stencil_3d</a> = {
    <a href="#fld-stencil_3d.nx">nx</a> : int,
    <a href="#fld-stencil_3d.ny">ny</a> : int,
    <a href="#fld-stencil_3d.nz">nz</a> : int,
    <a href="#fld-stencil_3d.ab">aB</a> : Tensor.f64,
    <a href="#fld-stencil_3d.as">aS</a> : Tensor.f64,
    <a href="#fld-stencil_3d.aw">aW</a> : Tensor.f64,
    <a href="#fld-stencil_3d.ap">aP</a> : Tensor.f64,
    <a href="#fld-stencil_3d.ae">aE</a> : Tensor.f64,
    <a href="#fld-stencil_3d.an">aN</a> : Tensor.f64,
    <a href="#fld-stencil_3d.at">aT</a> : Tensor.f64,
    <a href="#fld-stencil_3d.rhs">rhs</a> : Tensor.f64
  }
  type <a href="#type-elliptic_2d">elliptic_2d</a> = {
    <a href="#fld-elliptic_2d.xmin">xMin</a> : real,
    <a href="#fld-elliptic_2d.xmax">xMax</a> : real,
    <a href="#fld-elliptic_2d.ymin">yMin</a> : real,
    <a href="#fld-elliptic_2d.ymax">yMax</a> : real,
    <a href="#fld-elliptic_2d.nx">nx</a> : int,
    <a href="#fld-elliptic_2d.ny">ny</a> : int,
    <a href="#fld-elliptic_2d.a">a</a> : real * real -&gt; real,
    <a href="#fld-elliptic_2d.bx">bx</a> : real * real -&gt; real,
    <a href="#fld-elliptic_2d.by">by</a> : real * real -&gt; real,
    <a href="#fld-elliptic_2d.c">c</a> : real * real -&gt; real,
    <a href="#fld-elliptic_2d.f">f</a> : real * real -&gt; real,
    <a href="#fld-elliptic_2d.leftbc">leftBc</a> : bc_2d,
    <a href="#fld-elliptic_2d.rightbc">rightBc</a> : bc_2d,
    <a href="#fld-elliptic_2d.bottombc">bottomBc</a> : bc_2d,
    <a href="#fld-elliptic_2d.topbc">topBc</a> : bc_2d
  }
  type <a href="#type-elliptic_3d">elliptic_3d</a> = {
    <a href="#fld-elliptic_3d.xmin">xMin</a> : real,
    <a href="#fld-elliptic_3d.xmax">xMax</a> : real,
    <a href="#fld-elliptic_3d.ymin">yMin</a> : real,
    <a href="#fld-elliptic_3d.ymax">yMax</a> : real,
    <a href="#fld-elliptic_3d.zmin">zMin</a> : real,
    <a href="#fld-elliptic_3d.zmax">zMax</a> : real,
    <a href="#fld-elliptic_3d.nx">nx</a> : int,
    <a href="#fld-elliptic_3d.ny">ny</a> : int,
    <a href="#fld-elliptic_3d.nz">nz</a> : int,
    <a href="#fld-elliptic_3d.a">a</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.bx">bx</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.by">by</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.bz">bz</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.c">c</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.f">f</a> : real * real * real -&gt; real,
    <a href="#fld-elliptic_3d.xminbc">xMinBc</a> : bc_3d,
    <a href="#fld-elliptic_3d.xmaxbc">xMaxBc</a> : bc_3d,
    <a href="#fld-elliptic_3d.yminbc">yMinBc</a> : bc_3d,
    <a href="#fld-elliptic_3d.ymaxbc">yMaxBc</a> : bc_3d,
    <a href="#fld-elliptic_3d.zminbc">zMinBc</a> : bc_3d,
    <a href="#fld-elliptic_3d.zmaxbc">zMaxBc</a> : bc_3d
  }
  type <a href="#type-result_2d">result_2d</a> = {
    <a href="#fld-result_2d.method">method</a> : string,
    <a href="#fld-result_2d.nx">nx</a> : int,
    <a href="#fld-result_2d.ny">ny</a> : int,
    <a href="#fld-result_2d.u">u</a> : Tensor.f64,
    <a href="#fld-result_2d.residualnorm">residualNorm</a> : real,
    <a href="#fld-result_2d.iterations">iterations</a> : int,
    <a href="#fld-result_2d.converged">converged</a> : bool
  }
  type <a href="#type-result_3d">result_3d</a> = {
    <a href="#fld-result_3d.method">method</a> : string,
    <a href="#fld-result_3d.nx">nx</a> : int,
    <a href="#fld-result_3d.ny">ny</a> : int,
    <a href="#fld-result_3d.nz">nz</a> : int,
    <a href="#fld-result_3d.u">u</a> : Tensor.f64,
    <a href="#fld-result_3d.residualnorm">residualNorm</a> : real,
    <a href="#fld-result_3d.iterations">iterations</a> : int,
    <a href="#fld-result_3d.converged">converged</a> : bool
  }
  val <a href="#val-defaultsipoptions">defaultSipOptions</a> : sip_options
  val <a href="#val-defaultmgoptions">defaultMgOptions</a> : mg_options
  val <a href="#val-solvefastpoisson2d">solveFastPoisson2d</a> : {
    <a href="#fld-solvefastpoisson2d.xmin">xMin</a> : real,
    <a href="#fld-solvefastpoisson2d.xmax">xMax</a> : real,
    <a href="#fld-solvefastpoisson2d.ymin">yMin</a> : real,
    <a href="#fld-solvefastpoisson2d.ymax">yMax</a> : real,
    <a href="#fld-solvefastpoisson2d.nx">nx</a> : int,
    <a href="#fld-solvefastpoisson2d.ny">ny</a> : int,
    <a href="#fld-solvefastpoisson2d.lambda">lambda</a> : real,
    <a href="#fld-solvefastpoisson2d.xbc">xBc</a> : fast_bc,
    <a href="#fld-solvefastpoisson2d.ybc">yBc</a> : fast_bc,
    <a href="#fld-solvefastpoisson2d.rhs">rhs</a> : Tensor.f64,
    <a href="#fld-solvefastpoisson2d.xminvals">xMinVals</a> : RealVector.vector option,
    <a href="#fld-solvefastpoisson2d.xmaxvals">xMaxVals</a> : RealVector.vector option,
    <a href="#fld-solvefastpoisson2d.yminvals">yMinVals</a> : RealVector.vector option,
    <a href="#fld-solvefastpoisson2d.ymaxvals">yMaxVals</a> : RealVector.vector option,
    <a href="#fld-solvefastpoisson2d.limits">limits</a> : PdeLimits.t option
  } -&gt; result_2d
  val <a href="#val-solvefastpoisson3d">solveFastPoisson3d</a> : {
    <a href="#fld-solvefastpoisson3d.xmin">xMin</a> : real,
    <a href="#fld-solvefastpoisson3d.xmax">xMax</a> : real,
    <a href="#fld-solvefastpoisson3d.ymin">yMin</a> : real,
    <a href="#fld-solvefastpoisson3d.ymax">yMax</a> : real,
    <a href="#fld-solvefastpoisson3d.zmin">zMin</a> : real,
    <a href="#fld-solvefastpoisson3d.zmax">zMax</a> : real,
    <a href="#fld-solvefastpoisson3d.nx">nx</a> : int,
    <a href="#fld-solvefastpoisson3d.ny">ny</a> : int,
    <a href="#fld-solvefastpoisson3d.nz">nz</a> : int,
    <a href="#fld-solvefastpoisson3d.lambda">lambda</a> : real,
    <a href="#fld-solvefastpoisson3d.xbc">xBc</a> : fast_bc,
    <a href="#fld-solvefastpoisson3d.ybc">yBc</a> : fast_bc,
    <a href="#fld-solvefastpoisson3d.zbc">zBc</a> : fast_bc,
    <a href="#fld-solvefastpoisson3d.rhs">rhs</a> : Tensor.f64,
    <a href="#fld-solvefastpoisson3d.xminface">xMinFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.xmaxface">xMaxFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.yminface">yMinFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.ymaxface">yMaxFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.zminface">zMinFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.zmaxface">zMaxFace</a> : Tensor.f64 option,
    <a href="#fld-solvefastpoisson3d.limits">limits</a> : PdeLimits.t option
  } -&gt; result_3d
  val <a href="#val-solvesip2d">solveSip2d</a> : sip_options -&gt; stencil_2d -&gt; result_2d
  val <a href="#val-solvesip3d">solveSip3d</a> : sip_options -&gt; stencil_3d -&gt; result_3d
  val <a href="#val-assemble2d">assemble2d</a> : elliptic_2d -&gt; {<a href="#fld-assemble2d.stencil">stencil</a> : stencil_2d, <a href="#fld-assemble2d.matrix">matrix</a> : SparseMat.f64, <a href="#fld-assemble2d.rhs">rhs</a> : Tensor.f64}
  val <a href="#val-assemble3d">assemble3d</a> : elliptic_3d -&gt; {<a href="#fld-assemble3d.stencil">stencil</a> : stencil_3d, <a href="#fld-assemble3d.matrix">matrix</a> : SparseMat.f64, <a href="#fld-assemble3d.rhs">rhs</a> : Tensor.f64}
  val <a href="#val-solve2d">solve2d</a> : mg_options -&gt; elliptic_2d -&gt; result_2d
  val <a href="#val-solve3d">solve3d</a> : mg_options -&gt; elliptic_3d -&gt; result_3d
  val <a href="#val-solveamg">solveAmg</a> : {
    <a href="#fld-solveamg.tol">tol</a> : real,
    <a href="#fld-solveamg.maxiter">maxIter</a> : int,
    <a href="#fld-solveamg.amgoptions">amgOptions</a> : SparsePrecond.amg_options option
  } -&gt; {
    matrix : SparseMat.f64,
    rhs : Tensor.f64,
    symmetric : bool
  } -&gt; {
    solution : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }
end
</pre>

## Boundary, cycle, and solver method types

### <a name="type-fast_bc"></a>`fast_bc`

```sml
datatype fast_bc =
    FastDirichlet
  | FastNeumann
  | FastPeriodic
```

Separable per-axis boundary condition type for O(N log N) FFT/DCT/DST solvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fastdirichlet"></a>`FastDirichlet` |  | Prescribed Dirichlet values on both ends of the axis (DST-I interior solve). |
| <a name="con-fastneumann"></a>`FastNeumann` |  | Prescribed outward normal flux on both ends of the axis (DCT-I solve). |
| <a name="con-fastperiodic"></a>`FastPeriodic` |  | Periodic wrap-around boundary condition along the axis (FFT solve). |

### <a name="type-bc_2d"></a>`bc_2d`

```sml
datatype bc_2d =
    Dirichlet2d of real * real -> real
  | Neumann2d of real * real -> real
  | Robin2d of real * real -> {alpha : real, beta : real, gamma : real}
```

Boundary condition on one face of a general 2D elliptic domain.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirichlet2d"></a>`Dirichlet2d` | `real * real -> real` |  |
| <a name="con-neumann2d"></a>`Neumann2d` | `real * real -> real` | Essential condition `u(x, y) = g(x, y)`. |
| <a name="con-robin2d"></a>`Robin2d` | `real * real -> {alpha : real, beta : real, gamma : real}` | Outward normal derivative `du/dn(x, y) = g(x, y)`. |

Robin condition `alpha * u + beta * du/dn = gamma`.

### <a name="type-bc_3d"></a>`bc_3d`

```sml
datatype bc_3d =
    Dirichlet3d of real * real * real -> real
  | Neumann3d of real * real * real -> real
  | Robin3d of real * real * real -> {alpha : real, beta : real, gamma : real}
```

Boundary condition on one face of a general 3D elliptic domain.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirichlet3d"></a>`Dirichlet3d` | `real * real * real -> real` |  |
| <a name="con-neumann3d"></a>`Neumann3d` | `real * real * real -> real` | Essential condition `u(x, y, z) = g(x, y, z)`. |
| <a name="con-robin3d"></a>`Robin3d` | `real * real * real -> {alpha : real, beta : real, gamma : real}` | Outward normal derivative `du/dn(x, y, z) = g(x, y, z)`. |

Robin condition `alpha * u + beta * du/dn = gamma`.

### <a name="type-mg_cycle"></a>`mg_cycle`

```sml
datatype mg_cycle =
    VCycle
  | WCycle
```

Multigrid cycling strategy for geometric multigrid solvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vcycle"></a>`VCycle` |  | Standard V-cycle visiting each coarse grid once per level. |
| <a name="con-wcycle"></a>`WCycle` |  | W-cycle visiting each coarse grid twice per level for sharper convergence. |

### <a name="type-elliptic_solver"></a>`elliptic_solver`

```sml
datatype elliptic_solver =
    GeometricMg of mg_cycle
  | AlgebraicMg
  | StoneSip
  | DirectSparse
```

Linear solver backend for general variable-coefficient 2D/3D elliptic systems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geometricmg"></a>`GeometricMg` | `mg_cycle` | Geometric Red-Black Gauss-Seidel V/W-cycle multigrid. |
| <a name="con-algebraicmg"></a>`AlgebraicMg` |  | Algebraic Multigrid (SparsePrecond.setupAmg) + Krylov acceleration. |
| <a name="con-stonesip"></a>`StoneSip` |  | Stone's Strongly Implicit Procedure (5-point 2D or 7-point 3D). |
| <a name="con-directsparse"></a>`DirectSparse` |  | Direct sparse LU/Cholesky factorization (SparseDirect.solve). |

### <a name="type-sip_options"></a>`sip_options`

```sml
type sip_options = {
  alpha : real,
  cyclicAlpha : bool,
  omega : real,
  tol : real,
  maxIter : int,
  limits : PdeLimits.t option
}
```

Configuration for Stone's Strongly Implicit Procedure (`d03ea`, `d03eb`, `d03ec`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sip_options.alpha"></a>`alpha` | `real` |  |
| <a name="fld-sip_options.cyclicalpha"></a>`cyclicAlpha` | `bool` |  |
| <a name="fld-sip_options.omega"></a>`omega` | `real` |  |
| <a name="fld-sip_options.tol"></a>`tol` | `real` |  |
| <a name="fld-sip_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-sip_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-mg_options"></a>`mg_options`

```sml
type mg_options = {
  solver : elliptic_solver,
  preSmooth : int,
  postSmooth : int,
  tol : real,
  maxIter : int,
  limits : PdeLimits.t option
}
```

Configuration for geometric multigrid, AMG, or direct general elliptic solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mg_options.solver"></a>`solver` | `elliptic_solver` |  |
| <a name="fld-mg_options.presmooth"></a>`preSmooth` | `int` |  |
| <a name="fld-mg_options.postsmooth"></a>`postSmooth` | `int` |  |
| <a name="fld-mg_options.tol"></a>`tol` | `real` |  |
| <a name="fld-mg_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-mg_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-stencil_2d"></a>`stencil_2d`

```sml
type stencil_2d = {
  nx : int,
  ny : int,
  aS : Tensor.f64,
  aW : Tensor.f64,
  aP : Tensor.f64,
  aE : Tensor.f64,
  aN : Tensor.f64,
  rhs : Tensor.f64
}
```

2D 5-point stencil system `aS u_{i,j-1} + aW u_{i-1,j} + aP u_{i,j} + aE u_{i+1,j} + aN u_{i,j+1} = rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stencil_2d.nx"></a>`nx` | `int` |  |
| <a name="fld-stencil_2d.ny"></a>`ny` | `int` |  |
| <a name="fld-stencil_2d.as"></a>`aS` | `Tensor.f64` |  |
| <a name="fld-stencil_2d.aw"></a>`aW` | `Tensor.f64` |  |
| <a name="fld-stencil_2d.ap"></a>`aP` | `Tensor.f64` |  |
| <a name="fld-stencil_2d.ae"></a>`aE` | `Tensor.f64` |  |
| <a name="fld-stencil_2d.an"></a>`aN` | `Tensor.f64` |  |
| <a name="fld-stencil_2d.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="type-stencil_3d"></a>`stencil_3d`

```sml
type stencil_3d = {
  nx : int,
  ny : int,
  nz : int,
  aB : Tensor.f64,
  aS : Tensor.f64,
  aW : Tensor.f64,
  aP : Tensor.f64,
  aE : Tensor.f64,
  aN : Tensor.f64,
  aT : Tensor.f64,
  rhs : Tensor.f64
}
```

3D 7-point stencil system over `[nz, ny, nx]` tensors `aB, aS, aW, aP, aE, aN, aT` and `rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stencil_3d.nx"></a>`nx` | `int` |  |
| <a name="fld-stencil_3d.ny"></a>`ny` | `int` |  |
| <a name="fld-stencil_3d.nz"></a>`nz` | `int` |  |
| <a name="fld-stencil_3d.ab"></a>`aB` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.as"></a>`aS` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.aw"></a>`aW` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.ap"></a>`aP` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.ae"></a>`aE` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.an"></a>`aN` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.at"></a>`aT` | `Tensor.f64` |  |
| <a name="fld-stencil_3d.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="type-elliptic_2d"></a>`elliptic_2d`

```sml
type elliptic_2d = {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  nx : int,
  ny : int,
  a : real * real -> real,
  bx : real * real -> real,
  by : real * real -> real,
  c : real * real -> real,
  f : real * real -> real,
  leftBc : bc_2d,
  rightBc : bc_2d,
  bottomBc : bc_2d,
  topBc : bc_2d
}
```

General 2D variable-coefficient elliptic PDE `-div(a grad u) + bx u_x + by u_y + c u = f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elliptic_2d.xmin"></a>`xMin` | `real` |  |
| <a name="fld-elliptic_2d.xmax"></a>`xMax` | `real` |  |
| <a name="fld-elliptic_2d.ymin"></a>`yMin` | `real` |  |
| <a name="fld-elliptic_2d.ymax"></a>`yMax` | `real` |  |
| <a name="fld-elliptic_2d.nx"></a>`nx` | `int` |  |
| <a name="fld-elliptic_2d.ny"></a>`ny` | `int` |  |
| <a name="fld-elliptic_2d.a"></a>`a` | `real * real -> real` |  |
| <a name="fld-elliptic_2d.bx"></a>`bx` | `real * real -> real` |  |
| <a name="fld-elliptic_2d.by"></a>`by` | `real * real -> real` |  |
| <a name="fld-elliptic_2d.c"></a>`c` | `real * real -> real` |  |
| <a name="fld-elliptic_2d.f"></a>`f` | `real * real -> real` |  |
| <a name="fld-elliptic_2d.leftbc"></a>`leftBc` | `bc_2d` |  |
| <a name="fld-elliptic_2d.rightbc"></a>`rightBc` | `bc_2d` |  |
| <a name="fld-elliptic_2d.bottombc"></a>`bottomBc` | `bc_2d` |  |
| <a name="fld-elliptic_2d.topbc"></a>`topBc` | `bc_2d` |  |

### <a name="type-elliptic_3d"></a>`elliptic_3d`

```sml
type elliptic_3d = {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  zMin : real,
  zMax : real,
  nx : int,
  ny : int,
  nz : int,
  a : real * real * real -> real,
  bx : real * real * real -> real,
  by : real * real * real -> real,
  bz : real * real * real -> real,
  c : real * real * real -> real,
  f : real * real * real -> real,
  xMinBc : bc_3d,
  xMaxBc : bc_3d,
  yMinBc : bc_3d,
  yMaxBc : bc_3d,
  zMinBc : bc_3d,
  zMaxBc : bc_3d
}
```

General 3D variable-coefficient elliptic PDE `-div(a grad u) + bx u_x + by u_y + bz u_z + c u = f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elliptic_3d.xmin"></a>`xMin` | `real` |  |
| <a name="fld-elliptic_3d.xmax"></a>`xMax` | `real` |  |
| <a name="fld-elliptic_3d.ymin"></a>`yMin` | `real` |  |
| <a name="fld-elliptic_3d.ymax"></a>`yMax` | `real` |  |
| <a name="fld-elliptic_3d.zmin"></a>`zMin` | `real` |  |
| <a name="fld-elliptic_3d.zmax"></a>`zMax` | `real` |  |
| <a name="fld-elliptic_3d.nx"></a>`nx` | `int` |  |
| <a name="fld-elliptic_3d.ny"></a>`ny` | `int` |  |
| <a name="fld-elliptic_3d.nz"></a>`nz` | `int` |  |
| <a name="fld-elliptic_3d.a"></a>`a` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.bx"></a>`bx` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.by"></a>`by` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.bz"></a>`bz` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.c"></a>`c` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.f"></a>`f` | `real * real * real -> real` |  |
| <a name="fld-elliptic_3d.xminbc"></a>`xMinBc` | `bc_3d` |  |
| <a name="fld-elliptic_3d.xmaxbc"></a>`xMaxBc` | `bc_3d` |  |
| <a name="fld-elliptic_3d.yminbc"></a>`yMinBc` | `bc_3d` |  |
| <a name="fld-elliptic_3d.ymaxbc"></a>`yMaxBc` | `bc_3d` |  |
| <a name="fld-elliptic_3d.zminbc"></a>`zMinBc` | `bc_3d` |  |
| <a name="fld-elliptic_3d.zmaxbc"></a>`zMaxBc` | `bc_3d` |  |

### <a name="type-result_2d"></a>`result_2d`

```sml
type result_2d = {
  method : string,
  nx : int,
  ny : int,
  u : Tensor.f64,
  residualNorm : real,
  iterations : int,
  converged : bool
}
```

Result of a 2D elliptic PDE solve with `[ny, nx]` solution tensor and convergence diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result_2d.method"></a>`method` | `string` |  |
| <a name="fld-result_2d.nx"></a>`nx` | `int` |  |
| <a name="fld-result_2d.ny"></a>`ny` | `int` |  |
| <a name="fld-result_2d.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-result_2d.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-result_2d.iterations"></a>`iterations` | `int` |  |
| <a name="fld-result_2d.converged"></a>`converged` | `bool` |  |

### <a name="type-result_3d"></a>`result_3d`

```sml
type result_3d = {
  method : string,
  nx : int,
  ny : int,
  nz : int,
  u : Tensor.f64,
  residualNorm : real,
  iterations : int,
  converged : bool
}
```

Result of a 3D elliptic PDE solve with `[nz, ny, nx]` solution tensor and convergence diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-result_3d.method"></a>`method` | `string` |  |
| <a name="fld-result_3d.nx"></a>`nx` | `int` |  |
| <a name="fld-result_3d.ny"></a>`ny` | `int` |  |
| <a name="fld-result_3d.nz"></a>`nz` | `int` |  |
| <a name="fld-result_3d.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-result_3d.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-result_3d.iterations"></a>`iterations` | `int` |  |
| <a name="fld-result_3d.converged"></a>`converged` | `bool` |  |

## Default configurations

### <a name="val-defaultsipoptions"></a>`defaultSipOptions`

```sml
val defaultSipOptions : sip_options
```

Default Stone SIP options (`alpha = 0.92`, `cyclicAlpha = true`, `omega = 1.0`, `tol = 1e-10`, `maxIter = 500`).

### <a name="val-defaultmgoptions"></a>`defaultMgOptions`

```sml
val defaultMgOptions : mg_options
```

Default general elliptic options (`GeometricMg VCycle`, `preSmooth = 2`, `postSmooth = 2`, `tol = 1e-10`, `maxIter = 200`).

## 2D and 3D O(N log N) FFT/DCT/DST Fast Poisson &amp; Helmholtz

### <a name="val-solvefastpoisson2d"></a>`solveFastPoisson2d`

```sml
val solveFastPoisson2d : {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  nx : int,
  ny : int,
  lambda : real,
  xBc : fast_bc,
  yBc : fast_bc,
  rhs : Tensor.f64,
  xMinVals : RealVector.vector option,
  xMaxVals : RealVector.vector option,
  yMinVals : RealVector.vector option,
  yMaxVals : RealVector.vector option,
  limits : PdeLimits.t option
} -> result_2d
```

`solveFastPoisson2d spec` solves `-Delta u + lambda * u = f` on a 2D grid in O(N log N).

Uses DST-I for [`FastDirichlet`](#con-fastdirichlet), DCT-I for [`FastNeumann`](#con-fastneumann), and FFT for [`FastPeriodic`](#con-fastperiodic)
axes via `lib/fft`, lifting optional inhomogeneous boundary values into `f`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid grid dimensions, `SingularSystem` resonance, non-finite inputs, or limits.

**Equivalents** NAG Mark 31.1 `d03fa` (2D slice).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvefastpoisson2d.xmin"></a>`xMin` | `real` |  |
| <a name="fld-solvefastpoisson2d.xmax"></a>`xMax` | `real` |  |
| <a name="fld-solvefastpoisson2d.ymin"></a>`yMin` | `real` |  |
| <a name="fld-solvefastpoisson2d.ymax"></a>`yMax` | `real` |  |
| <a name="fld-solvefastpoisson2d.nx"></a>`nx` | `int` |  |
| <a name="fld-solvefastpoisson2d.ny"></a>`ny` | `int` |  |
| <a name="fld-solvefastpoisson2d.lambda"></a>`lambda` | `real` |  |
| <a name="fld-solvefastpoisson2d.xbc"></a>`xBc` | `fast_bc` |  |
| <a name="fld-solvefastpoisson2d.ybc"></a>`yBc` | `fast_bc` |  |
| <a name="fld-solvefastpoisson2d.rhs"></a>`rhs` | `Tensor.f64` |  |
| <a name="fld-solvefastpoisson2d.xminvals"></a>`xMinVals` | `RealVector.vector option` |  |
| <a name="fld-solvefastpoisson2d.xmaxvals"></a>`xMaxVals` | `RealVector.vector option` |  |
| <a name="fld-solvefastpoisson2d.yminvals"></a>`yMinVals` | `RealVector.vector option` |  |
| <a name="fld-solvefastpoisson2d.ymaxvals"></a>`yMaxVals` | `RealVector.vector option` |  |
| <a name="fld-solvefastpoisson2d.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="val-solvefastpoisson3d"></a>`solveFastPoisson3d`

```sml
val solveFastPoisson3d : {
  xMin : real,
  xMax : real,
  yMin : real,
  yMax : real,
  zMin : real,
  zMax : real,
  nx : int,
  ny : int,
  nz : int,
  lambda : real,
  xBc : fast_bc,
  yBc : fast_bc,
  zBc : fast_bc,
  rhs : Tensor.f64,
  xMinFace : Tensor.f64 option,
  xMaxFace : Tensor.f64 option,
  yMinFace : Tensor.f64 option,
  yMaxFace : Tensor.f64 option,
  zMinFace : Tensor.f64 option,
  zMaxFace : Tensor.f64 option,
  limits : PdeLimits.t option
} -> result_3d
```

`solveFastPoisson3d spec` solves `-Delta u + lambda * u = f` on a 3D grid in O(N log N).

Uses separable DST-I, DCT-I, and FFT transforms along `z`, `y`, and `x` via `lib/fft`,
lifting optional 2D face boundary tensors into `f` (`d03fa`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid dimensions, `SingularSystem` resonance, non-finite inputs, or limits.

**Equivalents** NAG Mark 31.1 `d03fa`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvefastpoisson3d.xmin"></a>`xMin` | `real` |  |
| <a name="fld-solvefastpoisson3d.xmax"></a>`xMax` | `real` |  |
| <a name="fld-solvefastpoisson3d.ymin"></a>`yMin` | `real` |  |
| <a name="fld-solvefastpoisson3d.ymax"></a>`yMax` | `real` |  |
| <a name="fld-solvefastpoisson3d.zmin"></a>`zMin` | `real` |  |
| <a name="fld-solvefastpoisson3d.zmax"></a>`zMax` | `real` |  |
| <a name="fld-solvefastpoisson3d.nx"></a>`nx` | `int` |  |
| <a name="fld-solvefastpoisson3d.ny"></a>`ny` | `int` |  |
| <a name="fld-solvefastpoisson3d.nz"></a>`nz` | `int` |  |
| <a name="fld-solvefastpoisson3d.lambda"></a>`lambda` | `real` |  |
| <a name="fld-solvefastpoisson3d.xbc"></a>`xBc` | `fast_bc` |  |
| <a name="fld-solvefastpoisson3d.ybc"></a>`yBc` | `fast_bc` |  |
| <a name="fld-solvefastpoisson3d.zbc"></a>`zBc` | `fast_bc` |  |
| <a name="fld-solvefastpoisson3d.rhs"></a>`rhs` | `Tensor.f64` |  |
| <a name="fld-solvefastpoisson3d.xminface"></a>`xMinFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.xmaxface"></a>`xMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.yminface"></a>`yMinFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.ymaxface"></a>`yMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.zminface"></a>`zMinFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.zmaxface"></a>`zMaxFace` | `Tensor.f64 option` |  |
| <a name="fld-solvefastpoisson3d.limits"></a>`limits` | `PdeLimits.t option` |  |

## Stone's Strongly Implicit Procedure (\`SIP\`)

### <a name="val-solvesip2d"></a>`solveSip2d`

```sml
val solveSip2d : sip_options -> stencil_2d -> result_2d
```

`solveSip2d opts stencil` solves a 2D 5-point elliptic FD system via Stone's SIP (`d03ea`, `d03eb`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on shape mismatch, singular pivot, non-finite inputs, or exceeded limits.

**Equivalents** NAG Mark 31.1 `d03ea`, `d03eb`.

### <a name="val-solvesip3d"></a>`solveSip3d`

```sml
val solveSip3d : sip_options -> stencil_3d -> result_3d
```

`solveSip3d opts stencil` solves a 3D 7-point elliptic FD system via Weinstein-Stone-Kwan 3D SIP (`d03ec`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on shape mismatch, singular pivot, non-finite inputs, or exceeded limits.

**Equivalents** NAG Mark 31.1 `d03ec`.

## General Variable-Coefficient 2D/3D Assembly, Multigrid &amp; AMG

### <a name="val-assemble2d"></a>`assemble2d`

```sml
val assemble2d : elliptic_2d -> {stencil : stencil_2d, matrix : SparseMat.f64, rhs : Tensor.f64}
```

`assemble2d prob` discretizes general 2D elliptic PDE `prob` into a 5-point stencil and CSR matrix.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid domain, boundary, non-finite coefficients, or exceeded limits.

**Equivalents** NAG Mark 31.1 `d03ee`, `d03ef`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assemble2d.stencil"></a>`stencil` | `stencil_2d` |  |
| <a name="fld-assemble2d.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-assemble2d.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-assemble3d"></a>`assemble3d`

```sml
val assemble3d : elliptic_3d -> {stencil : stencil_3d, matrix : SparseMat.f64, rhs : Tensor.f64}
```

`assemble3d prob` discretizes general 3D elliptic PDE `prob` into a 7-point stencil and CSR matrix.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid domain, boundary, non-finite coefficients, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assemble3d.stencil"></a>`stencil` | `stencil_3d` |  |
| <a name="fld-assemble3d.matrix"></a>`matrix` | `SparseMat.f64` |  |
| <a name="fld-assemble3d.rhs"></a>`rhs` | `Tensor.f64` |  |

### <a name="val-solve2d"></a>`solve2d`

```sml
val solve2d : mg_options -> elliptic_2d -> result_2d
```

`solve2d opts prob` solves general 2D elliptic PDE `prob` using geometric multigrid, AMG, SIP, or direct sparse LU.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid options, domain, singularity, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03ed`, `d03eb`.

### <a name="val-solve3d"></a>`solve3d`

```sml
val solve3d : mg_options -> elliptic_3d -> result_3d
```

`solve3d opts prob` solves general 3D elliptic PDE `prob` using geometric multigrid, AMG, SIP, or direct sparse LU.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid options, domain, singularity, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03ua`, `d03ec`.

### <a name="val-solveamg"></a>`solveAmg`

```sml
val solveAmg : {
  tol : real,
  maxIter : int,
  amgOptions : SparsePrecond.amg_options option
} -> {
  matrix : SparseMat.f64,
  rhs : Tensor.f64,
  symmetric : bool
} -> {
  solution : Tensor.f64,
  residualNorm : real,
  iterations : int,
  converged : bool
}
```

`solveAmg opts {matrix, rhs, symmetric}` solves sparse elliptic system `matrix * x = rhs` via AMG-preconditioned Krylov.

Uses SparsePrecond.setupAmg with SparseKrylov.cg when `symmetric = true` and
SparseKrylov.gmres otherwise.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid dimensions, non-finite inputs, or solver failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveamg.tol"></a>`tol` | `real` |  |
| <a name="fld-solveamg.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-solveamg.amgoptions"></a>`amgOptions` | `SparsePrecond.amg_options option` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_elliptic\_sig.sml; do not edit.</sub>
