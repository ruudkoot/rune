# structure MagmaGrpPC

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpPC**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_PC`](../sig/MAGMA_GRP_PC.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_pc.sml](../../../../../lib/compat/magma/group/magma_grp_pc.sml) |

## Synopsis

```sml
structure MagmaGrpPC :> MAGMA_GRP_PC where type grp = PcGroup.t and type elt = PcGroup.elt and type perm_grp = PermGroup.t
```

Magma V2.30 finite soluble PC group compatibility facade (`H70`).

## Members

What each means is on [`MAGMA_GRP_PC`](../sig/MAGMA_GRP_PC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_PC.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`elt`](../sig/MAGMA_GRP_PC.md#type-elt) | `PcGroup.elt` |
| type | [`grp`](../sig/MAGMA_GRP_PC.md#type-grp) | `PcGroup.t` |
| type | [`perm_grp`](../sig/MAGMA_GRP_PC.md#type-perm_grp) | `PermGroup.t` |
| type | [`presentation`](../sig/MAGMA_GRP_PC.md#type-presentation) | `{conjugates : (int * int * (int * int) list) list, powers : (int * int) list vector, relOrders : int vector}` |
| val | [`CarterSubgroup`](../sig/MAGMA_GRP_PC.md#val-cartersubgroup) | `budget -> PcGroup.t -> PcGroup.t` |
| val | [`Complements`](../sig/MAGMA_GRP_PC.md#val-complements) | `budget -> PcGroup.t * PcGroup.t -> PcGroup.t list` |
| val | [`ConjugacyClasses`](../sig/MAGMA_GRP_PC.md#val-conjugacyclasses) | `budget -> PcGroup.t -> {centralizer : PcGroup.t, length : IntInf.int, order : IntInf.int, rep : PcGroup.elt} list` |
| val | [`Descendants`](../sig/MAGMA_GRP_PC.md#val-descendants) | `budget -> {Class : int option, Group : PcGroup.t, StepSize : int option} -> PcGroup.t list` |
| val | [`ElementToSequence`](../sig/MAGMA_GRP_PC.md#val-elementtosequence) | `PcGroup.elt -> int vector` |
| val | [`FittingSubgroup`](../sig/MAGMA_GRP_PC.md#val-fittingsubgroup) | `budget -> PcGroup.t -> PcGroup.t` |
| val | [`FrattiniSubgroup`](../sig/MAGMA_GRP_PC.md#val-frattinisubgroup) | `budget -> PcGroup.t -> PcGroup.t` |
| val | [`HallSubgroup`](../sig/MAGMA_GRP_PC.md#val-hallsubgroup) | `budget -> PcGroup.t * IntInf.int list -> PcGroup.t` |
| val | [`IsIsomorphic`](../sig/MAGMA_GRP_PC.md#val-isisomorphic) | `budget -> PcGroup.t * PcGroup.t -> bool * {backward : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PcGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PcGroup.elt -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> PcGroup.elt option) option}}, forward : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PcGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PcGroup.elt -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> PcGroup.elt option) option}}} option` |
| val | [`MaximalSubgroups`](../sig/MAGMA_GRP_PC.md#val-maximalsubgroups) | `budget -> PcGroup.t -> {length : IntInf.int, order : IntInf.int, subgroup : PcGroup.t} list` |
| val | [`NormalSubgroups`](../sig/MAGMA_GRP_PC.md#val-normalsubgroups) | `budget -> PcGroup.t -> {length : IntInf.int, order : IntInf.int, subgroup : PcGroup.t} list` |
| val | [`Order`](../sig/MAGMA_GRP_PC.md#val-order) | `PcGroup.t -> IntInf.int` |
| val | [`PCGenerators`](../sig/MAGMA_GRP_PC.md#val-pcgenerators) | `PcGroup.t -> PcGroup.elt list` |
| val | [`PCGroup`](../sig/MAGMA_GRP_PC.md#val-pcgroup) | `budget -> PermGroup.t -> PcGroup.t * {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PcGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PcGroup.elt -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> PcGroup.elt option) option}}, forward : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> Perm.t option) option}}}` |
| val | [`PolycyclicGroup`](../sig/MAGMA_GRP_PC.md#val-polycyclicgroup) | `budget -> presentation -> PcGroup.t` |
| val | [`SpecialPresentation`](../sig/MAGMA_GRP_PC.md#val-specialpresentation) | `budget -> PcGroup.t -> PcGroup.t * {backward : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PcGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PcGroup.elt -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> PcGroup.elt option) option}}, forward : {imageGensOpt : PcGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PcGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PcGroup.elt -> PcGroup.elt option, codomainName : string, domainName : string, preimageOpt : (PcGroup.elt -> PcGroup.elt option) option}}}` |
| val | [`Subgroups`](../sig/MAGMA_GRP_PC.md#val-subgroups) | `budget -> {OrderDividing : IntInf.int option, OrderEqual : IntInf.int option} -> PcGroup.t -> {length : IntInf.int, order : IntInf.int, subgroup : PcGroup.t} list` |
| val | [`SylowBasis`](../sig/MAGMA_GRP_PC.md#val-sylowbasis) | `budget -> PcGroup.t -> (IntInf.int * PcGroup.t) list` |
| val | [`SylowSubgroup`](../sig/MAGMA_GRP_PC.md#val-sylowsubgroup) | `budget -> PcGroup.t * IntInf.int -> PcGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_pc.sml; do not edit.</sub>
