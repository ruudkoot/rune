# structure MagmaFldFunAb

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldFunAb**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_FUN_AB`](../sig/MAGMA_FLD_FUN_AB.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

## Synopsis

```sml
structure MagmaFldFunAb :> MAGMA_FLD_FUN_AB where type 'a witt_ring = 'a WittRing.ring and type 'a witt_vec = 'a WittRing.vec and type 'a ore_ring = 'a DrinfeldMod.ore_ring and type 'a ore_poly = 'a DrinfeldMod.ore_poly and type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module
```

Magma V2.30 typed Global Function Field CFT, Witt Vectors, and Drinfeld
Modules compatibility facade (`H47`).

## Members

What each means is on [`MAGMA_FLD_FUN_AB`](../sig/MAGMA_FLD_FUN_AB.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`abelian_ext`](../sig/MAGMA_FLD_FUN_AB.md#type-abelian_ext) | `{artinMap : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a Divisor.divisor list option, kind : MathMap.hom_kind, map : {applyOpt : 'a Divisor.divisor -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> 'a Divisor.divisor option) option}}, baseField : 'a AlgFunField.field, conductor : 'a Divisor.divisor, degree : int, exactConstDeg : int, galoisGroup : {freeRank : int, invariants : IntInf.int list}, genus : int, modulus : 'a Divisor.divisor}` |
| type | [`drinfeld_mod`](../sig/MAGMA_FLD_FUN_AB.md#type-drinfeld_mod) | `('a, 'b) DrinfeldMod.module` |
| type | [`ore_poly`](../sig/MAGMA_FLD_FUN_AB.md#type-ore_poly) | `'a DrinfeldMod.ore_poly` |
| type | [`ore_ring`](../sig/MAGMA_FLD_FUN_AB.md#type-ore_ring) | `'a DrinfeldMod.ore_ring` |
| type | [`ray_class_group`](../sig/MAGMA_FLD_FUN_AB.md#type-ray_class_group) | `{field : 'a AlgFunField.field, finitePart : {freeRank : int, invariants : IntInf.int list}, fromDivisor : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a Divisor.divisor list option, kind : MathMap.hom_kind, map : {applyOpt : 'a Divisor.divisor -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> 'a Divisor.divisor option) option}}, group : {freeRank : int, invariants : IntInf.int list}, modulus : 'a Divisor.divisor, toDivisor : {imageGensOpt : 'a Divisor.divisor list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> 'a Divisor.divisor option, codomainName : string, domainName : string, preimageOpt : ('a Divisor.divisor -> AbelianGroup.elt option) option}}}` |
| type | [`witt_ring`](../sig/MAGMA_FLD_FUN_AB.md#type-witt_ring) | `'a WittRing.ring` |
| type | [`witt_vec`](../sig/MAGMA_FLD_FUN_AB.md#type-witt_vec) | `'a WittRing.vec` |
| val | [`AbelianExtension`](../sig/MAGMA_FLD_FUN_AB.md#val-abelianextension) | `'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext` |
| val | [`ArtinMap`](../sig/MAGMA_FLD_FUN_AB.md#val-artinmap) | `'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt` |
| val | [`ArtinSchreierExtension`](../sig/MAGMA_FLD_FUN_AB.md#val-artinschreierextension) | `'a AlgFunField.field * 'a AlgFunField.elt * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`ArtinSchreierWittExtension`](../sig/MAGMA_FLD_FUN_AB.md#val-artinschreierwittextension) | `'a AlgFunField.field * 'a AlgFunField.elt WittRing.vec * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`CarlitzModule`](../sig/MAGMA_FLD_FUN_AB.md#val-carlitzmodule) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * string -> ('a, 'a RatFunc.rfrac) DrinfeldMod.module` |
| val | [`CarlitzRayClassField`](../sig/MAGMA_FLD_FUN_AB.md#val-carlitzrayclassfield) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector * {xName : string, yName : string} -> 'a AlgFunField.field` |
| val | [`Conductor`](../sig/MAGMA_FLD_FUN_AB.md#val-conductor) | `'a abelian_ext -> 'a Divisor.divisor` |
| val | [`DrinfeldRank`](../sig/MAGMA_FLD_FUN_AB.md#val-drinfeldrank) | `('a, 'b) DrinfeldMod.module -> int` |
| val | [`ExplicitFunctionField`](../sig/MAGMA_FLD_FUN_AB.md#val-explicitfunctionfield) | `'a abelian_ext * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`HayesModule`](../sig/MAGMA_FLD_FUN_AB.md#val-hayesmodule) | `'a AlgFunField.field * 'a -> ('a, 'a AlgFunField.elt) DrinfeldMod.module` |
| val | [`KummerExtension`](../sig/MAGMA_FLD_FUN_AB.md#val-kummerextension) | `'a AlgFunField.field * int * 'a AlgFunField.elt * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`NormGroup`](../sig/MAGMA_FLD_FUN_AB.md#val-normgroup) | `{baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt} * 'a Divisor.divisor -> {normSubgroup : {hnfRows : IntInf.int vector vector, index : IntInf.int option}, rcg : 'a ray_class_group}` |
| val | [`OrePolynomialRing`](../sig/MAGMA_FLD_FUN_AB.md#val-orepolynomialring) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * IntInf.int * string -> 'a DrinfeldMod.ore_ring` |
| val | [`PrimitiveTorsionPolynomial`](../sig/MAGMA_FLD_FUN_AB.md#val-primitivetorsionpolynomial) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * ('a, 'b) DrinfeldMod.module * 'a vector -> 'b vector` |
| val | [`RayClassGroup`](../sig/MAGMA_FLD_FUN_AB.md#val-rayclassgroup) | `'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group` |
| val | [`RayResidueRing`](../sig/MAGMA_FLD_FUN_AB.md#val-rayresiduering) | `'a AlgFunField.field * 'a Divisor.divisor -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`TorsionPolynomial`](../sig/MAGMA_FLD_FUN_AB.md#val-torsionpolynomial) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * ('a, 'b) DrinfeldMod.module * 'a vector -> 'b vector` |
| val | [`WittAdd`](../sig/MAGMA_FLD_FUN_AB.md#val-wittadd) | `'a WittRing.ring * 'a WittRing.vec * 'a WittRing.vec -> 'a WittRing.vec` |
| val | [`WittFrobenius`](../sig/MAGMA_FLD_FUN_AB.md#val-wittfrobenius) | `'a WittRing.ring * 'a WittRing.vec -> 'a WittRing.vec` |
| val | [`WittGhostComponents`](../sig/MAGMA_FLD_FUN_AB.md#val-wittghostcomponents) | `'a WittRing.ring * 'a WittRing.vec -> 'a vector` |
| val | [`WittMul`](../sig/MAGMA_FLD_FUN_AB.md#val-wittmul) | `'a WittRing.ring * 'a WittRing.vec * 'a WittRing.vec -> 'a WittRing.vec` |
| val | [`WittRing`](../sig/MAGMA_FLD_FUN_AB.md#val-wittring) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxClassGroupIters : int, maxExtensionDegree : int, maxOrderIters : int, maxPlaces : int, maxPolyDegree : int, maxRiemannRochDim : int, maxSeriesPrec : int, maxWittLength : int} * {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * IntInf.int * int -> 'a WittRing.ring` |
| val | [`WittTeichmullerLift`](../sig/MAGMA_FLD_FUN_AB.md#val-wittteichmullerlift) | `'a WittRing.ring * 'a -> 'a WittRing.vec` |
| val | [`WittVector`](../sig/MAGMA_FLD_FUN_AB.md#val-wittvector) | `'a WittRing.ring * 'a vector -> 'a WittRing.vec` |
| val | [`WittVerschiebung`](../sig/MAGMA_FLD_FUN_AB.md#val-wittverschiebung) | `'a WittRing.ring * 'a WittRing.vec -> 'a WittRing.vec` |
| val | [`jInvariant`](../sig/MAGMA_FLD_FUN_AB.md#val-jinvariant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('b, 'a) DrinfeldMod.module -> 'a` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun.sml; do not edit.</sub>
