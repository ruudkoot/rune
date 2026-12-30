# structure Cone

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Cone**

|  |  |
| --- | --- |
| Signature | [`CONE`](../sig/CONE.md) |
| Status | required |
| Members | 56 |
| Tests | not listed |
| Source | [lib/math/polytope/cone.sml](../../../../../lib/math/polytope/cone.sml) |

## Synopsis

```sml
structure Cone :> CONE
```

Cone: rational polyhedral cones and fans.

## Members

What each means is on [`CONE`](../sig/CONE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`face`](../sig/CONE.md#type-face) | `{dimension : int, facetIndices : int list, rayIndices : int list}` |
| type | [`face_lattice`](../sig/CONE.md#type-face_lattice) | `{levels : face list vector, linealityDim : int}` |
| type | [`fan`](../sig/CONE.md#type-fan) | *a type of its own* |
| type | [`t`](../sig/CONE.md#type-t) | *a type of its own* |
| val | [`ambientDim`](../sig/CONE.md#val-ambientdim) | `t -> int` |
| val | [`contains`](../sig/CONE.md#val-contains) | `t * Rational.t vector -> bool` |
| val | [`dimension`](../sig/CONE.md#val-dimension) | `t -> int` |
| val | [`dual`](../sig/CONE.md#val-dual) | `t -> t` |
| val | [`equations`](../sig/CONE.md#val-equations) | `t -> IntInf.int vector list` |
| val | [`fVector`](../sig/CONE.md#val-fvector) | `t -> int list` |
| val | [`faceLattice`](../sig/CONE.md#val-facelattice) | `t -> face_lattice` |
| val | [`faceLatticeWithBudget`](../sig/CONE.md#val-facelatticewithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> face_lattice` |
| val | [`faces`](../sig/CONE.md#val-faces) | `t * int -> face list` |
| val | [`fan`](../sig/CONE.md#val-fan) | `int * t list -> fan` |
| val | [`fanAmbientDim`](../sig/CONE.md#val-fanambientdim) | `fan -> int` |
| val | [`fanConesOfDim`](../sig/CONE.md#val-fanconesofdim) | `fan * int -> t list` |
| val | [`fanMaximalCones`](../sig/CONE.md#val-fanmaximalcones) | `fan -> t list` |
| val | [`fanRays`](../sig/CONE.md#val-fanrays) | `fan -> IntInf.int vector list` |
| val | [`fanWithBudget`](../sig/CONE.md#val-fanwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> int * t list -> fan` |
| val | [`fromGenerators`](../sig/CONE.md#val-fromgenerators) | `{ambientDim : int, lineality : Rational.t vector list, rays : Rational.t vector list} -> t` |
| val | [`fromGeneratorsWithBudget`](../sig/CONE.md#val-fromgeneratorswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> {ambientDim : int, lineality : Rational.t vector list, rays : Rational.t vector list} -> t` |
| val | [`fromHalfspaces`](../sig/CONE.md#val-fromhalfspaces) | `{ambientDim : int, equations : Rational.t vector list, inequalities : Rational.t vector list} -> t` |
| val | [`fromHalfspacesWithBudget`](../sig/CONE.md#val-fromhalfspaceswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> {ambientDim : int, equations : Rational.t vector list, inequalities : Rational.t vector list} -> t` |
| val | [`fromInequalities`](../sig/CONE.md#val-frominequalities) | `int * Rational.t vector list -> t` |
| val | [`fromInequalitiesWithBudget`](../sig/CONE.md#val-frominequalitieswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> int * Rational.t vector list -> t` |
| val | [`fromIntRays`](../sig/CONE.md#val-fromintrays) | `int * IntInf.int vector list -> t` |
| val | [`fromRays`](../sig/CONE.md#val-fromrays) | `int * Rational.t vector list -> t` |
| val | [`fromRaysWithBudget`](../sig/CONE.md#val-fromrayswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> int * Rational.t vector list -> t` |
| val | [`hilbertBasis`](../sig/CONE.md#val-hilbertbasis) | `t -> IntInf.int vector list` |
| val | [`hilbertBasisWithBudget`](../sig/CONE.md#val-hilbertbasiswithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector list` |
| val | [`index`](../sig/CONE.md#val-index) | `t -> IntInf.int option` |
| val | [`interiorContains`](../sig/CONE.md#val-interiorcontains) | `t * Rational.t vector -> bool` |
| val | [`intersection`](../sig/CONE.md#val-intersection) | `t * t -> t` |
| val | [`intersectionWithBudget`](../sig/CONE.md#val-intersectionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`isCompleteFan`](../sig/CONE.md#val-iscompletefan) | `fan -> bool` |
| val | [`isFace`](../sig/CONE.md#val-isface) | `t * t -> bool` |
| val | [`isFullDimensional`](../sig/CONE.md#val-isfulldimensional) | `t -> bool` |
| val | [`isGorenstein`](../sig/CONE.md#val-isgorenstein) | `t -> bool` |
| val | [`isPointed`](../sig/CONE.md#val-ispointed) | `t -> bool` |
| val | [`isSimplicial`](../sig/CONE.md#val-issimplicial) | `t -> bool` |
| val | [`isSimplicialFan`](../sig/CONE.md#val-issimplicialfan) | `fan -> bool` |
| val | [`isSmooth`](../sig/CONE.md#val-issmooth) | `t -> bool` |
| val | [`isSmoothFan`](../sig/CONE.md#val-issmoothfan) | `fan -> bool` |
| val | [`isSubcone`](../sig/CONE.md#val-issubcone) | `t * t -> bool` |
| val | [`lineality`](../sig/CONE.md#val-lineality) | `t -> IntInf.int vector list` |
| val | [`linealityDim`](../sig/CONE.md#val-linealitydim) | `t -> int` |
| val | [`minimalInequalities`](../sig/CONE.md#val-minimalinequalities) | `t -> IntInf.int vector list` |
| val | [`minimalRays`](../sig/CONE.md#val-minimalrays) | `t -> IntInf.int vector list` |
| val | [`positiveOrthant`](../sig/CONE.md#val-positiveorthant) | `int -> t` |
| val | [`starSubdivision`](../sig/CONE.md#val-starsubdivision) | `fan * IntInf.int vector -> fan` |
| val | [`starSubdivisionWithBudget`](../sig/CONE.md#val-starsubdivisionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> fan * IntInf.int vector -> fan` |
| val | [`sum`](../sig/CONE.md#val-sum) | `t * t -> t` |
| val | [`sumWithBudget`](../sig/CONE.md#val-sumwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`triangulation`](../sig/CONE.md#val-triangulation) | `t -> t list` |
| val | [`zGenerators`](../sig/CONE.md#val-zgenerators) | `t -> IntInf.int vector list` |
| val | [`zero`](../sig/CONE.md#val-zero) | `int -> t` |

---

<sub>Generated by runedoc from lib/math/polytope/cone.sml; do not edit.</sub>
