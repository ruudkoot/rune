# structure MagmaSmpCpx

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaSmpCpx**

|  |  |
| --- | --- |
| Signature | [`MAGMA_SMP_CPX`](../sig/MAGMA_SMP_CPX.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_smp\_cpx.sml](../../../../../lib/compat/magma/geom/magma_smp_cpx.sml) |

## Synopsis

```sml
structure MagmaSmpCpx :> MAGMA_SMP_CPX
```

Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`),
dispatching directly to [`SimplicialCpx`](../../../math/topology/str/SimplicialCpx.md).

## Members

What each means is on [`MAGMA_SMP_CPX`](../sig/MAGMA_SMP_CPX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`AlexanderDual`](../sig/MAGMA_SMP_CPX.md#val-alexanderdual) | `SimplicialCpx.t * int list -> SimplicialCpx.t` |
| val | [`BarycentricSubdivision`](../sig/MAGMA_SMP_CPX.md#val-barycentricsubdivision) | `SimplicialCpx.t -> SimplicialCpx.t` |
| val | [`BettiNumbers`](../sig/MAGMA_SMP_CPX.md#val-bettinumbers) | `SimplicialCpx.t -> int list` |
| val | [`BoundaryMatrix`](../sig/MAGMA_SMP_CPX.md#val-boundarymatrix) | `SimplicialCpx.t * int -> IntMat.t` |
| val | [`Cohomology`](../sig/MAGMA_SMP_CPX.md#val-cohomology) | `SimplicialCpx.t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`Cone`](../sig/MAGMA_SMP_CPX.md#val-cone) | `SimplicialCpx.t -> SimplicialCpx.t` |
| val | [`Dimension`](../sig/MAGMA_SMP_CPX.md#val-dimension) | `SimplicialCpx.t -> int` |
| val | [`EulerCharacteristic`](../sig/MAGMA_SMP_CPX.md#val-eulercharacteristic) | `SimplicialCpx.t -> int` |
| val | [`Faces`](../sig/MAGMA_SMP_CPX.md#val-faces) | `SimplicialCpx.t * int -> int list list` |
| val | [`Facets`](../sig/MAGMA_SMP_CPX.md#val-facets) | `SimplicialCpx.t -> int list list` |
| val | [`FlagComplex`](../sig/MAGMA_SMP_CPX.md#val-flagcomplex) | `(int * int list) list -> SimplicialCpx.t` |
| val | [`Homology`](../sig/MAGMA_SMP_CPX.md#val-homology) | `SimplicialCpx.t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`HomologyField`](../sig/MAGMA_SMP_CPX.md#val-homologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * SimplicialCpx.t * int -> 'a VecSpace.t` |
| val | [`InducedHomology`](../sig/MAGMA_SMP_CPX.md#val-inducedhomology) | `SimplicialCpx.simplicial_map * int -> {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> AbelianGroup.elt option) option}}` |
| val | [`IsCohenMacaulay`](../sig/MAGMA_SMP_CPX.md#val-iscohenmacaulay) | `SimplicialCpx.t -> bool` |
| val | [`IsFlagComplex`](../sig/MAGMA_SMP_CPX.md#val-isflagcomplex) | `SimplicialCpx.t -> bool` |
| val | [`IsPure`](../sig/MAGMA_SMP_CPX.md#val-ispure) | `SimplicialCpx.t -> bool` |
| val | [`Join`](../sig/MAGMA_SMP_CPX.md#val-join) | `SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t` |
| val | [`KleinBottle`](../sig/MAGMA_SMP_CPX.md#val-kleinbottle) | `SimplicialCpx.t` |
| val | [`LensSpace`](../sig/MAGMA_SMP_CPX.md#val-lensspace) | `int -> SimplicialCpx.t` |
| val | [`Link`](../sig/MAGMA_SMP_CPX.md#val-link) | `SimplicialCpx.t * int list -> SimplicialCpx.t` |
| val | [`OrderComplex`](../sig/MAGMA_SMP_CPX.md#val-ordercomplex) | `{elements : int list, relations : (int * int) list} -> SimplicialCpx.t` |
| val | [`Product`](../sig/MAGMA_SMP_CPX.md#val-product) | `SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t` |
| val | [`Prune`](../sig/MAGMA_SMP_CPX.md#val-prune) | `SimplicialCpx.t * int list -> SimplicialCpx.t` |
| val | [`RealProjectivePlane`](../sig/MAGMA_SMP_CPX.md#val-realprojectiveplane) | `SimplicialCpx.t` |
| val | [`ReducedHomology`](../sig/MAGMA_SMP_CPX.md#val-reducedhomology) | `SimplicialCpx.t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`Simplex`](../sig/MAGMA_SMP_CPX.md#val-simplex) | `int -> SimplicialCpx.t` |
| val | [`SimplicialComplex`](../sig/MAGMA_SMP_CPX.md#val-simplicialcomplex) | `int list list -> SimplicialCpx.t` |
| val | [`SimplicialMap`](../sig/MAGMA_SMP_CPX.md#val-simplicialmap) | `{dst : SimplicialCpx.t, src : SimplicialCpx.t, vertexMap : (int * int) list} -> SimplicialCpx.simplicial_map` |
| val | [`SparseBoundaryMatrix`](../sig/MAGMA_SMP_CPX.md#val-sparseboundarymatrix) | `SimplicialCpx.t * int -> IntInf.int SparseExactCore.csr` |
| val | [`Sphere`](../sig/MAGMA_SMP_CPX.md#val-sphere) | `int -> SimplicialCpx.t` |
| val | [`Star`](../sig/MAGMA_SMP_CPX.md#val-star) | `SimplicialCpx.t * int list -> SimplicialCpx.t` |
| val | [`Suspension`](../sig/MAGMA_SMP_CPX.md#val-suspension) | `SimplicialCpx.t -> SimplicialCpx.t` |
| val | [`Torus`](../sig/MAGMA_SMP_CPX.md#val-torus) | `SimplicialCpx.t` |
| val | [`Vertices`](../sig/MAGMA_SMP_CPX.md#val-vertices) | `SimplicialCpx.t -> int list` |
| val | [`fVector`](../sig/MAGMA_SMP_CPX.md#val-fvector) | `SimplicialCpx.t -> int list` |
| val | [`hVector`](../sig/MAGMA_SMP_CPX.md#val-hvector) | `SimplicialCpx.t -> int list` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_smp\_cpx.sml; do not edit.</sub>
