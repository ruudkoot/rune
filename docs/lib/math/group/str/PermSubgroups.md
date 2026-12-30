# structure PermSubgroups

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PermSubgroups**

|  |  |
| --- | --- |
| Signature | [`PERM_SUBGROUPS`](../sig/PERM_SUBGROUPS.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/group/perm\_subgroups.sml](../../../../../lib/math/group/perm_subgroups.sml) |

## Synopsis

```sml
structure PermSubgroups :> PERM_SUBGROUPS where type perm_group = PermGroup.t
```

Structural series, solvable radical, Fitting and Frattini subgroups, socle,
chief and composition series with simple group naming, Cannon-Holt-Slattery
conjugacy classes, Cannon-Cox-Holt normal subgroups, maximal subgroups,
cyclic-extension subgroup lattice, and exact group isomorphism (`H65`).

## Members

What each means is on [`PERM_SUBGROUPS`](../sig/PERM_SUBGROUPS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/PERM_SUBGROUPS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`comp_factor`](../sig/PERM_SUBGROUPS.md#type-comp_factor) | `{degree : int, name : string, order : IntInf.int}` |
| type | [`conj_class`](../sig/PERM_SUBGROUPS.md#type-conj_class) | `{centralizer : PermGroup.t, length : IntInf.int, order : IntInf.int, rep : Perm.t}` |
| type | [`lattice_node`](../sig/PERM_SUBGROUPS.md#type-lattice_node) | `{children : int list, classLength : IntInf.int, id : int, order : IntInf.int, parents : int list, subgroup : PermGroup.t}` |
| type | [`perm_group`](../sig/PERM_SUBGROUPS.md#type-perm_group) | `PermGroup.t` |
| type | [`subgroup_class`](../sig/PERM_SUBGROUPS.md#type-subgroup_class) | `{length : IntInf.int, order : IntInf.int, subgroup : PermGroup.t}` |
| type | [`subgroup_filter`](../sig/PERM_SUBGROUPS.md#type-subgroup_filter) | `{indexLimit : IntInf.int option, orderDividing : IntInf.int option, orderEqual : IntInf.int option, orderMultipleOf : IntInf.int option}` |
| val | [`abelianQuotient`](../sig/PERM_SUBGROUPS.md#val-abelianquotient) | `budget -> PermGroup.t -> {hom : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> Perm.t option) option}}, quot : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`chiefFactors`](../sig/PERM_SUBGROUPS.md#val-chieffactors) | `budget -> PermGroup.t -> comp_factor list` |
| val | [`chiefSeries`](../sig/PERM_SUBGROUPS.md#val-chiefseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`classMap`](../sig/PERM_SUBGROUPS.md#val-classmap) | `budget -> PermGroup.t * conj_class list -> Perm.t -> int` |
| val | [`compositionFactors`](../sig/PERM_SUBGROUPS.md#val-compositionfactors) | `budget -> PermGroup.t -> comp_factor list` |
| val | [`compositionSeries`](../sig/PERM_SUBGROUPS.md#val-compositionseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`conjugacyClasses`](../sig/PERM_SUBGROUPS.md#val-conjugacyclasses) | `budget -> PermGroup.t -> conj_class list` |
| val | [`core`](../sig/PERM_SUBGROUPS.md#val-core) | `budget -> PermGroup.t * PermGroup.t -> PermGroup.t` |
| val | [`derivedSeries`](../sig/PERM_SUBGROUPS.md#val-derivedseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`derivedSubgroup`](../sig/PERM_SUBGROUPS.md#val-derivedsubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`exponent`](../sig/PERM_SUBGROUPS.md#val-exponent) | `budget -> PermGroup.t -> IntInf.int` |
| val | [`fittingSubgroup`](../sig/PERM_SUBGROUPS.md#val-fittingsubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`frattiniSubgroup`](../sig/PERM_SUBGROUPS.md#val-frattinisubgroup) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`isAlmostSimple`](../sig/PERM_SUBGROUPS.md#val-isalmostsimple) | `budget -> PermGroup.t -> bool` |
| val | [`isElementaryAbelian`](../sig/PERM_SUBGROUPS.md#val-iselementaryabelian) | `budget -> PermGroup.t -> bool` |
| val | [`isIsomorphic`](../sig/PERM_SUBGROUPS.md#val-isisomorphic) | `budget -> PermGroup.t * PermGroup.t -> {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}} option` |
| val | [`isNilpotent`](../sig/PERM_SUBGROUPS.md#val-isnilpotent) | `budget -> PermGroup.t -> bool` |
| val | [`isPerfect`](../sig/PERM_SUBGROUPS.md#val-isperfect) | `budget -> PermGroup.t -> bool` |
| val | [`isSimple`](../sig/PERM_SUBGROUPS.md#val-issimple) | `budget -> PermGroup.t -> bool` |
| val | [`isSolvable`](../sig/PERM_SUBGROUPS.md#val-issolvable) | `budget -> PermGroup.t -> bool` |
| val | [`lowerCentralSeries`](../sig/PERM_SUBGROUPS.md#val-lowercentralseries) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`maximalNormalSubgroups`](../sig/PERM_SUBGROUPS.md#val-maximalnormalsubgroups) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`maximalSubgroups`](../sig/PERM_SUBGROUPS.md#val-maximalsubgroups) | `budget -> PermGroup.t -> subgroup_class list` |
| val | [`minimalNormalSubgroups`](../sig/PERM_SUBGROUPS.md#val-minimalnormalsubgroups) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`normalSubgroups`](../sig/PERM_SUBGROUPS.md#val-normalsubgroups) | `budget -> PermGroup.t -> subgroup_class list` |
| val | [`pCore`](../sig/PERM_SUBGROUPS.md#val-pcore) | `budget -> PermGroup.t * IntInf.int -> PermGroup.t` |
| val | [`socle`](../sig/PERM_SUBGROUPS.md#val-socle) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`socleFactors`](../sig/PERM_SUBGROUPS.md#val-soclefactors) | `budget -> PermGroup.t -> PermGroup.t list` |
| val | [`solvableRadical`](../sig/PERM_SUBGROUPS.md#val-solvableradical) | `budget -> PermGroup.t -> PermGroup.t` |
| val | [`subgroupLattice`](../sig/PERM_SUBGROUPS.md#val-subgrouplattice) | `budget -> PermGroup.t -> lattice_node vector` |
| val | [`subgroups`](../sig/PERM_SUBGROUPS.md#val-subgroups) | `budget -> subgroup_filter -> PermGroup.t -> subgroup_class list` |
| val | [`upperCentralSeries`](../sig/PERM_SUBGROUPS.md#val-uppercentralseries) | `budget -> PermGroup.t -> PermGroup.t list` |

---

<sub>Generated by runedoc from lib/math/group/perm\_subgroups.sml; do not edit.</sub>
