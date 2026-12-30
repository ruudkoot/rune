# structure JacHyp

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **JacHyp**

|  |  |
| --- | --- |
| Signature | [`JAC_HYP`](../sig/JAC_HYP.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/math/curve/jac\_hyp.sml](../../../../../lib/math/curve/jac_hyp.sml) |

## Synopsis

```sml
structure JacHyp :> JAC_HYP
```

## Members

What each means is on [`JAC_HYP`](../sig/JAC_HYP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`chabauty_result`](../sig/JAC_HYP.md#type-chabauty_result) | `{annihilatingDiff : (Padic.t * Padic.t) option, bound : int, discZeroCounts : (int * int) list, points : Rational.t Hyperell.point list, primeUsed : IntInf.int option, proven : bool}` |
| type | [`divisor`](../sig/JAC_HYP.md#type-divisor) | *a type of its own* |
| type | [`group_ff_result`](../sig/JAC_HYP.md#type-group_ff_result) | `{gens : FiniteField.elt divisor list, group : {freeRank : int, invariants : IntInf.int list}, lPoly : IntPoly.t, order : IntInf.int}` |
| type | [`igusa_clebsch`](../sig/JAC_HYP.md#type-igusa_clebsch) | `{i10 : Rational.t, i2 : Rational.t, i4 : Rational.t, i6 : Rational.t}` |
| type | [`kummer_point`](../sig/JAC_HYP.md#type-kummer_point) | `{k1 : Rational.t, k2 : Rational.t, k3 : Rational.t, k4 : Rational.t}` |
| type | [`kummer_surface`](../sig/JAC_HYP.md#type-kummer_surface) | `{curve : {p : Rational.t vector, q : Rational.t vector}, heightDiffBound : RealBall.t, quartic : Rational.t MPoly.mpoly}` |
| type | [`richelot_result`](../sig/JAC_HYP.md#type-richelot_result) | `{codomain : {p : Rational.t vector, q : Rational.t vector}, delta : Rational.t, domain : {p : Rational.t vector, q : Rational.t vector}, dualMapDivisor : Rational.t divisor -> Rational.t divisor, dualQuads : RatPoly.t * RatPoly.t * RatPoly.t, mapDivisor : Rational.t divisor -> Rational.t divisor}` |
| type | [`shioda_invs`](../sig/JAC_HYP.md#type-shioda_invs) | `{j10 : Rational.t, j2 : Rational.t, j3 : Rational.t, j4 : Rational.t, j5 : Rational.t, j6 : Rational.t, j7 : Rational.t, j8 : Rational.t, j9 : Rational.t}` |
| type | [`torsion_result`](../sig/JAC_HYP.md#type-torsion_result) | `{divisors : Rational.t divisor list, group : {freeRank : int, invariants : IntInf.int list}, order : int}` |
| type | [`two_selmer_result`](../sig/JAC_HYP.md#type-two_selmer_result) | `{badPrimes : IntInf.int list, componentDegrees : int list, localDims : (IntInf.int option * int) list, rankUpper : int, selmer2Dim : int, selmerBasis : Rational.t vector list, twoTorsionDim : int}` |
| val | [`absoluteIgusaInvariants`](../sig/JAC_HYP.md#val-absoluteigusainvariants) | `{p : Rational.t vector, q : Rational.t vector} -> Rational.t * Rational.t * Rational.t` |
| val | [`add`](../sig/JAC_HYP.md#val-add) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a divisor * 'a divisor -> 'a divisor` |
| val | [`canonicalHeight`](../sig/JAC_HYP.md#val-canonicalheight) | `int * {p : Rational.t vector, q : Rational.t vector} * Rational.t divisor -> RealBall.t` |
| val | [`chabauty0`](../sig/JAC_HYP.md#val-chabauty0) | `{p : Rational.t vector, q : Rational.t vector} -> chabauty_result` |
| val | [`chabautyColeman`](../sig/JAC_HYP.md#val-chabautycoleman) | `{p : Rational.t vector, q : Rational.t vector} * Rational.t divisor * IntInf.int option * int option -> chabauty_result` |
| val | [`equal`](../sig/JAC_HYP.md#val-equal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a divisor * 'a divisor -> bool` |
| val | [`fromMumford`](../sig/JAC_HYP.md#val-frommumford) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a vector * 'a vector -> 'a divisor` |
| val | [`fromPoint`](../sig/JAC_HYP.md#val-frompoint) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a Hyperell.point -> 'a divisor` |
| val | [`fromPointPair`](../sig/JAC_HYP.md#val-frompointpair) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a Hyperell.point * 'a Hyperell.point -> 'a divisor` |
| val | [`groupStructureFF`](../sig/JAC_HYP.md#val-groupstructureff) | `FiniteField.field * {p : FiniteField.elt vector, q : FiniteField.elt vector} -> group_ff_result` |
| val | [`igusaClebschInvariants`](../sig/JAC_HYP.md#val-igusaclebschinvariants) | `{p : Rational.t vector, q : Rational.t vector} -> igusa_clebsch` |
| val | [`igusaInvariants`](../sig/JAC_HYP.md#val-igusainvariants) | `{p : Rational.t vector, q : Rational.t vector} -> {j10 : Rational.t, j2 : Rational.t, j4 : Rational.t, j6 : Rational.t, j8 : Rational.t}` |
| val | [`isOnKummer`](../sig/JAC_HYP.md#val-isonkummer) | `kummer_surface * kummer_point -> bool` |
| val | [`isZero`](../sig/JAC_HYP.md#val-iszero) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a divisor -> bool` |
| val | [`kummerDouble`](../sig/JAC_HYP.md#val-kummerdouble) | `kummer_surface * kummer_point -> kummer_point` |
| val | [`kummerSurface`](../sig/JAC_HYP.md#val-kummersurface) | `int * {p : Rational.t vector, q : Rational.t vector} -> kummer_surface` |
| val | [`lPolyFF`](../sig/JAC_HYP.md#val-lpolyff) | `FiniteField.field * {p : FiniteField.elt vector, q : FiniteField.elt vector} -> IntPoly.t` |
| val | [`mul`](../sig/JAC_HYP.md#val-mul) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a divisor * IntInf.int -> 'a divisor` |
| val | [`mumfordU`](../sig/JAC_HYP.md#val-mumfordu) | `'a divisor -> 'a vector` |
| val | [`mumfordV`](../sig/JAC_HYP.md#val-mumfordv) | `'a divisor -> 'a vector` |
| val | [`naiveHeight`](../sig/JAC_HYP.md#val-naiveheight) | `kummer_point -> RealBall.t` |
| val | [`neg`](../sig/JAC_HYP.md#val-neg) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a divisor -> 'a divisor` |
| val | [`orderFF`](../sig/JAC_HYP.md#val-orderff) | `FiniteField.field * {p : FiniteField.elt vector, q : FiniteField.elt vector} -> IntInf.int` |
| val | [`richelotIsogeny`](../sig/JAC_HYP.md#val-richelotisogeny) | `{p : Rational.t vector, q : Rational.t vector} * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result` |
| val | [`shiodaInvariants`](../sig/JAC_HYP.md#val-shiodainvariants) | `{p : Rational.t vector, q : Rational.t vector} -> shioda_invs` |
| val | [`sub`](../sig/JAC_HYP.md#val-sub) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {p : 'a vector, q : 'a vector} * 'a divisor * 'a divisor -> 'a divisor` |
| val | [`toKummer`](../sig/JAC_HYP.md#val-tokummer) | `{p : Rational.t vector, q : Rational.t vector} * Rational.t divisor -> kummer_point` |
| val | [`torsionSubgroup`](../sig/JAC_HYP.md#val-torsionsubgroup) | `{p : Rational.t vector, q : Rational.t vector} -> torsion_result` |
| val | [`twoSelmerGroup`](../sig/JAC_HYP.md#val-twoselmergroup) | `{p : Rational.t vector, q : Rational.t vector} -> two_selmer_result` |
| val | [`zero`](../sig/JAC_HYP.md#val-zero) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a divisor` |

---

<sub>Generated by runedoc from lib/math/curve/jac\_hyp.sml; do not edit.</sub>
