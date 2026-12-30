# structure EtaleAlg

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **EtaleAlg**

|  |  |
| --- | --- |
| Signature | [`ETALE_ALG`](../sig/ETALE_ALG.md) |
| Status | required |
| Members | 79 |
| Tests | not listed |
| Source | [lib/math/nf/etale\_alg.sml](../../../../../lib/math/nf/etale_alg.sml) |

## Synopsis

```sml
structure EtaleAlg :> ETALE_ALG
```

## Members

What each means is on [`ETALE_ALG`](../sig/ETALE_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt`](../sig/ETALE_ALG.md#type-elt) | *a type of its own* |
| type | [`icm_data`](../sig/ETALE_ALG.md#type-icm_data) | `{classes : icm_entry list, order : EtaleAlg.order, overorders : EtaleAlg.order list, size : int, weakClasses : ideal list}` |
| type | [`icm_entry`](../sig/ETALE_ALG.md#type-icm_entry) | `{ideal : ideal, isInvertibleInOrder : bool, multiplicatorRing : EtaleAlg.order}` |
| type | [`ideal`](../sig/ETALE_ALG.md#type-ideal) | *a type of its own* |
| type | [`order`](../sig/ETALE_ALG.md#type-order) | *a type of its own* |
| type | [`picard_data`](../sig/ETALE_ALG.md#type-picard_data) | `{elements : ideal list, gens : ideal list, group : {freeRank : int, invariants : IntInf.int list}, isPrincipal : ideal -> elt option, order : EtaleAlg.order}` |
| type | [`t`](../sig/ETALE_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/ETALE_ALG.md#val-add) | `t * elt * elt -> elt` |
| val | [`charPoly`](../sig/ETALE_ALG.md#val-charpoly) | `t * elt -> RatPoly.t` |
| val | [`colonIdeal`](../sig/ETALE_ALG.md#val-colonideal) | `t * ideal * ideal -> ideal` |
| val | [`components`](../sig/ETALE_ALG.md#val-components) | `t -> Nf.t list` |
| val | [`conductor`](../sig/ETALE_ALG.md#val-conductor) | `EtaleAlg.order -> ideal` |
| val | [`definingPolyOpt`](../sig/ETALE_ALG.md#val-definingpolyopt) | `t -> IntPoly.t option` |
| val | [`dimension`](../sig/ETALE_ALG.md#val-dimension) | `t -> int` |
| val | [`discriminant`](../sig/ETALE_ALG.md#val-discriminant) | `t -> IntInf.int` |
| val | [`equal`](../sig/ETALE_ALG.md#val-equal) | `elt * elt -> bool` |
| val | [`equationOrder`](../sig/ETALE_ALG.md#val-equationorder) | `t -> EtaleAlg.order` |
| val | [`fromComponents`](../sig/ETALE_ALG.md#val-fromcomponents) | `t * Nf.elt list -> elt` |
| val | [`fromCoords`](../sig/ETALE_ALG.md#val-fromcoords) | `t * Rational.t vector -> elt` |
| val | [`fromFields`](../sig/ETALE_ALG.md#val-fromfields) | `Nf.t list -> t` |
| val | [`fromInt`](../sig/ETALE_ALG.md#val-fromint) | `t * IntInf.int -> elt` |
| val | [`fromPoly`](../sig/ETALE_ALG.md#val-frompoly) | `IntPoly.t * int -> t` |
| val | [`fromRat`](../sig/ETALE_ALG.md#val-fromrat) | `t * Rational.t -> elt` |
| val | [`fromRatPoly`](../sig/ETALE_ALG.md#val-fromratpoly) | `RatPoly.t * int -> t` |
| val | [`idealAdd`](../sig/ETALE_ALG.md#val-idealadd) | `t * ideal * ideal -> ideal` |
| val | [`idealClassMonoid`](../sig/ETALE_ALG.md#val-idealclassmonoid) | `EtaleAlg.order -> icm_data` |
| val | [`idealContains`](../sig/ETALE_ALG.md#val-idealcontains) | `ideal * elt -> bool` |
| val | [`idealEqual`](../sig/ETALE_ALG.md#val-idealequal) | `ideal * ideal -> bool` |
| val | [`idealFromBasis`](../sig/ETALE_ALG.md#val-idealfrombasis) | `EtaleAlg.order * RatMat.t -> ideal` |
| val | [`idealFromGens`](../sig/ETALE_ALG.md#val-idealfromgens) | `EtaleAlg.order * elt list -> ideal` |
| val | [`idealIndex`](../sig/ETALE_ALG.md#val-idealindex) | `ideal * ideal -> Rational.t` |
| val | [`idealIntersect`](../sig/ETALE_ALG.md#val-idealintersect) | `t * ideal * ideal -> ideal` |
| val | [`idealMul`](../sig/ETALE_ALG.md#val-idealmul) | `t * ideal * ideal -> ideal` |
| val | [`idealScale`](../sig/ETALE_ALG.md#val-idealscale) | `t * elt * ideal -> ideal` |
| val | [`idealSubset`](../sig/ETALE_ALG.md#val-idealsubset) | `ideal * ideal -> bool` |
| val | [`idealToMatrix`](../sig/ETALE_ALG.md#val-idealtomatrix) | `ideal -> IntMat.t * IntInf.int` |
| val | [`idempotents`](../sig/ETALE_ALG.md#val-idempotents) | `t -> elt list` |
| val | [`inv`](../sig/ETALE_ALG.md#val-inv) | `t * elt -> elt` |
| val | [`invOpt`](../sig/ETALE_ALG.md#val-invopt) | `t * elt -> elt option` |
| val | [`isBass`](../sig/ETALE_ALG.md#val-isbass) | `EtaleAlg.order -> bool` |
| val | [`isGorenstein`](../sig/ETALE_ALG.md#val-isgorenstein) | `EtaleAlg.order -> bool` |
| val | [`isInvertible`](../sig/ETALE_ALG.md#val-isinvertible) | `EtaleAlg.order * ideal -> bool` |
| val | [`isIsomorphicIdeal`](../sig/ETALE_ALG.md#val-isisomorphicideal) | `EtaleAlg.order * ideal * ideal -> elt option` |
| val | [`isOrder`](../sig/ETALE_ALG.md#val-isorder) | `t * RatMat.t -> bool` |
| val | [`isUnit`](../sig/ETALE_ALG.md#val-isunit) | `elt -> bool` |
| val | [`isWeaklyEquivalent`](../sig/ETALE_ALG.md#val-isweaklyequivalent) | `t * ideal * ideal -> bool` |
| val | [`isZero`](../sig/ETALE_ALG.md#val-iszero) | `elt -> bool` |
| val | [`maximalOrder`](../sig/ETALE_ALG.md#val-maximalorder) | `t -> EtaleAlg.order` |
| val | [`minPoly`](../sig/ETALE_ALG.md#val-minpoly) | `t * elt -> RatPoly.t` |
| val | [`mul`](../sig/ETALE_ALG.md#val-mul) | `t * elt * elt -> elt` |
| val | [`multiplicatorRing`](../sig/ETALE_ALG.md#val-multiplicatorring) | `t * ideal -> EtaleAlg.order` |
| val | [`neg`](../sig/ETALE_ALG.md#val-neg) | `t * elt -> elt` |
| val | [`norm`](../sig/ETALE_ALG.md#val-norm) | `t * elt -> Rational.t` |
| val | [`numComponents`](../sig/ETALE_ALG.md#val-numcomponents) | `t -> int` |
| val | [`one`](../sig/ETALE_ALG.md#val-one) | `t -> elt` |
| val | [`orderAlg`](../sig/ETALE_ALG.md#val-orderalg) | `EtaleAlg.order -> t` |
| val | [`orderAsIdeal`](../sig/ETALE_ALG.md#val-orderasideal) | `EtaleAlg.order -> ideal` |
| val | [`orderBasis`](../sig/ETALE_ALG.md#val-orderbasis) | `EtaleAlg.order -> elt vector` |
| val | [`orderBasisMat`](../sig/ETALE_ALG.md#val-orderbasismat) | `EtaleAlg.order -> IntMat.t` |
| val | [`orderContains`](../sig/ETALE_ALG.md#val-ordercontains) | `EtaleAlg.order * elt -> bool` |
| val | [`orderDisc`](../sig/ETALE_ALG.md#val-orderdisc) | `EtaleAlg.order -> IntInf.int` |
| val | [`orderEqual`](../sig/ETALE_ALG.md#val-orderequal) | `EtaleAlg.order * EtaleAlg.order -> bool` |
| val | [`orderFromBasis`](../sig/ETALE_ALG.md#val-orderfrombasis) | `t * RatMat.t -> EtaleAlg.order` |
| val | [`orderFromGens`](../sig/ETALE_ALG.md#val-orderfromgens) | `t * elt list -> EtaleAlg.order` |
| val | [`orderIndex`](../sig/ETALE_ALG.md#val-orderindex) | `EtaleAlg.order -> IntInf.int` |
| val | [`orderSubset`](../sig/ETALE_ALG.md#val-ordersubset) | `EtaleAlg.order * EtaleAlg.order -> bool` |
| val | [`overorders`](../sig/ETALE_ALG.md#val-overorders) | `EtaleAlg.order -> EtaleAlg.order list` |
| val | [`picardGroup`](../sig/ETALE_ALG.md#val-picardgroup) | `EtaleAlg.order -> picard_data` |
| val | [`pow`](../sig/ETALE_ALG.md#val-pow) | `t * elt * IntInf.int -> elt` |
| val | [`primitiveEltOpt`](../sig/ETALE_ALG.md#val-primitiveeltopt) | `t -> elt option` |
| val | [`ringCtx`](../sig/ETALE_ALG.md#val-ringctx) | `t -> {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}` |
| val | [`scale`](../sig/ETALE_ALG.md#val-scale) | `t * Rational.t * elt -> elt` |
| val | [`sub`](../sig/ETALE_ALG.md#val-sub) | `t * elt * elt -> elt` |
| val | [`toComponents`](../sig/ETALE_ALG.md#val-tocomponents) | `elt -> Nf.elt list` |
| val | [`toCoords`](../sig/ETALE_ALG.md#val-tocoords) | `elt -> Rational.t vector` |
| val | [`trace`](../sig/ETALE_ALG.md#val-trace) | `t * elt -> Rational.t` |
| val | [`traceDual`](../sig/ETALE_ALG.md#val-tracedual) | `EtaleAlg.order -> ideal` |
| val | [`weakEquivalenceClasses`](../sig/ETALE_ALG.md#val-weakequivalenceclasses) | `EtaleAlg.order -> ideal list` |
| val | [`zero`](../sig/ETALE_ALG.md#val-zero) | `t -> elt` |

---

<sub>Generated by runedoc from lib/math/nf/etale\_alg.sml; do not edit.</sub>
