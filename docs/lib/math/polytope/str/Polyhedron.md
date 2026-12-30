# structure Polyhedron

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Polyhedron**

|  |  |
| --- | --- |
| Signature | [`POLYHEDRON`](../sig/POLYHEDRON.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/math/polytope/polyhedron.sml](../../../../../lib/math/polytope/polyhedron.sml) |

## Synopsis

```sml
structure Polyhedron :> POLYHEDRON
```

Polyhedron: general unbounded convex polyhedra in `Q^d`.

## Members

What each means is on [`POLYHEDRON`](../sig/POLYHEDRON.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`affine_hull`](../sig/POLYHEDRON.md#type-affine_hull) | `{basis : IntInf.int vector list, equations : hyperplane list, point : Rational.t vector}` |
| type | [`halfspace`](../sig/POLYHEDRON.md#type-halfspace) | `{bound : Rational.t, normal : Rational.t vector}` |
| type | [`hyperplane`](../sig/POLYHEDRON.md#type-hyperplane) | `{normal : Rational.t vector, rhs : Rational.t}` |
| type | [`t`](../sig/POLYHEDRON.md#type-t) | *a type of its own* |
| val | [`affineHull`](../sig/POLYHEDRON.md#val-affinehull) | `t -> affine_hull option` |
| val | [`ambientDim`](../sig/POLYHEDRON.md#val-ambientdim) | `t -> int` |
| val | [`contains`](../sig/POLYHEDRON.md#val-contains) | `t * Rational.t vector -> bool` |
| val | [`dimension`](../sig/POLYHEDRON.md#val-dimension) | `t -> int` |
| val | [`empty`](../sig/POLYHEDRON.md#val-empty) | `int -> t` |
| val | [`equations`](../sig/POLYHEDRON.md#val-equations) | `t -> hyperplane list` |
| val | [`fromCone`](../sig/POLYHEDRON.md#val-fromcone) | `Cone.t -> t` |
| val | [`fromHRep`](../sig/POLYHEDRON.md#val-fromhrep) | `{ambientDim : int, equations : hyperplane list, inequalities : halfspace list} -> t` |
| val | [`fromHRepWithBudget`](../sig/POLYHEDRON.md#val-fromhrepwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> {ambientDim : int, equations : hyperplane list, inequalities : halfspace list} -> t` |
| val | [`fromPolytope`](../sig/POLYHEDRON.md#val-frompolytope) | `Polytope.t -> t` |
| val | [`fromVRep`](../sig/POLYHEDRON.md#val-fromvrep) | `{ambientDim : int, lineality : Rational.t vector list, rays : Rational.t vector list, vertices : Rational.t vector list} -> t` |
| val | [`fromVRepWithBudget`](../sig/POLYHEDRON.md#val-fromvrepwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> {ambientDim : int, lineality : Rational.t vector list, rays : Rational.t vector list, vertices : Rational.t vector list} -> t` |
| val | [`halfspace`](../sig/POLYHEDRON.md#val-halfspace) | `halfspace -> t` |
| val | [`inequalities`](../sig/POLYHEDRON.md#val-inequalities) | `t -> halfspace list` |
| val | [`integerPointsBounded`](../sig/POLYHEDRON.md#val-integerpointsbounded) | `t -> IntInf.int vector list` |
| val | [`integerPointsBoundedWithBudget`](../sig/POLYHEDRON.md#val-integerpointsboundedwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t -> IntInf.int vector list` |
| val | [`intersection`](../sig/POLYHEDRON.md#val-intersection) | `t * t -> t` |
| val | [`intersectionWithBudget`](../sig/POLYHEDRON.md#val-intersectionwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`isBounded`](../sig/POLYHEDRON.md#val-isbounded) | `t -> bool` |
| val | [`isEmpty`](../sig/POLYHEDRON.md#val-isempty) | `t -> bool` |
| val | [`isFullDimensional`](../sig/POLYHEDRON.md#val-isfulldimensional) | `t -> bool` |
| val | [`lineality`](../sig/POLYHEDRON.md#val-lineality) | `t -> IntInf.int vector list` |
| val | [`minkowskiSum`](../sig/POLYHEDRON.md#val-minkowskisum) | `t * t -> t` |
| val | [`minkowskiSumWithBudget`](../sig/POLYHEDRON.md#val-minkowskisumwithbudget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBranchNodes : int, maxFacets : int, maxHilbertBasis : int, maxLatticePoints : int, maxVertices : int} -> t * t -> t` |
| val | [`projectFourierMotzkin`](../sig/POLYHEDRON.md#val-projectfouriermotzkin) | `t * int list -> t` |
| val | [`projection`](../sig/POLYHEDRON.md#val-projection) | `t * int list -> t` |
| val | [`rays`](../sig/POLYHEDRON.md#val-rays) | `t -> IntInf.int vector list` |
| val | [`recessionCone`](../sig/POLYHEDRON.md#val-recessioncone) | `t -> Cone.t` |
| val | [`toPolytopeOpt`](../sig/POLYHEDRON.md#val-topolytopeopt) | `t -> Polytope.t option` |
| val | [`universe`](../sig/POLYHEDRON.md#val-universe) | `int -> t` |
| val | [`vertices`](../sig/POLYHEDRON.md#val-vertices) | `t -> Rational.t vector list` |

---

<sub>Generated by runedoc from lib/math/polytope/polyhedron.sml; do not edit.</sub>
