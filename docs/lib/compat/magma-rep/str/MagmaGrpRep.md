# structure MagmaGrpRep

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpRep**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_REP`](../sig/MAGMA_GRP_REP.md) |
| Status | required |
| Members | 21 |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_grp\_rep.sml](../../../../../lib/compat/magma/rep/magma_grp_rep.sml) |

## Synopsis

```sml
structure MagmaGrpRep :> MAGMA_GRP_REP where type ('g, 'k) rep = ('g, 'k) GrpRep.t
```

Typed Magma V2.30 abstract group representation facade (`H103`: [`GrpRep`](../../../math/rep/str/GrpRep.md),
new in V2.29), dispatching directly to [`GrpRep`](../../../math/rep/str/GrpRep.md).

## Members

What each means is on [`MAGMA_GRP_REP`](../sig/MAGMA_GRP_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`rep`](../sig/MAGMA_GRP_REP.md#type-rep) | `('a, 'b) GrpRep.t` |
| val | [`Character`](../sig/MAGMA_GRP_REP.md#val-character) | `('a, 'b) GrpRep.t -> 'a -> 'b` |
| val | [`DecompositionFinite`](../sig/MAGMA_GRP_REP.md#val-decompositionfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * ('b, 'a) GrpRep.t -> ('b, 'a) GrpRep.t list * 'a vector vector * Random.gen` |
| val | [`DecompositionMaschke`](../sig/MAGMA_GRP_REP.md#val-decompositionmaschke) | `budget -> ('a vector -> ('a vector * int) list) -> ('b, 'a) GrpRep.t -> ('b, 'a) GrpRep.t list * 'a vector vector` |
| val | [`Degree`](../sig/MAGMA_GRP_REP.md#val-degree) | `('a, 'b) GrpRep.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_GRP_REP.md#val-directsum) | `('a, 'b) GrpRep.t list -> ('a, 'b) GrpRep.t` |
| val | [`Dual`](../sig/MAGMA_GRP_REP.md#val-dual) | `('a, 'b) GrpRep.t -> ('a, 'b) GrpRep.t` |
| val | [`Evaluate`](../sig/MAGMA_GRP_REP.md#val-evaluate) | `('a, 'b) GrpRep.t * 'a -> 'b vector vector` |
| val | [`ExteriorPower`](../sig/MAGMA_GRP_REP.md#val-exteriorpower) | `budget -> ('a, 'b) GrpRep.t * int -> ('a, 'b) GrpRep.t` |
| val | [`HomomorphismSpace`](../sig/MAGMA_GRP_REP.md#val-homomorphismspace) | `budget -> ('a, 'b) GrpRep.t * ('a, 'b) GrpRep.t -> 'b vector vector list` |
| val | [`Induction`](../sig/MAGMA_GRP_REP.md#val-induction) | `budget -> ('a, 'b) GrpRep.t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * {cosetReps : 'c vector, groupGens : 'c list, inSub : 'c -> bool, toSub : 'c -> 'a} -> ('c, 'b) GrpRep.t` |
| val | [`Inflation`](../sig/MAGMA_GRP_REP.md#val-inflation) | `('a, 'b) GrpRep.t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * 'c list * ('c -> 'a) -> ('c, 'b) GrpRep.t` |
| val | [`IsEquivalentFinite`](../sig/MAGMA_GRP_REP.md#val-isequivalentfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * ('b, 'a) GrpRep.t * ('b, 'a) GrpRep.t -> bool * 'a vector vector option * Random.gen` |
| val | [`IsIrreducibleFinite`](../sig/MAGMA_GRP_REP.md#val-isirreduciblefinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> Random.gen * ('b, 'a) GrpRep.t -> {provenance : MathError.provenance, value : bool} * Random.gen` |
| val | [`PermutationRepresentation`](../sig/MAGMA_GRP_REP.md#val-permutationrepresentation) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * Perm.t list -> (Perm.t, 'a) GrpRep.t` |
| val | [`Representation`](../sig/MAGMA_GRP_REP.md#val-representation) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * int * 'a list * {imageGensOpt : 'b vector vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a list option, kind : MathMap.hom_kind, map : {applyOpt : 'a -> 'b vector vector option, codomainName : string, domainName : string, preimageOpt : ('b vector vector -> 'a option) option}} -> ('a, 'b) GrpRep.t` |
| val | [`Restriction`](../sig/MAGMA_GRP_REP.md#val-restriction) | `('a, 'b) GrpRep.t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * 'c list * ('c -> 'a) -> ('c, 'b) GrpRep.t` |
| val | [`SymmetricPower`](../sig/MAGMA_GRP_REP.md#val-symmetricpower) | `budget -> ('a, 'b) GrpRep.t * int -> ('a, 'b) GrpRep.t` |
| val | [`TensorProduct`](../sig/MAGMA_GRP_REP.md#val-tensorproduct) | `('a, 'b) GrpRep.t * ('a, 'b) GrpRep.t -> ('a, 'b) GrpRep.t` |
| val | [`TrivialRepresentation`](../sig/MAGMA_GRP_REP.md#val-trivialrepresentation) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * 'a list -> ('a, 'b) GrpRep.t` |

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_grp\_rep.sml; do not edit.</sub>
