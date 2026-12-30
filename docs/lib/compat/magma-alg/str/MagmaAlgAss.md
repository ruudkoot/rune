# structure MagmaAlgAss

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgAss**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_ASS`](../sig/MAGMA_ALG_ASS.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_ass.sml](../../../../../lib/compat/magma/alg/magma_alg_ass.sml) |

## Synopsis

```sml
structure MagmaAlgAss :> MAGMA_ALG_ASS where type 'k alg = 'k AssocAlgExt.t and type z_order = AssocAlgExt.z_order and type z_ideal = AssocAlgExt.z_ideal and type 'k wedderburn = 'k AssocAlgExt.wedderburn_malcev
```

Typed Magma V2.30 associative algebra and `Z`\-order compatibility facade
(`H90`: `AlgAss`), dispatching directly to [`AssocAlgExt`](../../../math/ncalg/str/AssocAlgExt.md).

## Members

What each means is on [`MAGMA_ALG_ASS`](../sig/MAGMA_ALG_ASS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_ASS.md#type-alg) | `'a AssocAlgExt.t` |
| type | [`budget`](../sig/MAGMA_ALG_ASS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`wedderburn`](../sig/MAGMA_ALG_ASS.md#type-wedderburn) | `{factors : {algebra : 'a AssocAlgExt.t, centerDim : int, degree : int, idempotent : 'a vector, isSplitMatrix : bool, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}} list, isSeparable : bool, radical : 'a VecSpace.t, semisimpleQuotient : 'a AssocAlgExt.t, splittingBasisOpt : 'a vector vector option}` |
| type | [`z_ideal`](../sig/MAGMA_ALG_ASS.md#type-z_ideal) | `AssocAlgExt.z_ideal` |
| type | [`z_order`](../sig/MAGMA_ALG_ASS.md#type-z_order) | `AssocAlgExt.z_order` |
| val | [`AssociativeAlgebra`](../sig/MAGMA_ALG_ASS.md#val-associativealgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a AssocAlgExt.t` |
| val | [`CentralIdempotents`](../sig/MAGMA_ALG_ASS.md#val-centralidempotents) | `budget -> ('a vector -> ('a vector * int) list) -> 'a AssocAlgExt.t -> 'a vector list` |
| val | [`CentralIdempotentsFinite`](../sig/MAGMA_ALG_ASS.md#val-centralidempotentsfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a AssocAlgExt.t -> 'a vector list` |
| val | [`Centre`](../sig/MAGMA_ALG_ASS.md#val-centre) | `'a AssocAlgExt.t -> 'a AssocAlgExt.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_ALG_ASS.md#val-characteristicpolynomial) | `'a AssocAlgExt.t * 'a vector -> 'a vector` |
| val | [`Dimension`](../sig/MAGMA_ALG_ASS.md#val-dimension) | `'a AssocAlgExt.t -> int` |
| val | [`Discriminant`](../sig/MAGMA_ALG_ASS.md#val-discriminant) | `AssocAlgExt.z_order -> IntInf.int` |
| val | [`IsMaximal`](../sig/MAGMA_ALG_ASS.md#val-ismaximal) | `budget -> AssocAlgExt.z_order -> bool` |
| val | [`IsSemisimple`](../sig/MAGMA_ALG_ASS.md#val-issemisimple) | `budget -> 'a AssocAlgExt.t -> bool` |
| val | [`IsSimple`](../sig/MAGMA_ALG_ASS.md#val-issimple) | `budget -> 'a AssocAlgExt.t -> bool` |
| val | [`JacobsonRadical`](../sig/MAGMA_ALG_ASS.md#val-jacobsonradical) | `budget -> 'a AssocAlgExt.t -> 'a VecSpace.t` |
| val | [`LeftIdeal`](../sig/MAGMA_ALG_ASS.md#val-leftideal) | `AssocAlgExt.z_order * Rational.t vector list -> AssocAlgExt.z_ideal` |
| val | [`LeftOrder`](../sig/MAGMA_ALG_ASS.md#val-leftorder) | `AssocAlgExt.z_ideal -> AssocAlgExt.z_order` |
| val | [`MaximalOrder`](../sig/MAGMA_ALG_ASS.md#val-maximalorder) | `budget -> AssocAlgExt.z_order -> AssocAlgExt.z_order` |
| val | [`MinimalPolynomial`](../sig/MAGMA_ALG_ASS.md#val-minimalpolynomial) | `'a AssocAlgExt.t * 'a vector -> 'a vector` |
| val | [`Norm`](../sig/MAGMA_ALG_ASS.md#val-norm) | `'a AssocAlgExt.t * 'a vector -> 'a` |
| val | [`Order`](../sig/MAGMA_ALG_ASS.md#val-order) | `Rational.t AssocAlgExt.t * RatMat.t -> AssocAlgExt.z_order` |
| val | [`RightIdeal`](../sig/MAGMA_ALG_ASS.md#val-rightideal) | `AssocAlgExt.z_order * Rational.t vector list -> AssocAlgExt.z_ideal` |
| val | [`RightOrder`](../sig/MAGMA_ALG_ASS.md#val-rightorder) | `AssocAlgExt.z_ideal -> AssocAlgExt.z_order` |
| val | [`Trace`](../sig/MAGMA_ALG_ASS.md#val-trace) | `'a AssocAlgExt.t * 'a vector -> 'a` |
| val | [`TwoSidedIdeal`](../sig/MAGMA_ALG_ASS.md#val-twosidedideal) | `AssocAlgExt.z_order * Rational.t vector list -> AssocAlgExt.z_ideal` |
| val | [`WedderburnDecomposition`](../sig/MAGMA_ALG_ASS.md#val-wedderburndecomposition) | `budget -> ('a vector -> ('a vector * int) list) -> 'a AssocAlgExt.t -> 'a wedderburn` |
| val | [`WedderburnDecompositionFinite`](../sig/MAGMA_ALG_ASS.md#val-wedderburndecompositionfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a AssocAlgExt.t -> 'a wedderburn` |
| val | [`WedderburnDecompositionRat`](../sig/MAGMA_ALG_ASS.md#val-wedderburndecompositionrat) | `budget -> Rational.t AssocAlgExt.t -> Rational.t wedderburn` |
| val | [`pMaximalOrder`](../sig/MAGMA_ALG_ASS.md#val-pmaximalorder) | `budget -> AssocAlgExt.z_order * IntInf.int -> AssocAlgExt.z_order` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_ass.sml; do not edit.</sub>
