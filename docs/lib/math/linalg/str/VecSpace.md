# structure VecSpace

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **VecSpace**

|  |  |
| --- | --- |
| Signature | [`VEC_SPACE`](../sig/VEC_SPACE.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/math/linalg/vec\_space.sml](../../../../../lib/math/linalg/vec_space.sml) |

## Synopsis

```sml
structure VecSpace :> VEC_SPACE
```

Embedded and abstract row-vector spaces over arbitrary exact fields
`'a RingCtx.field_ctx` (Magma V2.30 Chapter `H29`).

## Members

What each means is on [`VEC_SPACE`](../sig/VEC_SPACE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`hom_space`](../sig/VEC_SPACE.md#type-hom_space) | `{codomain : 'a t, domain : 'a t, fromHom : ('a vector -> 'a vector) -> 'a vector, fromMatrix : 'a vector vector -> 'a vector, space : 'a t, toHom : 'a vector -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, toMatrix : 'a vector -> 'a vector vector}` |
| type | [`t`](../sig/VEC_SPACE.md#type-t) | *a type of its own* |
| val | [`abstractSpace`](../sig/VEC_SPACE.md#val-abstractspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`ambientForm`](../sig/VEC_SPACE.md#val-ambientform) | `'a t -> 'a vector vector` |
| val | [`basis`](../sig/VEC_SPACE.md#val-basis) | `'a t -> 'a vector vector` |
| val | [`basisMatrix`](../sig/VEC_SPACE.md#val-basismatrix) | `'a t -> 'a vector vector` |
| val | [`complement`](../sig/VEC_SPACE.md#val-complement) | `'a t * 'a t -> 'a t` |
| val | [`coordinates`](../sig/VEC_SPACE.md#val-coordinates) | `'a t * 'a vector -> 'a vector` |
| val | [`coordinatesOpt`](../sig/VEC_SPACE.md#val-coordinatesopt) | `'a t * 'a vector -> 'a vector option` |
| val | [`degree`](../sig/VEC_SPACE.md#val-degree) | `'a t -> int` |
| val | [`dimension`](../sig/VEC_SPACE.md#val-dimension) | `'a t -> int` |
| val | [`directSum`](../sig/VEC_SPACE.md#val-directsum) | `'a t * 'a t -> {inj1 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, inj2 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, proj1 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, proj2 : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, space : 'a t}` |
| val | [`directSumList`](../sig/VEC_SPACE.md#val-directsumlist) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a t list -> {embeddings : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}} list, projections : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}} list, space : 'a t}` |
| val | [`dual`](../sig/VEC_SPACE.md#val-dual) | `'a t -> {annihilator : 'a t -> 'a t, dual : 'a t, eval : 'a vector * 'a vector -> 'a}` |
| val | [`echelonBasis`](../sig/VEC_SPACE.md#val-echelonbasis) | `'a t -> 'a vector vector` |
| val | [`equal`](../sig/VEC_SPACE.md#val-equal) | `'a t * 'a t -> bool` |
| val | [`field`](../sig/VEC_SPACE.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromCoordinates`](../sig/VEC_SPACE.md#val-fromcoordinates) | `'a t * 'a vector -> 'a vector` |
| val | [`fromGenerators`](../sig/VEC_SPACE.md#val-fromgenerators) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector list -> 'a t` |
| val | [`fullSpace`](../sig/VEC_SPACE.md#val-fullspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`gramMatrix`](../sig/VEC_SPACE.md#val-grammatrix) | `'a t -> 'a vector vector` |
| val | [`homSpace`](../sig/VEC_SPACE.md#val-homspace) | `'a t * 'a t -> 'a hom_space` |
| val | [`innerProduct`](../sig/VEC_SPACE.md#val-innerproduct) | `'a t * 'a vector * 'a vector -> 'a` |
| val | [`innerProductSpace`](../sig/VEC_SPACE.md#val-innerproductspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a t` |
| val | [`isAbstract`](../sig/VEC_SPACE.md#val-isabstract) | `'a t -> bool` |
| val | [`isSubspace`](../sig/VEC_SPACE.md#val-issubspace) | `'a t * 'a t -> bool` |
| val | [`meet`](../sig/VEC_SPACE.md#val-meet) | `'a t * 'a t -> 'a t` |
| val | [`member`](../sig/VEC_SPACE.md#val-member) | `'a t * 'a vector -> bool` |
| val | [`orthogonalBasis`](../sig/VEC_SPACE.md#val-orthogonalbasis) | `'a t -> 'a vector vector option` |
| val | [`orthogonalComplement`](../sig/VEC_SPACE.md#val-orthogonalcomplement) | `'a t * 'a t -> 'a t` |
| val | [`pivots`](../sig/VEC_SPACE.md#val-pivots) | `'a t -> int vector` |
| val | [`quotient`](../sig/VEC_SPACE.md#val-quotient) | `'a t * 'a t -> {lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, quot : 'a t}` |
| val | [`subspace`](../sig/VEC_SPACE.md#val-subspace) | `'a t * 'a vector list -> 'a t` |
| val | [`sum`](../sig/VEC_SPACE.md#val-sum) | `'a t * 'a t -> 'a t` |
| val | [`withBasis`](../sig/VEC_SPACE.md#val-withbasis) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector list -> 'a t` |
| val | [`withInnerProduct`](../sig/VEC_SPACE.md#val-withinnerproduct) | `'a t * 'a vector vector -> 'a t` |
| val | [`zero`](../sig/VEC_SPACE.md#val-zero) | `'a t -> 'a vector` |
| val | [`zeroSpace`](../sig/VEC_SPACE.md#val-zerospace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |

---

<sub>Generated by runedoc from lib/math/linalg/vec\_space.sml; do not edit.</sub>
