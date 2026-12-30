# structure MagmaModAlg

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModAlg**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_ALG`](../sig/MAGMA_MOD_ALG.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_mod\_alg.sml](../../../../../lib/compat/magma/rep/magma_mod_alg.sml) |

## Synopsis

```sml
structure MagmaModAlg :> MAGMA_MOD_ALG where type 'k mod_t = 'k ModAlg.t
```

Typed Magma V2.30 algebra-module and MeatAxe compatibility facade (`H99`:
[`ModAlg`](../../../math/rep/str/ModAlg.md) / `ModGrp`), dispatching directly to [`ModAlg`](../../../math/rep/str/ModAlg.md) and [`MeatAxe`](../../../math/rep/str/MeatAxe.md).

## Members

What each means is on [`MAGMA_MOD_ALG`](../sig/MAGMA_MOD_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_MOD_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`lattice_node`](../sig/MAGMA_MOD_ALG.md#type-lattice_node) | `{children : int list, dim : int, id : int, isMaximal : bool, isMinimal : bool, parents : int list, subspace : 'a subspace}` |
| type | [`mod_t`](../sig/MAGMA_MOD_ALG.md#type-mod_t) | `'a ModAlg.t` |
| type | [`subspace`](../sig/MAGMA_MOD_ALG.md#type-subspace) | `{ambientDim : int, basis : 'a vector vector, dim : int, pivots : int vector}` |
| val | [`AHom`](../sig/MAGMA_MOD_ALG.md#val-ahom) | `budget -> 'a ModAlg.t * 'a ModAlg.t -> 'a vector vector list` |
| val | [`ActionGenerators`](../sig/MAGMA_MOD_ALG.md#val-actiongenerators) | `'a ModAlg.t -> 'a vector vector list` |
| val | [`CompositionFactors`](../sig/MAGMA_MOD_ALG.md#val-compositionfactors) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> ('a ModAlg.t * int) list * Random.gen` |
| val | [`CompositionSeries`](../sig/MAGMA_MOD_ALG.md#val-compositionseries) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> 'a ModAlg.t list * 'a vector vector * Random.gen` |
| val | [`Constituents`](../sig/MAGMA_MOD_ALG.md#val-constituents) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> 'a ModAlg.t list * Random.gen` |
| val | [`Dimension`](../sig/MAGMA_MOD_ALG.md#val-dimension) | `'a ModAlg.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_MOD_ALG.md#val-directsum) | `'a ModAlg.t list -> 'a ModAlg.t` |
| val | [`Dual`](../sig/MAGMA_MOD_ALG.md#val-dual) | `'a ModAlg.t -> 'a ModAlg.t` |
| val | [`EndomorphismAlgebra`](../sig/MAGMA_MOD_ALG.md#val-endomorphismalgebra) | `budget -> 'a ModAlg.t -> 'a vector vector list * 'a vector vector vector` |
| val | [`ExteriorPower`](../sig/MAGMA_MOD_ALG.md#val-exteriorpower) | `budget -> 'a ModAlg.t * int -> 'a ModAlg.t` |
| val | [`GHom`](../sig/MAGMA_MOD_ALG.md#val-ghom) | `budget -> 'a ModAlg.t * 'a ModAlg.t -> 'a vector vector list` |
| val | [`GModule`](../sig/MAGMA_MOD_ALG.md#val-gmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a ModAlg.t` |
| val | [`IndecomposableSummands`](../sig/MAGMA_MOD_ALG.md#val-indecomposablesummands) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> 'a ModAlg.t list * 'a vector vector * Random.gen` |
| val | [`IsAbsolutelyIrreducible`](../sig/MAGMA_MOD_ALG.md#val-isabsolutelyirreducible) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> bool * int * 'a vector vector option * Random.gen` |
| val | [`IsIrreducible`](../sig/MAGMA_MOD_ALG.md#val-isirreducible) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> Random.gen * 'a ModAlg.t -> {provenance : MathError.provenance, value : bool} * Random.gen` |
| val | [`IsIsomorphic`](../sig/MAGMA_MOD_ALG.md#val-isisomorphic) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t * 'a ModAlg.t -> bool * 'a vector vector option * Random.gen` |
| val | [`Meataxe`](../sig/MAGMA_MOD_ALG.md#val-meataxe) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> Random.gen * 'a ModAlg.t -> 'a subspace option * MathError.provenance * Random.gen` |
| val | [`PermutationModule`](../sig/MAGMA_MOD_ALG.md#val-permutationmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * Perm.t list -> 'a ModAlg.t` |
| val | [`QuotientModule`](../sig/MAGMA_MOD_ALG.md#val-quotientmodule) | `'a ModAlg.t * 'a subspace -> 'a ModAlg.t * 'a vector vector` |
| val | [`RModule`](../sig/MAGMA_MOD_ALG.md#val-rmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a ModAlg.t` |
| val | [`Submodule`](../sig/MAGMA_MOD_ALG.md#val-submodule) | `'a ModAlg.t * 'a vector vector -> 'a ModAlg.t * 'a vector vector` |
| val | [`SubmoduleLattice`](../sig/MAGMA_MOD_ALG.md#val-submodulelattice) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a ModAlg.t -> ('a lattice_node vector, 'a lattice_node vector) MathError.decision * Random.gen` |
| val | [`SymmetricPower`](../sig/MAGMA_MOD_ALG.md#val-symmetricpower) | `budget -> 'a ModAlg.t * int -> 'a ModAlg.t` |
| val | [`TensorProduct`](../sig/MAGMA_MOD_ALG.md#val-tensorproduct) | `'a ModAlg.t * 'a ModAlg.t -> 'a ModAlg.t` |

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_mod\_alg.sml; do not edit.</sub>
