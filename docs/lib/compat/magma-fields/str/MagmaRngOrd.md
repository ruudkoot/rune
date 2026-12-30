# structure MagmaRngOrd

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngOrd**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_ORD`](../sig/MAGMA_RNG_ORD.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../../lib/compat/magma/fields/magma_rng_ord.sml) |

## Synopsis

```sml
structure MagmaRngOrd :> MAGMA_RNG_ORD where type ord = Montes.order and type ord_ideal = Montes.ord_ideal and type max_ideal = Ideal.t and type bnf = Bnf.t and type thue = Thue.t
```

Magma V2.30 typed compatibility facades for Orders and Algebraic Fields
(`H39`) and Galois Groups and Automorphisms (`H40`).

## Members

What each means is on [`MAGMA_RNG_ORD`](../sig/MAGMA_RNG_ORD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bnf`](../sig/MAGMA_RNG_ORD.md#type-bnf) | `Bnf.t` |
| type | [`max_ideal`](../sig/MAGMA_RNG_ORD.md#type-max_ideal) | `Ideal.t` |
| type | [`max_order_result`](../sig/MAGMA_RNG_ORD.md#type-max_order_result) | `{basis : RatPoly.t vector, basisDen : IntInf.int, basisMat : IntMat.t, certified : bool, disc : IntInf.int, index : IntInf.int, poly : IntPoly.t, polyDisc : IntInf.int}` |
| type | [`ord`](../sig/MAGMA_RNG_ORD.md#type-ord) | `Montes.order` |
| type | [`ord_ideal`](../sig/MAGMA_RNG_ORD.md#type-ord_ideal) | `Montes.ord_ideal` |
| type | [`picard_data`](../sig/MAGMA_RNG_ORD.md#type-picard_data) | `{classMap : Montes.ord_ideal -> AbelianGroup.elt, gens : Montes.ord_ideal list, group : {freeRank : int, invariants : IntInf.int list}, isPrincipal : Montes.ord_ideal -> Nf.elt option, order : Montes.order}` |
| type | [`prime_dec_entry`](../sig/MAGMA_RNG_ORD.md#type-prime_dec_entry) | `{ideal : Ideal.t option, inertiaDeg : int, norm : IntInf.int, omType : {inertiaDeg : int, levels : {inertiaStep : int, orderLevel : int, phi : IntPoly.t, residualField : FiniteField.field, residualPoly : FiniteField.elt vector, slopeDen : int, slopeNum : int} list, liftPrec : int, localDeg : int, localFactorApprox : IntPoly.t, okutsuBasis : RatPoly.t vector, omOrder : int, prime : IntInf.int, ramIndex : int}, primeIdeal : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} option, ramIndex : int, twoEltGen : RatPoly.t}` |
| type | [`sunit_group`](../sig/MAGMA_RNG_ORD.md#type-sunit_group) | `{bnf : Bnf.t, freeGens : Nf.elt list, fromCoords : IntInf.int vector -> Nf.elt, group : {freeRank : int, invariants : IntInf.int list}, hom : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> AbelianGroup.elt option) option}}, primes : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list, toCoords : Nf.elt -> IntInf.int vector option, torsionGen : Nf.elt, torsionOrder : int}` |
| type | [`thue`](../sig/MAGMA_RNG_ORD.md#type-thue) | `Thue.t` |
| val | [`Basis`](../sig/MAGMA_RNG_ORD.md#val-basis) | `Montes.order -> Nf.elt vector` |
| val | [`ClassGroup`](../sig/MAGMA_RNG_ORD.md#val-classgroup) | `Bnf.t -> {gens : Ideal.t list, group : {freeRank : int, invariants : IntInf.int list}}` |
| val | [`ClassGroupInit`](../sig/MAGMA_RNG_ORD.md#val-classgroupinit) | `IntPoly.t -> Bnf.t` |
| val | [`ClassNumber`](../sig/MAGMA_RNG_ORD.md#val-classnumber) | `Bnf.t -> IntInf.int` |
| val | [`ColonIdeal`](../sig/MAGMA_RNG_ORD.md#val-colonideal) | `Montes.order * Montes.ord_ideal * Montes.ord_ideal -> Montes.ord_ideal` |
| val | [`Conductor`](../sig/MAGMA_RNG_ORD.md#val-conductor) | `Montes.order -> {maxIdeal : Ideal.t, ordIdeal : Montes.ord_ideal}` |
| val | [`Decomposition`](../sig/MAGMA_RNG_ORD.md#val-decomposition) | `IntPoly.t * IntInf.int -> prime_dec_entry list` |
| val | [`Discriminant`](../sig/MAGMA_RNG_ORD.md#val-discriminant) | `Montes.order -> IntInf.int` |
| val | [`EquationOrder`](../sig/MAGMA_RNG_ORD.md#val-equationorder) | `Nf.t -> Montes.order` |
| val | [`Factorization`](../sig/MAGMA_RNG_ORD.md#val-factorization) | `Nf.t * Ideal.t -> ({antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} * int) list` |
| val | [`FundamentalUnits`](../sig/MAGMA_RNG_ORD.md#val-fundamentalunits) | `Bnf.t -> Nf.elt list` |
| val | [`Ideal`](../sig/MAGMA_RNG_ORD.md#val-ideal) | `Nf.t * Nf.elt list -> Ideal.t` |
| val | [`Index`](../sig/MAGMA_RNG_ORD.md#val-index) | `Montes.order -> IntInf.int` |
| val | [`IsInvertible`](../sig/MAGMA_RNG_ORD.md#val-isinvertible) | `Montes.order * Montes.ord_ideal -> bool` |
| val | [`IsMaximal`](../sig/MAGMA_RNG_ORD.md#val-ismaximal) | `Montes.order -> bool` |
| val | [`IsPrincipal`](../sig/MAGMA_RNG_ORD.md#val-isprincipal) | `Bnf.t * Ideal.t -> bool * Nf.elt option` |
| val | [`MaximalOrder`](../sig/MAGMA_RNG_ORD.md#val-maximalorder) | `IntPoly.t -> max_order_result` |
| val | [`MaximalOrderOfField`](../sig/MAGMA_RNG_ORD.md#val-maximalorderoffield) | `Nf.t -> Montes.order` |
| val | [`MultiplicatorRing`](../sig/MAGMA_RNG_ORD.md#val-multiplicatorring) | `Montes.order * Montes.ord_ideal -> Montes.order` |
| val | [`Norm`](../sig/MAGMA_RNG_ORD.md#val-norm) | `Nf.t * Ideal.t -> Rational.t` |
| val | [`NormEquation`](../sig/MAGMA_RNG_ORD.md#val-normequation) | `Bnf.t * IntInf.int -> Nf.elt list` |
| val | [`Order`](../sig/MAGMA_RNG_ORD.md#val-order) | `Nf.t * Nf.elt list -> Montes.order` |
| val | [`OrderFromConductor`](../sig/MAGMA_RNG_ORD.md#val-orderfromconductor) | `Nf.t * IntInf.int -> Montes.order` |
| val | [`OrderIdeal`](../sig/MAGMA_RNG_ORD.md#val-orderideal) | `Montes.order * Nf.elt list -> Montes.ord_ideal` |
| val | [`PicardGroup`](../sig/MAGMA_RNG_ORD.md#val-picardgroup) | `Bnf.t * Montes.order -> picard_data` |
| val | [`PrimeDecomposition`](../sig/MAGMA_RNG_ORD.md#val-primedecomposition) | `Nf.t * IntInf.int -> prime_dec_entry list` |
| val | [`Regulator`](../sig/MAGMA_RNG_ORD.md#val-regulator) | `Bnf.t -> RealBall.t` |
| val | [`SUnitGroup`](../sig/MAGMA_RNG_ORD.md#val-sunitgroup) | `Bnf.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list -> sunit_group` |
| val | [`Solutions`](../sig/MAGMA_RNG_ORD.md#val-solutions) | `Thue.t * IntInf.int -> (IntInf.int * IntInf.int) list` |
| val | [`Thue`](../sig/MAGMA_RNG_ORD.md#val-thue) | `IntPoly.t -> Thue.t` |
| val | [`Valuation`](../sig/MAGMA_RNG_ORD.md#val-valuation) | `Nf.t * Ideal.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} -> int` |
| val | [`pMaximalOrder`](../sig/MAGMA_RNG_ORD.md#val-pmaximalorder) | `IntPoly.t * IntInf.int -> max_order_result` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_ord.sml; do not edit.</sub>
