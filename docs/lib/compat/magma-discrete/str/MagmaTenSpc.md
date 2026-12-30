# structure MagmaTenSpc

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaTenSpc**

|  |  |
| --- | --- |
| Signature | [`MAGMA_TEN_SPC`](../sig/MAGMA_TEN_SPC.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

## Synopsis

```sml
structure MagmaTenSpc :> MAGMA_TEN_SPC where type 'a tensor = 'a Multilinear.tensor
```

Magma V2.30 typed Multilinear Algebra compatibility facade (`H63`).

## Members

What each means is on [`MAGMA_TEN_SPC`](../sig/MAGMA_TEN_SPC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`adjoint_algebra`](../sig/MAGMA_TEN_SPC.md#type-adjoint_algebra) | `{basis : ('a vector vector * 'a vector vector) list, dim : int, involutionOpt : ('a vector vector * 'a vector vector -> 'a vector vector * 'a vector vector) option, isStarAlgebra : bool, mul : ('a vector vector * 'a vector vector) * ('a vector vector * 'a vector vector) -> 'a vector vector * 'a vector vector}` |
| type | [`decomp_result`](../sig/MAGMA_TEN_SPC.md#type-decomp_result) | `{idempotents : 'a vector vector vector list, isotopism : 'a vector vector vector, summands : 'a Multilinear.tensor list}` |
| type | [`op_algebra`](../sig/MAGMA_TEN_SPC.md#type-op_algebra) | `{basis : 'a vector vector vector list, dim : int}` |
| type | [`orth_decomp_result`](../sig/MAGMA_TEN_SPC.md#type-orth_decomp_result) | `{blocks : 'a Multilinear.tensor list, idempotents : ('a vector vector * 'a vector vector) list, subspaces : ('a VecSpace.t * 'a VecSpace.t) list}` |
| type | [`pair_algebra`](../sig/MAGMA_TEN_SPC.md#type-pair_algebra) | `{basis : ('a vector vector * 'a vector vector) list, dim : int}` |
| type | [`tensor`](../sig/MAGMA_TEN_SPC.md#type-tensor) | `'a Multilinear.tensor` |
| val | [`AdjointAlgebra`](../sig/MAGMA_TEN_SPC.md#val-adjointalgebra) | `'a Multilinear.tensor -> 'a adjoint_algebra` |
| val | [`AlgebraDerivations`](../sig/MAGMA_TEN_SPC.md#val-algebraderivations) | `'a Multilinear.tensor -> 'a vector vector list` |
| val | [`ApplyIsotopism`](../sig/MAGMA_TEN_SPC.md#val-applyisotopism) | `'a Multilinear.tensor * 'a vector vector vector -> 'a Multilinear.tensor` |
| val | [`BaseField`](../sig/MAGMA_TEN_SPC.md#val-basefield) | `'a Multilinear.tensor -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`CentralDecomposition`](../sig/MAGMA_TEN_SPC.md#val-centraldecomposition) | `('a vector -> ('a vector * int) list) -> 'a Multilinear.tensor -> 'a decomp_result` |
| val | [`CentralDecompositionFinite`](../sig/MAGMA_TEN_SPC.md#val-centraldecompositionfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a Multilinear.tensor -> 'a decomp_result` |
| val | [`CentralDecompositionRat`](../sig/MAGMA_TEN_SPC.md#val-centraldecompositionrat) | `Rational.t Multilinear.tensor -> Rational.t decomp_result` |
| val | [`Centroid`](../sig/MAGMA_TEN_SPC.md#val-centroid) | `'a Multilinear.tensor -> 'a op_algebra` |
| val | [`CodomainDimension`](../sig/MAGMA_TEN_SPC.md#val-codomaindimension) | `'a Multilinear.tensor -> int` |
| val | [`Contraction`](../sig/MAGMA_TEN_SPC.md#val-contraction) | `'a Multilinear.tensor * int * 'a vector -> 'a Multilinear.tensor` |
| val | [`DerivationAlgebra`](../sig/MAGMA_TEN_SPC.md#val-derivationalgebra) | `'a Multilinear.tensor -> 'a op_algebra` |
| val | [`DirectSum`](../sig/MAGMA_TEN_SPC.md#val-directsum) | `'a Multilinear.tensor list -> 'a Multilinear.tensor` |
| val | [`DomainDimensions`](../sig/MAGMA_TEN_SPC.md#val-domaindimensions) | `'a Multilinear.tensor -> int vector` |
| val | [`Equal`](../sig/MAGMA_TEN_SPC.md#val-equal) | `'a Multilinear.tensor * 'a Multilinear.tensor -> bool` |
| val | [`Eval`](../sig/MAGMA_TEN_SPC.md#val-eval) | `'a Multilinear.tensor * 'a vector list -> 'a vector` |
| val | [`Frame`](../sig/MAGMA_TEN_SPC.md#val-frame) | `'a Multilinear.tensor -> 'a VecSpace.t vector` |
| val | [`Image`](../sig/MAGMA_TEN_SPC.md#val-image) | `'a Multilinear.tensor -> 'a VecSpace.t` |
| val | [`IsAlternating`](../sig/MAGMA_TEN_SPC.md#val-isalternating) | `'a Multilinear.tensor -> bool` |
| val | [`IsHomotopism`](../sig/MAGMA_TEN_SPC.md#val-ishomotopism) | `'a Multilinear.tensor * 'a Multilinear.tensor * 'a vector vector vector -> bool` |
| val | [`IsIsotopism`](../sig/MAGMA_TEN_SPC.md#val-isisotopism) | `'a Multilinear.tensor * 'a Multilinear.tensor * 'a vector vector vector -> bool` |
| val | [`IsNondegenerate`](../sig/MAGMA_TEN_SPC.md#val-isnondegenerate) | `'a Multilinear.tensor -> bool` |
| val | [`IsSymmetric`](../sig/MAGMA_TEN_SPC.md#val-issymmetric) | `'a Multilinear.tensor -> bool` |
| val | [`LeftNucleus`](../sig/MAGMA_TEN_SPC.md#val-leftnucleus) | `'a Multilinear.tensor -> 'a pair_algebra` |
| val | [`MidNucleus`](../sig/MAGMA_TEN_SPC.md#val-midnucleus) | `'a Multilinear.tensor -> 'a pair_algebra` |
| val | [`OrthogonalDecomposition`](../sig/MAGMA_TEN_SPC.md#val-orthogonaldecomposition) | `('a vector -> ('a vector * int) list) -> 'a Multilinear.tensor -> 'a orth_decomp_result` |
| val | [`OrthogonalDecompositionFinite`](../sig/MAGMA_TEN_SPC.md#val-orthogonaldecompositionfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a Multilinear.tensor -> 'a orth_decomp_result` |
| val | [`OrthogonalDecompositionRat`](../sig/MAGMA_TEN_SPC.md#val-orthogonaldecompositionrat) | `Rational.t Multilinear.tensor -> Rational.t orth_decomp_result` |
| val | [`Radical`](../sig/MAGMA_TEN_SPC.md#val-radical) | `'a Multilinear.tensor * int -> 'a VecSpace.t` |
| val | [`Radicals`](../sig/MAGMA_TEN_SPC.md#val-radicals) | `'a Multilinear.tensor -> 'a VecSpace.t list` |
| val | [`RightNucleus`](../sig/MAGMA_TEN_SPC.md#val-rightnucleus) | `'a Multilinear.tensor -> 'a pair_algebra` |
| val | [`Slice`](../sig/MAGMA_TEN_SPC.md#val-slice) | `'a Multilinear.tensor * int * int -> 'a Multilinear.tensor` |
| val | [`StructureConstants`](../sig/MAGMA_TEN_SPC.md#val-structureconstants) | `'a Multilinear.tensor -> 'a vector` |
| val | [`SystemOfForms`](../sig/MAGMA_TEN_SPC.md#val-systemofforms) | `'a Multilinear.tensor -> 'a vector vector list` |
| val | [`Tensor`](../sig/MAGMA_TEN_SPC.md#val-tensor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {codomain : int, coeffs : 'a vector, domains : int list} -> 'a Multilinear.tensor` |
| val | [`TensorFromAlgebra`](../sig/MAGMA_TEN_SPC.md#val-tensorfromalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * (int * int -> 'a vector) -> 'a Multilinear.tensor` |
| val | [`TensorFromForms`](../sig/MAGMA_TEN_SPC.md#val-tensorfromforms) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector list -> 'a Multilinear.tensor` |
| val | [`TensorFromTabulate`](../sig/MAGMA_TEN_SPC.md#val-tensorfromtabulate) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int list * int * (int list -> 'a vector) -> 'a Multilinear.tensor` |
| val | [`Valence`](../sig/MAGMA_TEN_SPC.md#val-valence) | `'a Multilinear.tensor -> int` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod.sml; do not edit.</sub>
