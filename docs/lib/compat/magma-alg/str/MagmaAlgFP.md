# structure MagmaAlgFP

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgFP**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_FP`](../sig/MAGMA_ALG_FP.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_fp.sml](../../../../../lib/compat/magma/alg/magma_alg_fp.sml) |

## Synopsis

```sml
structure MagmaAlgFP :> MAGMA_ALG_FP where type 'k free_alg = 'k FpAlg.free_alg and type 'k nc_poly = 'k FpAlg.nc_poly and type 'k fp_alg = 'k FpAlg.fp_alg and type 'k pbw_alg = 'k FpAlg.pbw_alg and type 'k ext_alg = 'k FpAlg.exterior_alg
```

Typed Magma V2.30 finitely presented algebra compatibility facade
(`H91`: `AlgFP`), dispatching directly to [`FpAlg`](../../../math/ncalg/str/FpAlg.md).

## Members

What each means is on [`MAGMA_ALG_FP`](../sig/MAGMA_ALG_FP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_ALG_FP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`ext_alg`](../sig/MAGMA_ALG_FP.md#type-ext_alg) | `'a FpAlg.exterior_alg` |
| type | [`fp_alg`](../sig/MAGMA_ALG_FP.md#type-fp_alg) | `'a FpAlg.fp_alg` |
| type | [`free_alg`](../sig/MAGMA_ALG_FP.md#type-free_alg) | `'a FpAlg.free_alg` |
| type | [`gb_partial`](../sig/MAGMA_ALG_FP.md#type-gb_partial) | `{degreeReached : int, overlapsProcessed : int, partialBasis : 'a FpAlg.nc_poly list}` |
| type | [`hilbert_series`](../sig/MAGMA_ALG_FP.md#type-hilbert_series) | `{dims : int vector, isFiniteDim : bool, rationalOpt : (IntPoly.t * IntPoly.t) option}` |
| type | [`nc_poly`](../sig/MAGMA_ALG_FP.md#type-nc_poly) | `'a FpAlg.nc_poly` |
| type | [`pbw_alg`](../sig/MAGMA_ALG_FP.md#type-pbw_alg) | `'a FpAlg.pbw_alg` |
| val | [`ExteriorAlgebra`](../sig/MAGMA_ALG_FP.md#val-exterioralgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a FpAlg.exterior_alg` |
| val | [`ExteriorWedge`](../sig/MAGMA_ALG_FP.md#val-exteriorwedge) | `'a FpAlg.exterior_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`FreeAlgebra`](../sig/MAGMA_ALG_FP.md#val-freealgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a FpAlg.free_alg` |
| val | [`Generator`](../sig/MAGMA_ALG_FP.md#val-generator) | `'a FpAlg.free_alg * int -> 'a FpAlg.nc_poly` |
| val | [`GroebnerBasis`](../sig/MAGMA_ALG_FP.md#val-groebnerbasis) | `budget -> 'a FpAlg.free_alg * 'a FpAlg.nc_poly list -> ('a FpAlg.nc_poly list, 'a gb_partial) MathError.decision` |
| val | [`GroebnerBasisDegree`](../sig/MAGMA_ALG_FP.md#val-groebnerbasisdegree) | `budget -> 'a FpAlg.free_alg * 'a FpAlg.nc_poly list * int -> 'a FpAlg.nc_poly list` |
| val | [`HilbertSeries`](../sig/MAGMA_ALG_FP.md#val-hilbertseries) | `budget -> 'a FpAlg.fp_alg * int -> hilbert_series` |
| val | [`IsFiniteDimensional`](../sig/MAGMA_ALG_FP.md#val-isfinitedimensional) | `'a FpAlg.fp_alg -> bool` |
| val | [`MonomialBasis`](../sig/MAGMA_ALG_FP.md#val-monomialbasis) | `budget -> 'a FpAlg.fp_alg -> int vector vector option` |
| val | [`MultiplicationTables`](../sig/MAGMA_ALG_FP.md#val-multiplicationtables) | `budget -> 'a FpAlg.fp_alg -> 'a vector vector vector option` |
| val | [`NormalForm`](../sig/MAGMA_ALG_FP.md#val-normalform) | `'a FpAlg.free_alg * 'a FpAlg.nc_poly list * 'a FpAlg.nc_poly -> 'a FpAlg.nc_poly` |
| val | [`PBWNormalForm`](../sig/MAGMA_ALG_FP.md#val-pbwnormalform) | `'a FpAlg.pbw_alg * 'a FpAlg.nc_poly -> 'a FpAlg.nc_poly` |
| val | [`QuotientAlgebra`](../sig/MAGMA_ALG_FP.md#val-quotientalgebra) | `budget -> 'a FpAlg.free_alg * 'a FpAlg.nc_poly list -> ('a FpAlg.fp_alg, 'a gb_partial) MathError.decision` |
| val | [`WeylAlgebra`](../sig/MAGMA_ALG_FP.md#val-weylalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a FpAlg.pbw_alg` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_fp.sml; do not edit.</sub>
