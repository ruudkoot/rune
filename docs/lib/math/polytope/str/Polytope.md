# structure Polytope

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Polytope**

|  |  |
| --- | --- |
| Signature | [`POLYTOPE`](../sig/POLYTOPE.md) |
| Status | required |
| Members | 73 |
| Tests | not listed |
| Source | [lib/math/polytope/polytope.sml](../../../../../lib/math/polytope/polytope.sml) |

## Synopsis

```sml
structure Polytope :> POLYTOPE
```

Polytope: exact rational and lattice convex polytopes.

## Members

What each means is on [`POLYTOPE`](../sig/POLYTOPE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ehrhart_series`](../sig/POLYTOPE.md#type-ehrhart_series) | `{denominatorPower : int, numerator : IntInf.int vector}` |
| type | [`face`](../sig/POLYTOPE.md#type-face) | `{dimension : int, facetIndices : int list, vertexIndices : int list}` |
| type | [`face_lattice`](../sig/POLYTOPE.md#type-face_lattice) | `{levels : face list vector}` |
| type | [`halfspace`](../sig/POLYTOPE.md#type-halfspace) | `{bound : Rational.t, normal : Rational.t vector}` |
| type | [`hyperplane`](../sig/POLYTOPE.md#type-hyperplane) | `{normal : Rational.t vector, rhs : Rational.t}` |
| type | [`polytope_hook`](../sig/POLYTOPE.md#type-polytope_hook) | `int * int -> IntInf.int vector vector option` |
| type | [`t`](../sig/POLYTOPE.md#type-t) | *a type of its own* |
| val | [`ambientDim`](../sig/POLYTOPE.md#val-ambientdim) | `t -> int` |
| val | [`boundaryPoints`](../sig/POLYTOPE.md#val-boundarypoints) | `t -> IntInf.int vector list` |
| val | [`boundaryPointsWithBudget`](../sig/POLYTOPE.md#val-boundarypointswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector list` |
| val | [`centeredCube`](../sig/POLYTOPE.md#val-centeredcube) | `int -> t` |
| val | [`contains`](../sig/POLYTOPE.md#val-contains) | `t * Rational.t vector -> bool` |
| val | [`convexHull`](../sig/POLYTOPE.md#val-convexhull) | `int * Rational.t vector list -> t` |
| val | [`countDilate`](../sig/POLYTOPE.md#val-countdilate) | `t * IntInf.int -> IntInf.int` |
| val | [`crossPolytope`](../sig/POLYTOPE.md#val-crosspolytope) | `int -> t` |
| val | [`cyclicPolytope`](../sig/POLYTOPE.md#val-cyclicpolytope) | `int * int -> t` |
| val | [`dilate`](../sig/POLYTOPE.md#val-dilate) | `t * Rational.t -> t` |
| val | [`dimension`](../sig/POLYTOPE.md#val-dimension) | `t -> int` |
| val | [`dual`](../sig/POLYTOPE.md#val-dual) | `t -> t` |
| val | [`ehrhartPolynomial`](../sig/POLYTOPE.md#val-ehrhartpolynomial) | `t -> Rational.t vector` |
| val | [`ehrhartPolynomialWithBudget`](../sig/POLYTOPE.md#val-ehrhartpolynomialwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> Rational.t vector` |
| val | [`ehrhartSeries`](../sig/POLYTOPE.md#val-ehrhartseries) | `t -> ehrhart_series` |
| val | [`ehrhartSeriesWithBudget`](../sig/POLYTOPE.md#val-ehrhartserieswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> ehrhart_series` |
| val | [`empty`](../sig/POLYTOPE.md#val-empty) | `int -> t` |
| val | [`equations`](../sig/POLYTOPE.md#val-equations) | `t -> hyperplane list` |
| val | [`evalEhrhart`](../sig/POLYTOPE.md#val-evalehrhart) | `Rational.t vector * IntInf.int -> Rational.t` |
| val | [`fVector`](../sig/POLYTOPE.md#val-fvector) | `t -> int list` |
| val | [`faceLattice`](../sig/POLYTOPE.md#val-facelattice) | `t -> face_lattice` |
| val | [`faceLatticeWithBudget`](../sig/POLYTOPE.md#val-facelatticewithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> face_lattice` |
| val | [`faces`](../sig/POLYTOPE.md#val-faces) | `t * int -> face list` |
| val | [`facets`](../sig/POLYTOPE.md#val-facets) | `t -> face list` |
| val | [`fromHalfspaces`](../sig/POLYTOPE.md#val-fromhalfspaces) | `{ambientDim : int, equations : hyperplane list, inequalities : halfspace list} -> t` |
| val | [`fromHalfspacesWithBudget`](../sig/POLYTOPE.md#val-fromhalfspaceswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> {ambientDim : int, equations : hyperplane list, inequalities : halfspace list} -> t` |
| val | [`fromHook`](../sig/POLYTOPE.md#val-fromhook) | `polytope_hook -> int * int -> t option` |
| val | [`fromIntVertices`](../sig/POLYTOPE.md#val-fromintvertices) | `int * IntInf.int vector list -> t` |
| val | [`fromIntVerticesWithBudget`](../sig/POLYTOPE.md#val-fromintverticeswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> int * IntInf.int vector list -> t` |
| val | [`fromVertices`](../sig/POLYTOPE.md#val-fromvertices) | `int * Rational.t vector list -> t` |
| val | [`fromVerticesWithBudget`](../sig/POLYTOPE.md#val-fromverticeswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> int * Rational.t vector list -> t` |
| val | [`hStarVector`](../sig/POLYTOPE.md#val-hstarvector) | `t -> IntInf.int vector` |
| val | [`hStarVectorWithBudget`](../sig/POLYTOPE.md#val-hstarvectorwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector` |
| val | [`hypercube`](../sig/POLYTOPE.md#val-hypercube) | `int -> t` |
| val | [`inequalities`](../sig/POLYTOPE.md#val-inequalities) | `t -> halfspace list` |
| val | [`interiorContains`](../sig/POLYTOPE.md#val-interiorcontains) | `t * Rational.t vector -> bool` |
| val | [`interiorPoints`](../sig/POLYTOPE.md#val-interiorpoints) | `t -> IntInf.int vector list` |
| val | [`interiorPointsWithBudget`](../sig/POLYTOPE.md#val-interiorpointswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector list` |
| val | [`intersection`](../sig/POLYTOPE.md#val-intersection) | `t * t -> t` |
| val | [`intersectionWithBudget`](../sig/POLYTOPE.md#val-intersectionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`isCanonical`](../sig/POLYTOPE.md#val-iscanonical) | `t -> bool` |
| val | [`isEmpty`](../sig/POLYTOPE.md#val-isempty) | `t -> bool` |
| val | [`isFullDimensional`](../sig/POLYTOPE.md#val-isfulldimensional) | `t -> bool` |
| val | [`isLatticePolytope`](../sig/POLYTOPE.md#val-islatticepolytope) | `t -> bool` |
| val | [`isReflexive`](../sig/POLYTOPE.md#val-isreflexive) | `t -> bool` |
| val | [`isSimple`](../sig/POLYTOPE.md#val-issimple) | `t -> bool` |
| val | [`isSimplicial`](../sig/POLYTOPE.md#val-issimplicial) | `t -> bool` |
| val | [`isSmooth`](../sig/POLYTOPE.md#val-issmooth) | `t -> bool` |
| val | [`isTerminal`](../sig/POLYTOPE.md#val-isterminal) | `t -> bool` |
| val | [`minkowskiSum`](../sig/POLYTOPE.md#val-minkowskisum) | `t * t -> t` |
| val | [`minkowskiSumWithBudget`](../sig/POLYTOPE.md#val-minkowskisumwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`normalFan`](../sig/POLYTOPE.md#val-normalfan) | `t -> Cone.fan` |
| val | [`normalizedVolume`](../sig/POLYTOPE.md#val-normalizedvolume) | `t -> Rational.t` |
| val | [`permutohedron`](../sig/POLYTOPE.md#val-permutohedron) | `int -> t` |
| val | [`points`](../sig/POLYTOPE.md#val-points) | `t -> IntInf.int vector list` |
| val | [`pointsWithBudget`](../sig/POLYTOPE.md#val-pointswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector list` |
| val | [`polar`](../sig/POLYTOPE.md#val-polar) | `t -> t` |
| val | [`reflexivePolygon`](../sig/POLYTOPE.md#val-reflexivepolygon) | `int -> t` |
| val | [`reflexivePolytope3D`](../sig/POLYTOPE.md#val-reflexivepolytope3d) | `int -> t` |
| val | [`regularTriangulation`](../sig/POLYTOPE.md#val-regulartriangulation) | `t * Rational.t vector -> int list list` |
| val | [`simplex`](../sig/POLYTOPE.md#val-simplex) | `int -> t` |
| val | [`translate`](../sig/POLYTOPE.md#val-translate) | `t * Rational.t vector -> t` |
| val | [`triangulation`](../sig/POLYTOPE.md#val-triangulation) | `t -> int list list` |
| val | [`triangulationWithBudget`](../sig/POLYTOPE.md#val-triangulationwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> int list list` |
| val | [`vertices`](../sig/POLYTOPE.md#val-vertices) | `t -> Rational.t vector list` |
| val | [`volume`](../sig/POLYTOPE.md#val-volume) | `t -> Rational.t` |

---

<sub>Generated by runedoc from lib/math/polytope/polytope.sml; do not edit.</sub>
