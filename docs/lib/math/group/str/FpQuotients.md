# structure FpQuotients

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FpQuotients**

|  |  |
| --- | --- |
| Signature | [`FP_QUOTIENTS`](../sig/FP_QUOTIENTS.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/math/group/fp\_quotients.sml](../../../../../lib/math/group/fp_quotients.sml) |

## Synopsis

```sml
structure FpQuotients :> FP_QUOTIENTS where type fp_group = FpGroup.t and type word = FreeGroup.word and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_group = GpcGroup.t and type gpc_elt = GpcGroup.elt and type perm_group = PermGroup.t
```

Quotient engines for finitely presented groups (`H80`): exact abelianization,
Havas-Newman `p`\-quotient ([`pQuotient`](../sig/FP_QUOTIENTS.md#val-pquotient)), Nickel nilpotent quotient
([`nilpotentQuotient`](../sig/FP_QUOTIENTS.md#val-nilpotentquotient)), Plesken-Bruckner / Niemeyer soluble quotient
([`solubleQuotient`](../sig/FP_QUOTIENTS.md#val-solublequotient)), and exact epimorphism searches ([`gQuotients`](../sig/FP_QUOTIENTS.md#val-gquotients),
[`simpleQuotients`](../sig/FP_QUOTIENTS.md#val-simplequotients)).

Zero hidden `ref` caches, 100% pure SML '97, global right-action convention.

## Members

What each means is on [`FP_QUOTIENTS`](../sig/FP_QUOTIENTS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/FP_QUOTIENTS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`fp_group`](../sig/FP_QUOTIENTS.md#type-fp_group) | `FpGroup.t` |
| type | [`gpc_elt`](../sig/FP_QUOTIENTS.md#type-gpc_elt) | `GpcGroup.elt` |
| type | [`gpc_group`](../sig/FP_QUOTIENTS.md#type-gpc_group) | `GpcGroup.t` |
| type | [`gq_result`](../sig/FP_QUOTIENTS.md#type-gq_result) | `{genImages : Perm.t vector, hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> FreeGroup.word option) option}}, target : PermGroup.t}` |
| type | [`nq_result`](../sig/FP_QUOTIENTS.md#type-nq_result) | `{hom : {imageGensOpt : GpcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> GpcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (GpcGroup.elt -> FreeGroup.word option) option}}, nilpClass : int, quot : GpcGroup.t}` |
| type | [`pc_elt`](../sig/FP_QUOTIENTS.md#type-pc_elt) | `PcGroup.elt` |
| type | [`pc_group`](../sig/FP_QUOTIENTS.md#type-pc_group) | `PcGroup.t` |
| type | [`perm_group`](../sig/FP_QUOTIENTS.md#type-perm_group) | `PermGroup.t` |
| type | [`pq_opts`](../sig/FP_QUOTIENTS.md#type-pq_opts) | `{exponentBound : IntInf.int option, pClass : int, prime : IntInf.int}` |
| type | [`pq_result`](../sig/FP_QUOTIENTS.md#type-pq_result) | `{classRanks : int list, hom : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> FreeGroup.word option) option}}, pClass : int, quot : PcGroup.t}` |
| type | [`simple_quot_result`](../sig/FP_QUOTIENTS.md#type-simple_quot_result) | `{hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> FreeGroup.word option) option}}, name : string, quot : PermGroup.t}` |
| type | [`sq_opts`](../sig/FP_QUOTIENTS.md#type-sq_opts) | `{orderBound : IntInf.int option, primes : IntInf.int list option}` |
| type | [`word`](../sig/FP_QUOTIENTS.md#type-word) | `FreeGroup.word` |
| val | [`abelianQuotient`](../sig/FP_QUOTIENTS.md#val-abelianquotient) | `FpGroup.t -> {hom : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> FreeGroup.word option) option}}, quot : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`gQuotients`](../sig/FP_QUOTIENTS.md#val-gquotients) | `budget -> FpGroup.t * PermGroup.t -> gq_result list` |
| val | [`nilpotentQuotient`](../sig/FP_QUOTIENTS.md#val-nilpotentquotient) | `budget -> {nilpClass : int} -> FpGroup.t -> nq_result` |
| val | [`pQuotient`](../sig/FP_QUOTIENTS.md#val-pquotient) | `budget -> pq_opts -> FpGroup.t -> pq_result` |
| val | [`simpleQuotients`](../sig/FP_QUOTIENTS.md#val-simplequotients) | `budget -> {maxOrder : IntInf.int, minOrder : IntInf.int} -> FpGroup.t -> simple_quot_result list` |
| val | [`solubleQuotient`](../sig/FP_QUOTIENTS.md#val-solublequotient) | `budget -> sq_opts -> FpGroup.t -> ({hom : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : FreeGroup.word list option, kind : MathMap.hom_kind, map : {applyOpt : FreeGroup.word -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> FreeGroup.word option) option}}, quot : PcGroup.t}, string) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/group/fp\_quotients.sml; do not edit.</sub>
