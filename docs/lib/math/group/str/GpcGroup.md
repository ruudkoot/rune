# structure GpcGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GpcGroup**

|  |  |
| --- | --- |
| Signature | [`GPC_GROUP`](../sig/GPC_GROUP.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/math/group/gpc\_group.sml](../../../../../lib/math/group/gpc_group.sml) |

## Synopsis

```sml
structure GpcGroup :> GPC_GROUP where type pc_group = PcGroup.t
```

Infinite and finite polycyclic groups (Magma V2.30 Chapter `H81`) given by
consistent polycyclic presentations with arbitrary finite or infinite cyclic
relative orders (`IntInf.int option`).

Implements inductive automorphism-extension collection over [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int)
exponents (logarithmic binary automorphism squaring), Sims cyclic-extension
consistency verification, canonical echelonized polycyclic generating
sequences (IPGS/CGS), subgroup membership, index, quotients, derived and
lower central series, Fitting and torsion subgroups, torsion-freeness
certification (including Bieberbach/crystallographic groups), center,
centralizers, normalizers, intersections, abelian and nilpotent quotients,
and homomorphisms.

## Members

What each means is on [`GPC_GROUP`](../sig/GPC_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GPC_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`elt`](../sig/GPC_GROUP.md#type-elt) | *a type of its own* |
| type | [`gen_power`](../sig/GPC_GROUP.md#type-gen_power) | `int * IntInf.int` |
| type | [`pc_group`](../sig/GPC_GROUP.md#type-pc_group) | `PcGroup.t` |
| type | [`presentation`](../sig/GPC_GROUP.md#type-presentation) | `{conjugates : (int * int * word) list, invConjugates : (int * int * word) list, powers : (int * word) list, relOrders : IntInf.int option vector}` |
| type | [`t`](../sig/GPC_GROUP.md#type-t) | *a type of its own* |
| type | [`word`](../sig/GPC_GROUP.md#type-word) | `gen_power list` |
| val | [`abelianQuotient`](../sig/GPC_GROUP.md#val-abelianquotient) | `budget -> t -> {hom : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> elt option) option}}, quot : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`center`](../sig/GPC_GROUP.md#val-center) | `budget -> t -> t` |
| val | [`centralizerElem`](../sig/GPC_GROUP.md#val-centralizerelem) | `budget -> t * elt -> t` |
| val | [`commutator`](../sig/GPC_GROUP.md#val-commutator) | `budget -> t * elt * elt -> elt` |
| val | [`conjugate`](../sig/GPC_GROUP.md#val-conjugate) | `budget -> t * elt * elt -> elt` |
| val | [`derivedSeries`](../sig/GPC_GROUP.md#val-derivedseries) | `budget -> t -> t list` |
| val | [`derivedSubgroup`](../sig/GPC_GROUP.md#val-derivedsubgroup) | `budget -> t -> t` |
| val | [`elemOrderOpt`](../sig/GPC_GROUP.md#val-elemorderopt) | `budget -> t * elt -> IntInf.int option` |
| val | [`exponents`](../sig/GPC_GROUP.md#val-exponents) | `elt -> IntInf.int vector` |
| val | [`fittingSubgroup`](../sig/GPC_GROUP.md#val-fittingsubgroup) | `budget -> t -> t` |
| val | [`fromAbelianGroup`](../sig/GPC_GROUP.md#val-fromabeliangroup) | `{freeRank : int, invariants : IntInf.int list} -> t` |
| val | [`fromExponents`](../sig/GPC_GROUP.md#val-fromexponents) | `t * IntInf.int vector -> elt` |
| val | [`fromPcGroup`](../sig/GPC_GROUP.md#val-frompcgroup) | `PcGroup.t -> t` |
| val | [`fromPresentation`](../sig/GPC_GROUP.md#val-frompresentation) | `budget -> presentation -> t` |
| val | [`generators`](../sig/GPC_GROUP.md#val-generators) | `t -> elt list` |
| val | [`groupCtx`](../sig/GPC_GROUP.md#val-groupctx) | `budget -> t -> {compare : elt * elt -> order, equal : elt * elt -> bool, identity : elt, inv : elt -> elt, isAbelian : bool, isIdentity : elt -> bool, mul : elt * elt -> elt, name : string, orderOpt : IntInf.int option, pow : elt * IntInf.int -> elt, randomOpt : (Random.gen -> elt * Random.gen) option, toString : elt -> string}` |
| val | [`hirschNumber`](../sig/GPC_GROUP.md#val-hirschnumber) | `t -> int` |
| val | [`homFromImages`](../sig/GPC_GROUP.md#val-homfromimages) | `budget -> t * {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a list -> {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> elt option) option}}` |
| val | [`identity`](../sig/GPC_GROUP.md#val-identity) | `t -> elt` |
| val | [`indexOpt`](../sig/GPC_GROUP.md#val-indexopt) | `budget -> t * t -> IntInf.int option` |
| val | [`intersection`](../sig/GPC_GROUP.md#val-intersection) | `budget -> t * t -> t` |
| val | [`inv`](../sig/GPC_GROUP.md#val-inv) | `budget -> t * elt -> elt` |
| val | [`isAbelian`](../sig/GPC_GROUP.md#val-isabelian) | `t -> bool` |
| val | [`isConsistent`](../sig/GPC_GROUP.md#val-isconsistent) | `budget -> t -> bool` |
| val | [`isFinite`](../sig/GPC_GROUP.md#val-isfinite) | `t -> bool` |
| val | [`isNilpotent`](../sig/GPC_GROUP.md#val-isnilpotent) | `budget -> t -> bool` |
| val | [`isNormal`](../sig/GPC_GROUP.md#val-isnormal) | `budget -> t * t -> bool` |
| val | [`isTorsionFree`](../sig/GPC_GROUP.md#val-istorsionfree) | `budget -> t -> bool` |
| val | [`lowerCentralSeries`](../sig/GPC_GROUP.md#val-lowercentralseries) | `budget -> t -> t list` |
| val | [`member`](../sig/GPC_GROUP.md#val-member) | `budget -> t * elt -> bool` |
| val | [`mul`](../sig/GPC_GROUP.md#val-mul) | `budget -> t * elt * elt -> elt` |
| val | [`nilpotentQuotient`](../sig/GPC_GROUP.md#val-nilpotentquotient) | `budget -> t * int -> {hom : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, quot : t}` |
| val | [`normalizer`](../sig/GPC_GROUP.md#val-normalizer) | `budget -> t * t -> t` |
| val | [`numGenerators`](../sig/GPC_GROUP.md#val-numgenerators) | `t -> int` |
| val | [`orderOpt`](../sig/GPC_GROUP.md#val-orderopt) | `t -> IntInf.int option` |
| val | [`pow`](../sig/GPC_GROUP.md#val-pow) | `budget -> t * elt * IntInf.int -> elt` |
| val | [`quotient`](../sig/GPC_GROUP.md#val-quotient) | `budget -> t * t -> {hom : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, quot : t}` |
| val | [`relOrders`](../sig/GPC_GROUP.md#val-relorders) | `t -> IntInf.int option vector` |
| val | [`subgroup`](../sig/GPC_GROUP.md#val-subgroup) | `budget -> t * elt list -> t` |
| val | [`toPcGroupOpt`](../sig/GPC_GROUP.md#val-topcgroupopt) | `t -> PcGroup.t option` |
| val | [`torsionSubgroup`](../sig/GPC_GROUP.md#val-torsionsubgroup) | `budget -> t -> t option` |

---

<sub>Generated by runedoc from lib/math/group/gpc\_group.sml; do not edit.</sub>
