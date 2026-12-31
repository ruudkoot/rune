# structure PdeFem2d

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **PdeFem2d**

|  |  |
| --- | --- |
| Signature | [`PDE_FEM_2D`](../sig/PDE_FEM_2D.md) |
| Status | required |
| Members | 21 |
| Tests | not listed |
| Source | [lib/math/pde/pde\_fem\_2d.sml](../../../../../lib/math/pde/pde_fem_2d.sml) |

## Synopsis

```sml
structure PdeFem2d :> PDE_FEM_2D
```

2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method
over Geom2dFemMesh.fem\_mesh with exact Dunavant triangle quadrature (up
to degree 6), Dirichlet/Neumann/Robin assembly matching
Geom2dFemMesh.femSparsityPattern, and steady elliptic plus transient
parabolic (Crank-Nicolson / BDF2) solvers.

## Members

What each means is on [`PDE_FEM_2D`](../sig/PDE_FEM_2D.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`assembly`](../sig/PDE_FEM_2D.md#type-assembly) | `{dirichletDofs : (int * real) vector, dofMap : dof_map, load : real Tensor.t, mass : real SparseMat.t, stiffness : real SparseMat.t}` |
| type | [`diffusion_tensor`](../sig/PDE_FEM_2D.md#type-diffusion_tensor) | `{kxx : real, kxy : real, kyx : real, kyy : real}` |
| type | [`dof_map`](../sig/PDE_FEM_2D.md#type-dof_map) | `{dofCoords : {x : real, y : real} vector, dofMarkers : int vector, elemDofs : int vector vector, numDofs : int, order : Geom2dFemMesh.fem_element_order, sparsity : {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}}` |
| type | [`elliptic_options`](../sig/PDE_FEM_2D.md#type-elliptic_options) | `{limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxIter : int, order : Geom2dFemMesh.fem_element_order, quadDegree : int, solver : fem_solver, tol : real}` |
| type | [`elliptic_problem`](../sig/PDE_FEM_2D.md#type-elliptic_problem) | `{bcForMarker : int -> fem_bc option, convection : ({x : real, y : real} -> {dx : real, dy : real}) option, diffusion : {x : real, y : real} -> diffusion_tensor, reaction : ({x : real, y : real} -> real) option, source : {x : real, y : real} -> real}` |
| datatype | [`fem_bc`](../sig/PDE_FEM_2D.md#type-fem_bc) | `FemDirichlet` &#124; `FemNeumann` &#124; `FemRobin` |
| datatype | [`fem_solver`](../sig/PDE_FEM_2D.md#type-fem_solver) | `FemDirect` &#124; `FemAmgCg` &#124; `FemAmgGmres` |
| datatype | [`order`](../sig/PDE_FEM_2D.md#type-order) | `P1` &#124; `P2` |
| type | [`parabolic_options`](../sig/PDE_FEM_2D.md#type-parabolic_options) | `{limits : {maxBytes : IntInf.int, maxComponents : int, maxElements : int, maxGridNodes : int, maxRefinementLevels : int, maxTimeSteps : int} option, maxIter : int, numSteps : int, order : Geom2dFemMesh.fem_element_order, quadDegree : int, scheme : parabolic_scheme, solver : fem_solver, tol : real}` |
| type | [`parabolic_problem`](../sig/PDE_FEM_2D.md#type-parabolic_problem) | `{bcForMarker : int * real -> fem_bc option, capacity : ({x : real, y : real} -> real) option, convection : ({x : real, y : real} -> {dx : real, dy : real}) option, diffusion : {x : real, y : real} -> diffusion_tensor, reaction : ({x : real, y : real} -> real) option, source : {x : real, y : real} * real -> real, t0 : real, t1 : real, u0 : {x : real, y : real} -> real}` |
| datatype | [`parabolic_scheme`](../sig/PDE_FEM_2D.md#type-parabolic_scheme) | `CrankNicolson` &#124; `Bdf2` |
| type | [`solution`](../sig/PDE_FEM_2D.md#type-solution) | `{converged : bool, dofMap : dof_map, evalAt : {x : real, y : real} -> real option, iterations : int, mesh : {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}, order : Geom2dFemMesh.fem_element_order, residualNorm : real, values : RealVector.vector}` |
| val | [`assembleElliptic`](../sig/PDE_FEM_2D.md#val-assembleelliptic) | `elliptic_options -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> elliptic_problem -> assembly` |
| val | [`buildDofMap`](../sig/PDE_FEM_2D.md#val-builddofmap) | `Geom2dFemMesh.fem_element_order -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> dof_map` |
| val | [`defaultEllipticOptions`](../sig/PDE_FEM_2D.md#val-defaultellipticoptions) | `elliptic_options` |
| val | [`defaultParabolicOptions`](../sig/PDE_FEM_2D.md#val-defaultparabolicoptions) | `parabolic_options` |
| val | [`h1Error`](../sig/PDE_FEM_2D.md#val-h1error) | `solution -> ({x : real, y : real} -> real) -> ({x : real, y : real} -> {dx : real, dy : real}) -> {h1 : real, h1Semi : real, l2 : real}` |
| val | [`isotropic`](../sig/PDE_FEM_2D.md#val-isotropic) | `real -> diffusion_tensor` |
| val | [`l2Error`](../sig/PDE_FEM_2D.md#val-l2error) | `solution -> ({x : real, y : real} -> real) -> real` |
| val | [`solveElliptic`](../sig/PDE_FEM_2D.md#val-solveelliptic) | `elliptic_options -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> elliptic_problem -> solution` |
| val | [`solveParabolic`](../sig/PDE_FEM_2D.md#val-solveparabolic) | `parabolic_options -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> parabolic_problem -> solution` |

---

<sub>Generated by runedoc from lib/math/pde/pde\_fem\_2d.sml; do not edit.</sub>
