# structure MagmaFldForms

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldForms**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_FORMS`](../sig/MAGMA_FLD_FORMS.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

## Synopsis

```sml
structure MagmaFldForms :> MAGMA_FLD_FORMS where type 'a space = 'a PolarSpace.t
```

Magma V2.30 typed Polar Spaces compatibility facade (`H30`).

## Members

What each means is on [`MAGMA_FLD_FORMS`](../sig/MAGMA_FLD_FORMS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`form_kind`](../sig/MAGMA_FLD_FORMS.md#type-form_kind) | `PolarSpace.form_kind` |
| type | [`orth_type`](../sig/MAGMA_FLD_FORMS.md#type-orth_type) | `PolarSpace.orth_type` |
| type | [`space`](../sig/MAGMA_FLD_FORMS.md#type-space) | `'a PolarSpace.t` |
| type | [`witt_decomp`](../sig/MAGMA_FLD_FORMS.md#type-witt_decomp) | `{anisotropic : 'a vector vector, hyperbolicPairs : ('a vector * 'a vector) list, radical : 'a vector vector}` |
| val | [`ArfInvariant`](../sig/MAGMA_FLD_FORMS.md#val-arfinvariant) | `'a PolarSpace.t -> int option` |
| val | [`BaseField`](../sig/MAGMA_FLD_FORMS.md#val-basefield) | `'a PolarSpace.t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`BilinearRadical`](../sig/MAGMA_FLD_FORMS.md#val-bilinearradical) | `'a PolarSpace.t -> 'a VecSpace.t` |
| val | [`Dimension`](../sig/MAGMA_FLD_FORMS.md#val-dimension) | `'a PolarSpace.t -> int` |
| val | [`EvalBilinear`](../sig/MAGMA_FLD_FORMS.md#val-evalbilinear) | `'a PolarSpace.t * 'a vector * 'a vector -> 'a` |
| val | [`EvalQuadratic`](../sig/MAGMA_FLD_FORMS.md#val-evalquadratic) | `'a PolarSpace.t * 'a vector -> 'a` |
| val | [`FormType`](../sig/MAGMA_FLD_FORMS.md#val-formtype) | `'a PolarSpace.t -> PolarSpace.orth_type` |
| val | [`GramMatrix`](../sig/MAGMA_FLD_FORMS.md#val-grammatrix) | `'a PolarSpace.t -> 'a vector vector` |
| val | [`HyperbolicBasis`](../sig/MAGMA_FLD_FORMS.md#val-hyperbolicbasis) | `'a PolarSpace.t -> ('a vector * 'a vector) list` |
| val | [`HyperbolicSplitting`](../sig/MAGMA_FLD_FORMS.md#val-hyperbolicsplitting) | `'a PolarSpace.t -> 'a witt_decomp` |
| val | [`IsIsometry`](../sig/MAGMA_FLD_FORMS.md#val-isisometry) | `'a PolarSpace.t * 'a vector vector -> bool` |
| val | [`IsIsometryBetween`](../sig/MAGMA_FLD_FORMS.md#val-isisometrybetween) | `'a PolarSpace.t * 'a PolarSpace.t * 'a vector vector -> bool` |
| val | [`IsIsotropic`](../sig/MAGMA_FLD_FORMS.md#val-isisotropic) | `'a PolarSpace.t -> bool` |
| val | [`IsIsotropicVector`](../sig/MAGMA_FLD_FORMS.md#val-isisotropicvector) | `'a PolarSpace.t * 'a vector -> bool` |
| val | [`IsNondegenerate`](../sig/MAGMA_FLD_FORMS.md#val-isnondegenerate) | `'a PolarSpace.t -> bool` |
| val | [`IsSingular`](../sig/MAGMA_FLD_FORMS.md#val-issingular) | `'a PolarSpace.t -> bool` |
| val | [`IsSingularVector`](../sig/MAGMA_FLD_FORMS.md#val-issingularvector) | `'a PolarSpace.t * 'a vector -> bool` |
| val | [`IsTotallyIsotropic`](../sig/MAGMA_FLD_FORMS.md#val-istotallyisotropic) | `'a PolarSpace.t * 'a VecSpace.t -> bool` |
| val | [`IsTotallySingular`](../sig/MAGMA_FLD_FORMS.md#val-istotallysingular) | `'a PolarSpace.t * 'a VecSpace.t -> bool` |
| val | [`Kind`](../sig/MAGMA_FLD_FORMS.md#val-kind) | `'a PolarSpace.t -> PolarSpace.form_kind` |
| val | [`MaximalTotallyIsotropic`](../sig/MAGMA_FLD_FORMS.md#val-maximaltotallyisotropic) | `'a PolarSpace.t -> 'a VecSpace.t` |
| val | [`OrthogonalComplement`](../sig/MAGMA_FLD_FORMS.md#val-orthogonalcomplement) | `'a PolarSpace.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`QuadraticMatrix`](../sig/MAGMA_FLD_FORMS.md#val-quadraticmatrix) | `'a PolarSpace.t -> 'a vector vector` |
| val | [`QuadraticSpace`](../sig/MAGMA_FLD_FORMS.md#val-quadraticspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`QuadraticSpaceFinite`](../sig/MAGMA_FLD_FORMS.md#val-quadraticspacefinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`QuadraticSpaceRat`](../sig/MAGMA_FLD_FORMS.md#val-quadraticspacerat) | `RatMat.t -> Rational.t PolarSpace.t` |
| val | [`QuadraticSpaceSym`](../sig/MAGMA_FLD_FORMS.md#val-quadraticspacesym) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`QuadraticSpaceSymFinite`](../sig/MAGMA_FLD_FORMS.md#val-quadraticspacesymfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`Radical`](../sig/MAGMA_FLD_FORMS.md#val-radical) | `'a PolarSpace.t -> 'a VecSpace.t` |
| val | [`SymplecticSpace`](../sig/MAGMA_FLD_FORMS.md#val-symplecticspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`SymplecticSpaceFinite`](../sig/MAGMA_FLD_FORMS.md#val-symplecticspacefinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`TransformForm`](../sig/MAGMA_FLD_FORMS.md#val-transformform) | `'a PolarSpace.t -> {formTypeOpt : PolarSpace.orth_type option, standardForm : 'a vector vector, transform : 'a vector vector}` |
| val | [`UnitarySpace`](../sig/MAGMA_FLD_FORMS.md#val-unitaryspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a -> 'a) * 'a vector vector -> 'a PolarSpace.t` |
| val | [`UnitarySpaceFinite`](../sig/MAGMA_FLD_FORMS.md#val-unitaryspacefinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a PolarSpace.t` |
| val | [`WittIndex`](../sig/MAGMA_FLD_FORMS.md#val-wittindex) | `'a PolarSpace.t -> int` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod.sml; do not edit.</sub>
