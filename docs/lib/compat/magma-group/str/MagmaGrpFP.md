# structure MagmaGrpFP

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpFP**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_FP`](../sig/MAGMA_GRP_FP.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_fp.sml](../../../../../lib/compat/magma/group/magma_grp_fp.sml) |

## Synopsis

```sml
structure MagmaGrpFP :> MAGMA_GRP_FP where type free_grp = FreeGroup.t and type word = FreeGroup.word and type grp = FpGroup.t and type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_grp = GpcGroup.t and type gpc_elt = GpcGroup.elt and type tc_strategy = ToddCoxeter.strategy
```

Magma V2.30 finitely presented group compatibility facade (`H79`\-`H80`).

## Members

What each means is on [`MAGMA_GRP_FP`](../sig/MAGMA_GRP_FP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_FP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`coset_table`](../sig/MAGMA_GRP_FP.md#type-coset_table) | `{image : int vector vector, invImage : int vector vector, numCosets : int, numGens : int}` |
| type | [`free_grp`](../sig/MAGMA_GRP_FP.md#type-free_grp) | `FreeGroup.t` |
| type | [`gpc_elt`](../sig/MAGMA_GRP_FP.md#type-gpc_elt) | `GpcGroup.elt` |
| type | [`gpc_grp`](../sig/MAGMA_GRP_FP.md#type-gpc_grp) | `GpcGroup.t` |
| type | [`grp`](../sig/MAGMA_GRP_FP.md#type-grp) | `FpGroup.t` |
| type | [`pc_elt`](../sig/MAGMA_GRP_FP.md#type-pc_elt) | `PcGroup.elt` |
| type | [`pc_grp`](../sig/MAGMA_GRP_FP.md#type-pc_grp) | `PcGroup.t` |
| type | [`perm_grp`](../sig/MAGMA_GRP_FP.md#type-perm_grp) | `PermGroup.t` |
| type | [`tc_partial`](../sig/MAGMA_GRP_FP.md#type-tc_partial) | `{activeCosets : int, definedCosets : int, maxCosetsReached : int}` |
| type | [`tc_strategy`](../sig/MAGMA_GRP_FP.md#type-tc_strategy) | `ToddCoxeter.strategy` |
| type | [`word`](../sig/MAGMA_GRP_FP.md#type-word) | `FreeGroup.word` |
| val | [`AbelianQuotient`](../sig/MAGMA_GRP_FP.md#val-abelianquotient) | `FpGroup.t -> {freeRank : int, invariants : IntInf.int list} * {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> FreeGroup.word option) option}}` |
| val | [`AbelianQuotientInvariants`](../sig/MAGMA_GRP_FP.md#val-abelianquotientinvariants) | `FpGroup.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`CosetAction`](../sig/MAGMA_GRP_FP.md#val-cosetaction) | `coset_table -> PermGroup.t * Perm.t vector` |
| val | [`FPGroup`](../sig/MAGMA_GRP_FP.md#val-fpgroup) | `FreeGroup.t * FreeGroup.word list -> FpGroup.t` |
| val | [`FromRelators`](../sig/MAGMA_GRP_FP.md#val-fromrelators) | `int * int vector list -> FpGroup.t` |
| val | [`GQuotients`](../sig/MAGMA_GRP_FP.md#val-gquotients) | `budget -> FpGroup.t * PermGroup.t -> {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> FreeGroup.word option) option}} list` |
| val | [`Index`](../sig/MAGMA_GRP_FP.md#val-index) | `budget -> FpGroup.t * FreeGroup.word list -> (int, tc_partial) MathError.decision` |
| val | [`LowIndexSubgroups`](../sig/MAGMA_GRP_FP.md#val-lowindexsubgroups) | `budget -> {MaxIndex : int, MinIndex : int, NormalOnly : bool} -> FpGroup.t -> ({cosetTable : coset_table, index : int, isNormal : bool, subgroupGens : FreeGroup.word list} list, int) MathError.decision` |
| val | [`Ngens`](../sig/MAGMA_GRP_FP.md#val-ngens) | `FpGroup.t -> int` |
| val | [`NilpotentQuotient`](../sig/MAGMA_GRP_FP.md#val-nilpotentquotient) | `budget -> FpGroup.t * int -> GpcGroup.t * {imageGensOpt : GpcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> GpcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (GpcGroup.elt -> FreeGroup.word option) option}}` |
| val | [`Order`](../sig/MAGMA_GRP_FP.md#val-order) | `budget -> FpGroup.t -> (IntInf.int, int) MathError.decision` |
| val | [`Relations`](../sig/MAGMA_GRP_FP.md#val-relations) | `FpGroup.t -> FreeGroup.word list` |
| val | [`Rewrite`](../sig/MAGMA_GRP_FP.md#val-rewrite) | `budget -> FpGroup.t * FreeGroup.word list -> ({backward : FreeGroup.word -> FreeGroup.word, forward : FreeGroup.word -> FreeGroup.word, group : FpGroup.t}, int) MathError.decision` |
| val | [`SimpleQuotients`](../sig/MAGMA_GRP_FP.md#val-simplequotients) | `budget -> IntInf.int * IntInf.int -> FpGroup.t -> {hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> FreeGroup.word option) option}}, name : string, quot : PermGroup.t} list` |
| val | [`Simplify`](../sig/MAGMA_GRP_FP.md#val-simplify) | `budget -> FpGroup.t -> {backward : FreeGroup.word -> FreeGroup.word, forward : FreeGroup.word -> FreeGroup.word, group : FpGroup.t}` |
| val | [`SolubleQuotient`](../sig/MAGMA_GRP_FP.md#val-solublequotient) | `budget -> {OrderBound : IntInf.int option, Primes : IntInf.int list option} -> FpGroup.t -> (PcGroup.t * {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> FreeGroup.word option) option}}, string) MathError.decision` |
| val | [`ToddCoxeter`](../sig/MAGMA_GRP_FP.md#val-toddcoxeter) | `budget -> {Standardize : bool, Strategy : ToddCoxeter.strategy} -> FpGroup.t * FreeGroup.word list -> (coset_table, tc_partial) MathError.decision` |
| val | [`pQuotient`](../sig/MAGMA_GRP_FP.md#val-pquotient) | `budget -> {Class : int, Exponent : IntInf.int option, Prime : IntInf.int} -> FpGroup.t -> PcGroup.t * {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> FreeGroup.word option) option}}` |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_fp.sml; do not edit.</sub>
