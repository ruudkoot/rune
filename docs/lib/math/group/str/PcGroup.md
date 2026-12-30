# structure PcGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PcGroup**

|  |  |
| --- | --- |
| Signature | [`PC_GROUP`](../sig/PC_GROUP.md) |
| Status | required |
| Members | 76 |
| Tests | not listed |
| Source | [lib/math/group/pc\_group.sml](../../../../../lib/math/group/pc_group.sml) |

## Synopsis

```sml
structure PcGroup :> PC_GROUP where type collector = PcCollector.t and type perm_group = PermGroup.t
```

Finite soluble groups represented by consistent power-conjugate (PC)
presentations (Magma V2.30 Chapter `H70`), canonical echelonized induced
generating sequences (IGS/CGS), Leedham-Green special ag-systems,
elementary-abelian lifting, 1-cocycle complements, Mecky-Neubuser conjugacy
classes, Eick-Leedham-Green-O'Brien isomorphism testing, and Newman-O'Brien
p-group generation.

## Members

What each means is on [`PC_GROUP`](../sig/PC_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/PC_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`collector`](../sig/PC_GROUP.md#type-collector) | `PcCollector.t` |
| type | [`conj_class`](../sig/PC_GROUP.md#type-conj_class) | `{centralizer : t, length : IntInf.int, order : IntInf.int, rep : elt}` |
| type | [`elt`](../sig/PC_GROUP.md#type-elt) | *a type of its own* |
| type | [`igs`](../sig/PC_GROUP.md#type-igs) | `elt list` |
| type | [`perm_group`](../sig/PC_GROUP.md#type-perm_group) | `PermGroup.t` |
| type | [`presentation`](../sig/PC_GROUP.md#type-presentation) | `{conjugates : (int * int * (int * int) list) list, powers : (int * int) list vector, relOrders : int vector}` |
| type | [`special_ag`](../sig/PC_GROUP.md#type-special_ag) | `{sylowGens : (IntInf.int * igs) list, weights : (int * int * int) vector}` |
| type | [`subgroup_class`](../sig/PC_GROUP.md#type-subgroup_class) | `{length : IntInf.int, order : IntInf.int, subgroup : t}` |
| type | [`t`](../sig/PC_GROUP.md#type-t) | *a type of its own* |
| val | [`abelianQuotient`](../sig/PC_GROUP.md#val-abelianquotient) | `t -> {hom : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> elt option) option}}, quot : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`carterSubgroup`](../sig/PC_GROUP.md#val-cartersubgroup) | `budget -> t -> t` |
| val | [`center`](../sig/PC_GROUP.md#val-center) | `budget -> t -> t` |
| val | [`centralizerElem`](../sig/PC_GROUP.md#val-centralizerelem) | `budget -> t * elt -> t` |
| val | [`centralizerSubgroup`](../sig/PC_GROUP.md#val-centralizersubgroup) | `budget -> t * t -> t` |
| val | [`collector`](../sig/PC_GROUP.md#val-collector) | `t -> PcCollector.t` |
| val | [`commutator`](../sig/PC_GROUP.md#val-commutator) | `t * elt * elt -> elt` |
| val | [`complements`](../sig/PC_GROUP.md#val-complements) | `budget -> t * t -> t list` |
| val | [`conjugacyClasses`](../sig/PC_GROUP.md#val-conjugacyclasses) | `budget -> t -> conj_class list` |
| val | [`conjugate`](../sig/PC_GROUP.md#val-conjugate) | `t * elt * elt -> elt` |
| val | [`cyclic`](../sig/PC_GROUP.md#val-cyclic) | `int -> t` |
| val | [`derivedSeries`](../sig/PC_GROUP.md#val-derivedseries) | `t -> t list` |
| val | [`derivedSubgroup`](../sig/PC_GROUP.md#val-derivedsubgroup) | `t -> t` |
| val | [`dihedral`](../sig/PC_GROUP.md#val-dihedral) | `int -> t` |
| val | [`directProduct`](../sig/PC_GROUP.md#val-directproduct) | `t * t -> t` |
| val | [`elemOrder`](../sig/PC_GROUP.md#val-elemorder) | `t * elt -> IntInf.int` |
| val | [`elementaryAbelian`](../sig/PC_GROUP.md#val-elementaryabelian) | `int * int -> t` |
| val | [`elements`](../sig/PC_GROUP.md#val-elements) | `budget -> t -> igs` |
| val | [`equal`](../sig/PC_GROUP.md#val-equal) | `t * t -> bool` |
| val | [`exponents`](../sig/PC_GROUP.md#val-exponents) | `elt -> int vector` |
| val | [`extraspecial`](../sig/PC_GROUP.md#val-extraspecial) | `IntInf.int * int * int -> t` |
| val | [`fittingSubgroup`](../sig/PC_GROUP.md#val-fittingsubgroup) | `budget -> t -> t` |
| val | [`frattiniSubgroup`](../sig/PC_GROUP.md#val-frattinisubgroup) | `budget -> t -> t` |
| val | [`fromAbelianGroup`](../sig/PC_GROUP.md#val-fromabeliangroup) | `{freeRank : int, invariants : IntInf.int list} -> {group : t, iso : {backward : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> elt option) option}}, forward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> AbelianGroup.elt option) option}}}}` |
| val | [`fromCollector`](../sig/PC_GROUP.md#val-fromcollector) | `PcCollector.t -> t` |
| val | [`fromExponents`](../sig/PC_GROUP.md#val-fromexponents) | `t * int vector -> elt` |
| val | [`fromPermGroup`](../sig/PC_GROUP.md#val-frompermgroup) | `budget -> PermGroup.t -> {group : t, iso : {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> elt option) option}}, forward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> Perm.t option) option}}}}` |
| val | [`fromPresentation`](../sig/PC_GROUP.md#val-frompresentation) | `budget -> presentation -> t` |
| val | [`groupCtx`](../sig/PC_GROUP.md#val-groupctx) | `t -> {compare : elt * elt -> order, equal : elt * elt -> bool, identity : elt, inv : elt -> elt, isAbelian : bool, isIdentity : elt -> bool, mul : elt * elt -> elt, name : string, orderOpt : IntInf.int option, pow : elt * IntInf.int -> elt, randomOpt : (Random.gen -> elt * Random.gen) option, toString : elt -> string}` |
| val | [`hallSubgroup`](../sig/PC_GROUP.md#val-hallsubgroup) | `budget -> t * IntInf.int list -> t` |
| val | [`homFromImages`](../sig/PC_GROUP.md#val-homfromimages) | `t * {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a list -> {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> elt option) option}}` |
| val | [`identity`](../sig/PC_GROUP.md#val-identity) | `t -> elt` |
| val | [`igs`](../sig/PC_GROUP.md#val-igs) | `t * igs -> igs` |
| val | [`index`](../sig/PC_GROUP.md#val-index) | `t * t -> IntInf.int` |
| val | [`intersection`](../sig/PC_GROUP.md#val-intersection) | `budget -> t * t -> t` |
| val | [`inv`](../sig/PC_GROUP.md#val-inv) | `t * elt -> elt` |
| val | [`isAbelian`](../sig/PC_GROUP.md#val-isabelian) | `t -> bool` |
| val | [`isConjugate`](../sig/PC_GROUP.md#val-isconjugate) | `budget -> t * elt * elt -> elt option` |
| val | [`isIsomorphic`](../sig/PC_GROUP.md#val-isisomorphic) | `budget -> t * t -> {backward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, forward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}} option` |
| val | [`isNilpotent`](../sig/PC_GROUP.md#val-isnilpotent) | `t -> bool` |
| val | [`isNormal`](../sig/PC_GROUP.md#val-isnormal) | `t * t -> bool` |
| val | [`isPGroup`](../sig/PC_GROUP.md#val-ispgroup) | `t -> (IntInf.int * int) option` |
| val | [`isSubgroup`](../sig/PC_GROUP.md#val-issubgroup) | `t * t -> bool` |
| val | [`lowerCentralSeries`](../sig/PC_GROUP.md#val-lowercentralseries) | `t -> t list` |
| val | [`maximalSubgroups`](../sig/PC_GROUP.md#val-maximalsubgroups) | `budget -> t -> subgroup_class list` |
| val | [`member`](../sig/PC_GROUP.md#val-member) | `t * elt -> bool` |
| val | [`mul`](../sig/PC_GROUP.md#val-mul) | `t * elt * elt -> elt` |
| val | [`normalClosure`](../sig/PC_GROUP.md#val-normalclosure) | `t * t -> t` |
| val | [`normalSubgroups`](../sig/PC_GROUP.md#val-normalsubgroups) | `budget -> t -> subgroup_class list` |
| val | [`normalizer`](../sig/PC_GROUP.md#val-normalizer) | `budget -> t * t -> t` |
| val | [`numPcGens`](../sig/PC_GROUP.md#val-numpcgens) | `t -> int` |
| val | [`order`](../sig/PC_GROUP.md#val-order) | `t -> IntInf.int` |
| val | [`pCentralSeries`](../sig/PC_GROUP.md#val-pcentralseries) | `t * IntInf.int -> t list` |
| val | [`pGroupDescendants`](../sig/PC_GROUP.md#val-pgroupdescendants) | `budget -> {group : t, pClass : int option, stepSize : int option} -> t list` |
| val | [`pcGens`](../sig/PC_GROUP.md#val-pcgens) | `t -> igs` |
| val | [`pow`](../sig/PC_GROUP.md#val-pow) | `t * elt * IntInf.int -> elt` |
| val | [`quotient`](../sig/PC_GROUP.md#val-quotient) | `t * t -> {hom : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, quot : t}` |
| val | [`random`](../sig/PC_GROUP.md#val-random) | `t * Random.gen -> elt * Random.gen` |
| val | [`specialPresentation`](../sig/PC_GROUP.md#val-specialpresentation) | `budget -> t -> {ag : special_ag, group : t, iso : {backward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, forward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}}}` |
| val | [`subgroup`](../sig/PC_GROUP.md#val-subgroup) | `t * igs -> t` |
| val | [`subgroups`](../sig/PC_GROUP.md#val-subgroups) | `budget -> {orderDividing : IntInf.int option, orderEqual : IntInf.int option} -> t -> subgroup_class list` |
| val | [`sylowBasis`](../sig/PC_GROUP.md#val-sylowbasis) | `budget -> t -> (IntInf.int * t) list` |
| val | [`sylowSubgroup`](../sig/PC_GROUP.md#val-sylowsubgroup) | `budget -> t * IntInf.int -> t` |
| val | [`toPermGroup`](../sig/PC_GROUP.md#val-topermgroup) | `budget -> t -> {group : PermGroup.t, iso : {backward : {imageGensOpt : igs option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : igs option, kind : MathMap.hom_kind, map : {applyOpt : elt -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> elt option) option}}}}` |
| val | [`upperCentralSeries`](../sig/PC_GROUP.md#val-uppercentralseries) | `budget -> t -> t list` |
| val | [`wreathProduct`](../sig/PC_GROUP.md#val-wreathproduct) | `budget -> t * t -> t` |

---

<sub>Generated by runedoc from lib/math/group/pc\_group.sml; do not edit.</sub>
