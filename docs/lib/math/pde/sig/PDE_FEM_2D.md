# signature PDE_FEM_2D

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_FEM_2D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_fem\_2d\_sig.sml](../../../../../lib/math/pde/pde_fem_2d_sig.sml) |

## Synopsis

```sml
signature PDE_FEM_2D
structure PdeFem2d :> PDE_FEM_2D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdeFem2d`](../str/PdeFem2d.md) | 2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method over Geom2dFemMesh.fem\_mesh with exact Dunavant triangle quadrature (up to degree 6), Dirichlet/Neumann/Robin assembly matching Geom2dFemMesh.femSparsityPattern, and steady elliptic plus transient parabolic (Crank-Nicolson / BDF2) solvers. | [lib/math/pde/pde\_fem\_2d.sml](../../../../../lib/math/pde/pde_fem_2d.sml) |

2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method
over Geom2dFemMesh.fem\_mesh using exact Dunavant quadrature (up to degree 6),
Dirichlet/Neumann/Robin boundary assembly matching Geom2dFemMesh.femSparsityPattern,
and steady elliptic plus transient parabolic (Crank-Nicolson / BDF2) solvers.

**Equivalents** NAG Mark 31.1 `D03`/`D06` (`d06cb`); FEniCS / scikit-fem P1/P2
triangular Lagrange FEM.

## Contents

[Element order, diffusion tensor, boundary, and DOF map types](#element-order-diffusion-tensor-boundary-and-dof-map-types) &middot;
[Defaults and helpers](#defaults-and-helpers) &middot;
[DOF mapping, assembly, solvers, and error norms](#dof-mapping-assembly-solvers-and-error-norms)

## Interface

<pre>
signature PDE_FEM_2D =
sig
  datatype <a href="#type-order">order</a> = datatype Geom2dFemMesh.fem_element_order
  type <a href="#type-diffusion_tensor">diffusion_tensor</a> = {
    <a href="#fld-diffusion_tensor.kxx">kxx</a> : real,
    <a href="#fld-diffusion_tensor.kxy">kxy</a> : real,
    <a href="#fld-diffusion_tensor.kyx">kyx</a> : real,
    <a href="#fld-diffusion_tensor.kyy">kyy</a> : real
  }
  datatype <a href="#type-fem_bc">fem_bc</a> =
      <a href="#con-femdirichlet">FemDirichlet</a> of Geom2d.point -&gt; real
    | <a href="#con-femneumann">FemNeumann</a> of Geom2d.point -&gt; real
    | <a href="#con-femrobin">FemRobin</a> of Geom2d.point -&gt; {alpha : real, beta : real}
  datatype <a href="#type-fem_solver">fem_solver</a> =
      <a href="#con-femdirect">FemDirect</a>
    | <a href="#con-femamgcg">FemAmgCg</a>
    | <a href="#con-femamggmres">FemAmgGmres</a>
  datatype <a href="#type-parabolic_scheme">parabolic_scheme</a> =
      <a href="#con-cranknicolson">CrankNicolson</a>
    | <a href="#con-bdf2">Bdf2</a>
  type <a href="#type-dof_map">dof_map</a> = {
    <a href="#fld-dof_map.order">order</a> : order,
    <a href="#fld-dof_map.numdofs">numDofs</a> : int,
    <a href="#fld-dof_map.dofcoords">dofCoords</a> : Geom2d.point vector,
    <a href="#fld-dof_map.dofmarkers">dofMarkers</a> : int vector,
    <a href="#fld-dof_map.elemdofs">elemDofs</a> : int vector vector,
    <a href="#fld-dof_map.sparsity">sparsity</a> : Geom2dFemMesh.sparsity_pattern
  }
  type <a href="#type-elliptic_problem">elliptic_problem</a> = {
    <a href="#fld-elliptic_problem.diffusion">diffusion</a> : Geom2d.point -&gt; diffusion_tensor,
    <a href="#fld-elliptic_problem.convection">convection</a> : (Geom2d.point -&gt; Geom2d.vec) option,
    <a href="#fld-elliptic_problem.reaction">reaction</a> : (Geom2d.point -&gt; real) option,
    <a href="#fld-elliptic_problem.source">source</a> : Geom2d.point -&gt; real,
    <a href="#fld-elliptic_problem.bcformarker">bcForMarker</a> : int -&gt; fem_bc option
  }
  type <a href="#type-parabolic_problem">parabolic_problem</a> = {
    <a href="#fld-parabolic_problem.capacity">capacity</a> : (Geom2d.point -&gt; real) option,
    <a href="#fld-parabolic_problem.diffusion">diffusion</a> : Geom2d.point -&gt; diffusion_tensor,
    <a href="#fld-parabolic_problem.convection">convection</a> : (Geom2d.point -&gt; Geom2d.vec) option,
    <a href="#fld-parabolic_problem.reaction">reaction</a> : (Geom2d.point -&gt; real) option,
    <a href="#fld-parabolic_problem.source">source</a> : Geom2d.point * real -&gt; real,
    <a href="#fld-parabolic_problem.bcformarker">bcForMarker</a> : int * real -&gt; fem_bc option,
    <a href="#fld-parabolic_problem.u0">u0</a> : Geom2d.point -&gt; real,
    <a href="#fld-parabolic_problem.t0">t0</a> : real,
    <a href="#fld-parabolic_problem.t1">t1</a> : real
  }
  type <a href="#type-elliptic_options">elliptic_options</a> = {
    <a href="#fld-elliptic_options.order">order</a> : order,
    <a href="#fld-elliptic_options.quaddegree">quadDegree</a> : int,
    <a href="#fld-elliptic_options.solver">solver</a> : fem_solver,
    <a href="#fld-elliptic_options.tol">tol</a> : real,
    <a href="#fld-elliptic_options.maxiter">maxIter</a> : int,
    <a href="#fld-elliptic_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-parabolic_options">parabolic_options</a> = {
    <a href="#fld-parabolic_options.order">order</a> : order,
    <a href="#fld-parabolic_options.quaddegree">quadDegree</a> : int,
    <a href="#fld-parabolic_options.scheme">scheme</a> : parabolic_scheme,
    <a href="#fld-parabolic_options.numsteps">numSteps</a> : int,
    <a href="#fld-parabolic_options.solver">solver</a> : fem_solver,
    <a href="#fld-parabolic_options.tol">tol</a> : real,
    <a href="#fld-parabolic_options.maxiter">maxIter</a> : int,
    <a href="#fld-parabolic_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-assembly">assembly</a> = {
    <a href="#fld-assembly.dofmap">dofMap</a> : dof_map,
    <a href="#fld-assembly.stiffness">stiffness</a> : SparseMat.f64,
    <a href="#fld-assembly.mass">mass</a> : SparseMat.f64,
    <a href="#fld-assembly.load">load</a> : Tensor.f64,
    <a href="#fld-assembly.dirichletdofs">dirichletDofs</a> : (int * real) vector
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.order">order</a> : order,
    <a href="#fld-solution.mesh">mesh</a> : Geom2dFemMesh.fem_mesh,
    <a href="#fld-solution.dofmap">dofMap</a> : dof_map,
    <a href="#fld-solution.values">values</a> : RealVector.vector,
    <a href="#fld-solution.residualnorm">residualNorm</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.converged">converged</a> : bool,
    <a href="#fld-solution.evalat">evalAt</a> : Geom2d.point -&gt; real option
  }
  val <a href="#val-isotropic">isotropic</a> : real -&gt; diffusion_tensor
  val <a href="#val-defaultellipticoptions">defaultEllipticOptions</a> : elliptic_options
  val <a href="#val-defaultparabolicoptions">defaultParabolicOptions</a> : parabolic_options
  val <a href="#val-builddofmap">buildDofMap</a> : order -&gt; Geom2dFemMesh.fem_mesh -&gt; dof_map
  val <a href="#val-assembleelliptic">assembleElliptic</a> : elliptic_options -&gt; Geom2dFemMesh.fem_mesh -&gt; elliptic_problem -&gt; assembly
  val <a href="#val-solveelliptic">solveElliptic</a> : elliptic_options -&gt; Geom2dFemMesh.fem_mesh -&gt; elliptic_problem -&gt; solution
  val <a href="#val-solveparabolic">solveParabolic</a> : parabolic_options -&gt; Geom2dFemMesh.fem_mesh -&gt; parabolic_problem -&gt; solution
  val <a href="#val-l2error">l2Error</a> : solution -&gt; (Geom2d.point -&gt; real) -&gt; real
  val <a href="#val-h1error">h1Error</a> : solution -&gt; (Geom2d.point -&gt; real) -&gt; (Geom2d.point -&gt; Geom2d.vec) -&gt; {
    <a href="#fld-h1error.l2">l2</a> : real,
    <a href="#fld-h1error.h1semi">h1Semi</a> : real,
    <a href="#fld-h1error.h1">h1</a> : real
  }
end
</pre>

## Element order, diffusion tensor, boundary, and DOF map types

### <a name="type-order"></a>`order`

```sml
datatype order = datatype Geom2dFemMesh.fem_element_order
```

Lagrange triangular finite-element order shared with Geom2dFemMesh.fem\_element\_order.

### <a name="type-diffusion_tensor"></a>`diffusion_tensor`

```sml
type diffusion_tensor = {
  kxx : real,
  kxy : real,
  kyx : real,
  kyy : real
}
```

2x2 diffusion tensor `[[kxx, kxy], [kyx, kyy]]` in `-div(K grad u)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffusion_tensor.kxx"></a>`kxx` | `real` |  |
| <a name="fld-diffusion_tensor.kxy"></a>`kxy` | `real` |  |
| <a name="fld-diffusion_tensor.kyx"></a>`kyx` | `real` |  |
| <a name="fld-diffusion_tensor.kyy"></a>`kyy` | `real` |  |

### <a name="type-fem_bc"></a>`fem_bc`

```sml
datatype fem_bc =
    FemDirichlet of Geom2d.point -> real
  | FemNeumann of Geom2d.point -> real
  | FemRobin of Geom2d.point -> {alpha : real, beta : real}
```

Boundary condition applied to boundary edges and DOFs matching a boundary marker.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-femdirichlet"></a>`FemDirichlet` | `Geom2d.point -> real` |  |
| <a name="con-femneumann"></a>`FemNeumann` | `Geom2d.point -> real` | Essential Dirichlet condition `u(p) = g(p)`. |
| <a name="con-femrobin"></a>`FemRobin` | `Geom2d.point -> {alpha : real, beta : real}` | Natural Neumann flux condition `n . (K grad u) = g(p)`. |

Robin boundary condition `n . (K grad u) + alpha(p) * u = beta(p)`.

### <a name="type-fem_solver"></a>`fem_solver`

```sml
datatype fem_solver =
    FemDirect
  | FemAmgCg
  | FemAmgGmres
```

Linear solver backend for assembled sparse FEM systems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-femdirect"></a>`FemDirect` |  | Direct sparse Cholesky/LU factorization (SparseDirect.solve). |
| <a name="con-femamgcg"></a>`FemAmgCg` |  | AMG-preconditioned Conjugate Gradient for symmetric positive-definite systems. |
| <a name="con-femamggmres"></a>`FemAmgGmres` |  | AMG-preconditioned restarted GMRES for general non-symmetric systems. |

### <a name="type-parabolic_scheme"></a>`parabolic_scheme`

```sml
datatype parabolic_scheme =
    CrankNicolson
  | Bdf2
```

Implicit time-stepping scheme for transient parabolic 2D FEM.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cranknicolson"></a>`CrankNicolson` |  | Second-order A-stable trapezoidal rule `(M + dt/2 K) u^{n+1} = (M - dt/2 K) u^n + ...`. |
| <a name="con-bdf2"></a>`Bdf2` |  | Second-order L-stable BDF2 with implicit Euler startup step. |

### <a name="type-dof_map"></a>`dof_map`

```sml
type dof_map = {
  order : order,
  numDofs : int,
  dofCoords : Geom2d.point vector,
  dofMarkers : int vector,
  elemDofs : int vector vector,
  sparsity : Geom2dFemMesh.sparsity_pattern
}
```

Degree-of-freedom numbering, node coordinates, element connectivity, and CSR pattern (`d06cb`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dof_map.order"></a>`order` | `order` |  |
| <a name="fld-dof_map.numdofs"></a>`numDofs` | `int` |  |
| <a name="fld-dof_map.dofcoords"></a>`dofCoords` | `Geom2d.point vector` |  |
| <a name="fld-dof_map.dofmarkers"></a>`dofMarkers` | `int vector` |  |
| <a name="fld-dof_map.elemdofs"></a>`elemDofs` | `int vector vector` |  |
| <a name="fld-dof_map.sparsity"></a>`sparsity` | `Geom2dFemMesh.sparsity_pattern` |  |

### <a name="type-elliptic_problem"></a>`elliptic_problem`

```sml
type elliptic_problem = {
  diffusion : Geom2d.point -> diffusion_tensor,
  convection : (Geom2d.point -> Geom2d.vec) option,
  reaction : (Geom2d.point -> real) option,
  source : Geom2d.point -> real,
  bcForMarker : int -> fem_bc option
}
```

Steady 2D elliptic FEM problem `-div(K grad u) + b . grad u + c u = f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elliptic_problem.diffusion"></a>`diffusion` | `Geom2d.point -> diffusion_tensor` |  |
| <a name="fld-elliptic_problem.convection"></a>`convection` | `(Geom2d.point -> Geom2d.vec) option` |  |
| <a name="fld-elliptic_problem.reaction"></a>`reaction` | `(Geom2d.point -> real) option` |  |
| <a name="fld-elliptic_problem.source"></a>`source` | `Geom2d.point -> real` |  |
| <a name="fld-elliptic_problem.bcformarker"></a>`bcForMarker` | `int -> fem_bc option` |  |

### <a name="type-parabolic_problem"></a>`parabolic_problem`

```sml
type parabolic_problem = {
  capacity : (Geom2d.point -> real) option,
  diffusion : Geom2d.point -> diffusion_tensor,
  convection : (Geom2d.point -> Geom2d.vec) option,
  reaction : (Geom2d.point -> real) option,
  source : Geom2d.point * real -> real,
  bcForMarker : int * real -> fem_bc option,
  u0 : Geom2d.point -> real,
  t0 : real,
  t1 : real
}
```

Transient 2D parabolic FEM problem `rho u_t - div(K grad u) + b . grad u + c u = f(p, t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parabolic_problem.capacity"></a>`capacity` | `(Geom2d.point -> real) option` |  |
| <a name="fld-parabolic_problem.diffusion"></a>`diffusion` | `Geom2d.point -> diffusion_tensor` |  |
| <a name="fld-parabolic_problem.convection"></a>`convection` | `(Geom2d.point -> Geom2d.vec) option` |  |
| <a name="fld-parabolic_problem.reaction"></a>`reaction` | `(Geom2d.point -> real) option` |  |
| <a name="fld-parabolic_problem.source"></a>`source` | `Geom2d.point * real -> real` |  |
| <a name="fld-parabolic_problem.bcformarker"></a>`bcForMarker` | `int * real -> fem_bc option` |  |
| <a name="fld-parabolic_problem.u0"></a>`u0` | `Geom2d.point -> real` |  |
| <a name="fld-parabolic_problem.t0"></a>`t0` | `real` |  |
| <a name="fld-parabolic_problem.t1"></a>`t1` | `real` |  |

### <a name="type-elliptic_options"></a>`elliptic_options`

```sml
type elliptic_options = {
  order : order,
  quadDegree : int,
  solver : fem_solver,
  tol : real,
  maxIter : int,
  limits : PdeLimits.t option
}
```

Configuration options for steady 2D FEM elliptic solves.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elliptic_options.order"></a>`order` | `order` |  |
| <a name="fld-elliptic_options.quaddegree"></a>`quadDegree` | `int` |  |
| <a name="fld-elliptic_options.solver"></a>`solver` | `fem_solver` |  |
| <a name="fld-elliptic_options.tol"></a>`tol` | `real` |  |
| <a name="fld-elliptic_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-elliptic_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-parabolic_options"></a>`parabolic_options`

```sml
type parabolic_options = {
  order : order,
  quadDegree : int,
  scheme : parabolic_scheme,
  numSteps : int,
  solver : fem_solver,
  tol : real,
  maxIter : int,
  limits : PdeLimits.t option
}
```

Configuration options for transient 2D FEM parabolic solves.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parabolic_options.order"></a>`order` | `order` |  |
| <a name="fld-parabolic_options.quaddegree"></a>`quadDegree` | `int` |  |
| <a name="fld-parabolic_options.scheme"></a>`scheme` | `parabolic_scheme` |  |
| <a name="fld-parabolic_options.numsteps"></a>`numSteps` | `int` |  |
| <a name="fld-parabolic_options.solver"></a>`solver` | `fem_solver` |  |
| <a name="fld-parabolic_options.tol"></a>`tol` | `real` |  |
| <a name="fld-parabolic_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-parabolic_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-assembly"></a>`assembly`

```sml
type assembly = {
  dofMap : dof_map,
  stiffness : SparseMat.f64,
  mass : SparseMat.f64,
  load : Tensor.f64,
  dirichletDofs : (int * real) vector
}
```

Assembled CSR stiffness matrix, mass matrix, load vector, and DOF map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assembly.dofmap"></a>`dofMap` | `dof_map` |  |
| <a name="fld-assembly.stiffness"></a>`stiffness` | `SparseMat.f64` |  |
| <a name="fld-assembly.mass"></a>`mass` | `SparseMat.f64` |  |
| <a name="fld-assembly.load"></a>`load` | `Tensor.f64` |  |
| <a name="fld-assembly.dirichletdofs"></a>`dirichletDofs` | `(int * real) vector` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  order : order,
  mesh : Geom2dFemMesh.fem_mesh,
  dofMap : dof_map,
  values : RealVector.vector,
  residualNorm : real,
  iterations : int,
  converged : bool,
  evalAt : Geom2d.point -> real option
}
```

Immutable 2D FEM solution with nodal values, residual, and point evaluator.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.order"></a>`order` | `order` |  |
| <a name="fld-solution.mesh"></a>`mesh` | `Geom2dFemMesh.fem_mesh` |  |
| <a name="fld-solution.dofmap"></a>`dofMap` | `dof_map` |  |
| <a name="fld-solution.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-solution.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-solution.iterations"></a>`iterations` | `int` |  |
| <a name="fld-solution.converged"></a>`converged` | `bool` |  |
| <a name="fld-solution.evalat"></a>`evalAt` | `Geom2d.point -> real option` |  |

## Defaults and helpers

### <a name="val-isotropic"></a>`isotropic`

```sml
val isotropic : real -> diffusion_tensor
```

`isotropic k` builds the isotropic 2x2 diffusion tensor `k * I`.

### <a name="val-defaultellipticoptions"></a>`defaultEllipticOptions`

```sml
val defaultEllipticOptions : elliptic_options
```

Default steady 2D FEM options (`P1`, `quadDegree = 6`, [`FemDirect`](#con-femdirect), `tol = 1e-10`, `maxIter = 500`).

### <a name="val-defaultparabolicoptions"></a>`defaultParabolicOptions`

```sml
val defaultParabolicOptions : parabolic_options
```

Default transient 2D FEM options (`P1`, `quadDegree = 6`, [`CrankNicolson`](#con-cranknicolson), `numSteps = 40`, [`FemDirect`](#con-femdirect)).

## DOF mapping, assembly, solvers, and error norms

### <a name="val-builddofmap"></a>`buildDofMap`

```sml
val buildDofMap : order -> Geom2dFemMesh.fem_mesh -> dof_map
```

`buildDofMap order mesh` constructs the `P1` or `P2` DOF map matching Geom2dFemMesh.femSparsityPattern.

Assigns vertex DOFs `0 .. nv-1` and, for `P2`, unique undirected edge-midpoint DOFs
`nv .. nv+ne-1` in ascending lexicographic order of `(min(u, v), max(u, v))`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid mesh indices or exceeded [`PdeLimits.default`](../sig/PDE_LIMITS.md#val-default).

**Equivalents** NAG Mark 31.1 `d06cb`.

### <a name="val-assembleelliptic"></a>`assembleElliptic`

```sml
val assembleElliptic : elliptic_options -> Geom2dFemMesh.fem_mesh -> elliptic_problem -> assembly
```

`assembleElliptic opts mesh prob` assembles the CSR stiffness/mass matrices and load vector of `prob`.

Integrates element contributions using exact Dunavant triangle quadrature up to
degree 6, applies Neumann/Robin boundary integrals, and preserves the exact CSR
sparsity pattern of Geom2dFemMesh.femSparsityPattern.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid mesh, quadrature degree, non-finite callbacks, or exceeded limits.

### <a name="val-solveelliptic"></a>`solveElliptic`

```sml
val solveElliptic : elliptic_options -> Geom2dFemMesh.fem_mesh -> elliptic_problem -> solution
```

`solveElliptic opts mesh prob` assembles and solves steady 2D elliptic FEM problem `prob` on `mesh`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid mesh, options, singular matrix, non-finite values, or limits.

### <a name="val-solveparabolic"></a>`solveParabolic`

```sml
val solveParabolic : parabolic_options -> Geom2dFemMesh.fem_mesh -> parabolic_problem -> solution
```

`solveParabolic opts mesh prob` integrates transient parabolic 2D FEM problem `prob` on `mesh`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid time span, mesh, options, singularity, or limits.

### <a name="val-l2error"></a>`l2Error`

```sml
val l2Error : solution -> (Geom2d.point -> real) -> real
```

`l2Error sol uExact` computes the exact Dunavant-integrated L2 error `||u_h - uExact||_{L2(Omega)}`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on non-finite `uExact` evaluation.

### <a name="val-h1error"></a>`h1Error`

```sml
val h1Error : solution -> (Geom2d.point -> real) -> (Geom2d.point -> Geom2d.vec) -> {
  l2 : real,
  h1Semi : real,
  h1 : real
}
```

`h1Error sol uExact gradExact` computes the H1 seminorm and full H1 error of `sol`.

Returns `{l2, h1Semi, h1}` integrated with degree-6 Dunavant quadrature over all elements.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on non-finite callback evaluation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-h1error.l2"></a>`l2` | `real` |  |
| <a name="fld-h1error.h1semi"></a>`h1Semi` | `real` |  |
| <a name="fld-h1error.h1"></a>`h1` | `real` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_fem\_2d\_sig.sml; do not edit.</sub>
