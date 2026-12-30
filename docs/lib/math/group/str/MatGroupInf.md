# structure MatGroupInf

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MatGroupInf**

|  |  |
| --- | --- |
| Signature | [`MAT_GROUP_INF`](../sig/MAT_GROUP_INF.md) |
| Status | required |
| Members | 21 |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_inf.sml](../../../../../lib/math/group/mat_group_inf.sml) |

## Synopsis

```sml
structure MatGroupInf :> MAT_GROUP_INF where type gpc_group = GpcGroup.t and type perm_group = PermGroup.t
```

Matrix groups over infinite fields (`H68`): Minkowski congruence
homomorphisms, decidable finiteness over `Q` and general exact fields,
complete reducibility via Cartan trace criterion, Jordan-Chevalley
nilpotency testing, and Assmann-Eick Polenta solubility and polycyclic
presentation algorithms.

Zero hidden `ref` caches, 100% pure SML '97, global right-action convention.

## Members

What each means is on [`MAT_GROUP_INF`](../sig/MAT_GROUP_INF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAT_GROUP_INF.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`congruence_hom`](../sig/MAT_GROUP_INF.md#type-congruence_hom) | `{imageOrder : IntInf.int, isIsomorphism : bool, prime : IntInf.int}` |
| type | [`gpc_group`](../sig/MAT_GROUP_INF.md#type-gpc_group) | `GpcGroup.t` |
| type | [`perm_group`](../sig/MAT_GROUP_INF.md#type-perm_group) | `PermGroup.t` |
| type | [`t`](../sig/MAT_GROUP_INF.md#type-t) | *a type of its own* |
| val | [`congruenceHomRat`](../sig/MAT_GROUP_INF.md#val-congruencehomrat) | `budget -> Rational.t t -> congruence_hom * (RatMat.t -> IntMat.t)` |
| val | [`degree`](../sig/MAT_GROUP_INF.md#val-degree) | `'a t -> int` |
| val | [`fieldCtx`](../sig/MAT_GROUP_INF.md#val-fieldctx) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`finiteOrderRat`](../sig/MAT_GROUP_INF.md#val-finiteorderrat) | `budget -> Rational.t t -> (IntInf.int option, int) MathError.decision` |
| val | [`fromGens`](../sig/MAT_GROUP_INF.md#val-fromgens) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fromRatGens`](../sig/MAT_GROUP_INF.md#val-fromratgens) | `int * RatMat.t list -> Rational.t t` |
| val | [`generators`](../sig/MAT_GROUP_INF.md#val-generators) | `'a t -> 'a vector vector list` |
| val | [`isAbelian`](../sig/MAT_GROUP_INF.md#val-isabelian) | `'a t -> bool` |
| val | [`isCompletelyReducibleRat`](../sig/MAT_GROUP_INF.md#val-iscompletelyreduciblerat) | `budget -> Rational.t t -> (bool, string) MathError.decision` |
| val | [`isFinite`](../sig/MAT_GROUP_INF.md#val-isfinite) | `budget -> 'a t * ('a * IntInf.int -> IntInf.int option) -> (bool, int) MathError.decision` |
| val | [`isFiniteRat`](../sig/MAT_GROUP_INF.md#val-isfiniterat) | `budget -> Rational.t t -> (bool, int) MathError.decision` |
| val | [`isNilpotentRat`](../sig/MAT_GROUP_INF.md#val-isnilpotentrat) | `budget -> Rational.t t -> (bool, string) MathError.decision` |
| val | [`isSolubleRat`](../sig/MAT_GROUP_INF.md#val-issolublerat) | `budget -> Rational.t t -> (bool, string) MathError.decision` |
| val | [`isUnipotent`](../sig/MAT_GROUP_INF.md#val-isunipotent) | `'a t -> bool` |
| val | [`toGpcGroupRat`](../sig/MAT_GROUP_INF.md#val-togpcgrouprat) | `budget -> Rational.t t -> ({group : GpcGroup.t, hom : {imageGensOpt : IntInf.int vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : RatMat.t list option, kind : MathMap.hom_kind, map : {applyOpt : RatMat.t -> IntInf.int vector option, codomainName : string, domainName : string, preimageOpt : (IntInf.int vector -> RatMat.t option) option}}} option, string) MathError.decision` |
| val | [`toPermGroupRat`](../sig/MAT_GROUP_INF.md#val-topermgrouprat) | `budget -> Rational.t t -> ({group : PermGroup.t, iso : {backward : {imageGensOpt : RatMat.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> RatMat.t option, codomainName : string, domainName : string, preimageOpt : (RatMat.t -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : RatMat.t list option, kind : MathMap.hom_kind, map : {applyOpt : RatMat.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> RatMat.t option) option}}}} option, string) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_inf.sml; do not edit.</sub>
