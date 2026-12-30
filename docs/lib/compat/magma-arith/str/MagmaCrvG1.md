# structure MagmaCrvG1

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvG1**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_G1`](../sig/MAGMA_CRV_G1.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

## Synopsis

```sml
structure MagmaCrvG1 :> MAGMA_CRV_G1
```

Magma V2.30 typed Models of Genus One Curves compatibility facade (`H135`).

## Members

What each means is on [`MAGMA_CRV_G1`](../sig/MAGMA_CRV_G1.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`deg2`](../sig/MAGMA_CRV_G1.md#type-deg2) | `{a : 'a, b : 'a, c : 'a, d : 'a, e : 'a}` |
| type | [`deg3`](../sig/MAGMA_CRV_G1.md#type-deg3) | `{a : 'a, a2 : 'a, a3 : 'a, b : 'a, b1 : 'a, b3 : 'a, c : 'a, c1 : 'a, c2 : 'a, m : 'a}` |
| type | [`deg4`](../sig/MAGMA_CRV_G1.md#type-deg4) | `{m1 : 'a vector vector, m2 : 'a vector vector}` |
| type | [`deg5`](../sig/MAGMA_CRV_G1.md#type-deg5) | `{mats : 'a vector vector vector}` |
| type | [`invariants`](../sig/MAGMA_CRV_G1.md#type-invariants) | `{c4 : 'a, c6 : 'a, disc : 'a, j : 'a}` |
| type | [`model`](../sig/MAGMA_CRV_G1.md#type-model) | `'a Genus1Model.model` |
| type | [`red_result`](../sig/MAGMA_CRV_G1.md#type-red_result) | `{invariants : Rational.t invariants, model : Rational.t Genus1Model.model, transform : Rational.t transform}` |
| type | [`transform`](../sig/MAGMA_CRV_G1.md#type-transform) | `{g : 'a vector vector option, scale : 'a, u : 'a vector vector}` |
| val | [`ApplyTransform`](../sig/MAGMA_CRV_G1.md#val-applytransform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a transform * 'a Genus1Model.model -> 'a Genus1Model.model` |
| val | [`Deg2InvariantsIJ`](../sig/MAGMA_CRV_G1.md#val-deg2invariantsij) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg2 -> {disc : 'a, i : 'a, j : 'a}` |
| val | [`Degree`](../sig/MAGMA_CRV_G1.md#val-degree) | `'a Genus1Model.model -> int` |
| val | [`Equations`](../sig/MAGMA_CRV_G1.md#val-equations) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg5 -> 'a vector vector vector` |
| val | [`GenusOneModelDeg2`](../sig/MAGMA_CRV_G1.md#val-genusonemodeldeg2) | `'a * 'a * 'a * 'a * 'a -> 'a Genus1Model.model` |
| val | [`GenusOneModelDeg3`](../sig/MAGMA_CRV_G1.md#val-genusonemodeldeg3) | `'a deg3 -> 'a Genus1Model.model` |
| val | [`GenusOneModelDeg4`](../sig/MAGMA_CRV_G1.md#val-genusonemodeldeg4) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector vector * 'a vector vector -> 'a Genus1Model.model` |
| val | [`GenusOneModelDeg5`](../sig/MAGMA_CRV_G1.md#val-genusonemodeldeg5) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector vector vector -> 'a Genus1Model.model` |
| val | [`GenusOneModelFromEllipticCurve`](../sig/MAGMA_CRV_G1.md#val-genusonemodelfromellipticcurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> int * {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a} -> 'a Genus1Model.model` |
| val | [`Hessian`](../sig/MAGMA_CRV_G1.md#val-hessian) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Genus1Model.model -> 'a Genus1Model.model` |
| val | [`IsEquivalent`](../sig/MAGMA_CRV_G1.md#val-isequivalent) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Genus1Model.model * 'a Genus1Model.model -> bool` |
| val | [`Jacobian`](../sig/MAGMA_CRV_G1.md#val-jacobian) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Genus1Model.model -> {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}` |
| val | [`JacobianQ`](../sig/MAGMA_CRV_G1.md#val-jacobianq) | `Rational.t Genus1Model.model -> Ell.curve_q` |
| val | [`Minimise`](../sig/MAGMA_CRV_G1.md#val-minimise) | `Rational.t Genus1Model.model -> red_result` |
| val | [`MinimiseAndReduce`](../sig/MAGMA_CRV_G1.md#val-minimiseandreduce) | `Rational.t Genus1Model.model -> red_result` |
| val | [`PencilQuartic`](../sig/MAGMA_CRV_G1.md#val-pencilquartic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a deg4 -> 'a deg2` |
| val | [`Reduce`](../sig/MAGMA_CRV_G1.md#val-reduce) | `Rational.t Genus1Model.model -> red_result` |
| val | [`cInvariants`](../sig/MAGMA_CRV_G1.md#val-cinvariants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Genus1Model.model -> 'a invariants` |
| val | [`cInvariantsFF`](../sig/MAGMA_CRV_G1.md#val-cinvariantsff) | `FiniteField.field * FiniteField.elt Genus1Model.model -> FiniteField.elt invariants` |
| val | [`cInvariantsQ`](../sig/MAGMA_CRV_G1.md#val-cinvariantsq) | `Rational.t Genus1Model.model -> Rational.t invariants` |
| val | [`nCovering`](../sig/MAGMA_CRV_G1.md#val-ncovering) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Genus1Model.model * 'a vector -> 'a Ell.point` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell.sml; do not edit.</sub>
