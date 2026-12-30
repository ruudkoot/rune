# signature PDE_1D_MOL

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_1D_MOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_1d\_mol\_sig.sml](../../../../../lib/math/pde/pde_1d_mol_sig.sml) |

## Synopsis

```sml
signature PDE_1D_MOL
structure Pde1dMol :> PDE_1D_MOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pde1dMol`](../str/Pde1dMol.md) | 1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: Skeel-Berzins conservative finite differences, piecewise C0 Chebyshev/Gauss-Legendre collocation, Keller Box, and adaptive MMPDE5/MMPDE6 moving meshes. | [lib/math/pde/pde\_1d\_mol.sml](../../../../../lib/math/pde/pde_1d_mol.sml) |

1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: conservative
Skeel-Berzins flux-form finite differences (Cartesian, cylindrical, and
spherical coordinates), Chebyshev/Gauss-Legendre C0 collocation, Keller Box
first-order discretization, and adaptive moving meshes (`MMPDE5`/`MMPDE6`).

**Equivalents** NAG Mark 31.1 `D03` (`d03pc`, `d03pd`, `d03ph`, `d03pp`,
`d03pr`).

## Contents

[Coordinate, boundary, and method types](#coordinate-boundary-and-method-types) &middot;
[Default options](#default-options) &middot;
[Solvers](#solvers)

## Interface

<pre>
signature PDE_1D_MOL =
sig
  datatype <a href="#type-geometry">geometry</a> =
      <a href="#con-cartesian">Cartesian</a>
    | <a href="#con-cylindrical">Cylindrical</a>
    | <a href="#con-spherical">Spherical</a>
  datatype <a href="#type-boundary_cond">boundary_cond</a> =
      <a href="#con-dirichlet">Dirichlet</a> of real * RealVector.vector -&gt; RealVector.vector
    | <a href="#con-flux">Flux</a> of real * RealVector.vector * RealVector.vector -&gt; RealVector.vector
    | <a href="#con-generalbc">GeneralBc</a> of {
        <a href="#fld-generalbc.beta">beta</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
        <a href="#fld-generalbc.gamma">gamma</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector
      }
  datatype <a href="#type-mmpde_kind">mmpde_kind</a> =
      <a href="#con-mmpde5">Mmpde5</a>
    | <a href="#con-mmpde6">Mmpde6</a>
  type <a href="#type-coupled_ode">coupled_ode</a> = {
    <a href="#fld-coupled_ode.numode">numOde</a> : int,
    <a href="#fld-coupled_ode.v0">v0</a> : RealVector.vector,
    <a href="#fld-coupled_ode.vp0">vp0</a> : RealVector.vector option,
    <a href="#fld-coupled_ode.varkinds">varKinds</a> : Dae.var_kind vector option,
    <a href="#fld-coupled_ode.residual">residual</a> : {
      t : real,
      v : RealVector.vector,
      vp : RealVector.vector,
      uAt : int -&gt; RealVector.vector
    } -&gt; RealVector.vector
  }
  type <a href="#type-flux_pde">flux_pde</a> = {
    <a href="#fld-flux_pde.numpde">numPde</a> : int,
    <a href="#fld-flux_pde.geometry">geometry</a> : geometry,
    <a href="#fld-flux_pde.pmatrix">pMatrix</a> : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -&gt; Tensor.f64) option,
    <a href="#fld-flux_pde.flux">flux</a> : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -&gt; RealVector.vector,
    <a href="#fld-flux_pde.source">source</a> : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -&gt; RealVector.vector,
    <a href="#fld-flux_pde.leftbc">leftBc</a> : boundary_cond,
    <a href="#fld-flux_pde.rightbc">rightBc</a> : boundary_cond,
    <a href="#fld-flux_pde.coupledode">coupledOde</a> : coupled_ode option
  }
  type <a href="#type-fd_options">fd_options</a> = {
    <a href="#fld-fd_options.rtol">rtol</a> : real,
    <a href="#fld-fd_options.atol">atol</a> : real,
    <a href="#fld-fd_options.initialstep">initialStep</a> : real option,
    <a href="#fld-fd_options.maxstep">maxStep</a> : real option,
    <a href="#fld-fd_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-collocation_options">collocation_options</a> = {
    <a href="#fld-collocation_options.polydegree">polyDegree</a> : int,
    <a href="#fld-collocation_options.rtol">rtol</a> : real,
    <a href="#fld-collocation_options.atol">atol</a> : real,
    <a href="#fld-collocation_options.initialstep">initialStep</a> : real option,
    <a href="#fld-collocation_options.maxstep">maxStep</a> : real option,
    <a href="#fld-collocation_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-keller_options">keller_options</a> = {
    <a href="#fld-keller_options.numsteps">numSteps</a> : int,
    <a href="#fld-keller_options.newtontol">newtonTol</a> : real,
    <a href="#fld-keller_options.maxnewtoniter">maxNewtonIter</a> : int,
    <a href="#fld-keller_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-moving_mesh_options">moving_mesh_options</a> = {
    <a href="#fld-moving_mesh_options.mmpde">mmpde</a> : mmpde_kind,
    <a href="#fld-moving_mesh_options.tau">tau</a> : real,
    <a href="#fld-moving_mesh_options.alpha">alpha</a> : real,
    <a href="#fld-moving_mesh_options.beta">beta</a> : real,
    <a href="#fld-moving_mesh_options.smoothpasses">smoothPasses</a> : int,
    <a href="#fld-moving_mesh_options.monitor">monitor</a> : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector} -&gt; real) option,
    <a href="#fld-moving_mesh_options.rtol">rtol</a> : real,
    <a href="#fld-moving_mesh_options.atol">atol</a> : real,
    <a href="#fld-moving_mesh_options.initialstep">initialStep</a> : real option,
    <a href="#fld-moving_mesh_options.maxstep">maxStep</a> : real option,
    <a href="#fld-moving_mesh_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.method">method</a> : string,
    <a href="#fld-solution.t0">t0</a> : real,
    <a href="#fld-solution.tend">tEnd</a> : real,
    <a href="#fld-solution.numpde">numPde</a> : int,
    <a href="#fld-solution.numode">numOde</a> : int,
    <a href="#fld-solution.xs">xs</a> : RealVector.vector,
    <a href="#fld-solution.ts">ts</a> : RealVector.vector,
    <a href="#fld-solution.ufinal">uFinal</a> : RealVector.vector vector,
    <a href="#fld-solution.vfinal">vFinal</a> : RealVector.vector,
    <a href="#fld-solution.xhistory">xHistory</a> : RealVector.vector vector,
    <a href="#fld-solution.uhistory">uHistory</a> : RealVector.vector vector vector,
    <a href="#fld-solution.evalat">evalAt</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.steps">steps</a> : int
  }
  val <a href="#val-defaultfdoptions">defaultFdOptions</a> : fd_options
  val <a href="#val-defaultcollocationoptions">defaultCollocationOptions</a> : collocation_options
  val <a href="#val-defaultkelleroptions">defaultKellerOptions</a> : keller_options
  val <a href="#val-defaultmovingmeshoptions">defaultMovingMeshOptions</a> : moving_mesh_options
  val <a href="#val-solvefd">solveFd</a> : fd_options -&gt; {
    <a href="#fld-solvefd.pde">pde</a> : flux_pde,
    <a href="#fld-solvefd.xs">xs</a> : RealVector.vector,
    <a href="#fld-solvefd.t0">t0</a> : real,
    <a href="#fld-solvefd.t1">t1</a> : real,
    <a href="#fld-solvefd.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; solution
  val <a href="#val-solvecollocation">solveCollocation</a> : collocation_options -&gt; {
    <a href="#fld-solvecollocation.pde">pde</a> : flux_pde,
    <a href="#fld-solvecollocation.breakpoints">breakpoints</a> : RealVector.vector,
    <a href="#fld-solvecollocation.t0">t0</a> : real,
    <a href="#fld-solvecollocation.t1">t1</a> : real,
    <a href="#fld-solvecollocation.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; solution
  val <a href="#val-solvekellerbox">solveKellerBox</a> : keller_options -&gt; {
    <a href="#fld-solvekellerbox.numvars">numVars</a> : int,
    <a href="#fld-solvekellerbox.numleftbc">numLeftBc</a> : int,
    <a href="#fld-solvekellerbox.residual">residual</a> : {
      x : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      ut : RealVector.vector
    } -&gt; RealVector.vector,
    <a href="#fld-solvekellerbox.leftbc">leftBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solvekellerbox.rightbc">rightBc</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solvekellerbox.xs">xs</a> : RealVector.vector,
    <a href="#fld-solvekellerbox.t0">t0</a> : real,
    <a href="#fld-solvekellerbox.t1">t1</a> : real,
    <a href="#fld-solvekellerbox.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; solution
  val <a href="#val-solvemovingmesh">solveMovingMesh</a> : moving_mesh_options -&gt; {
    <a href="#fld-solvemovingmesh.pde">pde</a> : flux_pde,
    <a href="#fld-solvemovingmesh.xs">xs</a> : RealVector.vector,
    <a href="#fld-solvemovingmesh.t0">t0</a> : real,
    <a href="#fld-solvemovingmesh.t1">t1</a> : real,
    <a href="#fld-solvemovingmesh.u0">u0</a> : real -&gt; RealVector.vector
  } -&gt; solution
end
</pre>

## Coordinate, boundary, and method types

### <a name="type-geometry"></a>`geometry`

```sml
datatype geometry =
    Cartesian
  | Cylindrical
  | Spherical
```

1D spatial coordinate geometry determining polar divergence weight `x^m`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cartesian"></a>`Cartesian` |  | Planar Cartesian coordinates (`m = 0`). |
| <a name="con-cylindrical"></a>`Cylindrical` |  | Axisymmetric cylindrical polar coordinates (`m = 1`). |
| <a name="con-spherical"></a>`Spherical` |  | Spherically symmetric polar coordinates (`m = 2`). |

### <a name="type-boundary_cond"></a>`boundary_cond`

```sml
datatype boundary_cond =
    Dirichlet of real * RealVector.vector -> RealVector.vector
  | Flux of real * RealVector.vector * RealVector.vector -> RealVector.vector
  | GeneralBc of {
      beta : real * RealVector.vector * RealVector.vector -> RealVector.vector,
      gamma : real * RealVector.vector * RealVector.vector -> RealVector.vector
    }
```

Boundary condition at `x = x0` or `x = xN` for an `npde`\-component system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirichlet"></a>`Dirichlet` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="con-flux"></a>`Flux` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` | Essential condition `u(t) = g(t, v)` where `v` is the auxiliary ODE vector. |
| <a name="con-generalbc"></a>`GeneralBc` | `{ beta : real * RealVector.vector * RealVector.vector -> RealVector.vector, gamma : real * RealVector.vector * RealVector.vector -> RealVector.vector }` | Natural flux condition `R(t, u, u_x, v) = g(t, u, v)` at the boundary. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalbc.beta"></a>`beta` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-generalbc.gamma"></a>`gamma` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |

General NAG condition `beta_i(t, u, v) * R_i + gamma_i(t, u, v) = 0`.

### <a name="type-mmpde_kind"></a>`mmpde_kind`

```sml
datatype mmpde_kind =
    Mmpde5
  | Mmpde6
```

Moving-mesh PDE formulation for adaptive 1D front tracking (`d03pp`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mmpde5"></a>`Mmpde5` |  | Explicit-velocity parabolic moving-mesh PDE `tau * x_t = (M * x_xi)_xi`. |
| <a name="con-mmpde6"></a>`Mmpde6` |  | Implicit elliptic-velocity moving-mesh PDE `-tau * x_{xi xi t} = (M * x_xi)_xi`. |

### <a name="type-coupled_ode"></a>`coupled_ode`

```sml
type coupled_ode = {
  numOde : int,
  v0 : RealVector.vector,
  vp0 : RealVector.vector option,
  varKinds : Dae.var_kind vector option,
  residual : {
    t : real,
    v : RealVector.vector,
    vp : RealVector.vector,
    uAt : int -> RealVector.vector
  } -> RealVector.vector
}
```

Optional coupled auxiliary ODE/DAE system `F(t, v, v', uGrid) = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coupled_ode.numode"></a>`numOde` | `int` |  |
| <a name="fld-coupled_ode.v0"></a>`v0` | `RealVector.vector` |  |
| <a name="fld-coupled_ode.vp0"></a>`vp0` | `RealVector.vector option` |  |
| <a name="fld-coupled_ode.varkinds"></a>`varKinds` | `Dae.var_kind vector option` |  |
| <a name="fld-coupled_ode.residual"></a>`residual` | `{ t : real, v : RealVector.vector, vp : RealVector.vector, uAt : int -> RealVector.vector } -> RealVector.vector` |  |

### <a name="type-flux_pde"></a>`flux_pde`

```sml
type flux_pde = {
  numPde : int,
  geometry : geometry,
  pMatrix : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> Tensor.f64) option,
  flux : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
  source : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
  leftBc : boundary_cond,
  rightBc : boundary_cond,
  coupledOde : coupled_ode option
}
```

Flux-form 1D parabolic PDE `P(x,t,u,ux) u_t + Q(x,t,u,ux,v) = x^(-m) (x^m R(x,t,u,ux,v))_x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flux_pde.numpde"></a>`numPde` | `int` |  |
| <a name="fld-flux_pde.geometry"></a>`geometry` | `geometry` |  |
| <a name="fld-flux_pde.pmatrix"></a>`pMatrix` | `({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> Tensor.f64) option` |  |
| <a name="fld-flux_pde.flux"></a>`flux` | `{x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector` |  |
| <a name="fld-flux_pde.source"></a>`source` | `{x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector` |  |
| <a name="fld-flux_pde.leftbc"></a>`leftBc` | `boundary_cond` |  |
| <a name="fld-flux_pde.rightbc"></a>`rightBc` | `boundary_cond` |  |
| <a name="fld-flux_pde.coupledode"></a>`coupledOde` | `coupled_ode option` |  |

### <a name="type-fd_options"></a>`fd_options`

```sml
type fd_options = {
  rtol : real,
  atol : real,
  initialStep : real option,
  maxStep : real option,
  limits : PdeLimits.t option
}
```

Configuration options for Skeel-Berzins finite-difference MOL (`d03pc`, `d03ph`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fd_options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-fd_options.atol"></a>`atol` | `real` |  |
| <a name="fld-fd_options.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-fd_options.maxstep"></a>`maxStep` | `real option` |  |
| <a name="fld-fd_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-collocation_options"></a>`collocation_options`

```sml
type collocation_options = {
  polyDegree : int,
  rtol : real,
  atol : real,
  initialStep : real option,
  maxStep : real option,
  limits : PdeLimits.t option
}
```

Configuration options for piecewise C0 Chebyshev/Gauss-Legendre collocation (`d03pd`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-collocation_options.polydegree"></a>`polyDegree` | `int` |  |
| <a name="fld-collocation_options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-collocation_options.atol"></a>`atol` | `real` |  |
| <a name="fld-collocation_options.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-collocation_options.maxstep"></a>`maxStep` | `real option` |  |
| <a name="fld-collocation_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-keller_options"></a>`keller_options`

```sml
type keller_options = {
  numSteps : int,
  newtonTol : real,
  maxNewtonIter : int,
  limits : PdeLimits.t option
}
```

Configuration options for the second-order Keller Box scheme (`d03pr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keller_options.numsteps"></a>`numSteps` | `int` |  |
| <a name="fld-keller_options.newtontol"></a>`newtonTol` | `real` |  |
| <a name="fld-keller_options.maxnewtoniter"></a>`maxNewtonIter` | `int` |  |
| <a name="fld-keller_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-moving_mesh_options"></a>`moving_mesh_options`

```sml
type moving_mesh_options = {
  mmpde : mmpde_kind,
  tau : real,
  alpha : real,
  beta : real,
  smoothPasses : int,
  monitor : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector} -> real) option,
  rtol : real,
  atol : real,
  initialStep : real option,
  maxStep : real option,
  limits : PdeLimits.t option
}
```

Configuration options for adaptive moving-mesh PDE integration (`d03pp`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moving_mesh_options.mmpde"></a>`mmpde` | `mmpde_kind` |  |
| <a name="fld-moving_mesh_options.tau"></a>`tau` | `real` |  |
| <a name="fld-moving_mesh_options.alpha"></a>`alpha` | `real` |  |
| <a name="fld-moving_mesh_options.beta"></a>`beta` | `real` |  |
| <a name="fld-moving_mesh_options.smoothpasses"></a>`smoothPasses` | `int` |  |
| <a name="fld-moving_mesh_options.monitor"></a>`monitor` | `({x : real, t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector} -> real) option` |  |
| <a name="fld-moving_mesh_options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-moving_mesh_options.atol"></a>`atol` | `real` |  |
| <a name="fld-moving_mesh_options.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-moving_mesh_options.maxstep"></a>`maxStep` | `real option` |  |
| <a name="fld-moving_mesh_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  method : string,
  t0 : real,
  tEnd : real,
  numPde : int,
  numOde : int,
  xs : RealVector.vector,
  ts : RealVector.vector,
  uFinal : RealVector.vector vector,
  vFinal : RealVector.vector,
  xHistory : RealVector.vector vector,
  uHistory : RealVector.vector vector vector,
  evalAt : real -> RealVector.vector,
  steps : int
}
```

Immutable 1D MOL solution with final spatial profile, time history, and interpolation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.method"></a>`method` | `string` |  |
| <a name="fld-solution.t0"></a>`t0` | `real` |  |
| <a name="fld-solution.tend"></a>`tEnd` | `real` |  |
| <a name="fld-solution.numpde"></a>`numPde` | `int` |  |
| <a name="fld-solution.numode"></a>`numOde` | `int` |  |
| <a name="fld-solution.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solution.ts"></a>`ts` | `RealVector.vector` |  |
| <a name="fld-solution.ufinal"></a>`uFinal` | `RealVector.vector vector` |  |
| <a name="fld-solution.vfinal"></a>`vFinal` | `RealVector.vector` |  |
| <a name="fld-solution.xhistory"></a>`xHistory` | `RealVector.vector vector` |  |
| <a name="fld-solution.uhistory"></a>`uHistory` | `RealVector.vector vector vector` |  |
| <a name="fld-solution.evalat"></a>`evalAt` | `real -> RealVector.vector` |  |
| <a name="fld-solution.steps"></a>`steps` | `int` |  |

## Default options

### <a name="val-defaultfdoptions"></a>`defaultFdOptions`

```sml
val defaultFdOptions : fd_options
```

Default Skeel-Berzins FD MOL options (`rtol = 1e-6`, `atol = 1e-9`).

### <a name="val-defaultcollocationoptions"></a>`defaultCollocationOptions`

```sml
val defaultCollocationOptions : collocation_options
```

Default piecewise C0 collocation options (`polyDegree = 3`, `rtol = 1e-6`, `atol = 1e-9`).

### <a name="val-defaultkelleroptions"></a>`defaultKellerOptions`

```sml
val defaultKellerOptions : keller_options
```

Default Keller Box options (`numSteps = 100`, `newtonTol = 1e-10`, `maxNewtonIter = 20`).

### <a name="val-defaultmovingmeshoptions"></a>`defaultMovingMeshOptions`

```sml
val defaultMovingMeshOptions : moving_mesh_options
```

Default moving-mesh options ([`Mmpde5`](#con-mmpde5), `tau = 1e-3`, `alpha = 1.0`, `beta = 0.0`, `smoothPasses = 3`).

## Solvers

### <a name="val-solvefd"></a>`solveFd`

```sml
val solveFd : fd_options -> {
  pde : flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> solution
```

`solveFd opts spec` integrates a 1D flux-form PDE with optional coupled ODE/DAEs by Skeel-Berzins FD.

Uses banded stiff BDF (Ivp.Bdf) when `pMatrix = NONE`, `coupledOde = NONE`,
and boundary conditions are explicit [`Dirichlet`](#con-dirichlet) or [`Flux`](#con-flux), and delegates to
Dae.solve (Dae.BdfDassl) for general `pMatrix`, [`GeneralBc`](#con-generalbc), or coupled ODE/DAEs.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid grid, configuration, boundaries, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03pc`, `d03ph`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvefd.pde"></a>`pde` | `flux_pde` |  |
| <a name="fld-solvefd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solvefd.t0"></a>`t0` | `real` |  |
| <a name="fld-solvefd.t1"></a>`t1` | `real` |  |
| <a name="fld-solvefd.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-solvecollocation"></a>`solveCollocation`

```sml
val solveCollocation : collocation_options -> {
  pde : flux_pde,
  breakpoints : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> solution
```

`solveCollocation opts spec` integrates a 1D flux-form PDE via piecewise C0 Gauss-Legendre collocation.

Places `polyDegree + 1` Chebyshev-Gauss-Lobatto nodes on each subinterval of `breakpoints`,
collocates the PDE at the `polyDegree - 1` interior Gauss-Legendre points, enforces
flux continuity across breakpoints, and integrates the resulting banded DAE via Dae.solve.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid degree, breakpoints, boundaries, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03pd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvecollocation.pde"></a>`pde` | `flux_pde` |  |
| <a name="fld-solvecollocation.breakpoints"></a>`breakpoints` | `RealVector.vector` |  |
| <a name="fld-solvecollocation.t0"></a>`t0` | `real` |  |
| <a name="fld-solvecollocation.t1"></a>`t1` | `real` |  |
| <a name="fld-solvecollocation.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-solvekellerbox"></a>`solveKellerBox`

```sml
val solveKellerBox : keller_options -> {
  numVars : int,
  numLeftBc : int,
  residual : {
    x : real,
    t : real,
    u : RealVector.vector,
    ux : RealVector.vector,
    ut : RealVector.vector
  } -> RealVector.vector,
  leftBc : real * RealVector.vector -> RealVector.vector,
  rightBc : real * RealVector.vector -> RealVector.vector,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> solution
```

`solveKellerBox opts spec` integrates a 1D first-order PDE system via the second-order Keller Box scheme.

Solves `residual {x, t, u, ux, ut} = 0` centered on each space-time cell
`[x_j, x_{j+1}] x [t^n, t^{n+1}]` subject to `leftBc` (`numLeft` equations)
and `rightBc` (`numVars - numLeft` equations) using Newton iteration with banded LU.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid grid, boundary counts, convergence failure, singularity, or limits.

**Equivalents** NAG Mark 31.1 `d03pr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvekellerbox.numvars"></a>`numVars` | `int` |  |
| <a name="fld-solvekellerbox.numleftbc"></a>`numLeftBc` | `int` |  |
| <a name="fld-solvekellerbox.residual"></a>`residual` | `{ x : real, t : real, u : RealVector.vector, ux : RealVector.vector, ut : RealVector.vector } -> RealVector.vector` |  |
| <a name="fld-solvekellerbox.leftbc"></a>`leftBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solvekellerbox.rightbc"></a>`rightBc` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solvekellerbox.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solvekellerbox.t0"></a>`t0` | `real` |  |
| <a name="fld-solvekellerbox.t1"></a>`t1` | `real` |  |
| <a name="fld-solvekellerbox.u0"></a>`u0` | `real -> RealVector.vector` |  |

### <a name="val-solvemovingmesh"></a>`solveMovingMesh`

```sml
val solveMovingMesh : moving_mesh_options -> {
  pde : flux_pde,
  xs : RealVector.vector,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector
} -> solution
```

`solveMovingMesh opts spec` integrates a 1D parabolic PDE with adaptive `MMPDE5` or `MMPDE6` moving nodes.

Couples the ALE-frame PDE discretization to the smoothed monitor-driven moving-mesh
equation over `[x_0, x_{N-1}]` and integrates the banded DAE via Dae.solve.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid grid, configuration, mesh tangling, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03pp`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvemovingmesh.pde"></a>`pde` | `flux_pde` |  |
| <a name="fld-solvemovingmesh.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solvemovingmesh.t0"></a>`t0` | `real` |  |
| <a name="fld-solvemovingmesh.t1"></a>`t1` | `real` |  |
| <a name="fld-solvemovingmesh.u0"></a>`u0` | `real -> RealVector.vector` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_1d\_mol\_sig.sml; do not edit.</sub>
