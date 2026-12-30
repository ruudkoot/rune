# structure MagmaModTupFld

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModTupFld**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_TUP_FLD`](../sig/MAGMA_MOD_TUP_FLD.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

## Synopsis

```sml
structure MagmaModTupFld :> MAGMA_MOD_TUP_FLD where type 'a space = 'a VecSpace.t
```

Magma V2.30 typed compatibility facades for Vector Spaces (`H29`), Polar
Spaces (`H30`), Modules over Rings (`H59`\-`H60`), Chain Complexes (`H62`),
and Multilinear Tensor Spaces (`H63`).

## Members

What each means is on [`MAGMA_MOD_TUP_FLD`](../sig/MAGMA_MOD_TUP_FLD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`hom_space`](../sig/MAGMA_MOD_TUP_FLD.md#type-hom_space) | `{codomain : 'a VecSpace.t, domain : 'a VecSpace.t, fromHom : ('a vector -> 'a vector) -> 'a vector, fromMatrix : 'a vector vector -> 'a vector, space : 'a VecSpace.t, toHom : 'a vector -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, toMatrix : 'a vector -> 'a vector vector}` |
| type | [`space`](../sig/MAGMA_MOD_TUP_FLD.md#type-space) | `'a VecSpace.t` |
| val | [`AbstractVectorSpace`](../sig/MAGMA_MOD_TUP_FLD.md#val-abstractvectorspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a VecSpace.t` |
| val | [`BaseField`](../sig/MAGMA_MOD_TUP_FLD.md#val-basefield) | `'a VecSpace.t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`Basis`](../sig/MAGMA_MOD_TUP_FLD.md#val-basis) | `'a VecSpace.t -> 'a vector vector` |
| val | [`BasisMatrix`](../sig/MAGMA_MOD_TUP_FLD.md#val-basismatrix) | `'a VecSpace.t -> 'a vector vector` |
| val | [`Complement`](../sig/MAGMA_MOD_TUP_FLD.md#val-complement) | `'a VecSpace.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`Coordinates`](../sig/MAGMA_MOD_TUP_FLD.md#val-coordinates) | `'a VecSpace.t * 'a vector -> 'a vector` |
| val | [`CoordinatesOpt`](../sig/MAGMA_MOD_TUP_FLD.md#val-coordinatesopt) | `'a VecSpace.t * 'a vector -> 'a vector option` |
| val | [`Degree`](../sig/MAGMA_MOD_TUP_FLD.md#val-degree) | `'a VecSpace.t -> int` |
| val | [`Dimension`](../sig/MAGMA_MOD_TUP_FLD.md#val-dimension) | `'a VecSpace.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_MOD_TUP_FLD.md#val-directsum) | `'a VecSpace.t * 'a VecSpace.t -> {inj1 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, inj2 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, proj1 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, proj2 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, space : 'a VecSpace.t}` |
| val | [`DirectSumList`](../sig/MAGMA_MOD_TUP_FLD.md#val-directsumlist) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a VecSpace.t list -> {embeddings : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}} list, projections : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}} list, space : 'a VecSpace.t}` |
| val | [`Dual`](../sig/MAGMA_MOD_TUP_FLD.md#val-dual) | `'a VecSpace.t -> {annihilator : 'a VecSpace.t -> 'a VecSpace.t, dual : 'a VecSpace.t, eval : 'a vector * 'a vector -> 'a}` |
| val | [`EchelonForm`](../sig/MAGMA_MOD_TUP_FLD.md#val-echelonform) | `'a VecSpace.t -> 'a vector vector` |
| val | [`Equal`](../sig/MAGMA_MOD_TUP_FLD.md#val-equal) | `'a VecSpace.t * 'a VecSpace.t -> bool` |
| val | [`FromCoordinates`](../sig/MAGMA_MOD_TUP_FLD.md#val-fromcoordinates) | `'a VecSpace.t * 'a vector -> 'a vector` |
| val | [`GramMatrix`](../sig/MAGMA_MOD_TUP_FLD.md#val-grammatrix) | `'a VecSpace.t -> 'a vector vector` |
| val | [`Hom`](../sig/MAGMA_MOD_TUP_FLD.md#val-hom) | `'a VecSpace.t * 'a VecSpace.t -> 'a hom_space` |
| val | [`InnerProduct`](../sig/MAGMA_MOD_TUP_FLD.md#val-innerproduct) | `'a VecSpace.t * 'a vector * 'a vector -> 'a` |
| val | [`InnerProductSpace`](../sig/MAGMA_MOD_TUP_FLD.md#val-innerproductspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a VecSpace.t` |
| val | [`IsSubspace`](../sig/MAGMA_MOD_TUP_FLD.md#val-issubspace) | `'a VecSpace.t * 'a VecSpace.t -> bool` |
| val | [`KSpace`](../sig/MAGMA_MOD_TUP_FLD.md#val-kspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a VecSpace.t` |
| val | [`Meet`](../sig/MAGMA_MOD_TUP_FLD.md#val-meet) | `'a VecSpace.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`Member`](../sig/MAGMA_MOD_TUP_FLD.md#val-member) | `'a VecSpace.t * 'a vector -> bool` |
| val | [`OrthogonalComplement`](../sig/MAGMA_MOD_TUP_FLD.md#val-orthogonalcomplement) | `'a VecSpace.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`OrthogonalizeGram`](../sig/MAGMA_MOD_TUP_FLD.md#val-orthogonalizegram) | `'a VecSpace.t -> 'a vector vector option` |
| val | [`Quotient`](../sig/MAGMA_MOD_TUP_FLD.md#val-quotient) | `'a VecSpace.t * 'a VecSpace.t -> {lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, quot : 'a VecSpace.t}` |
| val | [`Subspace`](../sig/MAGMA_MOD_TUP_FLD.md#val-subspace) | `'a VecSpace.t * 'a vector list -> 'a VecSpace.t` |
| val | [`SubspaceFromGenerators`](../sig/MAGMA_MOD_TUP_FLD.md#val-subspacefromgenerators) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector list -> 'a VecSpace.t` |
| val | [`Sum`](../sig/MAGMA_MOD_TUP_FLD.md#val-sum) | `'a VecSpace.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`VectorSpace`](../sig/MAGMA_MOD_TUP_FLD.md#val-vectorspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a VecSpace.t` |
| val | [`VectorSpaceWithBasis`](../sig/MAGMA_MOD_TUP_FLD.md#val-vectorspacewithbasis) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector list -> 'a VecSpace.t` |
| val | [`WithInnerProduct`](../sig/MAGMA_MOD_TUP_FLD.md#val-withinnerproduct) | `'a VecSpace.t * 'a vector vector -> 'a VecSpace.t` |
| val | [`Zero`](../sig/MAGMA_MOD_TUP_FLD.md#val-zero) | `'a VecSpace.t -> 'a vector` |
| val | [`ZeroSpace`](../sig/MAGMA_MOD_TUP_FLD.md#val-zerospace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a VecSpace.t` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod.sml; do not edit.</sub>
