# structure MagmaAlgNAss

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgNAss**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_NASS`](../sig/MAGMA_ALG_NASS.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_nass.sml](../../../../../lib/compat/magma/alg/magma_alg_nass.sml) |

## Synopsis

```sml
structure MagmaAlgNAss :> MAGMA_ALG_NASS where type 'k comp_alg = 'k NonAssocAlg.composition_alg and type 'k jordan_alg = 'k NonAssocAlg.jordan_alg
```

Typed Magma V2.30 non-associative algebra compatibility facade (`H98`),
dispatching directly to [`NonAssocAlg`](../../../math/ncalg/str/NonAssocAlg.md).

## Members

What each means is on [`MAGMA_ALG_NASS`](../sig/MAGMA_ALG_NASS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_ALG_NASS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`comp_alg`](../sig/MAGMA_ALG_NASS.md#type-comp_alg) | `'a NonAssocAlg.composition_alg` |
| type | [`generic_min_poly`](../sig/MAGMA_ALG_NASS.md#type-generic_min_poly) | `{cubicNormOpt : 'a option, degree : int, poly : 'a vector, quadTraceOpt : 'a option, trace : 'a}` |
| type | [`jordan_alg`](../sig/MAGMA_ALG_NASS.md#type-jordan_alg) | `'a NonAssocAlg.jordan_alg` |
| type | [`jordan_peirce`](../sig/MAGMA_ALG_NASS.md#type-jordan_peirce) | `{idempotent : 'a vector, j0 : 'a VecSpace.t, j1 : 'a VecSpace.t, jHalf : 'a VecSpace.t}` |
| type | [`triality_triple`](../sig/MAGMA_ALG_NASS.md#type-triality_triple) | `{g1 : 'a vector vector, g2 : 'a vector vector, g3 : 'a vector vector}` |
| val | [`AlbertAlgebra`](../sig/MAGMA_ALG_NASS.md#val-albertalgebra) | `'a NonAssocAlg.composition_alg * ('a * 'a * 'a) -> 'a NonAssocAlg.jordan_alg` |
| val | [`CompositionAlgebra`](../sig/MAGMA_ALG_NASS.md#val-compositionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a list -> 'a NonAssocAlg.composition_alg` |
| val | [`DerivationAlgebra`](../sig/MAGMA_ALG_NASS.md#val-derivationalgebra) | `budget -> 'a NonAssocAlg.jordan_alg -> 'a vector vector list` |
| val | [`GenericMinimalPolynomial`](../sig/MAGMA_ALG_NASS.md#val-genericminimalpolynomial) | `'a NonAssocAlg.jordan_alg * 'a vector -> 'a generic_min_poly` |
| val | [`GenericNorm`](../sig/MAGMA_ALG_NASS.md#val-genericnorm) | `'a NonAssocAlg.jordan_alg * 'a vector -> 'a` |
| val | [`GenericTrace`](../sig/MAGMA_ALG_NASS.md#val-generictrace) | `'a NonAssocAlg.jordan_alg * 'a vector -> 'a` |
| val | [`JordanAlgebra`](../sig/MAGMA_ALG_NASS.md#val-jordanalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a NonAssocAlg.jordan_alg` |
| val | [`JordanMul`](../sig/MAGMA_ALG_NASS.md#val-jordanmul) | `'a NonAssocAlg.jordan_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`OctonionAlgebra`](../sig/MAGMA_ALG_NASS.md#val-octonionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a * 'a * 'a) -> 'a NonAssocAlg.composition_alg` |
| val | [`OctonionConjugate`](../sig/MAGMA_ALG_NASS.md#val-octonionconjugate) | `'a NonAssocAlg.composition_alg * 'a vector -> 'a vector` |
| val | [`OctonionMul`](../sig/MAGMA_ALG_NASS.md#val-octonionmul) | `'a NonAssocAlg.composition_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`OctonionNorm`](../sig/MAGMA_ALG_NASS.md#val-octonionnorm) | `'a NonAssocAlg.composition_alg * 'a vector -> 'a` |
| val | [`PeirceDecomposition`](../sig/MAGMA_ALG_NASS.md#val-peircedecomposition) | `'a NonAssocAlg.jordan_alg * 'a vector -> 'a jordan_peirce` |
| val | [`SpinFactor`](../sig/MAGMA_ALG_NASS.md#val-spinfactor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a NonAssocAlg.jordan_alg` |
| val | [`SplitAlbertAlgebra`](../sig/MAGMA_ALG_NASS.md#val-splitalbertalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a NonAssocAlg.jordan_alg` |
| val | [`SplitOctonionAlgebra`](../sig/MAGMA_ALG_NASS.md#val-splitoctonionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a NonAssocAlg.composition_alg` |
| val | [`TrialityFromUnit`](../sig/MAGMA_ALG_NASS.md#val-trialityfromunit) | `'a NonAssocAlg.composition_alg * 'a vector -> 'a triality_triple` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_nass.sml; do not edit.</sub>
