# structure PModule

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PModule**

|  |  |
| --- | --- |
| Signature | [`P_MODULE`](../sig/P_MODULE.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/math/commalg/pmodule.sml](../../../../../lib/math/commalg/pmodule.sml) |

## Synopsis

```sml
structure PModule :> P_MODULE
```

## Members

What each means is on [`P_MODULE`](../sig/P_MODULE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`betti_table`](../sig/P_MODULE.md#type-betti_table) | `{entries : int vector vector, maxHomDeg : int, maxShift : int, minShift : int}` |
| type | [`budget`](../sig/P_MODULE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBasisSize : int, maxDegree : int, maxMatrixCols : int, maxMatrixRows : int, maxNnz : int, maxSPolys : int, maxTerms : int}` |
| type | [`free_resolution`](../sig/P_MODULE.md#type-free_resolution) | `{betti : betti_table, differentials : 'a mod_elt vector vector, isMinimal : bool, ranks : int vector, shifts : int vector vector}` |
| type | [`mod_elt`](../sig/P_MODULE.md#type-mod_elt) | `'a MPoly.mpoly vector` |
| datatype | [`module_order`](../sig/P_MODULE.md#type-module_order) | `TOP` &#124; `POT` |
| type | [`pmodule`](../sig/P_MODULE.md#type-pmodule) | *a type of its own* |
| val | [`annihilator`](../sig/P_MODULE.md#val-annihilator) | `budget -> 'a pmodule -> ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision` |
| val | [`bettiTable`](../sig/P_MODULE.md#val-bettitable) | `budget -> 'a pmodule -> (betti_table, 'a mod_elt list) MathError.decision` |
| val | [`depth`](../sig/P_MODULE.md#val-depth) | `budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision` |
| val | [`equal`](../sig/P_MODULE.md#val-equal) | `budget -> 'a pmodule * 'a pmodule -> bool` |
| val | [`extModule`](../sig/P_MODULE.md#val-extmodule) | `budget -> int * 'a pmodule * 'a pmodule -> ('a pmodule, 'a mod_elt list) MathError.decision` |
| val | [`fittingIdeal`](../sig/P_MODULE.md#val-fittingideal) | `budget -> 'a pmodule * int -> ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision` |
| val | [`free`](../sig/P_MODULE.md#val-free) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {vars : string vector} * module_order * int vector -> 'a pmodule` |
| val | [`gens`](../sig/P_MODULE.md#val-gens) | `'a pmodule -> 'a mod_elt list` |
| val | [`groebnerBasis`](../sig/P_MODULE.md#val-groebnerbasis) | `budget -> 'a pmodule -> ('a pmodule * 'a mod_elt list, 'a mod_elt list) MathError.decision` |
| val | [`hilbertSeries`](../sig/P_MODULE.md#val-hilbertseries) | `budget -> 'a pmodule -> ({denominatorExp : int, numerator : IntPoly.t}, 'a mod_elt list) MathError.decision` |
| val | [`homModule`](../sig/P_MODULE.md#val-hommodule) | `budget -> 'a pmodule * 'a pmodule -> ('a pmodule, 'a mod_elt list) MathError.decision` |
| val | [`intersect`](../sig/P_MODULE.md#val-intersect) | `budget -> 'a pmodule * 'a pmodule -> ('a pmodule, 'a mod_elt list) MathError.decision` |
| val | [`isMember`](../sig/P_MODULE.md#val-ismember) | `budget -> 'a pmodule * 'a mod_elt -> bool` |
| val | [`isZero`](../sig/P_MODULE.md#val-iszero) | `budget -> 'a pmodule -> bool` |
| val | [`minimalFreeResolution`](../sig/P_MODULE.md#val-minimalfreeresolution) | `budget -> 'a pmodule -> ('a free_resolution, 'a mod_elt list) MathError.decision` |
| val | [`normalForm`](../sig/P_MODULE.md#val-normalform) | `budget -> 'a pmodule * 'a mod_elt -> ('a mod_elt, 'a mod_elt list) MathError.decision` |
| val | [`projectiveDimension`](../sig/P_MODULE.md#val-projectivedimension) | `budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision` |
| val | [`quotient`](../sig/P_MODULE.md#val-quotient) | `'a pmodule * 'a mod_elt list -> 'a pmodule` |
| val | [`rank`](../sig/P_MODULE.md#val-rank) | `'a pmodule -> int` |
| val | [`regularity`](../sig/P_MODULE.md#val-regularity) | `budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision` |
| val | [`relations`](../sig/P_MODULE.md#val-relations) | `'a pmodule -> 'a mod_elt list` |
| val | [`shifts`](../sig/P_MODULE.md#val-shifts) | `'a pmodule -> int vector` |
| val | [`submodule`](../sig/P_MODULE.md#val-submodule) | `'a pmodule * 'a mod_elt list -> 'a pmodule` |
| val | [`sum`](../sig/P_MODULE.md#val-sum) | `'a pmodule * 'a pmodule -> 'a pmodule` |
| val | [`syzygyModule`](../sig/P_MODULE.md#val-syzygymodule) | `budget -> 'a pmodule -> ('a pmodule, 'a mod_elt list) MathError.decision` |
| val | [`torModule`](../sig/P_MODULE.md#val-tormodule) | `budget -> int * 'a pmodule * 'a pmodule -> ('a pmodule, 'a mod_elt list) MathError.decision` |
| val | [`verifyResolutionExact`](../sig/P_MODULE.md#val-verifyresolutionexact) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a free_resolution -> bool` |

---

<sub>Generated by runedoc from lib/math/commalg/pmodule.sml; do not edit.</sub>
