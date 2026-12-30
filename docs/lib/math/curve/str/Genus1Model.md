# structure Genus1Model

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Genus1Model**

|  |  |
| --- | --- |
| Signature | [`GENUS1_MODEL`](../sig/GENUS1_MODEL.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/math/curve/genus1\_model.sml](../../../../../lib/math/curve/genus1_model.sml) |

## Synopsis

```sml
structure Genus1Model :> GENUS1_MODEL
```

## Members

What each means is on [`GENUS1_MODEL`](../sig/GENUS1_MODEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`deg2`](../sig/GENUS1_MODEL.md#type-deg2) | `{a : 'a, b : 'a, c : 'a, d : 'a, e : 'a}` |
| type | [`deg3`](../sig/GENUS1_MODEL.md#type-deg3) | `{a : 'a, a2 : 'a, a3 : 'a, b : 'a, b1 : 'a, b3 : 'a, c : 'a, c1 : 'a, c2 : 'a, m : 'a}` |
| type | [`deg4`](../sig/GENUS1_MODEL.md#type-deg4) | `{m1 : 'a vector vector, m2 : 'a vector vector}` |
| type | [`deg5`](../sig/GENUS1_MODEL.md#type-deg5) | `{mats : 'a vector vector vector}` |
| type | [`invariants`](../sig/GENUS1_MODEL.md#type-invariants) | `{c4 : 'a, c6 : 'a, disc : 'a, j : 'a}` |
| datatype | [`model`](../sig/GENUS1_MODEL.md#type-model) | `Deg2` &#124; `Deg3` &#124; `Deg4` &#124; `Deg5` |
| type | [`red_result`](../sig/GENUS1_MODEL.md#type-red_result) | `{invariants : Rational.t invariants, model : Rational.t model, transform : Rational.t transform}` |
| type | [`transform`](../sig/GENUS1_MODEL.md#type-transform) | `{g : 'a vector vector option, scale : 'a, u : 'a vector vector}` |
| val | [`applyTransform`](../sig/GENUS1_MODEL.md#val-applytransform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a transform * 'a model -> 'a model` |
| val | [`cInvariants`](../sig/GENUS1_MODEL.md#val-cinvariants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a model -> 'a invariants` |
| val | [`cInvariantsFf`](../sig/GENUS1_MODEL.md#val-cinvariantsff) | `FiniteField.field * FiniteField.elt model -> FiniteField.elt invariants` |
| val | [`cInvariantsQ`](../sig/GENUS1_MODEL.md#val-cinvariantsq) | `Rational.t model -> Rational.t invariants` |
| val | [`degree`](../sig/GENUS1_MODEL.md#val-degree) | `'a model -> int` |
| val | [`fromEllipticCurve`](../sig/GENUS1_MODEL.md#val-fromellipticcurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> int * {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a} -> 'a model` |
| val | [`hessian`](../sig/GENUS1_MODEL.md#val-hessian) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a model -> 'a model` |
| val | [`invariantsDeg2IJ`](../sig/GENUS1_MODEL.md#val-invariantsdeg2ij) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg2 -> {disc : 'a, i : 'a, j : 'a}` |
| val | [`isEquivalent`](../sig/GENUS1_MODEL.md#val-isequivalent) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a model * 'a model -> bool` |
| val | [`jacobian`](../sig/GENUS1_MODEL.md#val-jacobian) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a model -> {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}` |
| val | [`jacobianQ`](../sig/GENUS1_MODEL.md#val-jacobianq) | `Rational.t model -> Ell.curve_q` |
| val | [`makeDeg2`](../sig/GENUS1_MODEL.md#val-makedeg2) | `'a * 'a * 'a * 'a * 'a -> 'a model` |
| val | [`makeDeg3`](../sig/GENUS1_MODEL.md#val-makedeg3) | `'a deg3 -> 'a model` |
| val | [`makeDeg4`](../sig/GENUS1_MODEL.md#val-makedeg4) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector vector * 'a vector vector -> 'a model` |
| val | [`makeDeg5`](../sig/GENUS1_MODEL.md#val-makedeg5) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector vector vector -> 'a model` |
| val | [`minimise`](../sig/GENUS1_MODEL.md#val-minimise) | `Rational.t model -> red_result` |
| val | [`minimiseAndReduce`](../sig/GENUS1_MODEL.md#val-minimiseandreduce) | `Rational.t model -> red_result` |
| val | [`nCovering`](../sig/GENUS1_MODEL.md#val-ncovering) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a model * 'a vector -> 'a Ell.point` |
| val | [`pencilQuartic`](../sig/GENUS1_MODEL.md#val-pencilquartic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg4 -> 'a deg2` |
| val | [`pfaffians`](../sig/GENUS1_MODEL.md#val-pfaffians) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg5 -> 'a vector vector vector` |
| val | [`reduce`](../sig/GENUS1_MODEL.md#val-reduce) | `Rational.t model -> red_result` |

---

<sub>Generated by runedoc from lib/math/curve/genus1\_model.sml; do not edit.</sub>
