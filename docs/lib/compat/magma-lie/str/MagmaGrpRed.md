# structure MagmaGrpRed

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpRed**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_RED`](../sig/MAGMA_GRP_RED.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_red.sml](../../../../../lib/compat/magma/lie/magma_grp_red.sml) |

## Synopsis

```sml
structure MagmaGrpRed :> MAGMA_GRP_RED where type root_dtm = RootDatum.t and type 'k grp = 'k ReductiveGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k inner_form_class = 'k ReductiveGroup.inner_form_class
```

Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`:
[`MagmaGrpRed`](MagmaGrpRed.md), new in V2.29), dispatching directly to [`ReductiveGroup`](../sig/MAGMA_GRP_RED.md#val-reductivegroup) and
[`Cartan`](../../../math/lie/str/Cartan.md).

## Members

What each means is on [`MAGMA_GRP_RED`](../sig/MAGMA_GRP_RED.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_RED.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`grp`](../sig/MAGMA_GRP_RED.md#type-grp) | `'a ReductiveGroup.t` |
| type | [`grp_lie`](../sig/MAGMA_GRP_RED.md#type-grp_lie) | `'a GroupOfLieType.t` |
| type | [`inner_form_class`](../sig/MAGMA_GRP_RED.md#type-inner_form_class) | `{brauerOrder : int, quaternionInvariants : ('a * 'a) list, titsIndex : {anisotropicRank : int, distinguishedOrbits : int list list, relativeRank : int}, twist : ReductiveGroup.form_twist}` |
| type | [`lie_alg`](../sig/MAGMA_GRP_RED.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`root_dtm`](../sig/MAGMA_GRP_RED.md#type-root_dtm) | `RootDatum.t` |
| type | [`splitting_field_info`](../sig/MAGMA_GRP_RED.md#type-splitting_field_info) | `{definingPoly : 'a vector, degree : int, galoisOrder : int, isAlreadySplit : bool}` |
| type | [`torus`](../sig/MAGMA_GRP_RED.md#type-torus) | `{basisMatrices : 'a vector vector list, isSplit : bool, rank : int, splittingPolyOpt : 'a vector option}` |
| val | [`CartanName`](../sig/MAGMA_GRP_RED.md#val-cartanname) | `budget -> 'a ReductiveGroup.t -> string` |
| val | [`ComponentGroup`](../sig/MAGMA_GRP_RED.md#val-componentgroup) | `'a ReductiveGroup.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`ConnectedComponent`](../sig/MAGMA_GRP_RED.md#val-connectedcomponent) | `'a ReductiveGroup.t -> 'a ReductiveGroup.t` |
| val | [`DefaultBudget`](../sig/MAGMA_GRP_RED.md#val-defaultbudget) | `budget` |
| val | [`Dimension`](../sig/MAGMA_GRP_RED.md#val-dimension) | `'a ReductiveGroup.t -> int` |
| val | [`GeneralLinearGroup`](../sig/MAGMA_GRP_RED.md#val-generallineargroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a ReductiveGroup.t` |
| val | [`GroupOfLieType`](../sig/MAGMA_GRP_RED.md#val-groupoflietype) | `budget -> 'a ReductiveGroup.t -> 'a GroupOfLieType.t option` |
| val | [`InnerFormFromQuaternion`](../sig/MAGMA_GRP_RED.md#val-innerformfromquaternion) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a * 'a) * int -> 'a ReductiveGroup.t` |
| val | [`InnerFormInvariants`](../sig/MAGMA_GRP_RED.md#val-innerforminvariants) | `budget -> 'a ReductiveGroup.t -> 'a inner_form_class` |
| val | [`IsConnected`](../sig/MAGMA_GRP_RED.md#val-isconnected) | `'a ReductiveGroup.t -> bool` |
| val | [`IsQuasiSplit`](../sig/MAGMA_GRP_RED.md#val-isquasisplit) | `'a ReductiveGroup.t -> bool` |
| val | [`IsReductive`](../sig/MAGMA_GRP_RED.md#val-isreductive) | `'a ReductiveGroup.t -> bool` |
| val | [`IsSemisimple`](../sig/MAGMA_GRP_RED.md#val-issemisimple) | `'a ReductiveGroup.t -> bool` |
| val | [`IsSplit`](../sig/MAGMA_GRP_RED.md#val-issplit) | `'a ReductiveGroup.t -> bool` |
| val | [`LieAlgebra`](../sig/MAGMA_GRP_RED.md#val-liealgebra) | `budget -> 'a ReductiveGroup.t -> 'a LieAlg.t` |
| val | [`MaximalSplitTorus`](../sig/MAGMA_GRP_RED.md#val-maximalsplittorus) | `budget -> 'a ReductiveGroup.t -> 'a torus` |
| val | [`MaximalTorus`](../sig/MAGMA_GRP_RED.md#val-maximaltorus) | `budget -> 'a ReductiveGroup.t -> 'a torus` |
| val | [`OrthogonalGroup`](../sig/MAGMA_GRP_RED.md#val-orthogonalgroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a ReductiveGroup.t` |
| val | [`Rank`](../sig/MAGMA_GRP_RED.md#val-rank) | `'a ReductiveGroup.t -> int` |
| val | [`ReductiveGroup`](../sig/MAGMA_GRP_RED.md#val-reductivegroup) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * RootDatum.t -> 'a ReductiveGroup.t` |
| val | [`RelativeRank`](../sig/MAGMA_GRP_RED.md#val-relativerank) | `'a ReductiveGroup.t -> int` |
| val | [`RootDatum`](../sig/MAGMA_GRP_RED.md#val-rootdatum) | `budget -> 'a ReductiveGroup.t -> RootDatum.t` |
| val | [`SemisimpleRank`](../sig/MAGMA_GRP_RED.md#val-semisimplerank) | `'a ReductiveGroup.t -> int` |
| val | [`SpecialLinearGroup`](../sig/MAGMA_GRP_RED.md#val-speciallineargroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a ReductiveGroup.t` |
| val | [`SpecialOrthogonalGroup`](../sig/MAGMA_GRP_RED.md#val-specialorthogonalgroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a ReductiveGroup.t` |
| val | [`SpecialUnitaryGroup`](../sig/MAGMA_GRP_RED.md#val-specialunitarygroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a ReductiveGroup.t` |
| val | [`SplittingField`](../sig/MAGMA_GRP_RED.md#val-splittingfield) | `budget -> 'a ReductiveGroup.t -> 'a splitting_field_info` |
| val | [`SymplecticGroup`](../sig/MAGMA_GRP_RED.md#val-symplecticgroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a ReductiveGroup.t` |
| val | [`UnitaryGroup`](../sig/MAGMA_GRP_RED.md#val-unitarygroup) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a PolarSpace.t -> 'a ReductiveGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_red.sml; do not edit.</sub>
