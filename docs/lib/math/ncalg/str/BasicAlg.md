# structure BasicAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **BasicAlg**

|  |  |
| --- | --- |
| Signature | [`BASIC_ALG`](../sig/BASIC_ALG.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/math/ncalg/basic\_alg.sml](../../../../../lib/math/ncalg/basic_alg.sml) |

## Synopsis

```sml
structure BasicAlg :> BASIC_ALG
```

Basic algebras (`H94`): Carlson path-tree basic algebras from quivers with
admissible relations, projective action matrices, or finite `p`\-group
algebras `F_q[P]`; simple/projective/injective/radical/socle/top/syzygy
modules and [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md) `Hom_A`; minimal projective resolutions,
[`ChainComplex`](../../linalg/str/ChainComplex.md) export, `Ext`, `Tor`, graded Yoneda cohomology rings, and
Kadeishvili/Merkulov homological perturbation `A_infinity` maps `m_k`
satisfying Keller's exact Stasheff identities.

## Members

What each means is on [`BASIC_ALG`](../sig/BASIC_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`a_infinity_map`](../sig/BASIC_ALG.md#type-a_infinity_map) | `{arity : int, eval : (int * 'a vector) list -> 'a vector, maxTotalDeg : int}` |
| type | [`arrow`](../sig/BASIC_ALG.md#type-arrow) | `{id : int, name : string, source : int, target : int}` |
| type | [`budget`](../sig/BASIC_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`cohom_gen`](../sig/BASIC_ALG.md#type-cohom_gen) | `{cocycle : 'a vector vector, degree : int, name : string}` |
| type | [`cohom_ring`](../sig/BASIC_ALG.md#type-cohom_ring) | `{cupProduct : (int * 'a vector) * (int * 'a vector) -> 'a vector, generators : 'a cohom_gen list, maxDegree : int, poincareSeries : int vector, relations : (int * string) list}` |
| type | [`ext_space`](../sig/BASIC_ALG.md#type-ext_space) | `{coboundaryDim : int, cocycleBasis : 'a vector vector list, degree : int, dim : int}` |
| type | [`mod_rep`](../sig/BASIC_ALG.md#type-mod_rep) | `{arrowMats : 'a vector vector vector, dim : int, idempotentMats : 'a vector vector vector, vertexDims : int vector}` |
| type | [`path`](../sig/BASIC_ALG.md#type-path) | `{arrows : int list, endVertex : int, startVertex : int}` |
| type | [`path_comb`](../sig/BASIC_ALG.md#type-path_comb) | `(path * 'a) list` |
| type | [`proj_resolution`](../sig/BASIC_ALG.md#type-proj_resolution) | `{differentials : 'a vector vector vector, isMinimal : bool, maxDegree : int, projMultiplicities : int vector vector, ranks : int vector}` |
| type | [`quiver`](../sig/BASIC_ALG.md#type-quiver) | `{arrows : arrow vector, numVertices : int}` |
| type | [`t`](../sig/BASIC_ALG.md#type-t) | *a type of its own* |
| type | [`tor_space`](../sig/BASIC_ALG.md#type-tor_space) | `{basis : 'a vector list, degree : int, dim : int}` |
| val | [`aInfinityMaps`](../sig/BASIC_ALG.md#val-ainfinitymaps) | `budget -> 'a t * 'a mod_rep * int * int -> 'a a_infinity_map list` |
| val | [`cartanMatrix`](../sig/BASIC_ALG.md#val-cartanmatrix) | `'a t -> IntMat.t` |
| val | [`cohomologyRing`](../sig/BASIC_ALG.md#val-cohomologyring) | `budget -> 'a t * 'a mod_rep * int -> 'a cohom_ring` |
| val | [`dim`](../sig/BASIC_ALG.md#val-dim) | `'a t -> int` |
| val | [`ext`](../sig/BASIC_ALG.md#val-ext) | `budget -> 'a t * 'a mod_rep * 'a mod_rep * int -> 'a ext_space` |
| val | [`field`](../sig/BASIC_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromPGroupAlgebra`](../sig/BASIC_ALG.md#val-frompgroupalgebra) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b list -> 'a t` |
| val | [`fromProjectiveActions`](../sig/BASIC_ALG.md#val-fromprojectiveactions) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector vector vector -> 'a t` |
| val | [`fromQuiverRelations`](../sig/BASIC_ALG.md#val-fromquiverrelations) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * quiver * 'a path_comb list -> 'a t` |
| val | [`homSpace`](../sig/BASIC_ALG.md#val-homspace) | `'a t * 'a mod_rep * 'a mod_rep -> 'a vector vector list` |
| val | [`injectiveModule`](../sig/BASIC_ALG.md#val-injectivemodule) | `'a t * int -> 'a mod_rep` |
| val | [`loewyLength`](../sig/BASIC_ALG.md#val-loewylength) | `'a t -> int` |
| val | [`moduleDirectSum`](../sig/BASIC_ALG.md#val-moduledirectsum) | `'a t * 'a mod_rep list -> 'a mod_rep` |
| val | [`numProjectives`](../sig/BASIC_ALG.md#val-numprojectives) | `'a t -> int` |
| val | [`opposite`](../sig/BASIC_ALG.md#val-opposite) | `'a t -> 'a t` |
| val | [`projectiveCover`](../sig/BASIC_ALG.md#val-projectivecover) | `'a t * 'a mod_rep -> {cover : 'a mod_rep, epimorphism : 'a vector vector, multiplicities : int vector}` |
| val | [`projectiveDims`](../sig/BASIC_ALG.md#val-projectivedims) | `'a t -> int vector` |
| val | [`projectiveModule`](../sig/BASIC_ALG.md#val-projectivemodule) | `'a t * int -> 'a mod_rep` |
| val | [`projectiveResolution`](../sig/BASIC_ALG.md#val-projectiveresolution) | `budget -> 'a t * 'a mod_rep * int -> 'a proj_resolution` |
| val | [`quiverOf`](../sig/BASIC_ALG.md#val-quiverof) | `'a t -> quiver` |
| val | [`radicalOfModule`](../sig/BASIC_ALG.md#val-radicalofmodule) | `'a t * 'a mod_rep -> {basis : 'a vector vector, sub : 'a mod_rep}` |
| val | [`regularModule`](../sig/BASIC_ALG.md#val-regularmodule) | `'a t -> 'a mod_rep` |
| val | [`resolutionToChainComplex`](../sig/BASIC_ALG.md#val-resolutiontochaincomplex) | `'a t * 'a proj_resolution -> 'a ChainComplex.field_complex` |
| val | [`simpleModule`](../sig/BASIC_ALG.md#val-simplemodule) | `'a t * int -> 'a mod_rep` |
| val | [`socleOfModule`](../sig/BASIC_ALG.md#val-socleofmodule) | `'a t * 'a mod_rep -> {basis : 'a vector vector, sub : 'a mod_rep}` |
| val | [`syzygy`](../sig/BASIC_ALG.md#val-syzygy) | `'a t * 'a mod_rep -> {embedding : 'a vector vector, syzygyMod : 'a mod_rep}` |
| val | [`toMulTables`](../sig/BASIC_ALG.md#val-tomultables) | `'a t -> 'a vector vector vector` |
| val | [`topOfModule`](../sig/BASIC_ALG.md#val-topofmodule) | `'a t * 'a mod_rep -> {projection : 'a vector vector, quot : 'a mod_rep}` |
| val | [`tor`](../sig/BASIC_ALG.md#val-tor) | `budget -> 'a t * 'a mod_rep * 'a mod_rep * int -> 'a tor_space` |
| val | [`verifyStasheff`](../sig/BASIC_ALG.md#val-verifystasheff) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a a_infinity_map list * (int * 'a vector) list -> bool` |

---

<sub>Generated by runedoc from lib/math/ncalg/basic\_alg.sml; do not edit.</sub>
