# structure MagmaGrpCoh

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpCoh**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_COH`](../sig/MAGMA_GRP_COH.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../../lib/compat/magma/group/magma_grp_struct.sml) |

## Synopsis

```sml
structure MagmaGrpCoh :> MAGMA_GRP_COH where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type fp_grp = FpGroup.t and type 'r cohom_mod = 'r GroupCohom.cohom_mod
```

Magma V2.30 group cohomology and extension compatibility facade (`H75`).

## Members

What each means is on [`MAGMA_GRP_COH`](../sig/MAGMA_GRP_COH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_COH.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`cohom_mod`](../sig/MAGMA_GRP_COH.md#type-cohom_mod) | `'a GroupCohom.cohom_mod` |
| type | [`fp_grp`](../sig/MAGMA_GRP_COH.md#type-fp_grp) | `FpGroup.t` |
| type | [`pc_grp`](../sig/MAGMA_GRP_COH.md#type-pc_grp) | `PcGroup.t` |
| type | [`perm_grp`](../sig/MAGMA_GRP_COH.md#type-perm_grp) | `PermGroup.t` |
| val | [`CohomologyDimension`](../sig/MAGMA_GRP_COH.md#val-cohomologydimension) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * int -> int` |
| val | [`CohomologyGroupFF`](../sig/MAGMA_GRP_COH.md#val-cohomologygroupff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * int -> {basis : 'a vector list, dim : int}` |
| val | [`CohomologyGroupInt`](../sig/MAGMA_GRP_COH.md#val-cohomologygroupint) | `budget -> IntInf.int GroupCohom.cohom_mod * int -> {freeRank : int, invariants : IntInf.int list} * IntInf.int vector list` |
| val | [`CohomologyModulePcFF`](../sig/MAGMA_GRP_COH.md#val-cohomologymodulepcff) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> PcGroup.t * int * 'a vector vector list -> 'a GroupCohom.cohom_mod` |
| val | [`CohomologyModulePermFF`](../sig/MAGMA_GRP_COH.md#val-cohomologymodulepermff) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> PermGroup.t * int * 'a vector vector list -> 'a GroupCohom.cohom_mod` |
| val | [`CohomologyModulePermInt`](../sig/MAGMA_GRP_COH.md#val-cohomologymodulepermint) | `PermGroup.t * int * IntMat.t list -> IntInf.int GroupCohom.cohom_mod` |
| val | [`CohomologyModulePermMod`](../sig/MAGMA_GRP_COH.md#val-cohomologymodulepermmod) | `PermGroup.t * int * IntInf.int * IntMat.t list -> IntInf.int GroupCohom.cohom_mod` |
| val | [`Corestriction`](../sig/MAGMA_GRP_COH.md#val-corestriction) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * 'a GroupCohom.cohom_mod * int -> 'a vector vector` |
| val | [`DistinctExtensions`](../sig/MAGMA_GRP_COH.md#val-distinctextensions) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod -> FpGroup.t list` |
| val | [`Extension`](../sig/MAGMA_GRP_COH.md#val-extension) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * 'a vector -> FpGroup.t` |
| val | [`Extensions`](../sig/MAGMA_GRP_COH.md#val-extensions) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod -> FpGroup.t list` |
| val | [`Inflation`](../sig/MAGMA_GRP_COH.md#val-inflation) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * 'a GroupCohom.cohom_mod * int -> 'a vector vector` |
| val | [`Restriction`](../sig/MAGMA_GRP_COH.md#val-restriction) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod * 'a GroupCohom.cohom_mod * int -> 'a vector vector` |
| val | [`SplitExtension`](../sig/MAGMA_GRP_COH.md#val-splitextension) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupCohom.cohom_mod -> FpGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_struct.sml; do not edit.</sub>
