# structure RatFunField

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RatFunField**

|  |  |
| --- | --- |
| Signature | [`RAT_FUN_FIELD`](../sig/RAT_FUN_FIELD.md) |
| Status | required |
| Members | 80 |
| Tests | not listed |
| Source | [lib/math/funfield/rat\_fun\_field.sml](../../../../../lib/math/funfield/rat_fun_field.sml) |

## Synopsis

```sml
structure RatFunField :> RAT_FUN_FIELD
```

## Members

What each means is on [`RAT_FUN_FIELD`](../sig/RAT_FUN_FIELD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`multi_elt`](../sig/RAT_FUN_FIELD.md#type-multi_elt) | *a type of its own* |
| type | [`multi_field`](../sig/RAT_FUN_FIELD.md#type-multi_field) | *a type of its own* |
| type | [`partial_fraction`](../sig/RAT_FUN_FIELD.md#type-partial_fraction) | `{polyPart : 'a vector, terms : ('a vector * int * 'a vector) list}` |
| type | [`pgl2_auto`](../sig/RAT_FUN_FIELD.md#type-pgl2_auto) | *a type of its own* |
| type | [`uni_elt`](../sig/RAT_FUN_FIELD.md#type-uni_elt) | *a type of its own* |
| type | [`uni_field`](../sig/RAT_FUN_FIELD.md#type-uni_field) | *a type of its own* |
| val | [`applyAuto`](../sig/RAT_FUN_FIELD.md#val-applyauto) | `'a uni_field * 'a pgl2_auto * 'a uni_elt -> 'a uni_elt` |
| val | [`autoCoeffs`](../sig/RAT_FUN_FIELD.md#val-autocoeffs) | `'a pgl2_auto -> {a : 'a, b : 'a, c : 'a, d : 'a}` |
| val | [`autoEqual`](../sig/RAT_FUN_FIELD.md#val-autoequal) | `'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> bool` |
| val | [`autoToHom`](../sig/RAT_FUN_FIELD.md#val-autotohom) | `'a uni_field * 'a pgl2_auto -> {imageGensOpt : 'a uni_elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a uni_elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a uni_elt -> 'a uni_elt option, codomainName : string, domainName : string, preimageOpt : ('a uni_elt -> 'a uni_elt option) option}}` |
| val | [`autoToIso`](../sig/RAT_FUN_FIELD.md#val-autotoiso) | `'a uni_field * 'a pgl2_auto -> {backward : {imageGensOpt : 'a uni_elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a uni_elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a uni_elt -> 'a uni_elt option, codomainName : string, domainName : string, preimageOpt : ('a uni_elt -> 'a uni_elt option) option}}, forward : {imageGensOpt : 'a uni_elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a uni_elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a uni_elt -> 'a uni_elt option, codomainName : string, domainName : string, preimageOpt : ('a uni_elt -> 'a uni_elt option) option}}}` |
| val | [`composeAuto`](../sig/RAT_FUN_FIELD.md#val-composeauto) | `'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> 'a pgl2_auto` |
| val | [`createMulti`](../sig/RAT_FUN_FIELD.md#val-createmulti) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a multi_field` |
| val | [`createMultiFiniteField`](../sig/RAT_FUN_FIELD.md#val-createmultifinitefield) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string vector -> 'a multi_field` |
| val | [`createMultiRat`](../sig/RAT_FUN_FIELD.md#val-createmultirat) | `string vector -> Rational.t multi_field` |
| val | [`createUni`](../sig/RAT_FUN_FIELD.md#val-createuni) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string -> 'a uni_field` |
| val | [`createUniFiniteField`](../sig/RAT_FUN_FIELD.md#val-createunifinitefield) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string -> 'a uni_field` |
| val | [`createUniRat`](../sig/RAT_FUN_FIELD.md#val-createunirat) | `string -> Rational.t uni_field` |
| val | [`createUniWithFactor`](../sig/RAT_FUN_FIELD.md#val-createuniwithfactor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string * ('a vector -> 'a * ('a vector * int) list) -> 'a uni_field` |
| val | [`identityAuto`](../sig/RAT_FUN_FIELD.md#val-identityauto) | `'a uni_field -> 'a pgl2_auto` |
| val | [`invertAuto`](../sig/RAT_FUN_FIELD.md#val-invertauto) | `'a uni_field * 'a pgl2_auto -> 'a pgl2_auto` |
| val | [`makeAuto`](../sig/RAT_FUN_FIELD.md#val-makeauto) | `'a uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a pgl2_auto` |
| val | [`multiAdd`](../sig/RAT_FUN_FIELD.md#val-multiadd) | `'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt` |
| val | [`multiBaseCtx`](../sig/RAT_FUN_FIELD.md#val-multibasectx) | `'a multi_field -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`multiCompare`](../sig/RAT_FUN_FIELD.md#val-multicompare) | `'a multi_field * 'a multi_elt * 'a multi_elt -> order` |
| val | [`multiDenominator`](../sig/RAT_FUN_FIELD.md#val-multidenominator) | `'a multi_elt -> 'a MPoly.mpoly` |
| val | [`multiDeriv`](../sig/RAT_FUN_FIELD.md#val-multideriv) | `'a multi_field * 'a multi_elt * int -> 'a multi_elt` |
| val | [`multiDivF`](../sig/RAT_FUN_FIELD.md#val-multidivf) | `'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt` |
| val | [`multiEqual`](../sig/RAT_FUN_FIELD.md#val-multiequal) | `'a multi_field * 'a multi_elt * 'a multi_elt -> bool` |
| val | [`multiEvaluate`](../sig/RAT_FUN_FIELD.md#val-multievaluate) | `'a multi_field * 'a multi_elt * 'a vector -> 'a` |
| val | [`multiFieldCtx`](../sig/RAT_FUN_FIELD.md#val-multifieldctx) | `'a multi_field -> {divF : 'a multi_elt * 'a multi_elt -> 'a multi_elt, fromRational : Rational.t -> 'a multi_elt, inv : 'a multi_elt -> 'a multi_elt, ring : {add : 'a multi_elt * 'a multi_elt -> 'a multi_elt, characteristic : IntInf.int, compare : 'a multi_elt * 'a multi_elt -> order, equal : 'a multi_elt * 'a multi_elt -> bool, fromInt : IntInf.int -> 'a multi_elt, invOpt : 'a multi_elt -> 'a multi_elt option, isCommutative : bool, isZero : 'a multi_elt -> bool, mul : 'a multi_elt * 'a multi_elt -> 'a multi_elt, name : string, neg : 'a multi_elt -> 'a multi_elt, one : 'a multi_elt, sub : 'a multi_elt * 'a multi_elt -> 'a multi_elt, toString : 'a multi_elt -> string, zero : 'a multi_elt}}` |
| val | [`multiFromBase`](../sig/RAT_FUN_FIELD.md#val-multifrombase) | `'a multi_field * 'a -> 'a multi_elt` |
| val | [`multiFromMPoly`](../sig/RAT_FUN_FIELD.md#val-multifrommpoly) | `'a multi_field * 'a MPoly.mpoly -> 'a multi_elt` |
| val | [`multiGen`](../sig/RAT_FUN_FIELD.md#val-multigen) | `'a multi_field * int -> 'a multi_elt` |
| val | [`multiInv`](../sig/RAT_FUN_FIELD.md#val-multiinv) | `'a multi_field * 'a multi_elt -> 'a multi_elt` |
| val | [`multiIsZero`](../sig/RAT_FUN_FIELD.md#val-multiiszero) | `'a multi_field * 'a multi_elt -> bool` |
| val | [`multiMake`](../sig/RAT_FUN_FIELD.md#val-multimake) | `'a multi_field * 'a MPoly.mpoly * 'a MPoly.mpoly -> 'a multi_elt` |
| val | [`multiMul`](../sig/RAT_FUN_FIELD.md#val-multimul) | `'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt` |
| val | [`multiNeg`](../sig/RAT_FUN_FIELD.md#val-multineg) | `'a multi_field * 'a multi_elt -> 'a multi_elt` |
| val | [`multiNumVars`](../sig/RAT_FUN_FIELD.md#val-multinumvars) | `'a multi_field -> int` |
| val | [`multiNumerator`](../sig/RAT_FUN_FIELD.md#val-multinumerator) | `'a multi_elt -> 'a MPoly.mpoly` |
| val | [`multiOne`](../sig/RAT_FUN_FIELD.md#val-multione) | `'a multi_field -> 'a multi_elt` |
| val | [`multiPow`](../sig/RAT_FUN_FIELD.md#val-multipow) | `'a multi_field * 'a multi_elt * IntInf.int -> 'a multi_elt` |
| val | [`multiSpec`](../sig/RAT_FUN_FIELD.md#val-multispec) | `'a multi_field -> {vars : string vector}` |
| val | [`multiSub`](../sig/RAT_FUN_FIELD.md#val-multisub) | `'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt` |
| val | [`multiSubstitute`](../sig/RAT_FUN_FIELD.md#val-multisubstitute) | `'a multi_field * 'a multi_elt * 'a multi_elt vector -> 'a multi_elt` |
| val | [`multiToString`](../sig/RAT_FUN_FIELD.md#val-multitostring) | `'a multi_field * 'a multi_elt -> string` |
| val | [`multiZero`](../sig/RAT_FUN_FIELD.md#val-multizero) | `'a multi_field -> 'a multi_elt` |
| val | [`partialFractions`](../sig/RAT_FUN_FIELD.md#val-partialfractions) | `'a uni_field * 'a uni_elt -> 'a partial_fraction` |
| val | [`partialFractionsSqf`](../sig/RAT_FUN_FIELD.md#val-partialfractionssqf) | `'a uni_field * 'a uni_elt -> 'a partial_fraction` |
| val | [`recombinePartialFractions`](../sig/RAT_FUN_FIELD.md#val-recombinepartialfractions) | `'a uni_field * 'a partial_fraction -> 'a uni_elt` |
| val | [`uniAdd`](../sig/RAT_FUN_FIELD.md#val-uniadd) | `'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt` |
| val | [`uniBaseCtx`](../sig/RAT_FUN_FIELD.md#val-unibasectx) | `'a uni_field -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`uniCompare`](../sig/RAT_FUN_FIELD.md#val-unicompare) | `'a uni_field * 'a uni_elt * 'a uni_elt -> order` |
| val | [`uniDenominator`](../sig/RAT_FUN_FIELD.md#val-unidenominator) | `'a uni_elt -> 'a vector` |
| val | [`uniDeriv`](../sig/RAT_FUN_FIELD.md#val-unideriv) | `'a uni_field * 'a uni_elt -> 'a uni_elt` |
| val | [`uniDivF`](../sig/RAT_FUN_FIELD.md#val-unidivf) | `'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt` |
| val | [`uniEqual`](../sig/RAT_FUN_FIELD.md#val-uniequal) | `'a uni_field * 'a uni_elt * 'a uni_elt -> bool` |
| val | [`uniEvaluate`](../sig/RAT_FUN_FIELD.md#val-unievaluate) | `'a uni_field * 'a uni_elt * 'a -> 'a` |
| val | [`uniFieldCtx`](../sig/RAT_FUN_FIELD.md#val-unifieldctx) | `'a uni_field -> {divF : 'a uni_elt * 'a uni_elt -> 'a uni_elt, fromRational : Rational.t -> 'a uni_elt, inv : 'a uni_elt -> 'a uni_elt, ring : {add : 'a uni_elt * 'a uni_elt -> 'a uni_elt, characteristic : IntInf.int, compare : 'a uni_elt * 'a uni_elt -> order, equal : 'a uni_elt * 'a uni_elt -> bool, fromInt : IntInf.int -> 'a uni_elt, invOpt : 'a uni_elt -> 'a uni_elt option, isCommutative : bool, isZero : 'a uni_elt -> bool, mul : 'a uni_elt * 'a uni_elt -> 'a uni_elt, name : string, neg : 'a uni_elt -> 'a uni_elt, one : 'a uni_elt, sub : 'a uni_elt * 'a uni_elt -> 'a uni_elt, toString : 'a uni_elt -> string, zero : 'a uni_elt}}` |
| val | [`uniFromBase`](../sig/RAT_FUN_FIELD.md#val-unifrombase) | `'a uni_field * 'a -> 'a uni_elt` |
| val | [`uniFromPoly`](../sig/RAT_FUN_FIELD.md#val-unifrompoly) | `'a uni_field * 'a vector -> 'a uni_elt` |
| val | [`uniFromRatFunc`](../sig/RAT_FUN_FIELD.md#val-unifromratfunc) | `'a uni_field * 'a RatFunc.rfrac -> 'a uni_elt` |
| val | [`uniGen`](../sig/RAT_FUN_FIELD.md#val-unigen) | `'a uni_field -> 'a uni_elt` |
| val | [`uniInv`](../sig/RAT_FUN_FIELD.md#val-uniinv) | `'a uni_field * 'a uni_elt -> 'a uni_elt` |
| val | [`uniIsZero`](../sig/RAT_FUN_FIELD.md#val-uniiszero) | `'a uni_field * 'a uni_elt -> bool` |
| val | [`uniMake`](../sig/RAT_FUN_FIELD.md#val-unimake) | `'a uni_field * 'a vector * 'a vector -> 'a uni_elt` |
| val | [`uniMul`](../sig/RAT_FUN_FIELD.md#val-unimul) | `'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt` |
| val | [`uniNeg`](../sig/RAT_FUN_FIELD.md#val-unineg) | `'a uni_field * 'a uni_elt -> 'a uni_elt` |
| val | [`uniNumerator`](../sig/RAT_FUN_FIELD.md#val-uninumerator) | `'a uni_elt -> 'a vector` |
| val | [`uniOne`](../sig/RAT_FUN_FIELD.md#val-unione) | `'a uni_field -> 'a uni_elt` |
| val | [`uniPow`](../sig/RAT_FUN_FIELD.md#val-unipow) | `'a uni_field * 'a uni_elt * IntInf.int -> 'a uni_elt` |
| val | [`uniSub`](../sig/RAT_FUN_FIELD.md#val-unisub) | `'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt` |
| val | [`uniSubstitute`](../sig/RAT_FUN_FIELD.md#val-unisubstitute) | `'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt` |
| val | [`uniToRatFunc`](../sig/RAT_FUN_FIELD.md#val-unitoratfunc) | `'a uni_elt -> 'a RatFunc.rfrac` |
| val | [`uniToString`](../sig/RAT_FUN_FIELD.md#val-unitostring) | `'a uni_field * 'a uni_elt -> string` |
| val | [`uniValuationAtInf`](../sig/RAT_FUN_FIELD.md#val-univaluationatinf) | `'a uni_field * 'a uni_elt -> int` |
| val | [`uniValuationAtPoly`](../sig/RAT_FUN_FIELD.md#val-univaluationatpoly) | `'a uni_field * 'a uni_elt * 'a vector -> int` |
| val | [`uniVarName`](../sig/RAT_FUN_FIELD.md#val-univarname) | `'a uni_field -> string` |
| val | [`uniZero`](../sig/RAT_FUN_FIELD.md#val-unizero) | `'a uni_field -> 'a uni_elt` |

---

<sub>Generated by runedoc from lib/math/funfield/rat\_fun\_field.sml; do not edit.</sub>
