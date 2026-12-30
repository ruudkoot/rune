# structure MagmaPMod

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaPMod**

|  |  |
| --- | --- |
| Signature | [`MAGMA_PMOD`](../sig/MAGMA_PMOD.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_pmod.sml](../../../../../lib/compat/magma/commalg/magma_pmod.sml) |

## Synopsis

```sml
structure MagmaPMod :> MAGMA_PMOD
```

Typed Magma V2.30 multivariate polynomial module facade (`H119`: `ModMPol`),
dispatching directly to [`PModule`](../../../math/commalg/str/PModule.md).

## Members

What each means is on [`MAGMA_PMOD`](../sig/MAGMA_PMOD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`betti_table`](../sig/MAGMA_PMOD.md#type-betti_table) | `{entries : int vector vector, maxHomDeg : int, maxShift : int, minShift : int}` |
| type | [`free_res`](../sig/MAGMA_PMOD.md#type-free_res) | `{betti : betti_table, differentials : 'a MPoly.mpoly vector vector vector, isMinimal : bool, ranks : int vector, shifts : int vector vector}` |
| type | [`mod_mpol`](../sig/MAGMA_PMOD.md#type-mod_mpol) | *a type of its own* |
| val | [`Annihilator`](../sig/MAGMA_PMOD.md#val-annihilator) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`BettiTable`](../sig/MAGMA_PMOD.md#val-bettitable) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> (betti_table, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`Depth`](../sig/MAGMA_PMOD.md#val-depth) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`Ext`](../sig/MAGMA_PMOD.md#val-ext) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * int * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`FittingIdeal`](../sig/MAGMA_PMOD.md#val-fittingideal) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol * int -> ('a MPoly.mpoly list, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`FreeModule`](../sig/MAGMA_PMOD.md#val-freemodule) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * int vector -> 'a mod_mpol` |
| val | [`Hom`](../sig/MAGMA_PMOD.md#val-hom) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`HomologicalDimension`](../sig/MAGMA_PMOD.md#val-homologicaldimension) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`MinimalFreeResolution`](../sig/MAGMA_PMOD.md#val-minimalfreeresolution) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> ('a free_res, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`QuotientModule`](../sig/MAGMA_PMOD.md#val-quotientmodule) | `'a mod_mpol * 'a MPoly.mpoly vector list -> 'a mod_mpol` |
| val | [`Regularity`](../sig/MAGMA_PMOD.md#val-regularity) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> (int, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`Submodule`](../sig/MAGMA_PMOD.md#val-submodule) | `'a mod_mpol * 'a MPoly.mpoly vector list -> 'a mod_mpol` |
| val | [`SyzygyModule`](../sig/MAGMA_PMOD.md#val-syzygymodule) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision` |
| val | [`Tor`](../sig/MAGMA_PMOD.md#val-tor) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * int * 'a mod_mpol * 'a mod_mpol -> ('a mod_mpol, 'a MPoly.mpoly vector list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_pmod.sml; do not edit.</sub>
