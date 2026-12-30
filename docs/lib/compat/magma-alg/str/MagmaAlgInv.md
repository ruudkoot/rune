# structure MagmaAlgInv

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgInv**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_INV`](../sig/MAGMA_ALG_INV.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_inv.sml](../../../../../lib/compat/magma/alg/magma_alg_inv.sml) |

## Synopsis

```sml
structure MagmaAlgInv :> MAGMA_ALG_INV where type 'k alg = 'k InvAlg.t and type 'k elt = 'k InvAlg.elt and type 'k taft_decomp = 'k InvAlg.taft_decomp
```

Typed Magma V2.30 algebra-with-involution compatibility facade
(`H96`: `*`\-algebras), dispatching directly to [`InvAlg`](../../../math/ncalg/str/InvAlg.md).

## Members

What each means is on [`MAGMA_ALG_INV`](../sig/MAGMA_ALG_INV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_INV.md#type-alg) | `'a InvAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_INV.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/MAGMA_ALG_INV.md#type-elt) | `'a InvAlg.elt` |
| datatype | [`star_type`](../sig/MAGMA_ALG_INV.md#type-star_type) | `SymplecticStar` &#124; `OrthogonalStar` &#124; `UnitaryStar` &#124; `ExchangeStar` |
| type | [`taft_decomp`](../sig/MAGMA_ALG_INV.md#type-taft_decomp) | `{isRecognised : bool, radicalBasis : 'a InvAlg.elt vector, semisimpleSubalg : 'a InvAlg.t, simpleSummands : {dim : int, factor : 'a InvAlg.t, fieldInvolutionOpt : ('a -> 'a) option, formOpt : 'a vector vector option, idempotent : 'a InvAlg.elt, starType : InvAlg.star_simple_type} list}` |
| val | [`AdjointAlgebra`](../sig/MAGMA_ALG_INV.md#val-adjointalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector list -> 'a InvAlg.t` |
| val | [`Dimension`](../sig/MAGMA_ALG_INV.md#val-dimension) | `'a InvAlg.t -> int` |
| val | [`IsometryGroup`](../sig/MAGMA_ALG_INV.md#val-isometrygroup) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a vector vector list -> 'a vector vector list * Random.gen` |
| val | [`PseudoIsometryGroup`](../sig/MAGMA_ALG_INV.md#val-pseudoisometrygroup) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a vector vector list -> 'a vector vector list * Random.gen` |
| val | [`RecogniseStarAlgebra`](../sig/MAGMA_ALG_INV.md#val-recognisestaralgebra) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a InvAlg.t -> 'a taft_decomp * Random.gen` |
| val | [`SimpleStarType`](../sig/MAGMA_ALG_INV.md#val-simplestartype) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a InvAlg.t -> star_type * Random.gen` |
| val | [`SkewSymmetricSpace`](../sig/MAGMA_ALG_INV.md#val-skewsymmetricspace) | `'a InvAlg.t -> 'a VecSpace.t` |
| val | [`Star`](../sig/MAGMA_ALG_INV.md#val-star) | `'a InvAlg.t * 'a InvAlg.elt -> 'a InvAlg.elt` |
| val | [`StarAlgebra`](../sig/MAGMA_ALG_INV.md#val-staralgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list * ('a vector vector -> 'a vector vector) -> 'a InvAlg.t` |
| val | [`SymmetricSpace`](../sig/MAGMA_ALG_INV.md#val-symmetricspace) | `'a InvAlg.t -> 'a VecSpace.t` |
| val | [`TaftDecomposition`](../sig/MAGMA_ALG_INV.md#val-taftdecomposition) | `budget -> ('a vector -> ('a vector * int) list) -> 'a InvAlg.t -> 'a taft_decomp` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_inv.sml; do not edit.</sub>
