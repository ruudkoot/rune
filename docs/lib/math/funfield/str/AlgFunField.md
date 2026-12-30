# structure AlgFunField

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AlgFunField**

|  |  |
| --- | --- |
| Signature | [`ALG_FUN_FIELD`](../sig/ALG_FUN_FIELD.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/math/funfield/alg\_fun\_field.sml](../../../../../lib/math/funfield/alg_fun_field.sml) |

## Synopsis

```sml
structure AlgFunField :> ALG_FUN_FIELD
```

## Members

What each means is on [`ALG_FUN_FIELD`](../sig/ALG_FUN_FIELD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`constant_field_info`](../sig/ALG_FUN_FIELD.md#type-constant_field_info) | `{basis : 'a elt vector, degree : int, generator : 'a elt, minPoly : 'a vector}` |
| type | [`elt`](../sig/ALG_FUN_FIELD.md#type-elt) | *a type of its own* |
| type | [`field`](../sig/ALG_FUN_FIELD.md#type-field) | *a type of its own* |
| type | [`tower_ext`](../sig/ALG_FUN_FIELD.md#type-tower_ext) | `{baseField : 'a field, embed : {imageGensOpt : 'a elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a elt -> 'a elt option, codomainName : string, domainName : string, preimageOpt : ('a elt -> 'a elt option) option}}, extField : 'a field, relDegree : int, relGen : 'a elt}` |
| val | [`add`](../sig/ALG_FUN_FIELD.md#val-add) | `'a field * 'a elt * 'a elt -> 'a elt` |
| val | [`baseCtx`](../sig/ALG_FUN_FIELD.md#val-basectx) | `'a field -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`baseGen`](../sig/ALG_FUN_FIELD.md#val-basegen) | `'a field -> 'a elt` |
| val | [`baseRatFuncCtx`](../sig/ALG_FUN_FIELD.md#val-baseratfuncctx) | `'a field -> {divF : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> 'a RatFunc.rfrac, fromRational : Rational.t -> 'a RatFunc.rfrac, inv : 'a RatFunc.rfrac -> 'a RatFunc.rfrac, ring : {add : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> 'a RatFunc.rfrac, characteristic : IntInf.int, compare : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> order, equal : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> bool, fromInt : IntInf.int -> 'a RatFunc.rfrac, invOpt : 'a RatFunc.rfrac -> 'a RatFunc.rfrac option, isCommutative : bool, isZero : 'a RatFunc.rfrac -> bool, mul : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> 'a RatFunc.rfrac, name : string, neg : 'a RatFunc.rfrac -> 'a RatFunc.rfrac, one : 'a RatFunc.rfrac, sub : 'a RatFunc.rfrac * 'a RatFunc.rfrac -> 'a RatFunc.rfrac, toString : 'a RatFunc.rfrac -> string, zero : 'a RatFunc.rfrac}}` |
| val | [`budget`](../sig/ALG_FUN_FIELD.md#val-budget) | `'a field -> {math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int}` |
| val | [`charPoly`](../sig/ALG_FUN_FIELD.md#val-charpoly) | `'a field * 'a elt -> 'a RatFunc.rfrac vector` |
| val | [`compare`](../sig/ALG_FUN_FIELD.md#val-compare) | `'a field * 'a elt * 'a elt -> order` |
| val | [`create`](../sig/ALG_FUN_FIELD.md#val-create) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac vector * {xName : string, yName : string} -> 'a field` |
| val | [`createFiniteField`](../sig/ALG_FUN_FIELD.md#val-createfinitefield) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunc.rfrac vector * {xName : string, yName : string} -> 'a field` |
| val | [`createFiniteFieldPoly`](../sig/ALG_FUN_FIELD.md#val-createfinitefieldpoly) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector * {xName : string, yName : string} -> 'a field` |
| val | [`createRat`](../sig/ALG_FUN_FIELD.md#val-createrat) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * Rational.t RatFunc.rfrac vector * {xName : string, yName : string} -> Rational.t field` |
| val | [`createRatPoly`](../sig/ALG_FUN_FIELD.md#val-createratpoly) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * Rational.t vector vector * {xName : string, yName : string} -> Rational.t field` |
| val | [`createWithFactor`](../sig/ALG_FUN_FIELD.md#val-createwithfactor) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a vector -> 'a * ('a vector * int) list) * 'a RatFunc.rfrac vector * {xName : string, yName : string} -> 'a field` |
| val | [`definingPoly`](../sig/ALG_FUN_FIELD.md#val-definingpoly) | `'a field -> 'a RatFunc.rfrac vector` |
| val | [`degree`](../sig/ALG_FUN_FIELD.md#val-degree) | `'a field -> int` |
| val | [`derivBase`](../sig/ALG_FUN_FIELD.md#val-derivbase) | `'a field * 'a elt -> 'a elt` |
| val | [`discriminant`](../sig/ALG_FUN_FIELD.md#val-discriminant) | `'a field -> 'a RatFunc.rfrac` |
| val | [`divF`](../sig/ALG_FUN_FIELD.md#val-divf) | `'a field * 'a elt * 'a elt -> 'a elt` |
| val | [`equal`](../sig/ALG_FUN_FIELD.md#val-equal) | `'a field * 'a elt * 'a elt -> bool` |
| val | [`exactConstantDegree`](../sig/ALG_FUN_FIELD.md#val-exactconstantdegree) | `'a field -> int` |
| val | [`exactConstantField`](../sig/ALG_FUN_FIELD.md#val-exactconstantfield) | `'a field -> 'a constant_field_info` |
| val | [`extend`](../sig/ALG_FUN_FIELD.md#val-extend) | `'a field * 'a elt vector * string -> 'a tower_ext` |
| val | [`factorBasePoly`](../sig/ALG_FUN_FIELD.md#val-factorbasepoly) | `'a field * 'a vector -> 'a * ('a vector * int) list` |
| val | [`factorExtPoly`](../sig/ALG_FUN_FIELD.md#val-factorextpoly) | `'a field * 'a vector * 'a vector vector -> 'a vector * ('a vector vector * int) list` |
| val | [`fieldCtx`](../sig/ALG_FUN_FIELD.md#val-fieldctx) | `'a field -> {divF : 'a elt * 'a elt -> 'a elt, fromRational : Rational.t -> 'a elt, inv : 'a elt -> 'a elt, ring : {add : 'a elt * 'a elt -> 'a elt, characteristic : IntInf.int, compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, fromInt : IntInf.int -> 'a elt, invOpt : 'a elt -> 'a elt option, isCommutative : bool, isZero : 'a elt -> bool, mul : 'a elt * 'a elt -> 'a elt, name : string, neg : 'a elt -> 'a elt, one : 'a elt, sub : 'a elt * 'a elt -> 'a elt, toString : 'a elt -> string, zero : 'a elt}}` |
| val | [`finiteFieldOpt`](../sig/ALG_FUN_FIELD.md#val-finitefieldopt) | `'a field -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} option` |
| val | [`fromBase`](../sig/ALG_FUN_FIELD.md#val-frombase) | `'a field * 'a -> 'a elt` |
| val | [`fromBasePoly`](../sig/ALG_FUN_FIELD.md#val-frombasepoly) | `'a field * 'a vector -> 'a elt` |
| val | [`fromBivariateFiniteField`](../sig/ALG_FUN_FIELD.md#val-frombivariatefinitefield) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a MPoly.mpoly * {xVar : int, yVar : int} -> 'a field` |
| val | [`fromBivariateRat`](../sig/ALG_FUN_FIELD.md#val-frombivariaterat) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * Rational.t MPoly.mpoly * {xVar : int, yVar : int} -> Rational.t field` |
| val | [`fromCoeffs`](../sig/ALG_FUN_FIELD.md#val-fromcoeffs) | `'a field * 'a RatFunc.rfrac vector -> 'a elt` |
| val | [`fromRatFunc`](../sig/ALG_FUN_FIELD.md#val-fromratfunc) | `'a field * 'a RatFunc.rfrac -> 'a elt` |
| val | [`gen`](../sig/ALG_FUN_FIELD.md#val-gen) | `'a field -> 'a elt` |
| val | [`genus`](../sig/ALG_FUN_FIELD.md#val-genus) | `'a field -> int` |
| val | [`infiniteDefiningPoly`](../sig/ALG_FUN_FIELD.md#val-infinitedefiningpoly) | `'a field -> 'a vector vector` |
| val | [`infiniteScaleExp`](../sig/ALG_FUN_FIELD.md#val-infinitescaleexp) | `'a field -> int` |
| val | [`integralDefiningPoly`](../sig/ALG_FUN_FIELD.md#val-integraldefiningpoly) | `'a field -> 'a vector vector` |
| val | [`integralScale`](../sig/ALG_FUN_FIELD.md#val-integralscale) | `'a field -> 'a vector` |
| val | [`inv`](../sig/ALG_FUN_FIELD.md#val-inv) | `'a field * 'a elt -> 'a elt` |
| val | [`isGlobal`](../sig/ALG_FUN_FIELD.md#val-isglobal) | `'a field -> bool` |
| val | [`isSeparable`](../sig/ALG_FUN_FIELD.md#val-isseparable) | `'a field -> bool` |
| val | [`isZero`](../sig/ALG_FUN_FIELD.md#val-iszero) | `'a field * 'a elt -> bool` |
| val | [`minPoly`](../sig/ALG_FUN_FIELD.md#val-minpoly) | `'a field * 'a elt -> 'a RatFunc.rfrac vector` |
| val | [`mul`](../sig/ALG_FUN_FIELD.md#val-mul) | `'a field * 'a elt * 'a elt -> 'a elt` |
| val | [`neg`](../sig/ALG_FUN_FIELD.md#val-neg) | `'a field * 'a elt -> 'a elt` |
| val | [`norm`](../sig/ALG_FUN_FIELD.md#val-norm) | `'a field * 'a elt -> 'a RatFunc.rfrac` |
| val | [`one`](../sig/ALG_FUN_FIELD.md#val-one) | `'a field -> 'a elt` |
| val | [`pow`](../sig/ALG_FUN_FIELD.md#val-pow) | `'a field * 'a elt * IntInf.int -> 'a elt` |
| val | [`relMinPoly`](../sig/ALG_FUN_FIELD.md#val-relminpoly) | `'a tower_ext * 'a elt -> 'a elt vector` |
| val | [`relNorm`](../sig/ALG_FUN_FIELD.md#val-relnorm) | `'a tower_ext * 'a elt -> 'a elt` |
| val | [`relTrace`](../sig/ALG_FUN_FIELD.md#val-reltrace) | `'a tower_ext * 'a elt -> 'a elt` |
| val | [`representationMatrix`](../sig/ALG_FUN_FIELD.md#val-representationmatrix) | `'a field * 'a elt -> 'a RatFunc.rfrac vector vector` |
| val | [`sub`](../sig/ALG_FUN_FIELD.md#val-sub) | `'a field * 'a elt * 'a elt -> 'a elt` |
| val | [`toCoeffs`](../sig/ALG_FUN_FIELD.md#val-tocoeffs) | `'a field * 'a elt -> 'a RatFunc.rfrac vector` |
| val | [`toString`](../sig/ALG_FUN_FIELD.md#val-tostring) | `'a field * 'a elt -> string` |
| val | [`trace`](../sig/ALG_FUN_FIELD.md#val-trace) | `'a field * 'a elt -> 'a RatFunc.rfrac` |
| val | [`varNames`](../sig/ALG_FUN_FIELD.md#val-varnames) | `'a field -> {xName : string, yName : string}` |
| val | [`zero`](../sig/ALG_FUN_FIELD.md#val-zero) | `'a field -> 'a elt` |

---

<sub>Generated by runedoc from lib/math/funfield/alg\_fun\_field.sml; do not edit.</sub>
