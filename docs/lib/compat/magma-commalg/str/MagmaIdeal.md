# structure MagmaIdeal

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaIdeal**

|  |  |
| --- | --- |
| Signature | [`MAGMA_IDEAL`](../sig/MAGMA_IDEAL.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_ideal.sml](../../../../../lib/compat/magma/commalg/magma_ideal.sml) |

## Synopsis

```sml
structure MagmaIdeal :> MAGMA_IDEAL
```

Typed Magma V2.30 polynomial ideal facade (`H116`: [`Ideal`](../sig/MAGMA_IDEAL.md#val-ideal)), dispatching
directly to [`PolyIdeal`](../../../math/commalg/str/PolyIdeal.md).

## Members

What each means is on [`MAGMA_IDEAL`](../sig/MAGMA_IDEAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ideal`](../sig/MAGMA_IDEAL.md#type-ideal) | *a type of its own* |
| val | [`Basis`](../sig/MAGMA_IDEAL.md#val-basis) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`ColonIdeal`](../sig/MAGMA_IDEAL.md#val-colonideal) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal * 'a ideal -> ('a ideal, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Dimension`](../sig/MAGMA_IDEAL.md#val-dimension) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal -> (int, 'a MPoly.mpoly list) MathError.decision` |
| val | [`EliminationIdeal`](../sig/MAGMA_IDEAL.md#val-eliminationideal) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal * int list -> ('a ideal, 'a MPoly.mpoly list) MathError.decision` |
| val | [`HilbertPolynomial`](../sig/MAGMA_IDEAL.md#val-hilbertpolynomial) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal -> (RatPoly.t, 'a MPoly.mpoly list) MathError.decision` |
| val | [`HilbertSeries`](../sig/MAGMA_IDEAL.md#val-hilbertseries) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal -> (IntPoly.t * int, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Ideal`](../sig/MAGMA_IDEAL.md#val-ideal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {order : GroebnerCtx.mono_order, spec : {vars : string vector}} * 'a MPoly.mpoly list -> 'a ideal` |
| val | [`IsEqual`](../sig/MAGMA_IDEAL.md#val-isequal) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal * 'a ideal -> bool` |
| val | [`IsIn`](../sig/MAGMA_IDEAL.md#val-isin) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a MPoly.mpoly * 'a ideal -> bool` |
| val | [`Meet`](../sig/MAGMA_IDEAL.md#val-meet) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal * 'a ideal -> ('a ideal, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Normalization`](../sig/MAGMA_IDEAL.md#val-normalization) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * ('a vector -> 'a * ('a vector * int) list) * 'a ideal -> ({relations : 'a MPoly.mpoly list, spec : {vars : string vector}}, 'a MPoly.mpoly list) MathError.decision` |
| val | [`PrimaryDecomposition`](../sig/MAGMA_IDEAL.md#val-primarydecomposition) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * ('a vector -> 'a * ('a vector * int) list) * 'a ideal -> ('a ideal list * 'a ideal list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Radical`](../sig/MAGMA_IDEAL.md#val-radical) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * ('a vector -> 'a * ('a vector * int) list) * 'a ideal -> ('a ideal, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Saturation`](../sig/MAGMA_IDEAL.md#val-saturation) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a ideal * 'a ideal -> ('a ideal * int, 'a MPoly.mpoly list) MathError.decision` |
| val | [`TriangularDecomposition`](../sig/MAGMA_IDEAL.md#val-triangulardecomposition) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * ('a vector -> 'a * ('a vector * int) list) * 'a ideal -> ('a ideal list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`Variety`](../sig/MAGMA_IDEAL.md#val-variety) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * ('a vector -> 'a * ('a vector * int) list) * 'a ideal -> ('a vector list, 'a MPoly.mpoly list) MathError.decision` |
| val | [`VarietyAlgClosure`](../sig/MAGMA_IDEAL.md#val-varietyalgclosure) | `{maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int} * 'a AlgClosure.closure * 'a ideal -> ('a AlgClosure.closure * 'a AlgClosure.elt vector list, 'a MPoly.mpoly list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_ideal.sml; do not edit.</sub>
