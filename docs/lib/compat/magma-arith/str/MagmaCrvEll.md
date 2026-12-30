# structure MagmaCrvEll

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvEll**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_ELL`](../sig/MAGMA_CRV_ELL.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

## Synopsis

```sml
structure MagmaCrvEll :> MAGMA_CRV_ELL where type curve_c = Ell.curve_c and type curve_padic = Ell.curve_padic
```

Magma V2.30 typed compatibility facades for Elliptic Curves (`H131`),
Elliptic Curves over Finite Fields (`H132`), Elliptic Curves over `Q` and
Number Fields (`H133`), Elliptic Curves over Function Fields (`H134`),
Models of Genus One Curves (`H135`), and Plane Quartics (`H136`).

## Members

What each means is on [`MAGMA_CRV_ELL`](../sig/MAGMA_CRV_ELL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`change`](../sig/MAGMA_CRV_ELL.md#type-change) | `{r : 'a, s : 'a, t : 'a, u : 'a}` |
| type | [`curve_c`](../sig/MAGMA_CRV_ELL.md#type-curve_c) | `Ell.curve_c` |
| type | [`curve_padic`](../sig/MAGMA_CRV_ELL.md#type-curve_padic) | `Ell.curve_padic` |
| type | [`isogeny_map`](../sig/MAGMA_CRV_ELL.md#type-isogeny_map) | `{degree : int, mapX : 'a RatFunc.rfrac, mapY : 'a vector * 'a vector * 'a vector * 'a vector, target : 'a weierstrass}` |
| type | [`point`](../sig/MAGMA_CRV_ELL.md#type-point) | `'a Ell.point` |
| type | [`weierstrass`](../sig/MAGMA_CRV_ELL.md#type-weierstrass) | `{a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}` |
| val | [`Add`](../sig/MAGMA_CRV_ELL.md#val-add) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point * 'a Ell.point -> 'a Ell.point` |
| val | [`ComposeChange`](../sig/MAGMA_CRV_ELL.md#val-composechange) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change * 'a change -> 'a change` |
| val | [`DivisionPolynomial`](../sig/MAGMA_CRV_ELL.md#val-divisionpolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * int -> 'a vector` |
| val | [`EisensteinNumber`](../sig/MAGMA_CRV_ELL.md#val-eisensteinnumber) | `int -> Ell.curve_c * int * bool -> ComplexBall.t` |
| val | [`EllipticCurve`](../sig/MAGMA_CRV_ELL.md#val-ellipticcurve) | `'a * 'a * 'a * 'a * 'a -> 'a weierstrass` |
| val | [`EllipticCurveC`](../sig/MAGMA_CRV_ELL.md#val-ellipticcurvec) | `int -> ComplexBall.t weierstrass -> Ell.curve_c` |
| val | [`EllipticCurveFromjInvariant`](../sig/MAGMA_CRV_ELL.md#val-ellipticcurvefromjinvariant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a -> 'a weierstrass` |
| val | [`EllipticCurvePadic`](../sig/MAGMA_CRV_ELL.md#val-ellipticcurvepadic) | `Padic.field * Padic.t weierstrass * int -> Ell.curve_padic` |
| val | [`EllipticExponentialC`](../sig/MAGMA_CRV_ELL.md#val-ellipticexponentialc) | `int -> Ell.curve_c * ComplexBall.t -> ComplexBall.t Ell.point` |
| val | [`EllipticLogarithmC`](../sig/MAGMA_CRV_ELL.md#val-ellipticlogarithmc) | `int -> Ell.curve_c * ComplexBall.t Ell.point -> ComplexBall.t` |
| val | [`EvaluateIsogeny`](../sig/MAGMA_CRV_ELL.md#val-evaluateisogeny) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a isogeny_map * 'a Ell.point -> 'a Ell.point` |
| val | [`Invariants`](../sig/MAGMA_CRV_ELL.md#val-invariants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass -> {b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a}` |
| val | [`InvertChange`](../sig/MAGMA_CRV_ELL.md#val-invertchange) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change -> 'a change` |
| val | [`IsOnCurve`](../sig/MAGMA_CRV_ELL.md#val-isoncurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point -> bool` |
| val | [`IsogenyFromKernel`](../sig/MAGMA_CRV_ELL.md#val-isogenyfromkernel) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a vector -> 'a isogeny_map` |
| val | [`MultiplicationByMMap`](../sig/MAGMA_CRV_ELL.md#val-multiplicationbymmap) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * int -> 'a vector * 'a vector` |
| val | [`Neg`](../sig/MAGMA_CRV_ELL.md#val-neg) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point -> 'a Ell.point` |
| val | [`Periods`](../sig/MAGMA_CRV_ELL.md#val-periods) | `int -> Ell.curve_c -> {area : RealBall.t, omega1 : ComplexBall.t, omega2 : ComplexBall.t}` |
| val | [`QuasiPeriods`](../sig/MAGMA_CRV_ELL.md#val-quasiperiods) | `int -> Ell.curve_c -> ComplexBall.t * ComplexBall.t` |
| val | [`ScalarMul`](../sig/MAGMA_CRV_ELL.md#val-scalarmul) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point * IntInf.int -> 'a Ell.point` |
| val | [`ShortWeierstrass`](../sig/MAGMA_CRV_ELL.md#val-shortweierstrass) | `'a * 'a * 'a -> 'a weierstrass` |
| val | [`Sub`](../sig/MAGMA_CRV_ELL.md#val-sub) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point * 'a Ell.point -> 'a Ell.point` |
| val | [`TransformPoint`](../sig/MAGMA_CRV_ELL.md#val-transformpoint) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Ell.point * 'a change -> 'a Ell.point` |
| val | [`TransformPointInv`](../sig/MAGMA_CRV_ELL.md#val-transformpointinv) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Ell.point * 'a change -> 'a Ell.point` |
| val | [`WeierstrassChange`](../sig/MAGMA_CRV_ELL.md#val-weierstrasschange) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a change -> 'a weierstrass` |
| val | [`WeierstrassP`](../sig/MAGMA_CRV_ELL.md#val-weierstrassp) | `int -> Ell.curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t` |
| val | [`WeierstrassSigma`](../sig/MAGMA_CRV_ELL.md#val-weierstrasssigma) | `int -> Ell.curve_c * ComplexBall.t -> ComplexBall.t` |
| val | [`WeierstrassZeta`](../sig/MAGMA_CRV_ELL.md#val-weierstrasszeta) | `int -> Ell.curve_c * ComplexBall.t -> ComplexBall.t` |
| val | [`WeilPairing`](../sig/MAGMA_CRV_ELL.md#val-weilpairing) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a weierstrass * 'a Ell.point * 'a Ell.point * IntInf.int -> 'a` |
| val | [`jInvariantC`](../sig/MAGMA_CRV_ELL.md#val-jinvariantc) | `int -> ComplexBall.t -> ComplexBall.t` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell.sml; do not edit.</sub>
