# structure Montes

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Montes**

|  |  |
| --- | --- |
| Signature | [`MONTES`](../sig/MONTES.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/math/nf/montes.sml](../../../../../lib/math/nf/montes.sml) |

## Synopsis

```sml
structure Montes :> MONTES
```

## Members

What each means is on [`MONTES`](../sig/MONTES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`max_order_result`](../sig/MONTES.md#type-max_order_result) | `{basis : RatPoly.t vector, basisDen : IntInf.int, basisMat : IntMat.t, certified : bool, disc : IntInf.int, index : IntInf.int, poly : IntPoly.t, polyDisc : IntInf.int}` |
| type | [`om_level`](../sig/MONTES.md#type-om_level) | `{inertiaStep : int, orderLevel : int, phi : IntPoly.t, residualField : FiniteField.field, residualPoly : FiniteField.elt vector, slopeDen : int, slopeNum : int}` |
| type | [`om_type`](../sig/MONTES.md#type-om_type) | `{inertiaDeg : int, levels : om_level list, liftPrec : int, localDeg : int, localFactorApprox : IntPoly.t, okutsuBasis : RatPoly.t vector, omOrder : int, prime : IntInf.int, ramIndex : int}` |
| type | [`ord_ideal`](../sig/MONTES.md#type-ord_ideal) | *a type of its own* |
| type | [`order`](../sig/MONTES.md#type-order) | *a type of its own* |
| type | [`picard_data`](../sig/MONTES.md#type-picard_data) | `{classMap : ord_ideal -> AbelianGroup.elt, gens : ord_ideal list, group : {freeRank : int, invariants : IntInf.int list}, isPrincipal : ord_ideal -> Nf.elt option, order : Montes.order}` |
| type | [`prime_dec_entry`](../sig/MONTES.md#type-prime_dec_entry) | `{ideal : Ideal.t option, inertiaDeg : int, norm : IntInf.int, omType : om_type, primeIdeal : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} option, ramIndex : int, twoEltGen : RatPoly.t}` |
| val | [`colonIdeal`](../sig/MONTES.md#val-colonideal) | `Montes.order * ord_ideal * ord_ideal -> ord_ideal` |
| val | [`conductor`](../sig/MONTES.md#val-conductor) | `Montes.order -> {maxIdeal : Ideal.t, ordIdeal : ord_ideal}` |
| val | [`equationOrder`](../sig/MONTES.md#val-equationorder) | `Nf.t -> Montes.order` |
| val | [`isInvertibleIdeal`](../sig/MONTES.md#val-isinvertibleideal) | `Montes.order * ord_ideal -> bool` |
| val | [`isMaximalOrder`](../sig/MONTES.md#val-ismaximalorder) | `Montes.order -> bool` |
| val | [`maximalOrder`](../sig/MONTES.md#val-maximalorder) | `IntPoly.t -> max_order_result` |
| val | [`maximalOrderOfNf`](../sig/MONTES.md#val-maximalorderofnf) | `Nf.t -> Montes.order` |
| val | [`multiplicatorRing`](../sig/MONTES.md#val-multiplicatorring) | `Montes.order * ord_ideal -> Montes.order` |
| val | [`omTypes`](../sig/MONTES.md#val-omtypes) | `IntPoly.t * IntInf.int -> om_type list` |
| val | [`ordIdealAdd`](../sig/MONTES.md#val-ordidealadd) | `Montes.order * ord_ideal * ord_ideal -> ord_ideal` |
| val | [`ordIdealContains`](../sig/MONTES.md#val-ordidealcontains) | `ord_ideal * Nf.elt -> bool` |
| val | [`ordIdealEqual`](../sig/MONTES.md#val-ordidealequal) | `ord_ideal * ord_ideal -> bool` |
| val | [`ordIdealFromGens`](../sig/MONTES.md#val-ordidealfromgens) | `Montes.order * Nf.elt list -> ord_ideal` |
| val | [`ordIdealFromMax`](../sig/MONTES.md#val-ordidealfrommax) | `Montes.order * Ideal.t -> ord_ideal` |
| val | [`ordIdealIntersect`](../sig/MONTES.md#val-ordidealintersect) | `Montes.order * ord_ideal * ord_ideal -> ord_ideal` |
| val | [`ordIdealMul`](../sig/MONTES.md#val-ordidealmul) | `Montes.order * ord_ideal * ord_ideal -> ord_ideal` |
| val | [`ordIdealNorm`](../sig/MONTES.md#val-ordidealnorm) | `Montes.order * ord_ideal -> Rational.t` |
| val | [`ordIdealToMatrix`](../sig/MONTES.md#val-ordidealtomatrix) | `ord_ideal -> IntMat.t * IntInf.int` |
| val | [`orderAsIdeal`](../sig/MONTES.md#val-orderasideal) | `Montes.order -> ord_ideal` |
| val | [`orderBasis`](../sig/MONTES.md#val-orderbasis) | `Montes.order -> Nf.elt vector` |
| val | [`orderBasisMat`](../sig/MONTES.md#val-orderbasismat) | `Montes.order -> IntMat.t` |
| val | [`orderContains`](../sig/MONTES.md#val-ordercontains) | `Montes.order * Nf.elt -> bool` |
| val | [`orderDisc`](../sig/MONTES.md#val-orderdisc) | `Montes.order -> IntInf.int` |
| val | [`orderEqual`](../sig/MONTES.md#val-orderequal) | `Montes.order * Montes.order -> bool` |
| val | [`orderFromBasis`](../sig/MONTES.md#val-orderfrombasis) | `Nf.t * IntMat.t -> Montes.order` |
| val | [`orderFromConductor`](../sig/MONTES.md#val-orderfromconductor) | `Nf.t * IntInf.int -> Montes.order` |
| val | [`orderIndex`](../sig/MONTES.md#val-orderindex) | `Montes.order -> IntInf.int` |
| val | [`orderNf`](../sig/MONTES.md#val-ordernf) | `Montes.order -> Nf.t` |
| val | [`pMaximalOrder`](../sig/MONTES.md#val-pmaximalorder) | `IntPoly.t * IntInf.int -> max_order_result` |
| val | [`picardGroup`](../sig/MONTES.md#val-picardgroup) | `Bnf.t * Montes.order -> picard_data` |
| val | [`primeDecomposition`](../sig/MONTES.md#val-primedecomposition) | `IntPoly.t * IntInf.int -> prime_dec_entry list` |
| val | [`primeDecompositionNf`](../sig/MONTES.md#val-primedecompositionnf) | `Nf.t * IntInf.int -> prime_dec_entry list` |
| val | [`suborder`](../sig/MONTES.md#val-suborder) | `Nf.t * Nf.elt list -> Montes.order` |

---

<sub>Generated by runedoc from lib/math/nf/montes.sml; do not edit.</sub>
