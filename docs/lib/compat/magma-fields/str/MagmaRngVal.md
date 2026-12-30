# structure MagmaRngVal

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngVal**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_VAL`](../sig/MAGMA_RNG_VAL.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../../lib/compat/magma/fields/magma_alg_ext.sml) |

## Synopsis

```sml
structure MagmaRngVal :> MAGMA_RNG_VAL where type rat_vr = ValRing.rat_vr and type rat_elt = ValRing.rat_elt and type 'k fun_vr = 'k ValRing.fun_vr
```

Magma V2.30 typed Valuation Rings compatibility facade (`H54`).

## Members

What each means is on [`MAGMA_RNG_VAL`](../sig/MAGMA_RNG_VAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`fun_elt`](../sig/MAGMA_RNG_VAL.md#type-fun_elt) | `'a vector * 'a vector` |
| type | [`fun_vr`](../sig/MAGMA_RNG_VAL.md#type-fun_vr) | `'a ValRing.fun_vr` |
| type | [`rat_elt`](../sig/MAGMA_RNG_VAL.md#type-rat_elt) | `ValRing.rat_elt` |
| type | [`rat_vr`](../sig/MAGMA_RNG_VAL.md#type-rat_vr) | `ValRing.rat_vr` |
| val | [`FunEuclideanContext`](../sig/MAGMA_RNG_VAL.md#val-funeuclideancontext) | `'a ValRing.fun_vr -> {divRem : 'a fun_elt * 'a fun_elt -> 'a fun_elt * 'a fun_elt, exactDiv : 'a fun_elt * 'a fun_elt -> 'a fun_elt option, gcd : 'a fun_elt * 'a fun_elt -> 'a fun_elt, gcdExt : 'a fun_elt * 'a fun_elt -> {g : 'a fun_elt, u : 'a fun_elt, v : 'a fun_elt}, ring : {add : 'a fun_elt * 'a fun_elt -> 'a fun_elt, characteristic : IntInf.int, compare : 'a fun_elt * 'a fun_elt -> order, equal : 'a fun_elt * 'a fun_elt -> bool, fromInt : IntInf.int -> 'a fun_elt, invOpt : 'a fun_elt -> 'a fun_elt option, isCommutative : bool, isZero : 'a fun_elt -> bool, mul : 'a fun_elt * 'a fun_elt -> 'a fun_elt, name : string, neg : 'a fun_elt -> 'a fun_elt, one : 'a fun_elt, sub : 'a fun_elt * 'a fun_elt -> 'a fun_elt, toString : 'a fun_elt -> string, zero : 'a fun_elt}, unitNormal : 'a fun_elt -> {canonical : 'a fun_elt, unitPart : 'a fun_elt}}` |
| val | [`FunUniformizer`](../sig/MAGMA_RNG_VAL.md#val-fununiformizer) | `'a ValRing.fun_vr -> 'a fun_elt` |
| val | [`FunValuation`](../sig/MAGMA_RNG_VAL.md#val-funvaluation) | `'a ValRing.fun_vr * 'a fun_elt -> int option` |
| val | [`RatDivRem`](../sig/MAGMA_RNG_VAL.md#val-ratdivrem) | `ValRing.rat_vr * ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt * ValRing.rat_elt` |
| val | [`RatEmbed`](../sig/MAGMA_RNG_VAL.md#val-ratembed) | `ValRing.rat_vr * Rational.t -> ValRing.rat_elt` |
| val | [`RatEuclideanContext`](../sig/MAGMA_RNG_VAL.md#val-rateuclideancontext) | `ValRing.rat_vr -> {divRem : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt * ValRing.rat_elt, exactDiv : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt option, gcd : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt, gcdExt : ValRing.rat_elt * ValRing.rat_elt -> {g : ValRing.rat_elt, u : ValRing.rat_elt, v : ValRing.rat_elt}, ring : {add : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt, characteristic : IntInf.int, compare : ValRing.rat_elt * ValRing.rat_elt -> order, equal : ValRing.rat_elt * ValRing.rat_elt -> bool, fromInt : IntInf.int -> ValRing.rat_elt, invOpt : ValRing.rat_elt -> ValRing.rat_elt option, isCommutative : bool, isZero : ValRing.rat_elt -> bool, mul : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt, name : string, neg : ValRing.rat_elt -> ValRing.rat_elt, one : ValRing.rat_elt, sub : ValRing.rat_elt * ValRing.rat_elt -> ValRing.rat_elt, toString : ValRing.rat_elt -> string, zero : ValRing.rat_elt}, unitNormal : ValRing.rat_elt -> {canonical : ValRing.rat_elt, unitPart : ValRing.rat_elt}}` |
| val | [`RatPrime`](../sig/MAGMA_RNG_VAL.md#val-ratprime) | `ValRing.rat_vr -> IntInf.int` |
| val | [`RatToRational`](../sig/MAGMA_RNG_VAL.md#val-rattorational) | `ValRing.rat_elt -> Rational.t` |
| val | [`RatUniformizer`](../sig/MAGMA_RNG_VAL.md#val-ratuniformizer) | `ValRing.rat_vr -> ValRing.rat_elt` |
| val | [`RatValuation`](../sig/MAGMA_RNG_VAL.md#val-ratvaluation) | `ValRing.rat_vr * ValRing.rat_elt -> int option` |
| val | [`ValuationRingFunAtInfinity`](../sig/MAGMA_RNG_VAL.md#val-valuationringfunatinfinity) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a ValRing.fun_vr` |
| val | [`ValuationRingFunAtPoly`](../sig/MAGMA_RNG_VAL.md#val-valuationringfunatpoly) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector -> 'a ValRing.fun_vr` |
| val | [`ValuationRingRat`](../sig/MAGMA_RNG_VAL.md#val-valuationringrat) | `IntInf.int -> ValRing.rat_vr` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_alg\_ext.sml; do not edit.</sub>
