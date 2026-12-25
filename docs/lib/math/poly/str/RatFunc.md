# structure RatFunc

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **RatFunc**

|  |  |
| --- | --- |
| Signature | [`RAT_FUNC_CTX`](../sig/RAT_FUNC_CTX.md) |
| Status | required |
| Members | 14 |
| Tests | not listed |
| Source | [lib/math/poly/rat\_func.sml](../../../../../lib/math/poly/rat_func.sml) |

## Synopsis

```sml
structure RatFunc :> RAT_FUNC_CTX
```

## Members

What each means is on [`RAT_FUNC_CTX`](../sig/RAT_FUNC_CTX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`rfrac`](../sig/RAT_FUNC_CTX.md#type-rfrac) | *a type of its own* |
| val | [`add`](../sig/RAT_FUNC_CTX.md#val-add) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac * 'a rfrac -> 'a rfrac` |
| val | [`bestApprPade`](../sig/RAT_FUNC_CTX.md#val-bestapprpade) | `{denDeg : int, numDeg : int, series : Rational.t vector} -> RatPoly.t * RatPoly.t` |
| val | [`denominator`](../sig/RAT_FUNC_CTX.md#val-denominator) | `'a rfrac -> 'a vector` |
| val | [`deriv`](../sig/RAT_FUNC_CTX.md#val-deriv) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac -> 'a rfrac` |
| val | [`divF`](../sig/RAT_FUNC_CTX.md#val-divf) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac * 'a rfrac -> 'a rfrac` |
| val | [`eval`](../sig/RAT_FUNC_CTX.md#val-eval) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac * 'a -> 'a` |
| val | [`fieldCtx`](../sig/RAT_FUNC_CTX.md#val-fieldctx) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {divF : 'a rfrac * 'a rfrac -> 'a rfrac, fromRational : Rational.t -> 'a rfrac, inv : 'a rfrac -> 'a rfrac, ring : {add : 'a rfrac * 'a rfrac -> 'a rfrac, characteristic : IntInf.int, compare : 'a rfrac * 'a rfrac -> order, equal : 'a rfrac * 'a rfrac -> bool, fromInt : IntInf.int -> 'a rfrac, invOpt : 'a rfrac -> 'a rfrac option, isCommutative : bool, isZero : 'a rfrac -> bool, mul : 'a rfrac * 'a rfrac -> 'a rfrac, name : string, neg : 'a rfrac -> 'a rfrac, one : 'a rfrac, sub : 'a rfrac * 'a rfrac -> 'a rfrac, toString : 'a rfrac -> string, zero : 'a rfrac}}` |
| val | [`inv`](../sig/RAT_FUNC_CTX.md#val-inv) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac -> 'a rfrac` |
| val | [`make`](../sig/RAT_FUNC_CTX.md#val-make) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a vector -> 'a rfrac` |
| val | [`mul`](../sig/RAT_FUNC_CTX.md#val-mul) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac * 'a rfrac -> 'a rfrac` |
| val | [`neg`](../sig/RAT_FUNC_CTX.md#val-neg) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac -> 'a rfrac` |
| val | [`numerator`](../sig/RAT_FUNC_CTX.md#val-numerator) | `'a rfrac -> 'a vector` |
| val | [`sub`](../sig/RAT_FUNC_CTX.md#val-sub) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a rfrac * 'a rfrac -> 'a rfrac` |

---

<sub>Generated by runedoc from lib/math/poly/rat\_func.sml; do not edit.</sub>
