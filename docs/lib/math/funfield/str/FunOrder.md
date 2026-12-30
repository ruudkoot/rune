# structure FunOrder

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FunOrder**

|  |  |
| --- | --- |
| Signature | [`FUN_ORDER`](../sig/FUN_ORDER.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/math/funfield/fun\_order.sml](../../../../../lib/math/funfield/fun_order.sml) |

## Synopsis

```sml
structure FunOrder :> FUN_ORDER
```

## Members

What each means is on [`FUN_ORDER`](../sig/FUN_ORDER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ideal`](../sig/FUN_ORDER.md#type-ideal) | *a type of its own* |
| type | [`order`](../sig/FUN_ORDER.md#type-order) | *a type of its own* |
| type | [`prime_factor`](../sig/FUN_ORDER.md#type-prime_factor) | `{antiUniformizer : 'a AlgFunField.elt, basePoly : 'a vector, ideal : 'a ideal, inertiaDeg : int, ramIndex : int, uniformizer : 'a AlgFunField.elt}` |
| val | [`basis`](../sig/FUN_ORDER.md#val-basis) | `'a FunOrder.order -> 'a AlgFunField.elt vector` |
| val | [`basisMatrix`](../sig/FUN_ORDER.md#val-basismatrix) | `'a FunOrder.order -> 'a RatFunc.rfrac vector vector` |
| val | [`basisMatrixInv`](../sig/FUN_ORDER.md#val-basismatrixinv) | `'a FunOrder.order -> 'a RatFunc.rfrac vector vector` |
| val | [`codifferent`](../sig/FUN_ORDER.md#val-codifferent) | `'a FunOrder.order -> 'a ideal` |
| val | [`decomposePrime`](../sig/FUN_ORDER.md#val-decomposeprime) | `'a FunOrder.order * 'a vector -> 'a prime_factor list` |
| val | [`dedekindCtx`](../sig/FUN_ORDER.md#val-dedekindctx) | `'a FunOrder.order -> {domain : {exactDiv : 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a AlgFunField.elt option, ring : {add : 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a AlgFunField.elt, characteristic : IntInf.int, compare : 'a AlgFunField.elt * 'a AlgFunField.elt -> order, equal : 'a AlgFunField.elt * 'a AlgFunField.elt -> bool, fromInt : IntInf.int -> 'a AlgFunField.elt, invOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, isCommutative : bool, isZero : 'a AlgFunField.elt -> bool, mul : 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a AlgFunField.elt, name : string, neg : 'a AlgFunField.elt -> 'a AlgFunField.elt, one : 'a AlgFunField.elt, sub : 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a AlgFunField.elt, toString : 'a AlgFunField.elt -> string, zero : 'a AlgFunField.elt}, unitNormal : 'a AlgFunField.elt -> {canonical : 'a AlgFunField.elt, unitPart : 'a AlgFunField.elt}}, idealAdd : 'a ideal * 'a ideal -> 'a ideal, idealFactor : 'a ideal -> ('a ideal * int) list, idealFromGens : 'a AlgFunField.elt list -> 'a ideal, idealMul : 'a ideal * 'a ideal -> 'a ideal, isPrincipal : 'a ideal -> 'a AlgFunField.elt option}` |
| val | [`degree`](../sig/FUN_ORDER.md#val-degree) | `'a FunOrder.order -> int` |
| val | [`different`](../sig/FUN_ORDER.md#val-different) | `'a FunOrder.order -> 'a ideal` |
| val | [`discriminant`](../sig/FUN_ORDER.md#val-discriminant) | `'a FunOrder.order -> 'a vector` |
| val | [`equationOrderFinite`](../sig/FUN_ORDER.md#val-equationorderfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`equationOrderInfinite`](../sig/FUN_ORDER.md#val-equationorderinfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`field`](../sig/FUN_ORDER.md#val-field) | `'a FunOrder.order -> 'a AlgFunField.field` |
| val | [`fromOrderCoords`](../sig/FUN_ORDER.md#val-fromordercoords) | `'a FunOrder.order * 'a RatFunc.rfrac vector -> 'a AlgFunField.elt` |
| val | [`idealAdd`](../sig/FUN_ORDER.md#val-idealadd) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealBasis`](../sig/FUN_ORDER.md#val-idealbasis) | `'a ideal -> 'a AlgFunField.elt vector` |
| val | [`idealColon`](../sig/FUN_ORDER.md#val-idealcolon) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealCompare`](../sig/FUN_ORDER.md#val-idealcompare) | `'a ideal * 'a ideal -> order` |
| val | [`idealContains`](../sig/FUN_ORDER.md#val-idealcontains) | `'a ideal * 'a AlgFunField.elt -> bool` |
| val | [`idealDenom`](../sig/FUN_ORDER.md#val-idealdenom) | `'a ideal -> 'a vector` |
| val | [`idealDiv`](../sig/FUN_ORDER.md#val-idealdiv) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealEqual`](../sig/FUN_ORDER.md#val-idealequal) | `'a ideal * 'a ideal -> bool` |
| val | [`idealFactor`](../sig/FUN_ORDER.md#val-idealfactor) | `'a ideal -> ('a prime_factor * int) list` |
| val | [`idealFromGens`](../sig/FUN_ORDER.md#val-idealfromgens) | `'a FunOrder.order * 'a AlgFunField.elt list -> 'a ideal` |
| val | [`idealFromHnf`](../sig/FUN_ORDER.md#val-idealfromhnf) | `'a FunOrder.order * 'a vector vector vector * 'a vector -> 'a ideal` |
| val | [`idealHnf`](../sig/FUN_ORDER.md#val-idealhnf) | `'a ideal -> 'a vector vector vector` |
| val | [`idealIntersect`](../sig/FUN_ORDER.md#val-idealintersect) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealInv`](../sig/FUN_ORDER.md#val-idealinv) | `'a ideal -> 'a ideal` |
| val | [`idealIsIntegral`](../sig/FUN_ORDER.md#val-idealisintegral) | `'a ideal -> bool` |
| val | [`idealMul`](../sig/FUN_ORDER.md#val-idealmul) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealNorm`](../sig/FUN_ORDER.md#val-idealnorm) | `'a ideal -> 'a RatFunc.rfrac` |
| val | [`idealOrder`](../sig/FUN_ORDER.md#val-idealorder) | `'a ideal -> 'a FunOrder.order` |
| val | [`idealPow`](../sig/FUN_ORDER.md#val-idealpow) | `'a ideal * int -> 'a ideal` |
| val | [`idealSubset`](../sig/FUN_ORDER.md#val-idealsubset) | `'a ideal * 'a ideal -> bool` |
| val | [`idealValuationAtPrime`](../sig/FUN_ORDER.md#val-idealvaluationatprime) | `'a prime_factor * 'a ideal -> int` |
| val | [`index`](../sig/FUN_ORDER.md#val-index) | `'a FunOrder.order -> 'a vector` |
| val | [`isInfinite`](../sig/FUN_ORDER.md#val-isinfinite) | `'a FunOrder.order -> bool` |
| val | [`isIntegral`](../sig/FUN_ORDER.md#val-isintegral) | `'a FunOrder.order * 'a AlgFunField.elt -> bool` |
| val | [`isMaximal`](../sig/FUN_ORDER.md#val-ismaximal) | `'a FunOrder.order -> bool` |
| val | [`maximalOrderFinite`](../sig/FUN_ORDER.md#val-maximalorderfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`maximalOrderInfinite`](../sig/FUN_ORDER.md#val-maximalorderinfinite) | `'a AlgFunField.field -> 'a FunOrder.order` |
| val | [`oneIdeal`](../sig/FUN_ORDER.md#val-oneideal) | `'a FunOrder.order -> 'a ideal` |
| val | [`pMaximalOrder`](../sig/FUN_ORDER.md#val-pmaximalorder) | `'a FunOrder.order * 'a vector -> 'a FunOrder.order` |
| val | [`principalIdeal`](../sig/FUN_ORDER.md#val-principalideal) | `'a FunOrder.order * 'a AlgFunField.elt -> 'a ideal` |
| val | [`toOrderCoords`](../sig/FUN_ORDER.md#val-toordercoords) | `'a FunOrder.order * 'a AlgFunField.elt -> 'a RatFunc.rfrac vector` |
| val | [`valuationAtPrime`](../sig/FUN_ORDER.md#val-valuationatprime) | `'a prime_factor * 'a AlgFunField.elt -> int` |

---

<sub>Generated by runedoc from lib/math/funfield/fun\_order.sml; do not edit.</sub>
