# structure PolarSpace

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PolarSpace**

|  |  |
| --- | --- |
| Signature | [`POLAR_SPACE`](../sig/POLAR_SPACE.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/linalg/polar\_space.sml](../../../../../lib/math/linalg/polar_space.sml) |

## Synopsis

```sml
structure PolarSpace :> POLAR_SPACE
```

Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary
exact fields `'a RingCtx.field_ctx`, including characteristic-2 quadratic
forms, Arf invariants, Witt decompositions, standard-form transforms, and
isometry tests (Magma V2.30 Chapter `H30`).

## Members

What each means is on [`POLAR_SPACE`](../sig/POLAR_SPACE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`form_kind`](../sig/POLAR_SPACE.md#type-form_kind) | `Symplectic` &#124; `Unitary` &#124; `OrthogonalSym` &#124; `OrthogonalQuad` |
| datatype | [`orth_type`](../sig/POLAR_SPACE.md#type-orth_type) | `Plus` &#124; `Minus` &#124; `Zero` |
| type | [`t`](../sig/POLAR_SPACE.md#type-t) | *a type of its own* |
| type | [`witt_decomp`](../sig/POLAR_SPACE.md#type-witt_decomp) | `{anisotropic : 'a vector vector, hyperbolicPairs : ('a vector * 'a vector) list, radical : 'a vector vector}` |
| val | [`arfInvariantOpt`](../sig/POLAR_SPACE.md#val-arfinvariantopt) | `'a t -> int option` |
| val | [`bilinearRadical`](../sig/POLAR_SPACE.md#val-bilinearradical) | `'a t -> 'a VecSpace.t` |
| val | [`dimension`](../sig/POLAR_SPACE.md#val-dimension) | `'a t -> int` |
| val | [`evalBilinear`](../sig/POLAR_SPACE.md#val-evalbilinear) | `'a t * 'a vector * 'a vector -> 'a` |
| val | [`evalQuad`](../sig/POLAR_SPACE.md#val-evalquad) | `'a t * 'a vector -> 'a` |
| val | [`field`](../sig/POLAR_SPACE.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`formType`](../sig/POLAR_SPACE.md#val-formtype) | `'a t -> orth_type` |
| val | [`gramMatrix`](../sig/POLAR_SPACE.md#val-grammatrix) | `'a t -> 'a vector vector` |
| val | [`hyperbolicBasis`](../sig/POLAR_SPACE.md#val-hyperbolicbasis) | `'a t -> ('a vector * 'a vector) list` |
| val | [`isIsometry`](../sig/POLAR_SPACE.md#val-isisometry) | `'a t * 'a vector vector -> bool` |
| val | [`isIsometryBetween`](../sig/POLAR_SPACE.md#val-isisometrybetween) | `'a t * 'a t * 'a vector vector -> bool` |
| val | [`isIsotropic`](../sig/POLAR_SPACE.md#val-isisotropic) | `'a t -> bool` |
| val | [`isIsotropicVec`](../sig/POLAR_SPACE.md#val-isisotropicvec) | `'a t * 'a vector -> bool` |
| val | [`isNondegenerate`](../sig/POLAR_SPACE.md#val-isnondegenerate) | `'a t -> bool` |
| val | [`isSingular`](../sig/POLAR_SPACE.md#val-issingular) | `'a t -> bool` |
| val | [`isSingularVec`](../sig/POLAR_SPACE.md#val-issingularvec) | `'a t * 'a vector -> bool` |
| val | [`isTotallyIsotropic`](../sig/POLAR_SPACE.md#val-istotallyisotropic) | `'a t * 'a VecSpace.t -> bool` |
| val | [`isTotallySingular`](../sig/POLAR_SPACE.md#val-istotallysingular) | `'a t * 'a VecSpace.t -> bool` |
| val | [`kind`](../sig/POLAR_SPACE.md#val-kind) | `'a t -> form_kind` |
| val | [`maximalTotallyIsotropic`](../sig/POLAR_SPACE.md#val-maximaltotallyisotropic) | `'a t -> 'a VecSpace.t` |
| val | [`orthComplement`](../sig/POLAR_SPACE.md#val-orthcomplement) | `'a t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`orthogonalQuad`](../sig/POLAR_SPACE.md#val-orthogonalquad) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a t` |
| val | [`orthogonalQuadFinite`](../sig/POLAR_SPACE.md#val-orthogonalquadfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a t` |
| val | [`orthogonalRat`](../sig/POLAR_SPACE.md#val-orthogonalrat) | `RatMat.t -> Rational.t t` |
| val | [`orthogonalSym`](../sig/POLAR_SPACE.md#val-orthogonalsym) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a t` |
| val | [`orthogonalSymFinite`](../sig/POLAR_SPACE.md#val-orthogonalsymfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a t` |
| val | [`quadMatrix`](../sig/POLAR_SPACE.md#val-quadmatrix) | `'a t -> 'a vector vector` |
| val | [`radical`](../sig/POLAR_SPACE.md#val-radical) | `'a t -> 'a VecSpace.t` |
| val | [`symplectic`](../sig/POLAR_SPACE.md#val-symplectic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a t` |
| val | [`symplecticFinite`](../sig/POLAR_SPACE.md#val-symplecticfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a t` |
| val | [`transformForm`](../sig/POLAR_SPACE.md#val-transformform) | `'a t -> {formTypeOpt : orth_type option, standardForm : 'a vector vector, transform : 'a vector vector}` |
| val | [`unitary`](../sig/POLAR_SPACE.md#val-unitary) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a -> 'a) * 'a vector vector -> 'a t` |
| val | [`unitaryFinite`](../sig/POLAR_SPACE.md#val-unitaryfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a t` |
| val | [`wittDecomposition`](../sig/POLAR_SPACE.md#val-wittdecomposition) | `'a t -> 'a witt_decomp` |
| val | [`wittIndex`](../sig/POLAR_SPACE.md#val-wittindex) | `'a t -> int` |

---

<sub>Generated by runedoc from lib/math/linalg/polar\_space.sml; do not edit.</sub>
