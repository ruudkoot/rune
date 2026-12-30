# structure MagmaCrvCon

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvCon**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_CON`](../sig/MAGMA_CRV_CON.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../../lib/compat/magma/arith/magma_quat_conic.sml) |

## Synopsis

```sml
structure MagmaCrvCon :> MAGMA_CRV_CON
```

Magma V2.30 typed Rational Curves and Conics compatibility facade (`H130`).

## Members

What each means is on [`MAGMA_CRV_CON`](../sig/MAGMA_CRV_CON.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bad_primes_nf`](../sig/MAGMA_CRV_CON.md#type-bad_primes_nf) | `{finitePrimes : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list, realPlaces : int list}` |
| type | [`bad_primes_q`](../sig/MAGMA_CRV_CON.md#type-bad_primes_q) | `{atInfinity : bool, finitePrimes : IntInf.int list}` |
| type | [`conic`](../sig/MAGMA_CRV_CON.md#type-conic) | `{a : 'a, b : 'a, c : 'a, d : 'a, e : 'a, f : 'a}` |
| type | [`legendre_model`](../sig/MAGMA_CRV_CON.md#type-legendre_model) | `{a : 'a, b : 'a, c : 'a, fromConic : 'a vector vector, toConic : 'a vector vector}` |
| type | [`parametrization`](../sig/MAGMA_CRV_CON.md#type-parametrization) | `{baseParam : 'a * 'a, basePoint : 'a point, invS : 'a point, invT : 'a point, xPoly : 'a point, yPoly : 'a point, zPoly : 'a point}` |
| type | [`point`](../sig/MAGMA_CRV_CON.md#type-point) | `'a * 'a * 'a` |
| type | [`quat_algebra`](../sig/MAGMA_CRV_CON.md#type-quat_algebra) | `{a : 'a, b : 'a}` |
| val | [`ApplyParametrization`](../sig/MAGMA_CRV_CON.md#val-applyparametrization) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a parametrization * ('a * 'a) -> 'a point` |
| val | [`BadPrimes`](../sig/MAGMA_CRV_CON.md#val-badprimes) | `Rational.t conic -> bad_primes_q` |
| val | [`BadPrimesNf`](../sig/MAGMA_CRV_CON.md#val-badprimesnf) | `Nf.t * Nf.elt conic -> bad_primes_nf` |
| val | [`Conic`](../sig/MAGMA_CRV_CON.md#val-conic) | `'a * 'a * 'a * 'a * 'a * 'a -> 'a conic` |
| val | [`DiagonalConic`](../sig/MAGMA_CRV_CON.md#val-diagonalconic) | `'a * 'a * 'a * 'a -> 'a conic` |
| val | [`Discriminant`](../sig/MAGMA_CRV_CON.md#val-discriminant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a` |
| val | [`Eval`](../sig/MAGMA_CRV_CON.md#val-eval) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> 'a` |
| val | [`HasRationalPoint`](../sig/MAGMA_CRV_CON.md#val-hasrationalpoint) | `Rational.t conic -> bool` |
| val | [`HasRationalPointFF`](../sig/MAGMA_CRV_CON.md#val-hasrationalpointff) | `FiniteField.field * FiniteField.elt conic -> bool` |
| val | [`HasRationalPointFunFF`](../sig/MAGMA_CRV_CON.md#val-hasrationalpointfunff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool` |
| val | [`HasRationalPointNf`](../sig/MAGMA_CRV_CON.md#val-hasrationalpointnf) | `Nf.t * Nf.elt conic -> bool` |
| val | [`InvertParametrization`](../sig/MAGMA_CRV_CON.md#val-invertparametrization) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a parametrization * 'a point -> 'a * 'a` |
| val | [`IsNonsingular`](../sig/MAGMA_CRV_CON.md#val-isnonsingular) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> bool` |
| val | [`IsOnConic`](../sig/MAGMA_CRV_CON.md#val-isonconic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> bool` |
| val | [`LegendrePolynomial`](../sig/MAGMA_CRV_CON.md#val-legendrepolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a legendre_model` |
| val | [`Parametrization`](../sig/MAGMA_CRV_CON.md#val-parametrization) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> 'a parametrization` |
| val | [`PointsEqual`](../sig/MAGMA_CRV_CON.md#val-pointsequal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a point -> bool` |
| val | [`QuaternionAlgebra`](../sig/MAGMA_CRV_CON.md#val-quaternionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a quat_algebra` |
| val | [`RationalPoint`](../sig/MAGMA_CRV_CON.md#val-rationalpoint) | `Rational.t conic -> Rational.t point option` |
| val | [`RationalPointFF`](../sig/MAGMA_CRV_CON.md#val-rationalpointff) | `FiniteField.field * FiniteField.elt conic -> FiniteField.elt point` |
| val | [`RationalPointFunFF`](../sig/MAGMA_CRV_CON.md#val-rationalpointfunff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> FiniteField.elt RatFunField.uni_elt point option` |
| val | [`RationalPointFunQ`](../sig/MAGMA_CRV_CON.md#val-rationalpointfunq) | `Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic -> Rational.t RatFunField.uni_elt point option` |
| val | [`RationalPointNf`](../sig/MAGMA_CRV_CON.md#val-rationalpointnf) | `Nf.t * Nf.elt conic -> Nf.elt point option` |
| val | [`Transform`](../sig/MAGMA_CRV_CON.md#val-transform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a vector vector -> 'a conic` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_quat\_conic.sml; do not edit.</sub>
