# structure FreeGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FreeGroup**

|  |  |
| --- | --- |
| Signature | [`FREE_GROUP`](../sig/FREE_GROUP.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/math/group/free\_group.sml](../../../../../lib/math/group/free_group.sml) |

## Synopsis

```sml
structure FreeGroup :> FREE_GROUP
```

Free groups (Magma V2.30 Chapter `H78`) with freely reduced words,
cyclically reduced conjugacy, Nielsen reduction, and Stallings graph
foldings.

## Members

What each means is on [`FREE_GROUP`](../sig/FREE_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/FREE_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`subgroup`](../sig/FREE_GROUP.md#type-subgroup) | *a type of its own* |
| type | [`t`](../sig/FREE_GROUP.md#type-t) | *a type of its own* |
| type | [`word`](../sig/FREE_GROUP.md#type-word) | *a type of its own* |
| val | [`commutator`](../sig/FREE_GROUP.md#val-commutator) | `FreeGroup.word * FreeGroup.word -> FreeGroup.word` |
| val | [`conjugate`](../sig/FREE_GROUP.md#val-conjugate) | `FreeGroup.word * FreeGroup.word -> FreeGroup.word` |
| val | [`cyclicallyReduce`](../sig/FREE_GROUP.md#val-cyclicallyreduce) | `FreeGroup.word -> {conjugator : FreeGroup.word, reduced : FreeGroup.word}` |
| val | [`evalIn`](../sig/FREE_GROUP.md#val-evalin) | `{compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} -> FreeGroup.word * 'a vector -> 'a` |
| val | [`exponentSum`](../sig/FREE_GROUP.md#val-exponentsum) | `FreeGroup.word * int -> IntInf.int` |
| val | [`fromRaw`](../sig/FREE_GROUP.md#val-fromraw) | `t * int vector -> FreeGroup.word` |
| val | [`generator`](../sig/FREE_GROUP.md#val-generator) | `t * int -> FreeGroup.word` |
| val | [`generatorNames`](../sig/FREE_GROUP.md#val-generatornames) | `t -> string vector` |
| val | [`generators`](../sig/FREE_GROUP.md#val-generators) | `t -> FreeGroup.word list` |
| val | [`groupCtx`](../sig/FREE_GROUP.md#val-groupctx) | `t -> {compare : FreeGroup.word * FreeGroup.word -> order, equal : FreeGroup.word * FreeGroup.word -> bool, identity : FreeGroup.word, inv : FreeGroup.word -> FreeGroup.word, isAbelian : bool, isIdentity : FreeGroup.word -> bool, mul : FreeGroup.word * FreeGroup.word -> FreeGroup.word, name : string, orderOpt : IntInf.int option, pow : FreeGroup.word * IntInf.int -> FreeGroup.word, randomOpt : (Random.gen -> FreeGroup.word * Random.gen) option, toString : FreeGroup.word -> string}` |
| val | [`homFromImages`](../sig/FREE_GROUP.md#val-homfromimages) | `t * {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a vector -> {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> FreeGroup.word option) option}}` |
| val | [`identity`](../sig/FREE_GROUP.md#val-identity) | `t -> FreeGroup.word` |
| val | [`inv`](../sig/FREE_GROUP.md#val-inv) | `FreeGroup.word -> FreeGroup.word` |
| val | [`isConjugate`](../sig/FREE_GROUP.md#val-isconjugate) | `FreeGroup.word * FreeGroup.word -> FreeGroup.word option` |
| val | [`isFreeAutomorphism`](../sig/FREE_GROUP.md#val-isfreeautomorphism) | `budget -> t * FreeGroup.word vector -> bool` |
| val | [`isIdentity`](../sig/FREE_GROUP.md#val-isidentity) | `FreeGroup.word -> bool` |
| val | [`length`](../sig/FREE_GROUP.md#val-length) | `FreeGroup.word -> int` |
| val | [`make`](../sig/FREE_GROUP.md#val-make) | `int -> t` |
| val | [`makeNamed`](../sig/FREE_GROUP.md#val-makenamed) | `string list -> t` |
| val | [`mul`](../sig/FREE_GROUP.md#val-mul) | `FreeGroup.word * FreeGroup.word -> FreeGroup.word` |
| val | [`nielsenBasis`](../sig/FREE_GROUP.md#val-nielsenbasis) | `budget -> t * FreeGroup.word list -> FreeGroup.word list` |
| val | [`pow`](../sig/FREE_GROUP.md#val-pow) | `FreeGroup.word * IntInf.int -> FreeGroup.word` |
| val | [`rank`](../sig/FREE_GROUP.md#val-rank) | `t -> int` |
| val | [`subgroupBasis`](../sig/FREE_GROUP.md#val-subgroupbasis) | `subgroup -> FreeGroup.word list` |
| val | [`subgroupFromGens`](../sig/FREE_GROUP.md#val-subgroupfromgens) | `budget -> t * FreeGroup.word list -> subgroup` |
| val | [`subgroupIndex`](../sig/FREE_GROUP.md#val-subgroupindex) | `subgroup -> IntInf.int option` |
| val | [`subgroupIntersect`](../sig/FREE_GROUP.md#val-subgroupintersect) | `budget -> subgroup * subgroup -> subgroup` |
| val | [`subgroupMember`](../sig/FREE_GROUP.md#val-subgroupmember) | `subgroup * FreeGroup.word -> bool` |
| val | [`subgroupRank`](../sig/FREE_GROUP.md#val-subgrouprank) | `subgroup -> int` |
| val | [`toRaw`](../sig/FREE_GROUP.md#val-toraw) | `FreeGroup.word -> int vector` |
| val | [`toString`](../sig/FREE_GROUP.md#val-tostring) | `t * FreeGroup.word -> string` |

---

<sub>Generated by runedoc from lib/math/group/free\_group.sml; do not edit.</sub>
