# structure MagmaCrvHyp

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvHyp**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_HYP`](../sig/MAGMA_CRV_HYP.md) |
| Status | required |
| Members | 67 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

## Synopsis

```sml
structure MagmaCrvHyp :> MAGMA_CRV_HYP where type 'a divisor = 'a JacHyp.divisor
```

Magma V2.30 typed compatibility facades for Hyperelliptic Curves (`H137`),
Modular Curves (`H140`), Small Modular Curves (`H141`), Congruence Subgroups
of `PSL_2(R)` (`H142`), and Arithmetic Fuchsian Groups and Shimura Curves
(`H143`).

## Members

What each means is on [`MAGMA_CRV_HYP`](../sig/MAGMA_CRV_HYP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`chabauty_result`](../sig/MAGMA_CRV_HYP.md#type-chabauty_result) | `{annihilatingDiff : (Padic.t * Padic.t) option, bound : int, discZeroCounts : (int * int) list, points : Rational.t Hyperell.point list, primeUsed : IntInf.int option, proven : bool}` |
| type | [`change`](../sig/MAGMA_CRV_HYP.md#type-change) | `{e : 'a, h : 'a vector, m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a}` |
| type | [`curve`](../sig/MAGMA_CRV_HYP.md#type-curve) | `{p : 'a vector, q : 'a vector}` |
| type | [`divisor`](../sig/MAGMA_CRV_HYP.md#type-divisor) | `'a JacHyp.divisor` |
| type | [`genus2_red`](../sig/MAGMA_CRV_HYP.md#type-genus2_red) | `{conductor : IntInf.int, conductorFactor : {factors : (IntInf.int * int) list, provenance : MathError.provenance, sign : int}, localTypes : (IntInf.int * string * string) list, minimalModel : Rational.t curve}` |
| type | [`group_ff_result`](../sig/MAGMA_CRV_HYP.md#type-group_ff_result) | `{gens : FiniteField.elt JacHyp.divisor list, group : {freeRank : int, invariants : IntInf.int list}, lPoly : IntPoly.t, order : IntInf.int}` |
| type | [`igusa_clebsch`](../sig/MAGMA_CRV_HYP.md#type-igusa_clebsch) | `{i10 : Rational.t, i2 : Rational.t, i4 : Rational.t, i6 : Rational.t}` |
| type | [`igusa_invs`](../sig/MAGMA_CRV_HYP.md#type-igusa_invs) | `{j10 : Rational.t, j2 : Rational.t, j4 : Rational.t, j6 : Rational.t, j8 : Rational.t}` |
| type | [`kummer_point`](../sig/MAGMA_CRV_HYP.md#type-kummer_point) | `{k1 : Rational.t, k2 : Rational.t, k3 : Rational.t, k4 : Rational.t}` |
| type | [`kummer_surface`](../sig/MAGMA_CRV_HYP.md#type-kummer_surface) | `{curve : Rational.t curve, heightDiffBound : RealBall.t, quartic : Rational.t MPoly.mpoly}` |
| type | [`point`](../sig/MAGMA_CRV_HYP.md#type-point) | `'a Hyperell.point` |
| type | [`richelot_result`](../sig/MAGMA_CRV_HYP.md#type-richelot_result) | `{codomain : Rational.t curve, delta : Rational.t, domain : Rational.t curve, dualMapDivisor : Rational.t JacHyp.divisor -> Rational.t JacHyp.divisor, dualQuads : RatPoly.t * RatPoly.t * RatPoly.t, mapDivisor : Rational.t JacHyp.divisor -> Rational.t JacHyp.divisor}` |
| type | [`shioda_invs`](../sig/MAGMA_CRV_HYP.md#type-shioda_invs) | `{j10 : Rational.t, j2 : Rational.t, j3 : Rational.t, j4 : Rational.t, j5 : Rational.t, j6 : Rational.t, j7 : Rational.t, j8 : Rational.t, j9 : Rational.t}` |
| type | [`torsion_result`](../sig/MAGMA_CRV_HYP.md#type-torsion_result) | `{divisors : Rational.t JacHyp.divisor list, group : {freeRank : int, invariants : IntInf.int list}, order : int}` |
| type | [`two_selmer_result`](../sig/MAGMA_CRV_HYP.md#type-two_selmer_result) | `{badPrimes : IntInf.int list, componentDegrees : int list, localDims : (IntInf.int option * int) list, rankUpper : int, selmer2Dim : int, selmerBasis : Rational.t vector list, twoTorsionDim : int}` |
| val | [`AbelianGroupFF`](../sig/MAGMA_CRV_HYP.md#val-abeliangroupff) | `FiniteField.field * FiniteField.elt curve -> group_ff_result` |
| val | [`AbsoluteInvariants`](../sig/MAGMA_CRV_HYP.md#val-absoluteinvariants) | `Rational.t curve -> Rational.t * Rational.t * Rational.t` |
| val | [`Automorphisms`](../sig/MAGMA_CRV_HYP.md#val-automorphisms) | `Rational.t curve -> Rational.t change list` |
| val | [`BigPeriodMatrix`](../sig/MAGMA_CRV_HYP.md#val-bigperiodmatrix) | `int -> ComplexBall.t curve -> BallLinAlg.complex_mat` |
| val | [`CanonicalHeight`](../sig/MAGMA_CRV_HYP.md#val-canonicalheight) | `int * Rational.t curve * Rational.t JacHyp.divisor -> RealBall.t` |
| val | [`Chabauty`](../sig/MAGMA_CRV_HYP.md#val-chabauty) | `Rational.t curve * Rational.t JacHyp.divisor * IntInf.int option * int option -> chabauty_result` |
| val | [`Chabauty0`](../sig/MAGMA_CRV_HYP.md#val-chabauty0) | `Rational.t curve -> chabauty_result` |
| val | [`ChangeCurve`](../sig/MAGMA_CRV_HYP.md#val-changecurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a change -> 'a curve` |
| val | [`ChangePoint`](../sig/MAGMA_CRV_HYP.md#val-changepoint) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Hyperell.point * 'a change -> 'a Hyperell.point` |
| val | [`ChangePointInv`](../sig/MAGMA_CRV_HYP.md#val-changepointinv) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a Hyperell.point * 'a change -> 'a Hyperell.point` |
| val | [`ComposeChange`](../sig/MAGMA_CRV_HYP.md#val-composechange) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change * 'a change -> 'a change` |
| val | [`Discriminant`](../sig/MAGMA_CRV_HYP.md#val-discriminant) | `Rational.t curve -> Rational.t` |
| val | [`DivisorAdd`](../sig/MAGMA_CRV_HYP.md#val-divisoradd) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a JacHyp.divisor * 'a JacHyp.divisor -> 'a JacHyp.divisor` |
| val | [`DivisorEqual`](../sig/MAGMA_CRV_HYP.md#val-divisorequal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a JacHyp.divisor * 'a JacHyp.divisor -> bool` |
| val | [`DivisorFromPoint`](../sig/MAGMA_CRV_HYP.md#val-divisorfrompoint) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a Hyperell.point -> 'a JacHyp.divisor` |
| val | [`DivisorFromPointPair`](../sig/MAGMA_CRV_HYP.md#val-divisorfrompointpair) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a Hyperell.point * 'a Hyperell.point -> 'a JacHyp.divisor` |
| val | [`DivisorMul`](../sig/MAGMA_CRV_HYP.md#val-divisormul) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a JacHyp.divisor * IntInf.int -> 'a JacHyp.divisor` |
| val | [`DivisorNeg`](../sig/MAGMA_CRV_HYP.md#val-divisorneg) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a JacHyp.divisor -> 'a JacHyp.divisor` |
| val | [`DivisorSub`](../sig/MAGMA_CRV_HYP.md#val-divisorsub) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a JacHyp.divisor * 'a JacHyp.divisor -> 'a JacHyp.divisor` |
| val | [`ExtremalModels`](../sig/MAGMA_CRV_HYP.md#val-extremalmodels) | `Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list` |
| val | [`FrobeniusCharacteristicPolynomial`](../sig/MAGMA_CRV_HYP.md#val-frobeniuscharacteristicpolynomial) | `Rational.t curve * IntInf.int -> IntPoly.t` |
| val | [`Genus`](../sig/MAGMA_CRV_HYP.md#val-genus) | `'a curve -> int` |
| val | [`Genus2CharacteristicPolynomial`](../sig/MAGMA_CRV_HYP.md#val-genus2characteristicpolynomial) | `Rational.t curve * IntInf.int -> IntPoly.t` |
| val | [`Genus2Reduction`](../sig/MAGMA_CRV_HYP.md#val-genus2reduction) | `Rational.t curve * IntInf.int option -> genus2_red` |
| val | [`HyperellipticCurve`](../sig/MAGMA_CRV_HYP.md#val-hyperellipticcurve) | `'a vector * 'a vector -> 'a curve` |
| val | [`IgusaClebschInvariants`](../sig/MAGMA_CRV_HYP.md#val-igusaclebschinvariants) | `Rational.t curve -> igusa_clebsch` |
| val | [`IgusaInvariants`](../sig/MAGMA_CRV_HYP.md#val-igusainvariants) | `Rational.t curve -> igusa_invs` |
| val | [`InvertChange`](../sig/MAGMA_CRV_HYP.md#val-invertchange) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a change -> 'a change` |
| val | [`IsIsomorphic`](../sig/MAGMA_CRV_HYP.md#val-isisomorphic) | `Rational.t curve * Rational.t curve -> bool * Rational.t change list` |
| val | [`IsOnCurve`](../sig/MAGMA_CRV_HYP.md#val-isoncurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a Hyperell.point -> bool` |
| val | [`IsOnKummer`](../sig/MAGMA_CRV_HYP.md#val-isonkummer) | `kummer_surface * kummer_point -> bool` |
| val | [`IsZeroDivisor`](../sig/MAGMA_CRV_HYP.md#val-iszerodivisor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a JacHyp.divisor -> bool` |
| val | [`JacobianElt`](../sig/MAGMA_CRV_HYP.md#val-jacobianelt) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a curve * 'a vector * 'a vector -> 'a JacHyp.divisor` |
| val | [`JacobianOrderFF`](../sig/MAGMA_CRV_HYP.md#val-jacobianorderff) | `FiniteField.field * FiniteField.elt curve -> IntInf.int` |
| val | [`KummerDouble`](../sig/MAGMA_CRV_HYP.md#val-kummerdouble) | `kummer_surface * kummer_point -> kummer_point` |
| val | [`KummerSurface`](../sig/MAGMA_CRV_HYP.md#val-kummersurface) | `int * Rational.t curve -> kummer_surface` |
| val | [`LPolynomialFF`](../sig/MAGMA_CRV_HYP.md#val-lpolynomialff) | `FiniteField.field * FiniteField.elt curve -> IntPoly.t` |
| val | [`MinimalDiscriminant`](../sig/MAGMA_CRV_HYP.md#val-minimaldiscriminant) | `Rational.t curve -> IntInf.int` |
| val | [`MinimalWeierstrassModel`](../sig/MAGMA_CRV_HYP.md#val-minimalweierstrassmodel) | `Rational.t curve -> Rational.t curve * Rational.t change` |
| val | [`MumfordU`](../sig/MAGMA_CRV_HYP.md#val-mumfordu) | `'a JacHyp.divisor -> 'a vector` |
| val | [`MumfordV`](../sig/MAGMA_CRV_HYP.md#val-mumfordv) | `'a JacHyp.divisor -> 'a vector` |
| val | [`NaiveHeight`](../sig/MAGMA_CRV_HYP.md#val-naiveheight) | `kummer_point -> RealBall.t` |
| val | [`Ordinate`](../sig/MAGMA_CRV_HYP.md#val-ordinate) | `Rational.t curve * Rational.t -> Rational.t list` |
| val | [`PadicFrobenius`](../sig/MAGMA_CRV_HYP.md#val-padicfrobenius) | `Rational.t curve * IntInf.int * int -> Padic.t vector vector` |
| val | [`RationalPoints`](../sig/MAGMA_CRV_HYP.md#val-rationalpoints) | `Rational.t curve * IntInf.int -> Rational.t Hyperell.point list` |
| val | [`ReducedModel`](../sig/MAGMA_CRV_HYP.md#val-reducedmodel) | `Rational.t curve -> Rational.t curve * Rational.t change` |
| val | [`RichelotIsogenousSurfaces`](../sig/MAGMA_CRV_HYP.md#val-richelotisogenoussurfaces) | `Rational.t curve * (RatPoly.t * RatPoly.t * RatPoly.t) -> richelot_result` |
| val | [`ShiodaInvariants`](../sig/MAGMA_CRV_HYP.md#val-shiodainvariants) | `Rational.t curve -> shioda_invs` |
| val | [`ToKummer`](../sig/MAGMA_CRV_HYP.md#val-tokummer) | `Rational.t curve * Rational.t JacHyp.divisor -> kummer_point` |
| val | [`TorsionSubgroup`](../sig/MAGMA_CRV_HYP.md#val-torsionsubgroup) | `Rational.t curve -> torsion_result` |
| val | [`TwoSelmerGroup`](../sig/MAGMA_CRV_HYP.md#val-twoselmergroup) | `Rational.t curve -> two_selmer_result` |
| val | [`ZeroDivisor`](../sig/MAGMA_CRV_HYP.md#val-zerodivisor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a JacHyp.divisor` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml; do not edit.</sub>
