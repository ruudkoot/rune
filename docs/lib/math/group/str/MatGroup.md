# structure MatGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MatGroup**

|  |  |
| --- | --- |
| Signature | [`MAT_GROUP`](../sig/MAT_GROUP.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/math/group/mat\_group.sml](../../../../../lib/math/group/mat_group.sml) |

## Synopsis

```sml
structure MatGroup :> MAT_GROUP where type perm_group = PermGroup.t
```

Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP
row-vector right-action convention (`v |-> v * g`, 0-based matrix indexing).

Provides validated invertible generator storage over any [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx),
classical matrix group constructors (`GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`,
`GU`, `SU`) over finite fields, row-vector orbit actions, faithful
permutation representations, composite products, subspace restriction, and
homomorphisms. Zero mutable `ref` caches.

## Members

What each means is on [`MAT_GROUP`](../sig/MAT_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAT_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`perm_group`](../sig/MAT_GROUP.md#type-perm_group) | `PermGroup.t` |
| type | [`t`](../sig/MAT_GROUP.md#type-t) | *a type of its own* |
| val | [`actRow`](../sig/MAT_GROUP.md#val-actrow) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a vector * 'a vector vector -> 'a vector` |
| val | [`degree`](../sig/MAT_GROUP.md#val-degree) | `'a t -> int` |
| val | [`directProduct`](../sig/MAT_GROUP.md#val-directproduct) | `'a t * 'a t -> 'a t` |
| val | [`fromGens`](../sig/MAT_GROUP.md#val-fromgens) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * int * 'a vector vector list -> 'a t` |
| val | [`generators`](../sig/MAT_GROUP.md#val-generators) | `'a t -> 'a vector vector list` |
| val | [`gl`](../sig/MAT_GROUP.md#val-gl) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a t` |
| val | [`go`](../sig/MAT_GROUP.md#val-go) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a t` |
| val | [`groupCtx`](../sig/MAT_GROUP.md#val-groupctx) | `'a t -> {compare : 'a vector vector * 'a vector vector -> order, equal : 'a vector vector * 'a vector vector -> bool, identity : 'a vector vector, inv : 'a vector vector -> 'a vector vector, isAbelian : bool, isIdentity : 'a vector vector -> bool, mul : 'a vector vector * 'a vector vector -> 'a vector vector, name : string, orderOpt : IntInf.int option, pow : 'a vector vector * IntInf.int -> 'a vector vector, randomOpt : (Random.gen -> 'a vector vector * Random.gen) option, toString : 'a vector vector -> string}` |
| val | [`gu`](../sig/MAT_GROUP.md#val-gu) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a t` |
| val | [`homFromImages`](../sig/MAT_GROUP.md#val-homfromimages) | `'a t * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b list -> {imageGensOpt : 'b list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector vector -> 'b option, codomainName : string, domainName : string, preimageOpt : ('b -> 'a vector vector option) option}}` |
| val | [`identity`](../sig/MAT_GROUP.md#val-identity) | `'a t -> 'a vector vector` |
| val | [`inducedActionOnSubspace`](../sig/MAT_GROUP.md#val-inducedactiononsubspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a t * 'a vector vector -> 'a t` |
| val | [`isAbelian`](../sig/MAT_GROUP.md#val-isabelian) | `'a t -> bool` |
| val | [`isTrivial`](../sig/MAT_GROUP.md#val-istrivial) | `'a t -> bool` |
| val | [`monomialGroup`](../sig/MAT_GROUP.md#val-monomialgroup) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * int * 'a list * Perm.t list -> 'a t` |
| val | [`omega`](../sig/MAT_GROUP.md#val-omega) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a t` |
| val | [`orbitRow`](../sig/MAT_GROUP.md#val-orbitrow) | `budget -> 'a t * 'a vector -> ('a vector list, 'a vector list) MathError.decision` |
| val | [`permRep`](../sig/MAT_GROUP.md#val-permrep) | `budget -> 'a t -> ({hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector vector -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a vector vector option) option}}, permGroup : PermGroup.t}, int) MathError.decision` |
| val | [`ringCtx`](../sig/MAT_GROUP.md#val-ringctx) | `'a t -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}` |
| val | [`sl`](../sig/MAT_GROUP.md#val-sl) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a t` |
| val | [`so`](../sig/MAT_GROUP.md#val-so) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a t` |
| val | [`sp`](../sig/MAT_GROUP.md#val-sp) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a t` |
| val | [`su`](../sig/MAT_GROUP.md#val-su) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a t` |
| val | [`tensorProduct`](../sig/MAT_GROUP.md#val-tensorproduct) | `'a t * 'a t -> 'a t` |

---

<sub>Generated by runedoc from lib/math/group/mat\_group.sml; do not edit.</sub>
