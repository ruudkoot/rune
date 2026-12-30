# structure MagmaLie

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLie**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LIE`](../sig/MAGMA_LIE.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_lie.sml](../../../../../lib/compat/magma/lie/magma_lie.sml) |

## Synopsis

```sml
structure MagmaLie :> MAGMA_LIE where type cartan = Cartan.t and type root_sys = RootSys.t and type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t and type 'k lie_bundle = 'k Lie.lie_bundle
```

Typed Magma V2.30 unified Lie-theory facade (`H104`: [`MagmaLie`](MagmaLie.md)),
dispatching directly to [`Lie`](../../../math/lie/str/Lie.md).

## Members

What each means is on [`MAGMA_LIE`](../sig/MAGMA_LIE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_LIE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan`](../sig/MAGMA_LIE.md#type-cartan) | `Cartan.t` |
| type | [`coxeter_grp`](../sig/MAGMA_LIE.md#type-coxeter_grp) | `CoxeterGroup.t` |
| type | [`grp_lie`](../sig/MAGMA_LIE.md#type-grp_lie) | `'a GroupOfLieType.t` |
| type | [`isogeny_type`](../sig/MAGMA_LIE.md#type-isogeny_type) | `RootDatum.isogeny_type` |
| type | [`lie_alg`](../sig/MAGMA_LIE.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`lie_bundle`](../sig/MAGMA_LIE.md#type-lie_bundle) | `{cartan : Cartan.t, groupOfLieType : 'a GroupOfLieType.t, lieAlg : 'a LieAlg.t, name : {dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list, reductiveGroup : 'a ReductiveGroup.t, rootDatum : RootDatum.t, rootSys : RootSys.t, weylGroup : CoxeterGroup.t}` |
| type | [`reductive_grp`](../sig/MAGMA_LIE.md#type-reductive_grp) | `'a ReductiveGroup.t` |
| type | [`reflection_grp`](../sig/MAGMA_LIE.md#type-reflection_grp) | `ReflectionGroup.t` |
| type | [`root_dtm`](../sig/MAGMA_LIE.md#type-root_dtm) | `RootDatum.t` |
| type | [`root_sys`](../sig/MAGMA_LIE.md#type-root_sys) | `RootSys.t` |
| val | [`DefaultBudget`](../sig/MAGMA_LIE.md#val-defaultbudget) | `budget` |
| val | [`DualRootDatum`](../sig/MAGMA_LIE.md#val-dualrootdatum) | `RootDatum.t -> RootDatum.t` |
| val | [`DualRootSystem`](../sig/MAGMA_LIE.md#val-dualrootsystem) | `RootSys.t -> RootSys.t` |
| val | [`GroupOfLieTypeOfRootDatum`](../sig/MAGMA_LIE.md#val-groupoflietypeofrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a GroupOfLieType.t` |
| val | [`LieAlgebraOfGroupOfLieType`](../sig/MAGMA_LIE.md#val-liealgebraofgroupoflietype) | `budget -> 'a GroupOfLieType.t -> 'a LieAlg.t` |
| val | [`LieAlgebraOfReductiveGroup`](../sig/MAGMA_LIE.md#val-liealgebraofreductivegroup) | `budget -> 'a ReductiveGroup.t -> 'a LieAlg.t` |
| val | [`LieAlgebraOfRootDatum`](../sig/MAGMA_LIE.md#val-liealgebraofrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a LieAlg.t` |
| val | [`LieBundle`](../sig/MAGMA_LIE.md#val-liebundle) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string * RootDatum.isogeny_type -> 'a lie_bundle` |
| val | [`ReductiveGroupOfRootDatum`](../sig/MAGMA_LIE.md#val-reductivegroupofrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a ReductiveGroup.t` |
| val | [`ReflectionGroupOfRootSystem`](../sig/MAGMA_LIE.md#val-reflectiongroupofrootsystem) | `budget -> RootSys.t -> ReflectionGroup.t` |
| val | [`RootDatumOfCartan`](../sig/MAGMA_LIE.md#val-rootdatumofcartan) | `budget -> Cartan.t * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`RootDatumOfGroupOfLieType`](../sig/MAGMA_LIE.md#val-rootdatumofgroupoflietype) | `'a GroupOfLieType.t -> RootDatum.t` |
| val | [`RootDatumOfLieAlgebra`](../sig/MAGMA_LIE.md#val-rootdatumofliealgebra) | `budget -> 'a LieAlg.t -> RootDatum.t option` |
| val | [`RootDatumOfReductiveGroup`](../sig/MAGMA_LIE.md#val-rootdatumofreductivegroup) | `budget -> 'a ReductiveGroup.t -> RootDatum.t` |
| val | [`RootDatumOfRootSystem`](../sig/MAGMA_LIE.md#val-rootdatumofrootsystem) | `budget -> RootSys.t * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`RootSystemOfCartan`](../sig/MAGMA_LIE.md#val-rootsystemofcartan) | `budget -> Cartan.t -> RootSys.t` |
| val | [`RootSystemOfRootDatum`](../sig/MAGMA_LIE.md#val-rootsystemofrootdatum) | `RootDatum.t -> RootSys.t` |
| val | [`WeylGroupOfRootDatum`](../sig/MAGMA_LIE.md#val-weylgroupofrootdatum) | `budget -> RootDatum.t -> CoxeterGroup.t` |
| val | [`WeylGroupOfRootSystem`](../sig/MAGMA_LIE.md#val-weylgroupofrootsystem) | `budget -> RootSys.t -> CoxeterGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_lie.sml; do not edit.</sub>
