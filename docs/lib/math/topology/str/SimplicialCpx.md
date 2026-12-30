# structure SimplicialCpx

[Algebraic Topology](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SimplicialCpx**

|  |  |
| --- | --- |
| Signature | [`SIMPLICIAL_CPX`](../sig/SIMPLICIAL_CPX.md) |
| Status | required |
| Members | 87 |
| Tests | not listed |
| Source | [lib/math/topology/simplicial\_cpx.sml](../../../../../lib/math/topology/simplicial_cpx.sml) |

## Synopsis

```sml
structure SimplicialCpx :> SIMPLICIAL_CPX
```

Finite abstract simplicial complexes, combinatorial invariants, topological
constructions, standard manifolds, exact sparse boundary matrices, integral
and field homology/cohomology, and simplicial maps (Magma V2.30 Chapter H153).

## Members

What each means is on [`SIMPLICIAL_CPX`](../sig/SIMPLICIAL_CPX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`simplex`](../sig/SIMPLICIAL_CPX.md#type-simplex) | `int list` |
| type | [`simplicial_map`](../sig/SIMPLICIAL_CPX.md#type-simplicial_map) | *a type of its own* |
| type | [`t`](../sig/SIMPLICIAL_CPX.md#type-t) | *a type of its own* |
| val | [`alexanderDual`](../sig/SIMPLICIAL_CPX.md#val-alexanderdual) | `t * simplex -> t` |
| val | [`applySimplex`](../sig/SIMPLICIAL_CPX.md#val-applysimplex) | `simplicial_map * simplex -> simplex` |
| val | [`applyVertex`](../sig/SIMPLICIAL_CPX.md#val-applyvertex) | `simplicial_map * int -> int` |
| val | [`augmentedBoundarySparseZ`](../sig/SIMPLICIAL_CPX.md#val-augmentedboundarysparsez) | `t * int -> IntInf.int SparseExactCore.csr` |
| val | [`augmentedChainComplexZ`](../sig/SIMPLICIAL_CPX.md#val-augmentedchaincomplexz) | `t -> ChainComplex.z_complex` |
| val | [`ball`](../sig/SIMPLICIAL_CPX.md#val-ball) | `int -> t` |
| val | [`barycentricSubdivision`](../sig/SIMPLICIAL_CPX.md#val-barycentricsubdivision) | `t -> t` |
| val | [`bettiNumberField`](../sig/SIMPLICIAL_CPX.md#val-bettinumberfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> int` |
| val | [`bettiNumberZ`](../sig/SIMPLICIAL_CPX.md#val-bettinumberz) | `t * int -> int` |
| val | [`bettiNumbersField`](../sig/SIMPLICIAL_CPX.md#val-bettinumbersfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t -> simplex` |
| val | [`bettiNumbersZ`](../sig/SIMPLICIAL_CPX.md#val-bettinumbersz) | `t -> simplex` |
| val | [`boundaryDenseField`](../sig/SIMPLICIAL_CPX.md#val-boundarydensefield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a vector vector` |
| val | [`boundaryDenseZ`](../sig/SIMPLICIAL_CPX.md#val-boundarydensez) | `t * int -> IntMat.t` |
| val | [`boundarySparseField`](../sig/SIMPLICIAL_CPX.md#val-boundarysparsefield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a SparseExactCore.csr` |
| val | [`boundarySparseZ`](../sig/SIMPLICIAL_CPX.md#val-boundarysparsez) | `t * int -> IntInf.int SparseExactCore.csr` |
| val | [`chainComplexField`](../sig/SIMPLICIAL_CPX.md#val-chaincomplexfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t -> 'a ChainComplex.field_complex` |
| val | [`chainComplexZ`](../sig/SIMPLICIAL_CPX.md#val-chaincomplexz) | `t -> ChainComplex.z_complex` |
| val | [`chainMapField`](../sig/SIMPLICIAL_CPX.md#val-chainmapfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> simplicial_map -> 'a ChainComplex.field_chain_map` |
| val | [`chainMapZ`](../sig/SIMPLICIAL_CPX.md#val-chainmapz) | `simplicial_map -> ChainComplex.z_chain_map` |
| val | [`cliqueComplex`](../sig/SIMPLICIAL_CPX.md#val-cliquecomplex) | `(int * simplex) list -> t` |
| val | [`coboundarySparseZ`](../sig/SIMPLICIAL_CPX.md#val-coboundarysparsez) | `t * int -> IntInf.int SparseExactCore.csr` |
| val | [`cohomologyField`](../sig/SIMPLICIAL_CPX.md#val-cohomologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a VecSpace.t` |
| val | [`cohomologyZ`](../sig/SIMPLICIAL_CPX.md#val-cohomologyz) | `t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`composeMap`](../sig/SIMPLICIAL_CPX.md#val-composemap) | `simplicial_map * simplicial_map -> simplicial_map` |
| val | [`cone`](../sig/SIMPLICIAL_CPX.md#val-cone) | `t -> t` |
| val | [`coneAt`](../sig/SIMPLICIAL_CPX.md#val-coneat) | `t * int -> t` |
| val | [`connectedComponents`](../sig/SIMPLICIAL_CPX.md#val-connectedcomponents) | `t -> t list` |
| val | [`deletion`](../sig/SIMPLICIAL_CPX.md#val-deletion) | `t * simplex -> t` |
| val | [`dimension`](../sig/SIMPLICIAL_CPX.md#val-dimension) | `t -> int` |
| val | [`empty`](../sig/SIMPLICIAL_CPX.md#val-empty) | `t` |
| val | [`equal`](../sig/SIMPLICIAL_CPX.md#val-equal) | `t * t -> bool` |
| val | [`eulerCharacteristic`](../sig/SIMPLICIAL_CPX.md#val-eulercharacteristic) | `t -> int` |
| val | [`fVector`](../sig/SIMPLICIAL_CPX.md#val-fvector) | `t -> simplex` |
| val | [`faces`](../sig/SIMPLICIAL_CPX.md#val-faces) | `t -> simplex list` |
| val | [`facesOfDim`](../sig/SIMPLICIAL_CPX.md#val-facesofdim) | `t * int -> simplex list` |
| val | [`facets`](../sig/SIMPLICIAL_CPX.md#val-facets) | `t -> simplex list` |
| val | [`flagComplex`](../sig/SIMPLICIAL_CPX.md#val-flagcomplex) | `(int * simplex) list -> t` |
| val | [`fromFacets`](../sig/SIMPLICIAL_CPX.md#val-fromfacets) | `simplex list -> t` |
| val | [`hVector`](../sig/SIMPLICIAL_CPX.md#val-hvector) | `t -> simplex` |
| val | [`hasFace`](../sig/SIMPLICIAL_CPX.md#val-hasface) | `t * simplex -> bool` |
| val | [`homologyField`](../sig/SIMPLICIAL_CPX.md#val-homologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a VecSpace.t` |
| val | [`homologyZ`](../sig/SIMPLICIAL_CPX.md#val-homologyz) | `t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`identityMap`](../sig/SIMPLICIAL_CPX.md#val-identitymap) | `t -> simplicial_map` |
| val | [`inducedHomologyField`](../sig/SIMPLICIAL_CPX.md#val-inducedhomologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> simplicial_map * int -> {hom : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, matrix : 'a vector vector}` |
| val | [`inducedHomologyZ`](../sig/SIMPLICIAL_CPX.md#val-inducedhomologyz) | `simplicial_map * int -> {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> AbelianGroup.elt option) option}}` |
| val | [`intersection`](../sig/SIMPLICIAL_CPX.md#val-intersection) | `t * t -> t` |
| val | [`isCohenMacaulay`](../sig/SIMPLICIAL_CPX.md#val-iscohenmacaulay) | `t -> bool` |
| val | [`isCohenMacaulayField`](../sig/SIMPLICIAL_CPX.md#val-iscohenmacaulayfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t -> bool` |
| val | [`isCohenMacaulayZ`](../sig/SIMPLICIAL_CPX.md#val-iscohenmacaulayz) | `t -> bool` |
| val | [`isEmpty`](../sig/SIMPLICIAL_CPX.md#val-isempty) | `t -> bool` |
| val | [`isFlagComplex`](../sig/SIMPLICIAL_CPX.md#val-isflagcomplex) | `t -> bool` |
| val | [`isPure`](../sig/SIMPLICIAL_CPX.md#val-ispure) | `t -> bool` |
| val | [`isVoid`](../sig/SIMPLICIAL_CPX.md#val-isvoid) | `t -> bool` |
| val | [`join`](../sig/SIMPLICIAL_CPX.md#val-join) | `t * t -> t` |
| val | [`kleinBottle`](../sig/SIMPLICIAL_CPX.md#val-kleinbottle) | `t` |
| val | [`lensSpace`](../sig/SIMPLICIAL_CPX.md#val-lensspace) | `int -> t` |
| val | [`lensSpacePQ`](../sig/SIMPLICIAL_CPX.md#val-lensspacepq) | `int * int -> t` |
| val | [`link`](../sig/SIMPLICIAL_CPX.md#val-link) | `t * simplex -> t` |
| val | [`mapSource`](../sig/SIMPLICIAL_CPX.md#val-mapsource) | `simplicial_map -> t` |
| val | [`mapTarget`](../sig/SIMPLICIAL_CPX.md#val-maptarget) | `simplicial_map -> t` |
| val | [`minimalNonFaces`](../sig/SIMPLICIAL_CPX.md#val-minimalnonfaces) | `t * simplex -> simplex list` |
| val | [`normalize`](../sig/SIMPLICIAL_CPX.md#val-normalize) | `t -> t` |
| val | [`orderComplex`](../sig/SIMPLICIAL_CPX.md#val-ordercomplex) | `{elements : simplex, relations : (int * int) list} -> t` |
| val | [`product`](../sig/SIMPLICIAL_CPX.md#val-product) | `t * t -> t` |
| val | [`realProjectivePlane`](../sig/SIMPLICIAL_CPX.md#val-realprojectiveplane) | `t` |
| val | [`reducedCohomologyField`](../sig/SIMPLICIAL_CPX.md#val-reducedcohomologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a VecSpace.t` |
| val | [`reducedCohomologyZ`](../sig/SIMPLICIAL_CPX.md#val-reducedcohomologyz) | `t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`reducedEulerCharacteristic`](../sig/SIMPLICIAL_CPX.md#val-reducedeulercharacteristic) | `t -> int` |
| val | [`reducedHomologyField`](../sig/SIMPLICIAL_CPX.md#val-reducedhomologyfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> t * int -> 'a VecSpace.t` |
| val | [`reducedHomologyZ`](../sig/SIMPLICIAL_CPX.md#val-reducedhomologyz) | `t * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`relabel`](../sig/SIMPLICIAL_CPX.md#val-relabel) | `(int -> int) * t -> t` |
| val | [`shift`](../sig/SIMPLICIAL_CPX.md#val-shift) | `int * t -> t` |
| val | [`simplex`](../sig/SIMPLICIAL_CPX.md#val-simplex) | `int -> t` |
| val | [`simplicialMap`](../sig/SIMPLICIAL_CPX.md#val-simplicialmap) | `{dst : t, src : t, vertexMap : (int * int) list} -> simplicial_map` |
| val | [`skeleton`](../sig/SIMPLICIAL_CPX.md#val-skeleton) | `t * int -> t` |
| val | [`sphere`](../sig/SIMPLICIAL_CPX.md#val-sphere) | `int -> t` |
| val | [`star`](../sig/SIMPLICIAL_CPX.md#val-star) | `t * simplex -> t` |
| val | [`suspension`](../sig/SIMPLICIAL_CPX.md#val-suspension) | `t -> t` |
| val | [`torus`](../sig/SIMPLICIAL_CPX.md#val-torus) | `t` |
| val | [`union`](../sig/SIMPLICIAL_CPX.md#val-union) | `t * t -> t` |
| val | [`verifyMap`](../sig/SIMPLICIAL_CPX.md#val-verifymap) | `{dst : t, src : t, vertexMap : (int * int) list} -> bool` |
| val | [`vertices`](../sig/SIMPLICIAL_CPX.md#val-vertices) | `t -> simplex` |
| val | [`vietorisRips`](../sig/SIMPLICIAL_CPX.md#val-vietorisrips) | `{dist : Rational.t vector vector, threshold : Rational.t} -> t` |
| val | [`void`](../sig/SIMPLICIAL_CPX.md#val-void) | `t` |

---

<sub>Generated by runedoc from lib/math/topology/simplicial\_cpx.sml; do not edit.</sub>
