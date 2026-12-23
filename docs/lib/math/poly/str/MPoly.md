# structure MPoly

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **MPoly**

|  |  |
| --- | --- |
| Signature | [`MPOLY_CTX`](../sig/MPOLY_CTX.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/math/poly/mpoly.sml](../../../../../lib/math/poly/mpoly.sml) |

## Synopsis

```sml
structure MPoly :> MPOLY_CTX
```

## Members

What each means is on [`MPOLY_CTX`](../sig/MPOLY_CTX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`mono`](../sig/MPOLY_CTX.md#type-mono) | `int vector` |
| type | [`mpoly`](../sig/MPOLY_CTX.md#type-mpoly) | *a type of its own* |
| type | [`ring_spec`](../sig/MPOLY_CTX.md#type-ring_spec) | `{vars : string vector}` |
| val | [`add`](../sig/MPOLY_CTX.md#val-add) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * 'a mpoly -> 'a mpoly` |
| val | [`const`](../sig/MPOLY_CTX.md#val-const) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> ring_spec * 'a -> 'a mpoly` |
| val | [`deriv`](../sig/MPOLY_CTX.md#val-deriv) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * int -> 'a mpoly` |
| val | [`diffOp`](../sig/MPOLY_CTX.md#val-diffop) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> {derivs : 'a mpoly vector, expr : 'a mpoly, order : int} -> 'a mpoly` |
| val | [`eval`](../sig/MPOLY_CTX.md#val-eval) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * 'a vector -> 'a` |
| val | [`factorIntMPoly`](../sig/MPOLY_CTX.md#val-factorintmpoly) | `IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list` |
| val | [`fromTerms`](../sig/MPOLY_CTX.md#val-fromterms) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> ring_spec * ('a * mono) list -> 'a mpoly` |
| val | [`mul`](../sig/MPOLY_CTX.md#val-mul) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * 'a mpoly -> 'a mpoly` |
| val | [`sub`](../sig/MPOLY_CTX.md#val-sub) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * 'a mpoly -> 'a mpoly` |
| val | [`substVec`](../sig/MPOLY_CTX.md#val-substvec) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mpoly * mono * 'a mpoly vector -> 'a mpoly` |
| val | [`toTerms`](../sig/MPOLY_CTX.md#val-toterms) | `'a mpoly -> ('a * mono) list` |
| val | [`var`](../sig/MPOLY_CTX.md#val-var) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> ring_spec * int -> 'a mpoly` |
| val | [`variables`](../sig/MPOLY_CTX.md#val-variables) | `'a mpoly -> string list` |
| val | [`zero`](../sig/MPOLY_CTX.md#val-zero) | `ring_spec -> 'a mpoly` |

---

<sub>Generated by runedoc from lib/math/poly/mpoly.sml; do not edit.</sub>
