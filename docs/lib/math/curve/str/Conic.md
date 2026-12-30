# structure Conic

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Conic**

|  |  |
| --- | --- |
| Signature | [`CONIC`](../sig/CONIC.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/math/curve/conic.sml](../../../../../lib/math/curve/conic.sml) |

## Synopsis

```sml
structure Conic :> CONIC
```

## Members

What each means is on [`CONIC`](../sig/CONIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bad_primes_nf`](../sig/CONIC.md#type-bad_primes_nf) | `{finitePrimes : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list, realPlaces : int list}` |
| type | [`bad_primes_q`](../sig/CONIC.md#type-bad_primes_q) | `{atInfinity : bool, finitePrimes : IntInf.int list}` |
| type | [`conic`](../sig/CONIC.md#type-conic) | `{a : 'a, b : 'a, c : 'a, d : 'a, e : 'a, f : 'a}` |
| type | [`legendre_model`](../sig/CONIC.md#type-legendre_model) | `{a : 'a, b : 'a, c : 'a, fromConic : 'a vector vector, toConic : 'a vector vector}` |
| type | [`parametrization`](../sig/CONIC.md#type-parametrization) | `{baseParam : 'a * 'a, basePoint : 'a point, invS : 'a point, invT : 'a point, xPoly : 'a point, yPoly : 'a point, zPoly : 'a point}` |
| type | [`point`](../sig/CONIC.md#type-point) | `'a * 'a * 'a` |
| type | [`quat_algebra`](../sig/CONIC.md#type-quat_algebra) | `{a : 'a, b : 'a}` |
| val | [`applyParam`](../sig/CONIC.md#val-applyparam) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a parametrization * ('a * 'a) -> 'a point` |
| val | [`badPrimesNf`](../sig/CONIC.md#val-badprimesnf) | `Nf.t * Nf.elt conic -> bad_primes_nf` |
| val | [`badPrimesQ`](../sig/CONIC.md#val-badprimesq) | `Rational.t conic -> bad_primes_q` |
| val | [`discriminant`](../sig/CONIC.md#val-discriminant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a` |
| val | [`eval`](../sig/CONIC.md#val-eval) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> 'a` |
| val | [`fromDiagonal`](../sig/CONIC.md#val-fromdiagonal) | `'a * 'a * 'a * 'a -> 'a conic` |
| val | [`hasRationalPointFf`](../sig/CONIC.md#val-hasrationalpointff) | `FiniteField.field * FiniteField.elt conic -> bool` |
| val | [`hasRationalPointFunFf`](../sig/CONIC.md#val-hasrationalpointfunff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool` |
| val | [`hasRationalPointNf`](../sig/CONIC.md#val-hasrationalpointnf) | `Nf.t * Nf.elt conic -> bool` |
| val | [`hasRationalPointQ`](../sig/CONIC.md#val-hasrationalpointq) | `Rational.t conic -> bool` |
| val | [`invertParam`](../sig/CONIC.md#val-invertparam) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a parametrization * 'a point -> 'a * 'a` |
| val | [`isNonsingular`](../sig/CONIC.md#val-isnonsingular) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> bool` |
| val | [`isOnConic`](../sig/CONIC.md#val-isonconic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> bool` |
| val | [`legendreModel`](../sig/CONIC.md#val-legendremodel) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a legendre_model` |
| val | [`make`](../sig/CONIC.md#val-make) | `'a * 'a * 'a * 'a * 'a * 'a -> 'a conic` |
| val | [`parametrization`](../sig/CONIC.md#val-parametrization) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a point -> 'a parametrization` |
| val | [`pointsEqual`](../sig/CONIC.md#val-pointsequal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a point * 'a point -> bool` |
| val | [`quaternionAlgebra`](../sig/CONIC.md#val-quaternionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic -> 'a quat_algebra` |
| val | [`rationalPointFf`](../sig/CONIC.md#val-rationalpointff) | `FiniteField.field * FiniteField.elt conic -> FiniteField.elt point` |
| val | [`rationalPointFunFf`](../sig/CONIC.md#val-rationalpointfunff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> FiniteField.elt RatFunField.uni_elt point option` |
| val | [`rationalPointFunQ`](../sig/CONIC.md#val-rationalpointfunq) | `Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic -> Rational.t RatFunField.uni_elt point option` |
| val | [`rationalPointNf`](../sig/CONIC.md#val-rationalpointnf) | `Nf.t * Nf.elt conic -> Nf.elt point option` |
| val | [`rationalPointQ`](../sig/CONIC.md#val-rationalpointq) | `Rational.t conic -> Rational.t point option` |
| val | [`transform`](../sig/CONIC.md#val-transform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a conic * 'a vector vector -> 'a conic` |

---

<sub>Generated by runedoc from lib/math/curve/conic.sml; do not edit.</sub>
