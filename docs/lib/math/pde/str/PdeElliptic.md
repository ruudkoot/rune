# structure PdeElliptic

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **PdeElliptic**

|  |  |
| --- | --- |
| Signature | [`PDE_ELLIPTIC`](../sig/PDE_ELLIPTIC.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/math/pde/pde\_elliptic.sml](../../../../../lib/math/pde/pde_elliptic.sml) |

## Synopsis

```sml
structure PdeElliptic :> PDE_ELLIPTIC
```

2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast
Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP)
for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel
V/W-cycle multigrid, and Algebraic Multigrid ([`SparsePrecond`](../../../sparse/str/SparsePrecond.md) \+ [`SparseKrylov`](../../../sparse/str/SparseKrylov.md)).

## Members

What each means is on [`PDE_ELLIPTIC`](../sig/PDE_ELLIPTIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bc_2d`](../sig/PDE_ELLIPTIC.md#type-bc_2d) | `Dirichlet2d` &#124; `Neumann2d` &#124; `Robin2d` |
| datatype | [`bc_3d`](../sig/PDE_ELLIPTIC.md#type-bc_3d) | `Dirichlet3d` &#124; `Neumann3d` &#124; `Robin3d` |
| type | [`elliptic_2d`](../sig/PDE_ELLIPTIC.md#type-elliptic_2d) | `{a : real * real -> real, bottomBc : bc_2d, bx : real * real -> real, by : real * real -> real, c : real * real -> real, f : real * real -> real, leftBc : bc_2d, nx : int, ny : int, rightBc : bc_2d, topBc : bc_2d, xMax : real, xMin : real, yMax : real, yMin : real}` |
| type | [`elliptic_3d`](../sig/PDE_ELLIPTIC.md#type-elliptic_3d) | `{a : real * real * real -> real, bx : real * real * real -> real, by : real * real * real -> real, bz : real * real * real -> real, c : real * real * real -> real, f : real * real * real -> real, nx : int, ny : int, nz : int, xMax : real, xMaxBc : bc_3d, xMin : real, xMinBc : bc_3d, yMax : real, yMaxBc : bc_3d, yMin : real, yMinBc : bc_3d, zMax : real, zMaxBc : bc_3d, zMin : real, zMinBc : bc_3d}` |
| datatype | [`elliptic_solver`](../sig/PDE_ELLIPTIC.md#type-elliptic_solver) | `GeometricMg` &#124; `AlgebraicMg` &#124; `StoneSip` &#124; `DirectSparse` |
| datatype | [`fast_bc`](../sig/PDE_ELLIPTIC.md#type-fast_bc) | `FastDirichlet` &#124; `FastNeumann` &#124; `FastPeriodic` |
| datatype | [`mg_cycle`](../sig/PDE_ELLIPTIC.md#type-mg_cycle) | `VCycle` &#124; `WCycle` |
| type | [`mg_options`](../sig/PDE_ELLIPTIC.md#type-mg_options) | `{limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxIter : int, postSmooth : int, preSmooth : int, solver : elliptic_solver, tol : real}` |
| type | [`result_2d`](../sig/PDE_ELLIPTIC.md#type-result_2d) | `{converged : bool, iterations : int, method : string, nx : int, ny : int, residualNorm : real, u : real Tensor.t}` |
| type | [`result_3d`](../sig/PDE_ELLIPTIC.md#type-result_3d) | `{converged : bool, iterations : int, method : string, nx : int, ny : int, nz : int, residualNorm : real, u : real Tensor.t}` |
| type | [`sip_options`](../sig/PDE_ELLIPTIC.md#type-sip_options) | `{alpha : real, cyclicAlpha : bool, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxIter : int, omega : real, tol : real}` |
| type | [`stencil_2d`](../sig/PDE_ELLIPTIC.md#type-stencil_2d) | `{aE : real Tensor.t, aN : real Tensor.t, aP : real Tensor.t, aS : real Tensor.t, aW : real Tensor.t, nx : int, ny : int, rhs : real Tensor.t}` |
| type | [`stencil_3d`](../sig/PDE_ELLIPTIC.md#type-stencil_3d) | `{aB : real Tensor.t, aE : real Tensor.t, aN : real Tensor.t, aP : real Tensor.t, aS : real Tensor.t, aT : real Tensor.t, aW : real Tensor.t, nx : int, ny : int, nz : int, rhs : real Tensor.t}` |
| val | [`assemble2d`](../sig/PDE_ELLIPTIC.md#val-assemble2d) | `elliptic_2d -> {matrix : real SparseMat.t, rhs : real Tensor.t, stencil : stencil_2d}` |
| val | [`assemble3d`](../sig/PDE_ELLIPTIC.md#val-assemble3d) | `elliptic_3d -> {matrix : real SparseMat.t, rhs : real Tensor.t, stencil : stencil_3d}` |
| val | [`defaultMgOptions`](../sig/PDE_ELLIPTIC.md#val-defaultmgoptions) | `mg_options` |
| val | [`defaultSipOptions`](../sig/PDE_ELLIPTIC.md#val-defaultsipoptions) | `sip_options` |
| val | [`solve2d`](../sig/PDE_ELLIPTIC.md#val-solve2d) | `mg_options -> elliptic_2d -> result_2d` |
| val | [`solve3d`](../sig/PDE_ELLIPTIC.md#val-solve3d) | `mg_options -> elliptic_3d -> result_3d` |
| val | [`solveAmg`](../sig/PDE_ELLIPTIC.md#val-solveamg) | `{amgOptions : {coarseSize : int, cycle : SparsePrecond.amg_cycle, maxLevels : int, method : SparsePrecond.amg_method, omega : real, postSmooth : int, preSmooth : int, smoother : SparsePrecond.amg_smoother, theta : real} option, maxIter : int, tol : real} -> {matrix : real SparseMat.t, rhs : real Tensor.t, symmetric : bool} -> {converged : bool, iterations : int, residualNorm : real, solution : real Tensor.t}` |
| val | [`solveFastPoisson2d`](../sig/PDE_ELLIPTIC.md#val-solvefastpoisson2d) | `{lambda : real, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, nx : int, ny : int, rhs : real Tensor.t, xBc : fast_bc, xMax : real, xMaxVals : RealVector.vector option, xMin : real, xMinVals : RealVector.vector option, yBc : fast_bc, yMax : real, yMaxVals : RealVector.vector option, yMin : real, yMinVals : RealVector.vector option} -> result_2d` |
| val | [`solveFastPoisson3d`](../sig/PDE_ELLIPTIC.md#val-solvefastpoisson3d) | `{lambda : real, limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, nx : int, ny : int, nz : int, rhs : real Tensor.t, xBc : fast_bc, xMax : real, xMaxFace : real Tensor.t option, xMin : real, xMinFace : real Tensor.t option, yBc : fast_bc, yMax : real, yMaxFace : real Tensor.t option, yMin : real, yMinFace : real Tensor.t option, zBc : fast_bc, zMax : real, zMaxFace : real Tensor.t option, zMin : real, zMinFace : real Tensor.t option} -> result_3d` |
| val | [`solveSip2d`](../sig/PDE_ELLIPTIC.md#val-solvesip2d) | `sip_options -> stencil_2d -> result_2d` |
| val | [`solveSip3d`](../sig/PDE_ELLIPTIC.md#val-solvesip3d) | `sip_options -> stencil_3d -> result_3d` |

---

<sub>Generated by runedoc from lib/math/pde/pde\_elliptic.sml; do not edit.</sub>
