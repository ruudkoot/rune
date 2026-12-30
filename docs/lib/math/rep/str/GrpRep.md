# structure GrpRep

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GrpRep**

|  |  |
| --- | --- |
| Signature | [`GRP_REP`](../sig/GRP_REP.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/rep/grp\_rep.sml](../../../../../lib/math/rep/grp_rep.sml) |

## Synopsis

```sml
structure GrpRep :> GRP_REP where type 'k mod_t = 'k ModAlg.t
```

## Members

What each means is on [`GRP_REP`](../sig/GRP_REP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GRP_REP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`mod_t`](../sig/GRP_REP.md#type-mod_t) | `'a ModAlg.t` |
| type | [`rep_decomp`](../sig/GRP_REP.md#type-rep_decomp) | `{basis : 'b vector vector, multiplicities : (int * int) list, summands : ('a, 'b) t list}` |
| type | [`rep_hom`](../sig/GRP_REP.md#type-rep_hom) | `{codomain : ('a, 'b) t, domain : ('a, 'b) t, matrix : 'b vector vector}` |
| type | [`t`](../sig/GRP_REP.md#type-t) | *a type of its own* |
| val | [`changeBasis`](../sig/GRP_REP.md#val-changebasis) | `('a, 'b) t * 'b vector vector -> ('a, 'b) t` |
| val | [`character`](../sig/GRP_REP.md#val-character) | `('a, 'b) t -> 'a -> 'b` |
| val | [`characterOnClasses`](../sig/GRP_REP.md#val-characteronclasses) | `('a, 'b) t * 'a vector -> 'b vector` |
| val | [`decomposeFinite`](../sig/GRP_REP.md#val-decomposefinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * ('b, 'a) t -> ('b, 'a) rep_decomp * Random.gen` |
| val | [`decomposeMaschke`](../sig/GRP_REP.md#val-decomposemaschke) | `budget -> ('a vector -> ('a vector * int) list) -> ('b, 'a) t -> ('b, 'a) rep_decomp` |
| val | [`degree`](../sig/GRP_REP.md#val-degree) | `('a, 'b) t -> int` |
| val | [`determinantRep`](../sig/GRP_REP.md#val-determinantrep) | `('a, 'b) t -> ('a, 'b) t` |
| val | [`directSum`](../sig/GRP_REP.md#val-directsum) | `('a, 'b) t list -> ('a, 'b) t` |
| val | [`dual`](../sig/GRP_REP.md#val-dual) | `('a, 'b) t -> ('a, 'b) t` |
| val | [`eval`](../sig/GRP_REP.md#val-eval) | `('a, 'b) t * 'a -> 'b vector vector` |
| val | [`exteriorPower`](../sig/GRP_REP.md#val-exteriorpower) | `budget -> ('a, 'b) t * int -> ('a, 'b) t` |
| val | [`fieldCtx`](../sig/GRP_REP.md#val-fieldctx) | `('a, 'b) t -> {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}}` |
| val | [`fromGenImages`](../sig/GRP_REP.md#val-fromgenimages) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * int * ('a * 'b vector vector) list * ('a -> 'b vector vector) -> ('a, 'b) t` |
| val | [`fromHom`](../sig/GRP_REP.md#val-fromhom) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * int * 'a list * {imageGensOpt : 'b vector vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a list option, kind : MathMap.hom_kind, map : {applyOpt : 'a -> 'b vector vector option, codomainName : string, domainName : string, preimageOpt : ('b vector vector -> 'a option) option}} -> ('a, 'b) t` |
| val | [`fromLinearChar`](../sig/GRP_REP.md#val-fromlinearchar) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * 'a list * ('a -> 'b) -> ('a, 'b) t` |
| val | [`genImages`](../sig/GRP_REP.md#val-genimages) | `('a, 'b) t -> 'b vector vector list` |
| val | [`generators`](../sig/GRP_REP.md#val-generators) | `('a, 'b) t -> 'a list` |
| val | [`groupCtx`](../sig/GRP_REP.md#val-groupctx) | `('a, 'b) t -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string}` |
| val | [`homSpace`](../sig/GRP_REP.md#val-homspace) | `budget -> ('a, 'b) t * ('a, 'b) t -> {basis : 'b vector vector list, dim : int, toHom : 'b vector -> ('a, 'b) rep_hom}` |
| val | [`induce`](../sig/GRP_REP.md#val-induce) | `budget -> ('a, 'b) t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * {cosetReps : 'c vector, groupGens : 'c list, inSub : 'c -> bool, toSub : 'c -> 'a} -> ('c, 'b) t` |
| val | [`inflate`](../sig/GRP_REP.md#val-inflate) | `('a, 'b) t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * 'c list * ('c -> 'a) -> ('c, 'b) t` |
| val | [`isEquivalentFinite`](../sig/GRP_REP.md#val-isequivalentfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * ('b, 'a) t * ('b, 'a) t -> 'a vector vector option * Random.gen` |
| val | [`isFaithfulOn`](../sig/GRP_REP.md#val-isfaithfulon) | `('a, 'b) t * 'a vector -> bool` |
| val | [`isIntertwiner`](../sig/GRP_REP.md#val-isintertwiner) | `('a, 'b) t * ('a, 'b) t * 'b vector vector -> bool` |
| val | [`isIrreducibleFinite`](../sig/GRP_REP.md#val-isirreduciblefinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> Random.gen * ('b, 'a) t -> {provenance : MathError.provenance, value : bool} * Random.gen` |
| val | [`permutationRep`](../sig/GRP_REP.md#val-permutationrep) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * Perm.t list -> (Perm.t, 'a) t` |
| val | [`regularRep`](../sig/GRP_REP.md#val-regularrep) | `budget -> {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * 'a list -> (('a, 'b) t, 'a list) MathError.decision` |
| val | [`restrict`](../sig/GRP_REP.md#val-restrict) | `('a, 'b) t * {compare : 'c * 'c -> order, equal : 'c * 'c -> bool, identity : 'c, inv : 'c -> 'c, isAbelian : bool, isIdentity : 'c -> bool, mul : 'c * 'c -> 'c, name : string, orderOpt : IntInf.int option, pow : 'c * IntInf.int -> 'c, randomOpt : (Random.gen -> 'c * Random.gen) option, toString : 'c -> string} * 'c list * ('c -> 'a) -> ('c, 'b) t` |
| val | [`symmetricPower`](../sig/GRP_REP.md#val-symmetricpower) | `budget -> ('a, 'b) t * int -> ('a, 'b) t` |
| val | [`tensorProduct`](../sig/GRP_REP.md#val-tensorproduct) | `('a, 'b) t * ('a, 'b) t -> ('a, 'b) t` |
| val | [`toHom`](../sig/GRP_REP.md#val-tohom) | `('a, 'b) t -> {imageGensOpt : 'b vector vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a list option, kind : MathMap.hom_kind, map : {applyOpt : 'a -> 'b vector vector option, codomainName : string, domainName : string, preimageOpt : ('b vector vector -> 'a option) option}}` |
| val | [`toModAlg`](../sig/GRP_REP.md#val-tomodalg) | `('a, 'b) t -> 'b ModAlg.t` |
| val | [`trivial`](../sig/GRP_REP.md#val-trivial) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * 'a list -> ('a, 'b) t` |
| val | [`verifyHomOn`](../sig/GRP_REP.md#val-verifyhomon) | `('a, 'b) t * 'a list -> bool` |

---

<sub>Generated by runedoc from lib/math/rep/grp\_rep.sml; do not edit.</sub>
