# structure MagmaRing

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRing**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RING`](../sig/MAGMA_RING.md) |
| Status | required |
| Members | 57 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |

## Synopsis

```sml
structure MagmaRing :> MAGMA_RING where type ff = FiniteField.field and type ff_elt = FiniteField.elt and type ff_morphism = FiniteField.morphism and type zn_ring = Zn.ring and type zn_elt = Zn.elem
```

Magma V2.30 typed compatibility facades for Basic Rings (`H18`\-`H22`,
`H26`), Dense Matrices (`H27`), and Sparse Matrices (`H28`).

## Members

What each means is on [`MAGMA_RING`](../sig/MAGMA_RING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex_field`](../sig/MAGMA_RING.md#type-complex_field) | `{add : ComplexBall.t * ComplexBall.t -> ComplexBall.t, conj : ComplexBall.t -> ComplexBall.t, divide : ComplexBall.t * ComplexBall.t -> ComplexBall.t, fromInt : IntInf.int -> ComplexBall.t, fromRat : Rational.t -> ComplexBall.t, i : ComplexBall.t, mul : ComplexBall.t * ComplexBall.t -> ComplexBall.t, one : ComplexBall.t, prec : int, sub : ComplexBall.t * ComplexBall.t -> ComplexBall.t, zero : ComplexBall.t}` |
| type | [`factorization`](../sig/MAGMA_RING.md#type-factorization) | `{factors : (IntInf.int * int) list, provenance : MathError.provenance, sign : int}` |
| type | [`ff`](../sig/MAGMA_RING.md#type-ff) | `FiniteField.field` |
| type | [`ff_elt`](../sig/MAGMA_RING.md#type-ff_elt) | `FiniteField.elt` |
| type | [`ff_morphism`](../sig/MAGMA_RING.md#type-ff_morphism) | `FiniteField.morphism` |
| type | [`prime_ring`](../sig/MAGMA_RING.md#type-prime_ring) | `{characteristic : IntInf.int, intRing : {add : IntInf.int * IntInf.int -> IntInf.int, characteristic : IntInf.int, compare : IntInf.int * IntInf.int -> order, equal : IntInf.int * IntInf.int -> bool, fromInt : IntInf.int -> IntInf.int, invOpt : IntInf.int -> IntInf.int option, isCommutative : bool, isZero : IntInf.int -> bool, mul : IntInf.int * IntInf.int -> IntInf.int, name : string, neg : IntInf.int -> IntInf.int, one : IntInf.int, sub : IntInf.int * IntInf.int -> IntInf.int, toString : IntInf.int -> string, zero : IntInf.int}, isZeroChar : bool, modRing : Zn.ring option}` |
| type | [`real_field`](../sig/MAGMA_RING.md#type-real_field) | `{add : RealBall.t * RealBall.t -> RealBall.t, divide : RealBall.t * RealBall.t -> RealBall.t, fromInt : IntInf.int -> RealBall.t, fromRat : Rational.t -> RealBall.t, mul : RealBall.t * RealBall.t -> RealBall.t, one : RealBall.t, prec : int, sqrt : RealBall.t -> RealBall.t, sub : RealBall.t * RealBall.t -> RealBall.t, zero : RealBall.t}` |
| type | [`zn_elt`](../sig/MAGMA_RING.md#type-zn_elt) | `Zn.elem` |
| type | [`zn_ring`](../sig/MAGMA_RING.md#type-zn_ring) | `Zn.ring` |
| val | [`CRT`](../sig/MAGMA_RING.md#val-crt) | `(IntInf.int * IntInf.int) * (IntInf.int * IntInf.int) -> (IntInf.int * IntInf.int) option` |
| val | [`Characteristic`](../sig/MAGMA_RING.md#val-characteristic) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> IntInf.int` |
| val | [`ComplexField`](../sig/MAGMA_RING.md#val-complexfield) | `int -> complex_field` |
| val | [`ConwayPolynomial`](../sig/MAGMA_RING.md#val-conwaypolynomial) | `IntInf.int * int -> IntInf.int vector option` |
| val | [`DefiningPolynomial`](../sig/MAGMA_RING.md#val-definingpolynomial) | `FiniteField.field -> IntInf.int vector` |
| val | [`DivRem`](../sig/MAGMA_RING.md#val-divrem) | `IntInf.int * IntInf.int -> IntInf.int * IntInf.int` |
| val | [`Divisors`](../sig/MAGMA_RING.md#val-divisors) | `IntInf.int -> IntInf.int vector` |
| val | [`ElementOrder`](../sig/MAGMA_RING.md#val-elementorder) | `FiniteField.field * FiniteField.elt -> IntInf.int` |
| val | [`Embed`](../sig/MAGMA_RING.md#val-embed) | `FiniteField.field * FiniteField.field -> FiniteField.morphism` |
| val | [`EulerPhi`](../sig/MAGMA_RING.md#val-eulerphi) | `IntInf.int -> IntInf.int` |
| val | [`ExactQuotient`](../sig/MAGMA_RING.md#val-exactquotient) | `IntInf.int * IntInf.int -> IntInf.int` |
| val | [`ExactQuotientCtx`](../sig/MAGMA_RING.md#val-exactquotientctx) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} -> 'a * 'a -> 'a option` |
| val | [`ExistsConwayPolynomial`](../sig/MAGMA_RING.md#val-existsconwaypolynomial) | `IntInf.int * int -> bool` |
| val | [`Factorization`](../sig/MAGMA_RING.md#val-factorization) | `IntInf.int -> factorization` |
| val | [`FieldContext`](../sig/MAGMA_RING.md#val-fieldcontext) | `FiniteField.field -> {divF : FiniteField.elt * FiniteField.elt -> FiniteField.elt, fromRational : Rational.t -> FiniteField.elt, inv : FiniteField.elt -> FiniteField.elt, ring : {add : FiniteField.elt * FiniteField.elt -> FiniteField.elt, characteristic : IntInf.int, compare : FiniteField.elt * FiniteField.elt -> order, equal : FiniteField.elt * FiniteField.elt -> bool, fromInt : IntInf.int -> FiniteField.elt, invOpt : FiniteField.elt -> FiniteField.elt option, isCommutative : bool, isZero : FiniteField.elt -> bool, mul : FiniteField.elt * FiniteField.elt -> FiniteField.elt, name : string, neg : FiniteField.elt -> FiniteField.elt, one : FiniteField.elt, sub : FiniteField.elt * FiniteField.elt -> FiniteField.elt, toString : FiniteField.elt -> string, zero : FiniteField.elt}}` |
| val | [`FiniteField`](../sig/MAGMA_RING.md#val-finitefield) | `IntInf.int * int -> FiniteField.field` |
| val | [`FiniteFieldContext`](../sig/MAGMA_RING.md#val-finitefieldcontext) | `FiniteField.field -> {degree : int, field : {divF : FiniteField.elt * FiniteField.elt -> FiniteField.elt, fromRational : Rational.t -> FiniteField.elt, inv : FiniteField.elt -> FiniteField.elt, ring : {add : FiniteField.elt * FiniteField.elt -> FiniteField.elt, characteristic : IntInf.int, compare : FiniteField.elt * FiniteField.elt -> order, equal : FiniteField.elt * FiniteField.elt -> bool, fromInt : IntInf.int -> FiniteField.elt, invOpt : FiniteField.elt -> FiniteField.elt option, isCommutative : bool, isZero : FiniteField.elt -> bool, mul : FiniteField.elt * FiniteField.elt -> FiniteField.elt, name : string, neg : FiniteField.elt -> FiniteField.elt, one : FiniteField.elt, sub : FiniteField.elt * FiniteField.elt -> FiniteField.elt, toString : FiniteField.elt -> string, zero : FiniteField.elt}}, frobenius : FiniteField.elt * int -> FiniteField.elt, order : IntInf.int, primRoot : FiniteField.elt, prime : IntInf.int}` |
| val | [`Frobenius`](../sig/MAGMA_RING.md#val-frobenius) | `FiniteField.field * FiniteField.elt * int -> FiniteField.elt` |
| val | [`GCD`](../sig/MAGMA_RING.md#val-gcd) | `IntInf.int * IntInf.int -> IntInf.int` |
| val | [`GF`](../sig/MAGMA_RING.md#val-gf) | `IntInf.int * int -> FiniteField.field` |
| val | [`GFPrime`](../sig/MAGMA_RING.md#val-gfprime) | `IntInf.int -> FiniteField.field` |
| val | [`GFWithHook`](../sig/MAGMA_RING.md#val-gfwithhook) | `(IntInf.int * int -> IntInf.int vector option) -> IntInf.int * int -> FiniteField.field` |
| val | [`GFWithPoly`](../sig/MAGMA_RING.md#val-gfwithpoly) | `IntInf.int * IntInf.int vector -> FiniteField.field` |
| val | [`IntegerRing`](../sig/MAGMA_RING.md#val-integerring) | `unit -> {add : IntInf.int * IntInf.int -> IntInf.int, characteristic : IntInf.int, compare : IntInf.int * IntInf.int -> order, equal : IntInf.int * IntInf.int -> bool, fromInt : IntInf.int -> IntInf.int, invOpt : IntInf.int -> IntInf.int option, isCommutative : bool, isZero : IntInf.int -> bool, mul : IntInf.int * IntInf.int -> IntInf.int, name : string, neg : IntInf.int -> IntInf.int, one : IntInf.int, sub : IntInf.int * IntInf.int -> IntInf.int, toString : IntInf.int -> string, zero : IntInf.int}` |
| val | [`IntegerRingMod`](../sig/MAGMA_RING.md#val-integerringmod) | `IntInf.int -> Zn.ring` |
| val | [`Integers`](../sig/MAGMA_RING.md#val-integers) | `unit -> {divRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int, exactDiv : IntInf.int * IntInf.int -> IntInf.int option, gcd : IntInf.int * IntInf.int -> IntInf.int, gcdExt : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}, ring : {add : IntInf.int * IntInf.int -> IntInf.int, characteristic : IntInf.int, compare : IntInf.int * IntInf.int -> order, equal : IntInf.int * IntInf.int -> bool, fromInt : IntInf.int -> IntInf.int, invOpt : IntInf.int -> IntInf.int option, isCommutative : bool, isZero : IntInf.int -> bool, mul : IntInf.int * IntInf.int -> IntInf.int, name : string, neg : IntInf.int -> IntInf.int, one : IntInf.int, sub : IntInf.int * IntInf.int -> IntInf.int, toString : IntInf.int -> string, zero : IntInf.int}, unitNormal : IntInf.int -> {canonical : IntInf.int, unitPart : IntInf.int}}` |
| val | [`IsPrime`](../sig/MAGMA_RING.md#val-isprime) | `IntInf.int -> bool` |
| val | [`IsPrimePower`](../sig/MAGMA_RING.md#val-isprimepower) | `IntInf.int -> (IntInf.int * int) option` |
| val | [`KroneckerSymbol`](../sig/MAGMA_RING.md#val-kroneckersymbol) | `IntInf.int * IntInf.int -> int` |
| val | [`LCM`](../sig/MAGMA_RING.md#val-lcm) | `IntInf.int * IntInf.int -> IntInf.int` |
| val | [`Log`](../sig/MAGMA_RING.md#val-log) | `FiniteField.field * FiniteField.elt * FiniteField.elt -> IntInf.int option` |
| val | [`MinimalPolynomialFF`](../sig/MAGMA_RING.md#val-minimalpolynomialff) | `FiniteField.field * FiniteField.elt -> IntInf.int vector` |
| val | [`Modexp`](../sig/MAGMA_RING.md#val-modexp) | `IntInf.int * IntInf.int * IntInf.int -> IntInf.int` |
| val | [`MoebiusMu`](../sig/MAGMA_RING.md#val-moebiusmu) | `IntInf.int -> int` |
| val | [`NextPrime`](../sig/MAGMA_RING.md#val-nextprime) | `IntInf.int -> IntInf.int` |
| val | [`NormFF`](../sig/MAGMA_RING.md#val-normff) | `FiniteField.field * FiniteField.elt -> IntInf.int` |
| val | [`OrderedRationals`](../sig/MAGMA_RING.md#val-orderedrationals) | `unit -> {abs : Rational.t -> Rational.t, field : {divF : Rational.t * Rational.t -> Rational.t, fromRational : Rational.t -> Rational.t, inv : Rational.t -> Rational.t, ring : {add : Rational.t * Rational.t -> Rational.t, characteristic : IntInf.int, compare : Rational.t * Rational.t -> order, equal : Rational.t * Rational.t -> bool, fromInt : IntInf.int -> Rational.t, invOpt : Rational.t -> Rational.t option, isCommutative : bool, isZero : Rational.t -> bool, mul : Rational.t * Rational.t -> Rational.t, name : string, neg : Rational.t -> Rational.t, one : Rational.t, sub : Rational.t * Rational.t -> Rational.t, toString : Rational.t -> string, zero : Rational.t}}, sign : Rational.t -> int}` |
| val | [`PreviousPrime`](../sig/MAGMA_RING.md#val-previousprime) | `IntInf.int -> IntInf.int option` |
| val | [`PrimeField`](../sig/MAGMA_RING.md#val-primefield) | `FiniteField.field -> FiniteField.field` |
| val | [`PrimeRing`](../sig/MAGMA_RING.md#val-primering) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> prime_ring` |
| val | [`PrimitiveElement`](../sig/MAGMA_RING.md#val-primitiveelement) | `FiniteField.field -> FiniteField.elt` |
| val | [`PrimitiveRoot`](../sig/MAGMA_RING.md#val-primitiveroot) | `IntInf.int -> IntInf.int option` |
| val | [`Rationals`](../sig/MAGMA_RING.md#val-rationals) | `unit -> {divF : Rational.t * Rational.t -> Rational.t, fromRational : Rational.t -> Rational.t, inv : Rational.t -> Rational.t, ring : {add : Rational.t * Rational.t -> Rational.t, characteristic : IntInf.int, compare : Rational.t * Rational.t -> order, equal : Rational.t * Rational.t -> bool, fromInt : IntInf.int -> Rational.t, invOpt : Rational.t -> Rational.t option, isCommutative : bool, isZero : Rational.t -> bool, mul : Rational.t * Rational.t -> Rational.t, name : string, neg : Rational.t -> Rational.t, one : Rational.t, sub : Rational.t * Rational.t -> Rational.t, toString : Rational.t -> string, zero : Rational.t}}` |
| val | [`RealField`](../sig/MAGMA_RING.md#val-realfield) | `int -> real_field` |
| val | [`ResidueFieldContext`](../sig/MAGMA_RING.md#val-residuefieldcontext) | `Zn.ring -> {divF : Zn.elem * Zn.elem -> Zn.elem, fromRational : Rational.t -> Zn.elem, inv : Zn.elem -> Zn.elem, ring : {add : Zn.elem * Zn.elem -> Zn.elem, characteristic : IntInf.int, compare : Zn.elem * Zn.elem -> order, equal : Zn.elem * Zn.elem -> bool, fromInt : IntInf.int -> Zn.elem, invOpt : Zn.elem -> Zn.elem option, isCommutative : bool, isZero : Zn.elem -> bool, mul : Zn.elem * Zn.elem -> Zn.elem, name : string, neg : Zn.elem -> Zn.elem, one : Zn.elem, sub : Zn.elem * Zn.elem -> Zn.elem, toString : Zn.elem -> string, zero : Zn.elem}} option` |
| val | [`ResidueRingContext`](../sig/MAGMA_RING.md#val-residueringcontext) | `Zn.ring -> {add : Zn.elem * Zn.elem -> Zn.elem, characteristic : IntInf.int, compare : Zn.elem * Zn.elem -> order, equal : Zn.elem * Zn.elem -> bool, fromInt : IntInf.int -> Zn.elem, invOpt : Zn.elem -> Zn.elem option, isCommutative : bool, isZero : Zn.elem -> bool, mul : Zn.elem * Zn.elem -> Zn.elem, name : string, neg : Zn.elem -> Zn.elem, one : Zn.elem, sub : Zn.elem * Zn.elem -> Zn.elem, toString : Zn.elem -> string, zero : Zn.elem}` |
| val | [`TraceFF`](../sig/MAGMA_RING.md#val-traceff) | `FiniteField.field * FiniteField.elt -> IntInf.int` |
| val | [`XGCD`](../sig/MAGMA_RING.md#val-xgcd) | `IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_ring\_mat.sml; do not edit.</sub>
