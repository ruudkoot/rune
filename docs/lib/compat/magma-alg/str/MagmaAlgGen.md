# structure MagmaAlgGen

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgGen**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_GEN`](../sig/MAGMA_ALG_GEN.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_gen.sml](../../../../../lib/compat/magma/alg/magma_alg_gen.sml) |

## Synopsis

```sml
structure MagmaAlgGen :> MAGMA_ALG_GEN where type 'k alg = 'k GenAlg.t and type 'k ideal = 'k GenAlg.ideal
```

Typed Magma V2.30 general algebra compatibility facade (`H88`: `AlgGen`),
dispatching directly to [`GenAlg`](../../../math/ncalg/str/GenAlg.md) and [`NcalgBudget`](../../../math/ncalg/str/NcalgBudget.md).

## Members

What each means is on [`MAGMA_ALG_GEN`](../sig/MAGMA_ALG_GEN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_GEN.md#type-alg) | `'a GenAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_GEN.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`ideal`](../sig/MAGMA_ALG_GEN.md#type-ideal) | `'a GenAlg.ideal` |
| val | [`Algebra`](../sig/MAGMA_ALG_GEN.md#val-algebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a GenAlg.t` |
| val | [`Annihilator`](../sig/MAGMA_ALG_GEN.md#val-annihilator) | `'a GenAlg.t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`Basis`](../sig/MAGMA_ALG_GEN.md#val-basis) | `'a GenAlg.t -> 'a vector vector` |
| val | [`Centre`](../sig/MAGMA_ALG_GEN.md#val-centre) | `'a GenAlg.t -> 'a GenAlg.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`Centroid`](../sig/MAGMA_ALG_GEN.md#val-centroid) | `'a GenAlg.t -> 'a vector vector list` |
| val | [`DefaultBudget`](../sig/MAGMA_ALG_GEN.md#val-defaultbudget) | `budget` |
| val | [`DerivationAlgebra`](../sig/MAGMA_ALG_GEN.md#val-derivationalgebra) | `'a GenAlg.t -> 'a vector vector list` |
| val | [`Dimension`](../sig/MAGMA_ALG_GEN.md#val-dimension) | `'a GenAlg.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_ALG_GEN.md#val-directsum) | `'a GenAlg.t * 'a GenAlg.t -> 'a GenAlg.t` |
| val | [`Ideal`](../sig/MAGMA_ALG_GEN.md#val-ideal) | `budget -> 'a GenAlg.t * 'a vector list -> 'a GenAlg.ideal` |
| val | [`IsAssociative`](../sig/MAGMA_ALG_GEN.md#val-isassociative) | `'a GenAlg.t -> bool` |
| val | [`IsCommutative`](../sig/MAGMA_ALG_GEN.md#val-iscommutative) | `'a GenAlg.t -> bool` |
| val | [`IsJordan`](../sig/MAGMA_ALG_GEN.md#val-isjordan) | `'a GenAlg.t -> bool` |
| val | [`IsLie`](../sig/MAGMA_ALG_GEN.md#val-islie) | `'a GenAlg.t -> bool` |
| val | [`IsUnitary`](../sig/MAGMA_ALG_GEN.md#val-isunitary) | `'a GenAlg.t -> bool * 'a vector option` |
| val | [`LeftIdeal`](../sig/MAGMA_ALG_GEN.md#val-leftideal) | `budget -> 'a GenAlg.t * 'a vector list -> 'a GenAlg.ideal` |
| val | [`LeftNucleus`](../sig/MAGMA_ALG_GEN.md#val-leftnucleus) | `'a GenAlg.t -> 'a VecSpace.t` |
| val | [`MidNucleus`](../sig/MAGMA_ALG_GEN.md#val-midnucleus) | `'a GenAlg.t -> 'a VecSpace.t` |
| val | [`Quotient`](../sig/MAGMA_ALG_GEN.md#val-quotient) | `'a GenAlg.t * 'a GenAlg.ideal -> 'a GenAlg.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`RepresentationMatrix`](../sig/MAGMA_ALG_GEN.md#val-representationmatrix) | `'a GenAlg.t * 'a vector * string -> 'a vector vector` |
| val | [`RightIdeal`](../sig/MAGMA_ALG_GEN.md#val-rightideal) | `budget -> 'a GenAlg.t * 'a vector list -> 'a GenAlg.ideal` |
| val | [`RightNucleus`](../sig/MAGMA_ALG_GEN.md#val-rightnucleus) | `'a GenAlg.t -> 'a VecSpace.t` |
| val | [`Subalgebra`](../sig/MAGMA_ALG_GEN.md#val-subalgebra) | `budget -> 'a GenAlg.t * 'a vector list -> 'a GenAlg.t * {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`TensorProduct`](../sig/MAGMA_ALG_GEN.md#val-tensorproduct) | `budget -> 'a GenAlg.t * 'a GenAlg.t -> 'a GenAlg.t` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_gen.sml; do not edit.</sub>
