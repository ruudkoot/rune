# structure Multilinear

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Multilinear**

|  |  |
| --- | --- |
| Signature | [`MULTILINEAR`](../sig/MULTILINEAR.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/math/linalg/multilinear.sml](../../../../../lib/math/linalg/multilinear.sml) |

## Synopsis

```sml
structure Multilinear :> MULTILINEAR
```

Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0`
over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`).

## Members

What each means is on [`MULTILINEAR`](../sig/MULTILINEAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`adjoint_algebra`](../sig/MULTILINEAR.md#type-adjoint_algebra) | `{basis : ('a vector vector * 'a vector vector) list, dim : int, involutionOpt : ('a vector vector * 'a vector vector -> 'a vector vector * 'a vector vector) option, isStarAlgebra : bool, mul : ('a vector vector * 'a vector vector) * ('a vector vector * 'a vector vector) -> 'a vector vector * 'a vector vector}` |
| type | [`decomp_result`](../sig/MULTILINEAR.md#type-decomp_result) | `{idempotents : 'a vector vector vector list, isotopism : 'a vector vector vector, summands : 'a tensor list}` |
| type | [`op_algebra`](../sig/MULTILINEAR.md#type-op_algebra) | `{basis : 'a vector vector vector list, dim : int}` |
| type | [`orth_decomp_result`](../sig/MULTILINEAR.md#type-orth_decomp_result) | `{blocks : 'a tensor list, idempotents : ('a vector vector * 'a vector vector) list, subspaces : ('a VecSpace.t * 'a VecSpace.t) list}` |
| type | [`pair_algebra`](../sig/MULTILINEAR.md#type-pair_algebra) | `{basis : ('a vector vector * 'a vector vector) list, dim : int}` |
| type | [`tensor`](../sig/MULTILINEAR.md#type-tensor) | *a type of its own* |
| val | [`adjointAlgebra`](../sig/MULTILINEAR.md#val-adjointalgebra) | `'a tensor -> 'a adjoint_algebra` |
| val | [`algebraDerivations`](../sig/MULTILINEAR.md#val-algebraderivations) | `'a tensor -> 'a vector vector list` |
| val | [`applyIsotopism`](../sig/MULTILINEAR.md#val-applyisotopism) | `'a tensor * 'a vector vector vector -> 'a tensor` |
| val | [`centralDecomposition`](../sig/MULTILINEAR.md#val-centraldecomposition) | `('a vector -> ('a vector * int) list) -> 'a tensor -> 'a decomp_result` |
| val | [`centralDecompositionFinite`](../sig/MULTILINEAR.md#val-centraldecompositionfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a tensor -> 'a decomp_result` |
| val | [`centralDecompositionRat`](../sig/MULTILINEAR.md#val-centraldecompositionrat) | `Rational.t tensor -> Rational.t decomp_result` |
| val | [`centroid`](../sig/MULTILINEAR.md#val-centroid) | `'a tensor -> 'a op_algebra` |
| val | [`codomainDim`](../sig/MULTILINEAR.md#val-codomaindim) | `'a tensor -> int` |
| val | [`contraction`](../sig/MULTILINEAR.md#val-contraction) | `'a tensor * int * 'a vector -> 'a tensor` |
| val | [`derivations`](../sig/MULTILINEAR.md#val-derivations) | `'a tensor -> 'a op_algebra` |
| val | [`directSum`](../sig/MULTILINEAR.md#val-directsum) | `'a tensor list -> 'a tensor` |
| val | [`domainDims`](../sig/MULTILINEAR.md#val-domaindims) | `'a tensor -> int vector` |
| val | [`equal`](../sig/MULTILINEAR.md#val-equal) | `'a tensor * 'a tensor -> bool` |
| val | [`eval`](../sig/MULTILINEAR.md#val-eval) | `'a tensor * 'a vector list -> 'a vector` |
| val | [`field`](../sig/MULTILINEAR.md#val-field) | `'a tensor -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`frame`](../sig/MULTILINEAR.md#val-frame) | `'a tensor -> 'a VecSpace.t vector` |
| val | [`fromAlgebraTable`](../sig/MULTILINEAR.md#val-fromalgebratable) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * (int * int -> 'a vector) -> 'a tensor` |
| val | [`fromBilinearForms`](../sig/MULTILINEAR.md#val-frombilinearforms) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector list -> 'a tensor` |
| val | [`fromStructureConstants`](../sig/MULTILINEAR.md#val-fromstructureconstants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {codomain : int, coeffs : 'a vector, domains : int list} -> 'a tensor` |
| val | [`fromTabulate`](../sig/MULTILINEAR.md#val-fromtabulate) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int list * int * (int list -> 'a vector) -> 'a tensor` |
| val | [`homotopismCheck`](../sig/MULTILINEAR.md#val-homotopismcheck) | `'a tensor * 'a tensor * 'a vector vector vector -> bool` |
| val | [`image`](../sig/MULTILINEAR.md#val-image) | `'a tensor -> 'a VecSpace.t` |
| val | [`isAlternating`](../sig/MULTILINEAR.md#val-isalternating) | `'a tensor -> bool` |
| val | [`isNondegenerate`](../sig/MULTILINEAR.md#val-isnondegenerate) | `'a tensor -> bool` |
| val | [`isSymmetric`](../sig/MULTILINEAR.md#val-issymmetric) | `'a tensor -> bool` |
| val | [`isotopismCheck`](../sig/MULTILINEAR.md#val-isotopismcheck) | `'a tensor * 'a tensor * 'a vector vector vector -> bool` |
| val | [`leftNucleus`](../sig/MULTILINEAR.md#val-leftnucleus) | `'a tensor -> 'a pair_algebra` |
| val | [`midNucleus`](../sig/MULTILINEAR.md#val-midnucleus) | `'a tensor -> 'a pair_algebra` |
| val | [`orthogonalDecomposition`](../sig/MULTILINEAR.md#val-orthogonaldecomposition) | `('a vector -> ('a vector * int) list) -> 'a tensor -> 'a orth_decomp_result` |
| val | [`orthogonalDecompositionFinite`](../sig/MULTILINEAR.md#val-orthogonaldecompositionfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a tensor -> 'a orth_decomp_result` |
| val | [`orthogonalDecompositionRat`](../sig/MULTILINEAR.md#val-orthogonaldecompositionrat) | `Rational.t tensor -> Rational.t orth_decomp_result` |
| val | [`radical`](../sig/MULTILINEAR.md#val-radical) | `'a tensor * int -> 'a VecSpace.t` |
| val | [`radicals`](../sig/MULTILINEAR.md#val-radicals) | `'a tensor -> 'a VecSpace.t list` |
| val | [`rightNucleus`](../sig/MULTILINEAR.md#val-rightnucleus) | `'a tensor -> 'a pair_algebra` |
| val | [`slice`](../sig/MULTILINEAR.md#val-slice) | `'a tensor * int * int -> 'a tensor` |
| val | [`structureConstants`](../sig/MULTILINEAR.md#val-structureconstants) | `'a tensor -> 'a vector` |
| val | [`systemOfForms`](../sig/MULTILINEAR.md#val-systemofforms) | `'a tensor -> 'a vector vector list` |
| val | [`valence`](../sig/MULTILINEAR.md#val-valence) | `'a tensor -> int` |

---

<sub>Generated by runedoc from lib/math/linalg/multilinear.sml; do not edit.</sub>
