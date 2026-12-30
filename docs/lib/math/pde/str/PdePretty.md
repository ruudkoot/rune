# structure PdePretty

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **PdePretty**

|  |  |
| --- | --- |
| Signature | [`PDE_PRETTY`](../sig/PDE_PRETTY.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/math/pde/pde\_pretty.sml](../../../../../lib/math/pde/pde_pretty.sml) |

## Synopsis

```sml
structure PdePretty :> PDE_PRETTY
```

Pretty-printing layout documents and summaries for `lib/math/pde`.

## Members

What each means is on [`PDE_PRETTY`](../sig/PDE_PRETTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/PDE_PRETTY.md#type-print_options) | `{lineWidth : int, maxItems : int, precision : int}` |
| val | [`defaultOptions`](../sig/PDE_PRETTY.md#val-defaultoptions) | `print_options` |
| val | [`doc1dMol`](../sig/PDE_PRETTY.md#val-doc1dmol) | `print_options -> {evalAt : real -> RealVector.vector, method : string, numOde : int, numPde : int, steps : int, t0 : real, tEnd : real, ts : RealVector.vector, uFinal : RealVector.vector vector, uHistory : RealVector.vector vector vector, vFinal : RealVector.vector, xHistory : RealVector.vector vector, xs : RealVector.vector} -> unit Pretty.doc` |
| val | [`doc2dMol`](../sig/PDE_PRETTY.md#val-doc2dmol) | `print_options -> {baseGrid : {hx : real, hy : real, level : int, nx : int, ny : int, values : real Tensor.t, xMax : real, xMin : real, yMax : real, yMin : real}, evalAt : real * real -> RealVector.vector, maxLevelUsed : int, method : Pde2dMol.time_method, numPde : int, patches : {hx : real, hy : real, level : int, nx : int, ny : int, values : real Tensor.t, xMax : real, xMin : real, yMax : real, yMin : real} vector, steps : int, t0 : real, tEnd : real} -> unit Pretty.doc` |
| val | [`docBlackScholes`](../sig/PDE_PRETTY.md#val-docblackscholes) | `print_options -> {delta : real, deltaGrid : RealVector.vector, gamma : real, gammaGrid : RealVector.vector, gridSize : int, price : real, scheme : PdeBlackScholes.time_scheme, spotGrid : RealVector.vector, steps : int, theta : real, values : RealVector.vector} -> unit Pretty.doc` |
| val | [`docElliptic2d`](../sig/PDE_PRETTY.md#val-docelliptic2d) | `print_options -> {converged : bool, iterations : int, method : string, nx : int, ny : int, residualNorm : real, u : real Tensor.t} -> unit Pretty.doc` |
| val | [`docElliptic3d`](../sig/PDE_PRETTY.md#val-docelliptic3d) | `print_options -> {converged : bool, iterations : int, method : string, nx : int, ny : int, nz : int, residualNorm : real, u : real Tensor.t} -> unit Pretty.doc` |
| val | [`docFem2d`](../sig/PDE_PRETTY.md#val-docfem2d) | `print_options -> {converged : bool, dofMap : {dofCoords : {x : real, y : real} vector, dofMarkers : int vector, elemDofs : int vector vector, numDofs : int, order : Geom2dFemMesh.fem_element_order, sparsity : {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}}, evalAt : {x : real, y : real} -> real option, iterations : int, mesh : {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}, order : Geom2dFemMesh.fem_element_order, residualNorm : real, values : RealVector.vector} -> unit Pretty.doc` |
| val | [`docHyperbolic`](../sig/PDE_PRETTY.md#val-dochyperbolic) | `print_options -> {dx : real, finalMass : RealVector.vector, fluxScheme : PdeHyperbolic.flux_scheme, initialMass : RealVector.vector, maxSpeed : real, numVars : int, nx : int, reconstruction : PdeHyperbolic.reconstruction, steps : int, t0 : real, tEnd : real, uFinal : RealVector.vector vector, xs : RealVector.vector} -> unit Pretty.doc` |
| val | [`toString1dMol`](../sig/PDE_PRETTY.md#val-tostring1dmol) | `{evalAt : real -> RealVector.vector, method : string, numOde : int, numPde : int, steps : int, t0 : real, tEnd : real, ts : RealVector.vector, uFinal : RealVector.vector vector, uHistory : RealVector.vector vector vector, vFinal : RealVector.vector, xHistory : RealVector.vector vector, xs : RealVector.vector} -> string` |
| val | [`toString2dMol`](../sig/PDE_PRETTY.md#val-tostring2dmol) | `{baseGrid : {hx : real, hy : real, level : int, nx : int, ny : int, values : real Tensor.t, xMax : real, xMin : real, yMax : real, yMin : real}, evalAt : real * real -> RealVector.vector, maxLevelUsed : int, method : Pde2dMol.time_method, numPde : int, patches : {hx : real, hy : real, level : int, nx : int, ny : int, values : real Tensor.t, xMax : real, xMin : real, yMax : real, yMin : real} vector, steps : int, t0 : real, tEnd : real} -> string` |
| val | [`toStringBlackScholes`](../sig/PDE_PRETTY.md#val-tostringblackscholes) | `{delta : real, deltaGrid : RealVector.vector, gamma : real, gammaGrid : RealVector.vector, gridSize : int, price : real, scheme : PdeBlackScholes.time_scheme, spotGrid : RealVector.vector, steps : int, theta : real, values : RealVector.vector} -> string` |
| val | [`toStringElliptic2d`](../sig/PDE_PRETTY.md#val-tostringelliptic2d) | `{converged : bool, iterations : int, method : string, nx : int, ny : int, residualNorm : real, u : real Tensor.t} -> string` |
| val | [`toStringElliptic3d`](../sig/PDE_PRETTY.md#val-tostringelliptic3d) | `{converged : bool, iterations : int, method : string, nx : int, ny : int, nz : int, residualNorm : real, u : real Tensor.t} -> string` |
| val | [`toStringFem2d`](../sig/PDE_PRETTY.md#val-tostringfem2d) | `{converged : bool, dofMap : {dofCoords : {x : real, y : real} vector, dofMarkers : int vector, elemDofs : int vector vector, numDofs : int, order : Geom2dFemMesh.fem_element_order, sparsity : {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}}, evalAt : {x : real, y : real} -> real option, iterations : int, mesh : {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}, order : Geom2dFemMesh.fem_element_order, residualNorm : real, values : RealVector.vector} -> string` |
| val | [`toStringHyperbolic`](../sig/PDE_PRETTY.md#val-tostringhyperbolic) | `{dx : real, finalMass : RealVector.vector, fluxScheme : PdeHyperbolic.flux_scheme, initialMass : RealVector.vector, maxSpeed : real, numVars : int, nx : int, reconstruction : PdeHyperbolic.reconstruction, steps : int, t0 : real, tEnd : real, uFinal : RealVector.vector vector, xs : RealVector.vector} -> string` |

---

<sub>Generated by runedoc from lib/math/pde/pde\_pretty.sml; do not edit.</sub>
