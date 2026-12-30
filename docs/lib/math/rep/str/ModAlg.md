# structure ModAlg

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ModAlg**

|  |  |
| --- | --- |
| Signature | [`MOD_ALG`](../sig/MOD_ALG.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/math/rep/mod\_alg.sml](../../../../../lib/math/rep/mod_alg.sml) |

## Synopsis

```sml
structure ModAlg :> MOD_ALG
```

## Members

What each means is on [`MOD_ALG`](../sig/MOD_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MOD_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`endo_ring`](../sig/MOD_ALG.md#type-endo_ring) | `{basis : 'a vector vector list, dim : int, module : 'a t, mulTables : 'a vector vector vector}` |
| type | [`hom_space`](../sig/MOD_ALG.md#type-hom_space) | `{basis : 'a vector vector list, codomain : 'a t, dim : int, domain : 'a t, toHom : 'a vector -> 'a mod_hom}` |
| type | [`mod_hom`](../sig/MOD_ALG.md#type-mod_hom) | `{codomain : 'a t, domain : 'a t, matrix : 'a vector vector}` |
| type | [`module_action`](../sig/MOD_ALG.md#type-module_action) | `{dim : int, gens : 'a vector vector list}` |
| type | [`subspace`](../sig/MOD_ALG.md#type-subspace) | `{ambientDim : int, basis : 'a vector vector, dim : int, pivots : int vector}` |
| type | [`t`](../sig/MOD_ALG.md#type-t) | *a type of its own* |
| val | [`actRow`](../sig/MOD_ALG.md#val-actrow) | `'a t * 'a vector * int -> 'a vector` |
| val | [`actionMatrices`](../sig/MOD_ALG.md#val-actionmatrices) | `'a t -> 'a vector vector list` |
| val | [`changeBasis`](../sig/MOD_ALG.md#val-changebasis) | `'a t * 'a vector vector -> 'a t` |
| val | [`composeHom`](../sig/MOD_ALG.md#val-composehom) | `'a mod_hom * 'a mod_hom -> 'a mod_hom` |
| val | [`dim`](../sig/MOD_ALG.md#val-dim) | `'a t -> int` |
| val | [`directSum`](../sig/MOD_ALG.md#val-directsum) | `'a t list -> {embeddings : 'a mod_hom list, module : 'a t, projections : 'a mod_hom list}` |
| val | [`dual`](../sig/MOD_ALG.md#val-dual) | `'a t -> 'a t` |
| val | [`endomorphismRing`](../sig/MOD_ALG.md#val-endomorphismring) | `budget -> 'a t -> 'a endo_ring` |
| val | [`exteriorPower`](../sig/MOD_ALG.md#val-exteriorpower) | `budget -> 'a t * int -> 'a t` |
| val | [`field`](../sig/MOD_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromActionMatrices`](../sig/MOD_ALG.md#val-fromactionmatrices) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fromGroupActionMatrices`](../sig/MOD_ALG.md#val-fromgroupactionmatrices) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fromSpinAction`](../sig/MOD_ALG.md#val-fromspinaction) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a module_action -> 'a t` |
| val | [`homSpace`](../sig/MOD_ALG.md#val-homspace) | `budget -> 'a t * 'a t -> 'a hom_space` |
| val | [`imageOfHom`](../sig/MOD_ALG.md#val-imageofhom) | `'a mod_hom -> 'a subspace` |
| val | [`induce`](../sig/MOD_ALG.md#val-induce) | `budget -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} -> {cosetReps : 'a vector, evalSub : 'a -> 'b vector vector, groupGens : 'a list, inSub : 'a -> bool, subMod : 'b t} -> 'b t` |
| val | [`isGroupModule`](../sig/MOD_ALG.md#val-isgroupmodule) | `'a t -> bool` |
| val | [`isModuleHom`](../sig/MOD_ALG.md#val-ismodulehom) | `'a t * 'a t * 'a vector vector -> bool` |
| val | [`isSubmodule`](../sig/MOD_ALG.md#val-issubmodule) | `'a t * 'a vector vector -> bool` |
| val | [`kernelOfHom`](../sig/MOD_ALG.md#val-kernelofhom) | `'a mod_hom -> 'a subspace` |
| val | [`numGens`](../sig/MOD_ALG.md#val-numgens) | `'a t -> int` |
| val | [`permutationModule`](../sig/MOD_ALG.md#val-permutationmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * Perm.t list -> 'a t` |
| val | [`quotient`](../sig/MOD_ALG.md#val-quotient) | `'a t * 'a subspace -> {projection : 'a mod_hom, quot : 'a t}` |
| val | [`regularModule`](../sig/MOD_ALG.md#val-regularmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`restrictByWords`](../sig/MOD_ALG.md#val-restrictbywords) | `'a t * int list list -> 'a t` |
| val | [`spinSubspace`](../sig/MOD_ALG.md#val-spinsubspace) | `'a t * 'a vector vector -> 'a subspace` |
| val | [`spinVector`](../sig/MOD_ALG.md#val-spinvector) | `'a t * 'a vector -> 'a subspace` |
| val | [`submodule`](../sig/MOD_ALG.md#val-submodule) | `'a t * 'a subspace -> {inclusion : 'a mod_hom, subMod : 'a t}` |
| val | [`subspaceMeet`](../sig/MOD_ALG.md#val-subspacemeet) | `'a t * 'a subspace * 'a subspace -> 'a subspace` |
| val | [`subspaceSum`](../sig/MOD_ALG.md#val-subspacesum) | `'a t * 'a subspace * 'a subspace -> 'a subspace` |
| val | [`symmetricPower`](../sig/MOD_ALG.md#val-symmetricpower) | `budget -> 'a t * int -> 'a t` |
| val | [`tensorProduct`](../sig/MOD_ALG.md#val-tensorproduct) | `'a t * 'a t -> 'a t` |
| val | [`toSpinAction`](../sig/MOD_ALG.md#val-tospinaction) | `'a t -> 'a module_action` |
| val | [`transposeModule`](../sig/MOD_ALG.md#val-transposemodule) | `'a t -> 'a t` |
| val | [`trivialModule`](../sig/MOD_ALG.md#val-trivialmodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |

---

<sub>Generated by runedoc from lib/math/rep/mod\_alg.sml; do not edit.</sub>
