# structure MagmaGrpPerm

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpPerm**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_PERM`](../sig/MAGMA_GRP_PERM.md) |
| Status | required |
| Members | 64 |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_perm.sml](../../../../../lib/compat/magma/group/magma_grp_perm.sml) |

## Synopsis

```sml
structure MagmaGrpPerm :> MAGMA_GRP_PERM where type grp = PermGroup.t and type bsgs = Bsgs.t
```

Magma V2.30 typed permutation group compatibility facade (`H65`),
dispatching directly to [`Bsgs`](../../../math/group/str/Bsgs.md), [`PermGroup`](../../../math/group/str/PermGroup.md), [`PermBacktrack`](../../../math/group/str/PermBacktrack.md), and
[`PermSubgroups`](../../../math/group/str/PermSubgroups.md).

## Members

What each means is on [`MAGMA_GRP_PERM`](../sig/MAGMA_GRP_PERM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`block_system`](../sig/MAGMA_GRP_PERM.md#type-block_system) | `{blockOf : int vector, blocks : int list list}` |
| type | [`bsgs`](../sig/MAGMA_GRP_PERM.md#type-bsgs) | `Bsgs.t` |
| type | [`budget`](../sig/MAGMA_GRP_PERM.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`conj_class`](../sig/MAGMA_GRP_PERM.md#type-conj_class) | `{centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t}` |
| type | [`grp`](../sig/MAGMA_GRP_PERM.md#type-grp) | `PermGroup.t` |
| type | [`lattice_node`](../sig/MAGMA_GRP_PERM.md#type-lattice_node) | `{children : int list, classLength : IntInf.int, id : int, order : IntInf.int, parents : int list, subgroup : PermGroup.t}` |
| type | [`subgroup_class`](../sig/MAGMA_GRP_PERM.md#type-subgroup_class) | `{length : IntInf.int, order : IntInf.int, subgroup : PermGroup.t}` |
| val | [`AlternatingGroup`](../sig/MAGMA_GRP_PERM.md#val-alternatinggroup) | `int -> PermGroup.t` |
| val | [`BSGS`](../sig/MAGMA_GRP_PERM.md#val-bsgs) | `PermGroup.t -> Bsgs.t` |
| val | [`Base`](../sig/MAGMA_GRP_PERM.md#val-base) | `PermGroup.t -> int list` |
| val | [`BlocksAction`](../sig/MAGMA_GRP_PERM.md#val-blocksaction) | `budget -> PermGroup.t * block_system -> {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} * PermGroup.t * PermGroup.t` |
| val | [`CentralizerElt`](../sig/MAGMA_GRP_PERM.md#val-centralizerelt) | `budget -> PermGroup.t * Perm.t -> PermGroup.t` |
| val | [`CentralizerSub`](../sig/MAGMA_GRP_PERM.md#val-centralizersub) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t` |
| val | [`Centre`](../sig/MAGMA_GRP_PERM.md#val-centre) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`ChiefSeries`](../sig/MAGMA_GRP_PERM.md#val-chiefseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`CompositionFactors`](../sig/MAGMA_GRP_PERM.md#val-compositionfactors) | `budget -> PermGroup.t -> {degree : int, name : string, order : IntInf.int} list` |
| val | [`ConjugacyClasses`](../sig/MAGMA_GRP_PERM.md#val-conjugacyclasses) | `budget -> PermGroup.t -> conj_class list` |
| val | [`CosetAction`](../sig/MAGMA_GRP_PERM.md#val-cosetaction) | `budget -> PermGroup.t * PermGroup.t -> {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} * PermGroup.t * PermGroup.t` |
| val | [`CyclicGroup`](../sig/MAGMA_GRP_PERM.md#val-cyclicgroup) | `int -> PermGroup.t` |
| val | [`Degree`](../sig/MAGMA_GRP_PERM.md#val-degree) | `PermGroup.t -> int` |
| val | [`DerivedSeries`](../sig/MAGMA_GRP_PERM.md#val-derivedseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`DerivedSubgroup`](../sig/MAGMA_GRP_PERM.md#val-derivedsubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`DihedralGroup`](../sig/MAGMA_GRP_PERM.md#val-dihedralgroup) | `int -> PermGroup.t` |
| val | [`DirectProduct`](../sig/MAGMA_GRP_PERM.md#val-directproduct) | `budget -> PermGroup.t list -> PermGroup.t` |
| val | [`ElementaryAbelianGroup`](../sig/MAGMA_GRP_PERM.md#val-elementaryabeliangroup) | `int * int -> PermGroup.t` |
| val | [`FittingSubgroup`](../sig/MAGMA_GRP_PERM.md#val-fittingsubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`FrattiniSubgroup`](../sig/MAGMA_GRP_PERM.md#val-frattinisubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`Generators`](../sig/MAGMA_GRP_PERM.md#val-generators) | `PermGroup.t -> Perm.t list` |
| val | [`Index`](../sig/MAGMA_GRP_PERM.md#val-index) | `PermGroup.t * PermGroup.t -> IntInf.int` |
| val | [`IsConjugate`](../sig/MAGMA_GRP_PERM.md#val-isconjugate) | `budget -> PermGroup.t * Perm.t * Perm.t -> bool * Perm.t option` |
| val | [`IsIsomorphic`](../sig/MAGMA_GRP_PERM.md#val-isisomorphic) | `budget -> PermGroup.t * PermGroup.t -> bool * {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}} option` |
| val | [`IsMember`](../sig/MAGMA_GRP_PERM.md#val-ismember) | `Perm.t * PermGroup.t -> bool` |
| val | [`IsNilpotent`](../sig/MAGMA_GRP_PERM.md#val-isnilpotent) | `budget -> PermGroup.t -> bool` |
| val | [`IsPrimitive`](../sig/MAGMA_GRP_PERM.md#val-isprimitive) | `PermGroup.t -> bool` |
| val | [`IsSimple`](../sig/MAGMA_GRP_PERM.md#val-issimple) | `budget -> PermGroup.t -> bool` |
| val | [`IsSoluble`](../sig/MAGMA_GRP_PERM.md#val-issoluble) | `budget -> PermGroup.t -> bool` |
| val | [`IsTransitive`](../sig/MAGMA_GRP_PERM.md#val-istransitive) | `PermGroup.t -> bool` |
| val | [`LowerCentralSeries`](../sig/MAGMA_GRP_PERM.md#val-lowercentralseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`MaximalSubgroups`](../sig/MAGMA_GRP_PERM.md#val-maximalsubgroups) | `budget -> PermGroup.t -> subgroup_class list` |
| val | [`Meet`](../sig/MAGMA_GRP_PERM.md#val-meet) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t` |
| val | [`MinimalPartitions`](../sig/MAGMA_GRP_PERM.md#val-minimalpartitions) | `PermGroup.t -> block_system list` |
| val | [`NormalSubgroups`](../sig/MAGMA_GRP_PERM.md#val-normalsubgroups) | `budget -> PermGroup.t -> subgroup_class list` |
| val | [`Normalizer`](../sig/MAGMA_GRP_PERM.md#val-normalizer) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t` |
| val | [`Orbit`](../sig/MAGMA_GRP_PERM.md#val-orbit) | `PermGroup.t * int -> int list` |
| val | [`OrbitAction`](../sig/MAGMA_GRP_PERM.md#val-orbitaction) | `budget -> PermGroup.t * int list -> {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} * PermGroup.t * PermGroup.t` |
| val | [`Orbits`](../sig/MAGMA_GRP_PERM.md#val-orbits) | `PermGroup.t -> int list list` |
| val | [`Order`](../sig/MAGMA_GRP_PERM.md#val-order) | `PermGroup.t -> IntInf.int` |
| val | [`PermutationGroup`](../sig/MAGMA_GRP_PERM.md#val-permutationgroup) | `budget -> int * Perm.t list -> PermGroup.t` |
| val | [`Quotient`](../sig/MAGMA_GRP_PERM.md#val-quotient) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t * {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}` |
| val | [`Random`](../sig/MAGMA_GRP_PERM.md#val-random) | `PermGroup.t * Random.gen -> Perm.t * Random.gen` |
| val | [`RandomSchreier`](../sig/MAGMA_GRP_PERM.md#val-randomschreier) | `budget -> int * Perm.t list * Random.gen -> PermGroup.t * Random.gen` |
| val | [`Socle`](../sig/MAGMA_GRP_PERM.md#val-socle) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`SolvableRadical`](../sig/MAGMA_GRP_PERM.md#val-solvableradical) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`StabilizerPoint`](../sig/MAGMA_GRP_PERM.md#val-stabilizerpoint) | `budget -> PermGroup.t * int -> PermGroup.t` |
| val | [`StabilizerSet`](../sig/MAGMA_GRP_PERM.md#val-stabilizerset) | `budget -> PermGroup.t * int list -> PermGroup.t` |
| val | [`StrongGenerators`](../sig/MAGMA_GRP_PERM.md#val-stronggenerators) | `PermGroup.t -> Perm.t list` |
| val | [`SubgroupLattice`](../sig/MAGMA_GRP_PERM.md#val-subgrouplattice) | `budget -> PermGroup.t -> lattice_node vector` |
| val | [`Subgroups`](../sig/MAGMA_GRP_PERM.md#val-subgroups) | `budget -> {IndexLimit : IntInf.int option, OrderDividing : IntInf.int option, OrderEqual : IntInf.int option} -> PermGroup.t -> subgroup_class list` |
| val | [`SylowSubgroup`](../sig/MAGMA_GRP_PERM.md#val-sylowsubgroup) | `budget -> PermGroup.t * IntInf.int -> PermGroup.t` |
| val | [`SymmetricGroup`](../sig/MAGMA_GRP_PERM.md#val-symmetricgroup) | `int -> PermGroup.t` |
| val | [`Transitivity`](../sig/MAGMA_GRP_PERM.md#val-transitivity) | `PermGroup.t -> int` |
| val | [`UpperCentralSeries`](../sig/MAGMA_GRP_PERM.md#val-uppercentralseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`Verify`](../sig/MAGMA_GRP_PERM.md#val-verify) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`WreathProduct`](../sig/MAGMA_GRP_PERM.md#val-wreathproduct) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_perm.sml; do not edit.</sub>
