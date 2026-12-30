# structure MagmaRootDtm

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRootDtm**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ROOT_DTM`](../sig/MAGMA_ROOT_DTM.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_root\_dtm.sml](../../../../../lib/compat/magma/lie/magma_root_dtm.sml) |

## Synopsis

```sml
structure MagmaRootDtm :> MAGMA_ROOT_DTM where type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type datum_hom = RootDatum.datum_hom
```

Typed Magma V2.30 root datum compatibility facade (`H107`: [`MagmaRootDtm`](MagmaRootDtm.md)),
dispatching directly to [`RootDatum`](../sig/MAGMA_ROOT_DTM.md#val-rootdatum).

## Members

What each means is on [`MAGMA_ROOT_DTM`](../sig/MAGMA_ROOT_DTM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_ROOT_DTM.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`datum_hom`](../sig/MAGMA_ROOT_DTM.md#type-datum_hom) | `{codomain : RootDatum.t, coweightMap : {imageGensOpt : IntInf.int vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : IntInf.int vector list option, kind : MathMap.hom_kind, map : {applyOpt : IntInf.int vector -> IntInf.int vector option, codomainName : string, domainName : string, preimageOpt : (IntInf.int vector -> IntInf.int vector option) option}}, domain : RootDatum.t, isIsogeny : bool, matrix : IntMat.t, weightMap : {imageGensOpt : IntInf.int vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : IntInf.int vector list option, kind : MathMap.hom_kind, map : {applyOpt : IntInf.int vector -> IntInf.int vector option, codomainName : string, domainName : string, preimageOpt : (IntInf.int vector -> IntInf.int vector option) option}}}` |
| type | [`isogeny_type`](../sig/MAGMA_ROOT_DTM.md#type-isogeny_type) | `RootDatum.isogeny_type` |
| type | [`root_dtm`](../sig/MAGMA_ROOT_DTM.md#type-root_dtm) | `RootDatum.t` |
| val | [`CartanMatrix`](../sig/MAGMA_ROOT_DTM.md#val-cartanmatrix) | `RootDatum.t -> IntMat.t` |
| val | [`CoisogenyGroup`](../sig/MAGMA_ROOT_DTM.md#val-coisogenygroup) | `RootDatum.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`DefaultBudget`](../sig/MAGMA_ROOT_DTM.md#val-defaultbudget) | `budget` |
| val | [`Dimension`](../sig/MAGMA_ROOT_DTM.md#val-dimension) | `RootDatum.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_ROOT_DTM.md#val-directsum) | `RootDatum.t * RootDatum.t -> RootDatum.t` |
| val | [`Dual`](../sig/MAGMA_ROOT_DTM.md#val-dual) | `RootDatum.t -> RootDatum.t` |
| val | [`ExtendedRootDatum`](../sig/MAGMA_ROOT_DTM.md#val-extendedrootdatum) | `budget -> RootDatum.t * int -> RootDatum.t` |
| val | [`FundamentalGroup`](../sig/MAGMA_ROOT_DTM.md#val-fundamentalgroup) | `RootDatum.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`IrreducibleRootDatum`](../sig/MAGMA_ROOT_DTM.md#val-irreduciblerootdatum) | `budget -> string * int * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`IsAdjoint`](../sig/MAGMA_ROOT_DTM.md#val-isadjoint) | `RootDatum.t -> bool` |
| val | [`IsIsogenous`](../sig/MAGMA_ROOT_DTM.md#val-isisogenous) | `RootDatum.t * RootDatum.t -> bool * datum_hom option` |
| val | [`IsIsomorphic`](../sig/MAGMA_ROOT_DTM.md#val-isisomorphic) | `RootDatum.t * RootDatum.t -> bool * datum_hom option` |
| val | [`IsReduced`](../sig/MAGMA_ROOT_DTM.md#val-isreduced) | `RootDatum.t -> bool` |
| val | [`IsSemisimple`](../sig/MAGMA_ROOT_DTM.md#val-issemisimple) | `RootDatum.t -> bool` |
| val | [`IsSimplyConnected`](../sig/MAGMA_ROOT_DTM.md#val-issimplyconnected) | `RootDatum.t -> bool` |
| val | [`IsTwisted`](../sig/MAGMA_ROOT_DTM.md#val-istwisted) | `RootDatum.t -> bool` |
| val | [`IsogenyGroup`](../sig/MAGMA_ROOT_DTM.md#val-isogenygroup) | `RootDatum.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`IsogenyType`](../sig/MAGMA_ROOT_DTM.md#val-isogenytype) | `RootDatum.t -> RootDatum.isogeny_type` |
| val | [`NonReducedBC`](../sig/MAGMA_ROOT_DTM.md#val-nonreducedbc) | `budget -> int * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`Rank`](../sig/MAGMA_ROOT_DTM.md#val-rank) | `RootDatum.t -> int` |
| val | [`RootDatum`](../sig/MAGMA_ROOT_DTM.md#val-rootdatum) | `budget -> string * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`RootDatumFromMatrices`](../sig/MAGMA_ROOT_DTM.md#val-rootdatumfrommatrices) | `budget -> IntMat.t * IntMat.t -> RootDatum.t` |
| val | [`SimpleCoroots`](../sig/MAGMA_ROOT_DTM.md#val-simplecoroots) | `RootDatum.t -> IntMat.t` |
| val | [`SimpleRoots`](../sig/MAGMA_ROOT_DTM.md#val-simpleroots) | `RootDatum.t -> IntMat.t` |
| val | [`ToralRootDatum`](../sig/MAGMA_ROOT_DTM.md#val-toralrootdatum) | `int -> RootDatum.t` |
| val | [`TwistedRootDatum`](../sig/MAGMA_ROOT_DTM.md#val-twistedrootdatum) | `budget -> string * RootDatum.isogeny_type * int * Perm.t -> RootDatum.t` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_root\_dtm.sml; do not edit.</sub>
