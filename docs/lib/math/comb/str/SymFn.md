# structure SymFn

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SymFn**

|  |  |
| --- | --- |
| Signature | [`SYM_FN`](../sig/SYM_FN.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/math/comb/sym\_fn.sml](../../../../../lib/math/comb/sym_fn.sml) |

## Synopsis

```sml
structure SymFn :> SYM_FN
```

## Members

What each means is on [`SYM_FN`](../sig/SYM_FN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`basis`](../sig/SYM_FN.md#type-basis) | `Schur` &#124; `Elem` &#124; `Homog` &#124; `Power` &#124; `Mono` |
| type | [`partition`](../sig/SYM_FN.md#type-partition) | `int list` |
| type | [`t`](../sig/SYM_FN.md#type-t) | *a type of its own* |
| val | [`add`](../sig/SYM_FN.md#val-add) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> 'a t` |
| val | [`basisElem`](../sig/SYM_FN.md#val-basiselem) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> basis * partition -> 'a t` |
| val | [`basisOf`](../sig/SYM_FN.md#val-basisof) | `'a t -> basis` |
| val | [`characterValue`](../sig/SYM_FN.md#val-charactervalue) | `partition * partition -> IntInf.int` |
| val | [`coeff`](../sig/SYM_FN.md#val-coeff) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * partition -> 'a` |
| val | [`const`](../sig/SYM_FN.md#val-const) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> basis * 'a -> 'a t` |
| val | [`degree`](../sig/SYM_FN.md#val-degree) | `'a t -> int` |
| val | [`equal`](../sig/SYM_FN.md#val-equal) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> bool` |
| val | [`evalPolynomial`](../sig/SYM_FN.md#val-evalpolynomial) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * {vars : string vector} -> 'a MPoly.mpoly` |
| val | [`frobeniusChar`](../sig/SYM_FN.md#val-frobeniuschar) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int * (partition -> 'a) -> 'a t` |
| val | [`fromTerms`](../sig/SYM_FN.md#val-fromterms) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> basis * (partition * 'a) list -> 'a t` |
| val | [`innerProduct`](../sig/SYM_FN.md#val-innerproduct) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> 'a` |
| val | [`isHomogeneous`](../sig/SYM_FN.md#val-ishomogeneous) | `'a t -> bool` |
| val | [`isZero`](../sig/SYM_FN.md#val-iszero) | `'a t -> bool` |
| val | [`kostka`](../sig/SYM_FN.md#val-kostka) | `partition * partition -> IntInf.int` |
| val | [`lrCoeff`](../sig/SYM_FN.md#val-lrcoeff) | `partition * partition * partition -> IntInf.int` |
| val | [`mul`](../sig/SYM_FN.md#val-mul) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> 'a t` |
| val | [`neg`](../sig/SYM_FN.md#val-neg) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`omega`](../sig/SYM_FN.md#val-omega) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`one`](../sig/SYM_FN.md#val-one) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> basis -> 'a t` |
| val | [`plethysm`](../sig/SYM_FN.md#val-plethysm) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> 'a t` |
| val | [`pow`](../sig/SYM_FN.md#val-pow) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * int -> 'a t` |
| val | [`scale`](../sig/SYM_FN.md#val-scale) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a * 'a t -> 'a t` |
| val | [`skewSchur`](../sig/SYM_FN.md#val-skewschur) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> partition * partition -> 'a t` |
| val | [`sub`](../sig/SYM_FN.md#val-sub) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t * 'a t -> 'a t` |
| val | [`toBasis`](../sig/SYM_FN.md#val-tobasis) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> basis -> 'a t -> 'a t` |
| val | [`toElem`](../sig/SYM_FN.md#val-toelem) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`toHomog`](../sig/SYM_FN.md#val-tohomog) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`toMono`](../sig/SYM_FN.md#val-tomono) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`toPower`](../sig/SYM_FN.md#val-topower) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`toSchur`](../sig/SYM_FN.md#val-toschur) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> 'a t` |
| val | [`toString`](../sig/SYM_FN.md#val-tostring) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a t -> string` |
| val | [`toTerms`](../sig/SYM_FN.md#val-toterms) | `'a t -> (partition * 'a) list` |
| val | [`zCentralizer`](../sig/SYM_FN.md#val-zcentralizer) | `partition -> IntInf.int` |
| val | [`zero`](../sig/SYM_FN.md#val-zero) | `basis -> 'a t` |

---

<sub>Generated by runedoc from lib/math/comb/sym\_fn.sml; do not edit.</sub>
