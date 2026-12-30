# structure DiffRing

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **DiffRing**

|  |  |
| --- | --- |
| Signature | [`DIFF_RING`](../sig/DIFF_RING.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/commalg/diff\_ring.sml](../../../../../lib/math/commalg/diff_ring.sml) |

## Synopsis

```sml
structure DiffRing :> DIFF_RING
```

## Members

What each means is on [`DIFF_RING`](../sig/DIFF_RING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/DIFF_RING.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBasisSize : int, maxDegree : int, maxMatrixCols : int, maxMatrixRows : int, maxNnz : int, maxSPolys : int, maxTerms : int}` |
| type | [`diff_field`](../sig/DIFF_RING.md#type-diff_field) | *a type of its own* |
| type | [`diff_op`](../sig/DIFF_RING.md#type-diff_op) | *a type of its own* |
| type | [`formal_sol`](../sig/DIFF_RING.md#type-formal_sol) | `{expPart : 'a PuiseuxSeries.pser, logTerms : 'a PuiseuxSeries.pser list, ramification : int}` |
| type | [`local_data`](../sig/DIFF_RING.md#type-local_data) | `{isRegularSingular : bool, isSingular : bool, slopes : Rational.t list}` |
| val | [`adjoint`](../sig/DIFF_RING.md#val-adjoint) | `'a diff_field * 'a diff_op -> 'a diff_op` |
| val | [`baseField`](../sig/DIFF_RING.md#val-basefield) | `'a diff_field -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`derivation`](../sig/DIFF_RING.md#val-derivation) | `'a diff_field * 'a -> 'a` |
| val | [`exponentialSolutions`](../sig/DIFF_RING.md#val-exponentialsolutions) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac diff_op -> ('a RatFunc.rfrac list, unit) MathError.decision` |
| val | [`exteriorPower`](../sig/DIFF_RING.md#val-exteriorpower) | `budget -> 'a diff_field * 'a diff_op * int -> ('a diff_op, unit) MathError.decision` |
| val | [`factorOperator`](../sig/DIFF_RING.md#val-factoroperator) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac diff_op -> ('a RatFunc.rfrac * 'a RatFunc.rfrac diff_op list, 'a RatFunc.rfrac diff_op list) MathError.decision` |
| val | [`formalSolutions`](../sig/DIFF_RING.md#val-formalsolutions) | `budget -> 'a AlgClosure.closure * 'a RatFunc.rfrac diff_op * 'a option * int -> ('a AlgClosure.closure * 'a AlgClosure.elt formal_sol list, unit) MathError.decision` |
| val | [`fromDerivation`](../sig/DIFF_RING.md#val-fromderivation) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a -> 'a) -> 'a diff_field` |
| val | [`gcld`](../sig/DIFF_RING.md#val-gcld) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`gcrd`](../sig/DIFF_RING.md#val-gcrd) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`indicialPolynomial`](../sig/DIFF_RING.md#val-indicialpolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac diff_op * 'a option -> 'a vector` |
| val | [`lclm`](../sig/DIFF_RING.md#val-lclm) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`lcrm`](../sig/DIFF_RING.md#val-lcrm) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`leftDivRem`](../sig/DIFF_RING.md#val-leftdivrem) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op` |
| val | [`localDataAt`](../sig/DIFF_RING.md#val-localdataat) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac diff_op * 'a option -> local_data` |
| val | [`opAdd`](../sig/DIFF_RING.md#val-opadd) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`opApply`](../sig/DIFF_RING.md#val-opapply) | `'a diff_field * 'a diff_op * 'a -> 'a` |
| val | [`opDeriv`](../sig/DIFF_RING.md#val-opderiv) | `'a diff_field -> 'a diff_op` |
| val | [`opEqual`](../sig/DIFF_RING.md#val-opequal) | `'a diff_field * 'a diff_op * 'a diff_op -> bool` |
| val | [`opFromCoeffs`](../sig/DIFF_RING.md#val-opfromcoeffs) | `'a diff_field * 'a vector -> 'a diff_op` |
| val | [`opIsZero`](../sig/DIFF_RING.md#val-opiszero) | `'a diff_op -> bool` |
| val | [`opMakeMonic`](../sig/DIFF_RING.md#val-opmakemonic) | `'a diff_field * 'a diff_op -> 'a diff_op` |
| val | [`opMul`](../sig/DIFF_RING.md#val-opmul) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`opNeg`](../sig/DIFF_RING.md#val-opneg) | `'a diff_field * 'a diff_op -> 'a diff_op` |
| val | [`opOne`](../sig/DIFF_RING.md#val-opone) | `'a diff_field -> 'a diff_op` |
| val | [`opOrder`](../sig/DIFF_RING.md#val-oporder) | `'a diff_op -> int` |
| val | [`opSub`](../sig/DIFF_RING.md#val-opsub) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op` |
| val | [`opToCoeffs`](../sig/DIFF_RING.md#val-optocoeffs) | `'a diff_op -> 'a vector` |
| val | [`opZero`](../sig/DIFF_RING.md#val-opzero) | `'a diff_field -> 'a diff_op` |
| val | [`ratFuncDiffField`](../sig/DIFF_RING.md#val-ratfuncdifffield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a RatFunc.rfrac diff_field` |
| val | [`rationalSolutions`](../sig/DIFF_RING.md#val-rationalsolutions) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac diff_op -> ('a RatFunc.rfrac list, unit) MathError.decision` |
| val | [`rightDivRem`](../sig/DIFF_RING.md#val-rightdivrem) | `'a diff_field * 'a diff_op * 'a diff_op -> 'a diff_op * 'a diff_op` |
| val | [`symmetricPower`](../sig/DIFF_RING.md#val-symmetricpower) | `budget -> 'a diff_field * 'a diff_op * int -> ('a diff_op, unit) MathError.decision` |
| val | [`verifyFactorization`](../sig/DIFF_RING.md#val-verifyfactorization) | `'a diff_field * 'a diff_op * 'a * 'a diff_op list -> bool` |

---

<sub>Generated by runedoc from lib/math/commalg/diff\_ring.sml; do not edit.</sub>
