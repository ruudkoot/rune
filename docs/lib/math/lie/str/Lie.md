# structure Lie

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Lie**

|  |  |
| --- | --- |
| Signature | [`LIE`](../sig/LIE.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/math/lie/lie.sml](../../../../../lib/math/lie/lie.sml) |

## Synopsis

```sml
structure Lie :> LIE where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t and type root_datum = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t
```

Unified Lie theory architecture and cross-conversions (`H104`) linking
[`CARTAN`](../sig/CARTAN.md), [`ROOT_SYS`](../sig/ROOT_SYS.md), [`ROOT_DATUM`](../sig/ROOT_DATUM.md), [`COXETER_GROUP`](../sig/COXETER_GROUP.md), [`REFLECTION_GROUP`](../sig/REFLECTION_GROUP.md),
[`LIE_ALG`](../sig/LIE_ALG.md), [`GROUP_OF_LIE_TYPE`](../sig/GROUP_OF_LIE_TYPE.md), and [`REDUCTIVE_GROUP`](../sig/REDUCTIVE_GROUP.md).

Provides synchronized single-step bundle construction from a Cartan name or
root datum and all 23 canonical cross-conversions across the eight Lie
theory structures, including Langlands duality and [`LieStruct`](../str/LieStruct.md)\-backed root
datum recovery from stripped split reductive Lie algebras.

Pure SML '97 with zero primitives, zero mutable refs, zero top-level `open`, zero
non-ASCII bytes, and zero `io`.

## Members

What each means is on [`LIE`](../sig/LIE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/LIE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`cartan`](../sig/LIE.md#type-cartan) | `Cartan.t` |
| type | [`cartan_name`](../sig/LIE.md#type-cartan_name) | `{dihedralOrder : int option, family : Cartan.family, isAffine : bool, rank : int, twist : int} list` |
| type | [`coxeter_grp`](../sig/LIE.md#type-coxeter_grp) | `CoxeterGroup.t` |
| type | [`grp_lie`](../sig/LIE.md#type-grp_lie) | `'a GroupOfLieType.t` |
| type | [`isogeny_type`](../sig/LIE.md#type-isogeny_type) | `RootDatum.isogeny_type` |
| type | [`lie_alg`](../sig/LIE.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`lie_bundle`](../sig/LIE.md#type-lie_bundle) | `{cartan : Cartan.t, groupOfLieType : 'a GroupOfLieType.t, lieAlg : 'a LieAlg.t, name : cartan_name, reductiveGroup : 'a ReductiveGroup.t, rootDatum : RootDatum.t, rootSys : RootSys.t, weylGroup : CoxeterGroup.t}` |
| type | [`reductive_grp`](../sig/LIE.md#type-reductive_grp) | `'a ReductiveGroup.t` |
| type | [`reflection_grp`](../sig/LIE.md#type-reflection_grp) | `ReflectionGroup.t` |
| type | [`root_datum`](../sig/LIE.md#type-root_datum) | `RootDatum.t` |
| type | [`root_sys`](../sig/LIE.md#type-root_sys) | `RootSys.t` |
| val | [`bundleFromName`](../sig/LIE.md#val-bundlefromname) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string * RootDatum.isogeny_type -> 'a lie_bundle` |
| val | [`bundleFromRootDatum`](../sig/LIE.md#val-bundlefromrootdatum) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a lie_bundle` |
| val | [`cartanToCoxeter`](../sig/LIE.md#val-cartantocoxeter) | `budget -> Cartan.t -> CoxeterGroup.t` |
| val | [`cartanToRootDatum`](../sig/LIE.md#val-cartantorootdatum) | `budget -> Cartan.t * RootDatum.isogeny_type -> RootDatum.t` |
| val | [`cartanToRootSys`](../sig/LIE.md#val-cartantorootsys) | `budget -> Cartan.t -> RootSys.t` |
| val | [`coxeterToCartan`](../sig/LIE.md#val-coxetertocartan) | `CoxeterGroup.t -> Cartan.t` |
| val | [`coxeterToReflectionOpt`](../sig/LIE.md#val-coxetertoreflectionopt) | `budget -> CoxeterGroup.t -> ReflectionGroup.t option` |
| val | [`coxeterToRootSysOpt`](../sig/LIE.md#val-coxetertorootsysopt) | `budget -> CoxeterGroup.t -> RootSys.t option` |
| val | [`dualRootDatum`](../sig/LIE.md#val-dualrootdatum) | `RootDatum.t -> RootDatum.t` |
| val | [`dualRootSys`](../sig/LIE.md#val-dualrootsys) | `RootSys.t -> RootSys.t` |
| val | [`groupOfLieTypeToLieAlg`](../sig/LIE.md#val-groupoflietypetoliealg) | `budget -> 'a GroupOfLieType.t -> 'a LieAlg.t` |
| val | [`groupOfLieTypeToRootDatum`](../sig/LIE.md#val-groupoflietypetorootdatum) | `'a GroupOfLieType.t -> RootDatum.t` |
| val | [`lieAlgToRootDatumOpt`](../sig/LIE.md#val-liealgtorootdatumopt) | `budget -> 'a LieAlg.t -> RootDatum.t option` |
| val | [`reductiveGroupToGroupOfLieTypeOpt`](../sig/LIE.md#val-reductivegrouptogroupoflietypeopt) | `budget -> 'a ReductiveGroup.t -> 'a GroupOfLieType.t option` |
| val | [`reductiveGroupToLieAlg`](../sig/LIE.md#val-reductivegrouptoliealg) | `budget -> 'a ReductiveGroup.t -> 'a LieAlg.t` |
| val | [`reductiveGroupToRootDatum`](../sig/LIE.md#val-reductivegrouptorootdatum) | `budget -> 'a ReductiveGroup.t -> RootDatum.t` |
| val | [`rootDatumToCartan`](../sig/LIE.md#val-rootdatumtocartan) | `RootDatum.t -> Cartan.t` |
| val | [`rootDatumToCoxeter`](../sig/LIE.md#val-rootdatumtocoxeter) | `budget -> RootDatum.t -> CoxeterGroup.t` |
| val | [`rootDatumToGroupOfLieType`](../sig/LIE.md#val-rootdatumtogroupoflietype) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a GroupOfLieType.t` |
| val | [`rootDatumToLieAlg`](../sig/LIE.md#val-rootdatumtoliealg) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a LieAlg.t` |
| val | [`rootDatumToReductiveGroup`](../sig/LIE.md#val-rootdatumtoreductivegroup) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a ReductiveGroup.t` |
| val | [`rootDatumToRootSys`](../sig/LIE.md#val-rootdatumtorootsys) | `RootDatum.t -> RootSys.t` |
| val | [`rootSysToCartan`](../sig/LIE.md#val-rootsystocartan) | `RootSys.t -> Cartan.t` |
| val | [`rootSysToCoxeter`](../sig/LIE.md#val-rootsystocoxeter) | `budget -> RootSys.t -> CoxeterGroup.t` |
| val | [`rootSysToReflection`](../sig/LIE.md#val-rootsystoreflection) | `budget -> RootSys.t -> ReflectionGroup.t` |
| val | [`rootSysToRootDatum`](../sig/LIE.md#val-rootsystorootdatum) | `budget -> RootSys.t * RootDatum.isogeny_type -> RootDatum.t` |

---

<sub>Generated by runedoc from lib/math/lie/lie.sml; do not edit.</sub>
