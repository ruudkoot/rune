# structure Pde1dMol

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Pde1dMol**

|  |  |
| --- | --- |
| Signature | [`PDE_1D_MOL`](../sig/PDE_1D_MOL.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/math/pde/pde\_1d\_mol.sml](../../../../../lib/math/pde/pde_1d_mol.sml) |

## Synopsis

```sml
structure Pde1dMol :> PDE_1D_MOL
```

1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: Skeel-Berzins
conservative finite differences, piecewise C0 Chebyshev/Gauss-Legendre
collocation, Keller Box, and adaptive MMPDE5/MMPDE6 moving meshes.

## Members

What each means is on [`PDE_1D_MOL`](../sig/PDE_1D_MOL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`boundary_cond`](../sig/PDE_1D_MOL.md#type-boundary_cond) | `Dirichlet` &#124; `Flux` &#124; `GeneralBc` |
| type | [`collocation_options`](../sig/PDE_1D_MOL.md#type-collocation_options) | `{atol : real, initialStep : real option, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxStep : real option, polyDegree : int, rtol : real}` |
| type | [`coupled_ode`](../sig/PDE_1D_MOL.md#type-coupled_ode) | `{numOde : int, residual : {t : real, uAt : int -> RealVector.vector, v : RealVector.vector, vp : RealVector.vector} -> RealVector.vector, v0 : RealVector.vector, varKinds : Dae.var_kind vector option, vp0 : RealVector.vector option}` |
| type | [`fd_options`](../sig/PDE_1D_MOL.md#type-fd_options) | `{atol : real, initialStep : real option, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxStep : real option, rtol : real}` |
| type | [`flux_pde`](../sig/PDE_1D_MOL.md#type-flux_pde) | `{coupledOde : coupled_ode option, flux : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector, geometry : geometry, leftBc : boundary_cond, numPde : int, pMatrix : ({t : real, u : RealVector.vector, ux : RealVector.vector, x : real} -> real Tensor.t) option, rightBc : boundary_cond, source : {t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector, x : real} -> RealVector.vector}` |
| datatype | [`geometry`](../sig/PDE_1D_MOL.md#type-geometry) | `Cartesian` &#124; `Cylindrical` &#124; `Spherical` |
| type | [`keller_options`](../sig/PDE_1D_MOL.md#type-keller_options) | `{limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxNewtonIter : int, newtonTol : real, numSteps : int}` |
| datatype | [`mmpde_kind`](../sig/PDE_1D_MOL.md#type-mmpde_kind) | `Mmpde5` &#124; `Mmpde6` |
| type | [`moving_mesh_options`](../sig/PDE_1D_MOL.md#type-moving_mesh_options) | `{alpha : real, atol : real, beta : real, initialStep : real option, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxStep : real option, mmpde : mmpde_kind, monitor : ({t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector, x : real} -> real) option, rtol : real, smoothPasses : int, tau : real}` |
| type | [`solution`](../sig/PDE_1D_MOL.md#type-solution) | `{evalAt : real -> RealVector.vector, method : string, numOde : int, numPde : int, steps : int, t0 : real, tEnd : real, ts : RealVector.vector, uFinal : RealVector.vector vector, uHistory : RealVector.vector vector vector, vFinal : RealVector.vector, xHistory : RealVector.vector vector, xs : RealVector.vector}` |
| val | [`defaultCollocationOptions`](../sig/PDE_1D_MOL.md#val-defaultcollocationoptions) | `collocation_options` |
| val | [`defaultFdOptions`](../sig/PDE_1D_MOL.md#val-defaultfdoptions) | `fd_options` |
| val | [`defaultKellerOptions`](../sig/PDE_1D_MOL.md#val-defaultkelleroptions) | `keller_options` |
| val | [`defaultMovingMeshOptions`](../sig/PDE_1D_MOL.md#val-defaultmovingmeshoptions) | `moving_mesh_options` |
| val | [`solveCollocation`](../sig/PDE_1D_MOL.md#val-solvecollocation) | `collocation_options -> {breakpoints : RealVector.vector, pde : flux_pde, t0 : real, t1 : real, u0 : real -> RealVector.vector} -> solution` |
| val | [`solveFd`](../sig/PDE_1D_MOL.md#val-solvefd) | `fd_options -> {pde : flux_pde, t0 : real, t1 : real, u0 : real -> RealVector.vector, xs : RealVector.vector} -> solution` |
| val | [`solveKellerBox`](../sig/PDE_1D_MOL.md#val-solvekellerbox) | `keller_options -> {leftBc : real * RealVector.vector -> RealVector.vector, numLeftBc : int, numVars : int, residual : {t : real, u : RealVector.vector, ut : RealVector.vector, ux : RealVector.vector, x : real} -> RealVector.vector, rightBc : real * RealVector.vector -> RealVector.vector, t0 : real, t1 : real, u0 : real -> RealVector.vector, xs : RealVector.vector} -> solution` |
| val | [`solveMovingMesh`](../sig/PDE_1D_MOL.md#val-solvemovingmesh) | `moving_mesh_options -> {pde : flux_pde, t0 : real, t1 : real, u0 : real -> RealVector.vector, xs : RealVector.vector} -> solution` |

---

<sub>Generated by runedoc from lib/math/pde/pde\_1d\_mol.sml; do not edit.</sub>
