# structure DrinfeldMod

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **DrinfeldMod**

|  |  |
| --- | --- |
| Signature | [`DRINFELD_MOD`](../sig/DRINFELD_MOD.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/math/funfield/drinfeld\_mod.sml](../../../../../lib/math/funfield/drinfeld_mod.sml) |

## Synopsis

```sml
structure DrinfeldMod :> DRINFELD_MOD
```

## Members

What each means is on [`DRINFELD_MOD`](../sig/DRINFELD_MOD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`module`](../sig/DRINFELD_MOD.md#type-module) | *a type of its own* |
| type | [`ore_poly`](../sig/DRINFELD_MOD.md#type-ore_poly) | *a type of its own* |
| type | [`ore_ring`](../sig/DRINFELD_MOD.md#type-ore_ring) | *a type of its own* |
| val | [`carlitz`](../sig/DRINFELD_MOD.md#val-carlitz) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string -> ('a, 'a RatFunc.rfrac) module` |
| val | [`carlitzRayClassField`](../sig/DRINFELD_MOD.md#val-carlitzrayclassfield) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector * {xName : string, yName : string} -> 'a AlgFunField.field` |
| val | [`evalPolyAction`](../sig/DRINFELD_MOD.md#val-evalpolyaction) | `('a, 'b) module * 'a vector -> 'b ore_poly` |
| val | [`fromGenAction`](../sig/DRINFELD_MOD.md#val-fromgenaction) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {divF : 'b * 'b -> 'b, fromRational : Rational.t -> 'b, inv : 'b -> 'b, ring : {add : 'b * 'b -> 'b, characteristic : IntInf.int, compare : 'b * 'b -> order, equal : 'b * 'b -> bool, fromInt : IntInf.int -> 'b, invOpt : 'b -> 'b option, isCommutative : bool, isZero : 'b -> bool, mul : 'b * 'b -> 'b, name : string, neg : 'b -> 'b, one : 'b, sub : 'b * 'b -> 'b, toString : 'b -> string, zero : 'b}} * ('a -> 'b) * IntInf.int * 'b * 'b ore_poly -> ('a, 'b) module` |
| val | [`hayesRank1`](../sig/DRINFELD_MOD.md#val-hayesrank1) | `'a AlgFunField.field * 'a -> ('a, 'a AlgFunField.elt) module` |
| val | [`jInvariant`](../sig/DRINFELD_MOD.md#val-jinvariant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('b, 'a) module -> 'a` |
| val | [`oreAdd`](../sig/DRINFELD_MOD.md#val-oreadd) | `'a ore_ring * 'a ore_poly * 'a ore_poly -> 'a ore_poly` |
| val | [`oreApply`](../sig/DRINFELD_MOD.md#val-oreapply) | `'a ore_ring * 'a ore_poly * 'a -> 'a` |
| val | [`oreBaseCtx`](../sig/DRINFELD_MOD.md#val-orebasectx) | `'a ore_ring -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}` |
| val | [`oreConst`](../sig/DRINFELD_MOD.md#val-oreconst) | `'a ore_ring * 'a -> 'a ore_poly` |
| val | [`oreCreate`](../sig/DRINFELD_MOD.md#val-orecreate) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * IntInf.int * ('a -> 'a) * string -> 'a ore_ring` |
| val | [`oreCreateField`](../sig/DRINFELD_MOD.md#val-orecreatefield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * IntInf.int * string -> 'a ore_ring` |
| val | [`oreDegree`](../sig/DRINFELD_MOD.md#val-oredegree) | `'a ore_poly -> int` |
| val | [`oreEqual`](../sig/DRINFELD_MOD.md#val-oreequal) | `'a ore_ring * 'a ore_poly * 'a ore_poly -> bool` |
| val | [`oreFromCoeffs`](../sig/DRINFELD_MOD.md#val-orefromcoeffs) | `'a ore_ring * 'a vector -> 'a ore_poly` |
| val | [`oreMul`](../sig/DRINFELD_MOD.md#val-oremul) | `'a ore_ring * 'a ore_poly * 'a ore_poly -> 'a ore_poly` |
| val | [`oreNeg`](../sig/DRINFELD_MOD.md#val-oreneg) | `'a ore_ring * 'a ore_poly -> 'a ore_poly` |
| val | [`oreOne`](../sig/DRINFELD_MOD.md#val-oreone) | `'a ore_ring -> 'a ore_poly` |
| val | [`oreQ`](../sig/DRINFELD_MOD.md#val-oreq) | `'a ore_ring -> IntInf.int` |
| val | [`oreRightDivRem`](../sig/DRINFELD_MOD.md#val-orerightdivrem) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a ore_ring * 'a ore_poly * 'a ore_poly -> 'a ore_poly * 'a ore_poly` |
| val | [`oreRightGcd`](../sig/DRINFELD_MOD.md#val-orerightgcd) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a ore_ring * 'a ore_poly * 'a ore_poly -> 'a ore_poly` |
| val | [`oreRing`](../sig/DRINFELD_MOD.md#val-orering) | `('a, 'b) module -> 'b ore_ring` |
| val | [`oreRingCtx`](../sig/DRINFELD_MOD.md#val-oreringctx) | `'a ore_ring -> {add : 'a ore_poly * 'a ore_poly -> 'a ore_poly, characteristic : IntInf.int, compare : 'a ore_poly * 'a ore_poly -> order, equal : 'a ore_poly * 'a ore_poly -> bool, fromInt : IntInf.int -> 'a ore_poly, invOpt : 'a ore_poly -> 'a ore_poly option, isCommutative : bool, isZero : 'a ore_poly -> bool, mul : 'a ore_poly * 'a ore_poly -> 'a ore_poly, name : string, neg : 'a ore_poly -> 'a ore_poly, one : 'a ore_poly, sub : 'a ore_poly * 'a ore_poly -> 'a ore_poly, toString : 'a ore_poly -> string, zero : 'a ore_poly}` |
| val | [`oreSub`](../sig/DRINFELD_MOD.md#val-oresub) | `'a ore_ring * 'a ore_poly * 'a ore_poly -> 'a ore_poly` |
| val | [`oreTau`](../sig/DRINFELD_MOD.md#val-oretau) | `'a ore_ring -> 'a ore_poly` |
| val | [`oreToAdditivePoly`](../sig/DRINFELD_MOD.md#val-oretoadditivepoly) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * 'a ore_ring * 'a ore_poly -> 'a vector` |
| val | [`oreToCoeffs`](../sig/DRINFELD_MOD.md#val-oretocoeffs) | `'a ore_poly -> 'a vector` |
| val | [`oreZero`](../sig/DRINFELD_MOD.md#val-orezero) | `'a ore_ring -> 'a ore_poly` |
| val | [`primitiveTorsionPoly`](../sig/DRINFELD_MOD.md#val-primitivetorsionpoly) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * ('a, 'b) module * 'a vector -> 'b vector` |
| val | [`rank`](../sig/DRINFELD_MOD.md#val-rank) | `('a, 'b) module -> int` |
| val | [`torsionPoly`](../sig/DRINFELD_MOD.md#val-torsionpoly) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * ('a, 'b) module * 'a vector -> 'b vector` |

---

<sub>Generated by runedoc from lib/math/funfield/drinfeld\_mod.sml; do not edit.</sub>
