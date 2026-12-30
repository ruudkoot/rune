# structure MagmaRngDiff

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngDiff**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_DIFF`](../sig/MAGMA_RNG_DIFF.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_diff.sml](../../../../../lib/compat/magma/commalg/magma_rng_diff.sml) |

## Synopsis

```sml
structure MagmaRngDiff :> MAGMA_RNG_DIFF
```

Typed Magma V2.30 differential rings and operators facade (`H121`: `RngDiff`),
dispatching directly to [`DiffRing`](../../../math/commalg/str/DiffRing.md).

## Members

What each means is on [`MAGMA_RNG_DIFF`](../sig/MAGMA_RNG_DIFF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`rng_diff`](../sig/MAGMA_RNG_DIFF.md#type-rng_diff) | *a type of its own* |
| type | [`rng_diff_op`](../sig/MAGMA_RNG_DIFF.md#type-rng_diff_op) | *a type of its own* |
| val | [`Adjoint`](../sig/MAGMA_RNG_DIFF.md#val-adjoint) | `'a rng_diff * 'a rng_diff_op -> 'a rng_diff_op` |
| val | [`DifferentialOperator`](../sig/MAGMA_RNG_DIFF.md#val-differentialoperator) | `'a rng_diff * 'a vector -> 'a rng_diff_op` |
| val | [`ExteriorPower`](../sig/MAGMA_RNG_DIFF.md#val-exteriorpower) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision` |
| val | [`Factorisation`](../sig/MAGMA_RNG_DIFF.md#val-factorisation) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac rng_diff_op -> ('a RatFunc.rfrac rng_diff_op list * 'a RatFunc.rfrac, 'a RatFunc.rfrac rng_diff_op list) MathError.decision` |
| val | [`FormalSolutionData`](../sig/MAGMA_RNG_DIFF.md#val-formalsolutiondata) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a AlgClosure.closure * 'a RatFunc.rfrac rng_diff_op * 'a option * int -> ('a AlgClosure.closure * ('a AlgClosure.elt PuiseuxSeries.pser * 'a AlgClosure.elt PuiseuxSeries.pser list) list, unit) MathError.decision` |
| val | [`GreatestCommonRightDivisor`](../sig/MAGMA_RNG_DIFF.md#val-greatestcommonrightdivisor) | `'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op` |
| val | [`IndicialPolynomial`](../sig/MAGMA_RNG_DIFF.md#val-indicialpolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac rng_diff_op * 'a option -> 'a vector` |
| val | [`LeastCommonLeftMultiple`](../sig/MAGMA_RNG_DIFF.md#val-leastcommonleftmultiple) | `'a rng_diff * 'a rng_diff_op * 'a rng_diff_op -> 'a rng_diff_op` |
| val | [`Order`](../sig/MAGMA_RNG_DIFF.md#val-order) | `'a rng_diff_op -> int` |
| val | [`RationalDifferentialField`](../sig/MAGMA_RNG_DIFF.md#val-rationaldifferentialfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a RatFunc.rfrac rng_diff` |
| val | [`RationalSolutions`](../sig/MAGMA_RNG_DIFF.md#val-rationalsolutions) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a RatFunc.rfrac rng_diff_op -> ('a RatFunc.rfrac list, unit) MathError.decision` |
| val | [`SymmetricPower`](../sig/MAGMA_RNG_DIFF.md#val-symmetricpower) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a rng_diff * 'a rng_diff_op * int -> ('a rng_diff_op, unit) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_diff.sml; do not edit.</sub>
