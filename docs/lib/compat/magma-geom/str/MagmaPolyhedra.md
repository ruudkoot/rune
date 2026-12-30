# structure MagmaPolyhedra

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaPolyhedra**

|  |  |
| --- | --- |
| Signature | [`MAGMA_POLYHEDRA`](../sig/MAGMA_POLYHEDRA.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_polyhedra.sml](../../../../../lib/compat/magma/geom/magma_polyhedra.sml) |

## Synopsis

```sml
structure MagmaPolyhedra :> MAGMA_POLYHEDRA
```

Typed Magma V2.30 convex polytopes, cones, fans, and polyhedra facade
(`H156`: `TorCon`, `TorFan`, `TorPol`), dispatching directly to [`Cone`](../sig/MAGMA_POLYHEDRA.md#val-cone),
[`Polytope`](../sig/MAGMA_POLYHEDRA.md#val-polytope), [`Polyhedron`](../sig/MAGMA_POLYHEDRA.md#val-polyhedron), and [`MathTables.polytopeHook`](../../../math/data/sig/MATH_TABLES.md#val-polytopehook).

## Members

What each means is on [`MAGMA_POLYHEDRA`](../sig/MAGMA_POLYHEDRA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`BoundaryPoints`](../sig/MAGMA_POLYHEDRA.md#val-boundarypoints) | `Polytope.t -> IntInf.int vector list` |
| val | [`Cone`](../sig/MAGMA_POLYHEDRA.md#val-cone) | `int * Rational.t vector list -> Cone.t` |
| val | [`ConeInequalities`](../sig/MAGMA_POLYHEDRA.md#val-coneinequalities) | `Cone.t -> IntInf.int vector list` |
| val | [`ConeRays`](../sig/MAGMA_POLYHEDRA.md#val-conerays) | `Cone.t -> IntInf.int vector list` |
| val | [`ConeWithInequalities`](../sig/MAGMA_POLYHEDRA.md#val-conewithinequalities) | `int * Rational.t vector list -> Cone.t` |
| val | [`CrossPolytope`](../sig/MAGMA_POLYHEDRA.md#val-crosspolytope) | `int -> Polytope.t` |
| val | [`Dimension`](../sig/MAGMA_POLYHEDRA.md#val-dimension) | `Polytope.t -> int` |
| val | [`DualCone`](../sig/MAGMA_POLYHEDRA.md#val-dualcone) | `Cone.t -> Cone.t` |
| val | [`EhrhartDeltaVector`](../sig/MAGMA_POLYHEDRA.md#val-ehrhartdeltavector) | `Polytope.t -> IntInf.int vector` |
| val | [`EhrhartPolynomial`](../sig/MAGMA_POLYHEDRA.md#val-ehrhartpolynomial) | `Polytope.t -> Rational.t vector` |
| val | [`EhrhartSeries`](../sig/MAGMA_POLYHEDRA.md#val-ehrhartseries) | `Polytope.t -> {denominatorPower : int, numerator : IntInf.int vector}` |
| val | [`Equations`](../sig/MAGMA_POLYHEDRA.md#val-equations) | `Polytope.t -> {normal : Rational.t vector, rhs : Rational.t} list` |
| val | [`Facets`](../sig/MAGMA_POLYHEDRA.md#val-facets) | `Polytope.t -> {dimension : int, facetIndices : int list, vertexIndices : int list} list` |
| val | [`Fan`](../sig/MAGMA_POLYHEDRA.md#val-fan) | `int * Cone.t list -> Cone.fan` |
| val | [`HilbertBasis`](../sig/MAGMA_POLYHEDRA.md#val-hilbertbasis) | `Cone.t -> IntInf.int vector list` |
| val | [`Hypercube`](../sig/MAGMA_POLYHEDRA.md#val-hypercube) | `int -> Polytope.t` |
| val | [`Inequalities`](../sig/MAGMA_POLYHEDRA.md#val-inequalities) | `Polytope.t -> {bound : Rational.t, normal : Rational.t vector} list` |
| val | [`InteriorPoints`](../sig/MAGMA_POLYHEDRA.md#val-interiorpoints) | `Polytope.t -> IntInf.int vector list` |
| val | [`IsCanonical`](../sig/MAGMA_POLYHEDRA.md#val-iscanonical) | `Polytope.t -> bool` |
| val | [`IsCompleteFan`](../sig/MAGMA_POLYHEDRA.md#val-iscompletefan) | `Cone.fan -> bool` |
| val | [`IsGorensteinCone`](../sig/MAGMA_POLYHEDRA.md#val-isgorensteincone) | `Cone.t -> bool` |
| val | [`IsPointed`](../sig/MAGMA_POLYHEDRA.md#val-ispointed) | `Cone.t -> bool` |
| val | [`IsReflexive`](../sig/MAGMA_POLYHEDRA.md#val-isreflexive) | `Polytope.t -> bool` |
| val | [`IsSimple`](../sig/MAGMA_POLYHEDRA.md#val-issimple) | `Polytope.t -> bool` |
| val | [`IsSimplicial`](../sig/MAGMA_POLYHEDRA.md#val-issimplicial) | `Polytope.t -> bool` |
| val | [`IsSimplicialCone`](../sig/MAGMA_POLYHEDRA.md#val-issimplicialcone) | `Cone.t -> bool` |
| val | [`IsSmooth`](../sig/MAGMA_POLYHEDRA.md#val-issmooth) | `Polytope.t -> bool` |
| val | [`IsSmoothCone`](../sig/MAGMA_POLYHEDRA.md#val-issmoothcone) | `Cone.t -> bool` |
| val | [`IsTerminal`](../sig/MAGMA_POLYHEDRA.md#val-isterminal) | `Polytope.t -> bool` |
| val | [`Meet`](../sig/MAGMA_POLYHEDRA.md#val-meet) | `Polytope.t * Polytope.t -> Polytope.t` |
| val | [`MinkowskiSum`](../sig/MAGMA_POLYHEDRA.md#val-minkowskisum) | `Polytope.t * Polytope.t -> Polytope.t` |
| val | [`NormalFan`](../sig/MAGMA_POLYHEDRA.md#val-normalfan) | `Polytope.t -> Cone.fan` |
| val | [`Points`](../sig/MAGMA_POLYHEDRA.md#val-points) | `Polytope.t -> IntInf.int vector list` |
| val | [`Polar`](../sig/MAGMA_POLYHEDRA.md#val-polar) | `Polytope.t -> Polytope.t` |
| val | [`Polyhedron`](../sig/MAGMA_POLYHEDRA.md#val-polyhedron) | `{ambientDim : int, lineality : Rational.t vector list, rays : Rational.t vector list, vertices : Rational.t vector list} -> Polyhedron.t` |
| val | [`PolyhedronWithInequalities`](../sig/MAGMA_POLYHEDRA.md#val-polyhedronwithinequalities) | `{ambientDim : int, equations : {normal : Rational.t vector, rhs : Rational.t} list, inequalities : {bound : Rational.t, normal : Rational.t vector} list} -> Polyhedron.t` |
| val | [`Polytope`](../sig/MAGMA_POLYHEDRA.md#val-polytope) | `int * Rational.t vector list -> Polytope.t` |
| val | [`PolytopeWithInequalities`](../sig/MAGMA_POLYHEDRA.md#val-polytopewithinequalities) | `{ambientDim : int, equations : {normal : Rational.t vector, rhs : Rational.t} list, inequalities : {bound : Rational.t, normal : Rational.t vector} list} -> Polytope.t` |
| val | [`Projection`](../sig/MAGMA_POLYHEDRA.md#val-projection) | `Polyhedron.t * int list -> Polyhedron.t` |
| val | [`ReflexivePolygon`](../sig/MAGMA_POLYHEDRA.md#val-reflexivepolygon) | `int -> Polytope.t` |
| val | [`ReflexivePolytopeFromDatabase`](../sig/MAGMA_POLYHEDRA.md#val-reflexivepolytopefromdatabase) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * int * int -> Polytope.t option` |
| val | [`StandardSimplex`](../sig/MAGMA_POLYHEDRA.md#val-standardsimplex) | `int -> Polytope.t` |
| val | [`StarSubdivision`](../sig/MAGMA_POLYHEDRA.md#val-starsubdivision) | `Cone.fan * IntInf.int vector -> Cone.fan` |
| val | [`Triangulation`](../sig/MAGMA_POLYHEDRA.md#val-triangulation) | `Polytope.t -> int list list` |
| val | [`Vertices`](../sig/MAGMA_POLYHEDRA.md#val-vertices) | `Polytope.t -> Rational.t vector list` |
| val | [`Volume`](../sig/MAGMA_POLYHEDRA.md#val-volume) | `Polytope.t -> Rational.t` |
| val | [`fVector`](../sig/MAGMA_POLYHEDRA.md#val-fvector) | `Polytope.t -> int list` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_polyhedra.sml; do not edit.</sub>
