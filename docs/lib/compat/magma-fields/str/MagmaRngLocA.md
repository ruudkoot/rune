# structure MagmaRngLocA

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngLocA**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_LOC_A`](../sig/MAGMA_RNG_LOC_A.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

## Synopsis

```sml
structure MagmaRngLocA :> MAGMA_RNG_LOC_A where type fld = LocalField.field and type elt = LocalField.elt
```

Magma V2.30 typed General Local Fields compatibility facade (`H50`).

## Members

What each means is on [`MAGMA_RNG_LOC_A`](../sig/MAGMA_RNG_LOC_A.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/MAGMA_RNG_LOC_A.md#type-auto_group) | `{elements : LocalField.auto vector, isGalois : bool, mulTable : int vector vector, order : int, permElements : Perm.t vector, permGens : Perm.t list}` |
| type | [`completion_info`](../sig/MAGMA_RNG_LOC_A.md#type-completion_info) | `{embed : RatPoly.t -> PadicExt.elt, factor : Padic.t vector, inertiaDeg : int, localField : LocalField.field, ramIndex : int}` |
| type | [`elt`](../sig/MAGMA_RNG_LOC_A.md#type-elt) | `PadicExt.elt` |
| type | [`fld`](../sig/MAGMA_RNG_LOC_A.md#type-fld) | `LocalField.field` |
| type | [`ram_filtration`](../sig/MAGMA_RNG_LOC_A.md#type-ram_filtration) | `{conductorExpOpt : int option, inertiaDeg : int, inertiaIndices : int list, isGalois : bool, lowerJumps : int list, ramIndex : int, steps : {lowerIndex : int, order : int, subgroupIndices : int list, upperIndex : Rational.t} list, upperJumps : Rational.t list, wildInertiaIndices : int list}` |
| type | [`subfield_info`](../sig/MAGMA_RNG_LOC_A.md#type-subfield_info) | `{definingPoly : RatPoly.t, degree : int, embedding : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}, primitiveElt : PadicExt.elt, subfield : LocalField.field}` |
| val | [`AutomorphismGroup`](../sig/MAGMA_RNG_LOC_A.md#val-automorphismgroup) | `LocalField.field -> auto_group` |
| val | [`Completion`](../sig/MAGMA_RNG_LOC_A.md#val-completion) | `IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list` |
| val | [`DefiningPolynomial`](../sig/MAGMA_RNG_LOC_A.md#val-definingpolynomial) | `LocalField.field -> RatPoly.t` |
| val | [`Degree`](../sig/MAGMA_RNG_LOC_A.md#val-degree) | `LocalField.field -> int` |
| val | [`Different`](../sig/MAGMA_RNG_LOC_A.md#val-different) | `LocalField.field -> int` |
| val | [`Discriminant`](../sig/MAGMA_RNG_LOC_A.md#val-discriminant) | `LocalField.field -> int` |
| val | [`HerbrandPhi`](../sig/MAGMA_RNG_LOC_A.md#val-herbrandphi) | `LocalField.field * Rational.t -> Rational.t` |
| val | [`HerbrandPsi`](../sig/MAGMA_RNG_LOC_A.md#val-herbrandpsi) | `LocalField.field * Rational.t -> Rational.t` |
| val | [`InertiaDegree`](../sig/MAGMA_RNG_LOC_A.md#val-inertiadegree) | `LocalField.field -> int` |
| val | [`IntegralBasis`](../sig/MAGMA_RNG_LOC_A.md#val-integralbasis) | `LocalField.field -> RatPoly.t vector` |
| val | [`IsIsomorphic`](../sig/MAGMA_RNG_LOC_A.md#val-isisomorphic) | `LocalField.field * LocalField.field -> bool * {backward : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}, forward : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}} option` |
| val | [`LocalField`](../sig/MAGMA_RNG_LOC_A.md#val-localfield) | `IntInf.int * IntPoly.t * PadicExt.prec_mode -> LocalField.field` |
| val | [`LocalFieldFromTower`](../sig/MAGMA_RNG_LOC_A.md#val-localfieldfromtower) | `PadicExt.ext -> LocalField.field` |
| val | [`LocalFieldPadic`](../sig/MAGMA_RNG_LOC_A.md#val-localfieldpadic) | `Padic.field * Padic.t vector * PadicExt.prec_mode -> LocalField.field` |
| val | [`LocalFieldRat`](../sig/MAGMA_RNG_LOC_A.md#val-localfieldrat) | `IntInf.int * RatPoly.t * PadicExt.prec_mode -> LocalField.field` |
| val | [`MinimalPolynomial`](../sig/MAGMA_RNG_LOC_A.md#val-minimalpolynomial) | `LocalField.field * PadicExt.elt -> Padic.t vector` |
| val | [`Norm`](../sig/MAGMA_RNG_LOC_A.md#val-norm) | `LocalField.field * PadicExt.elt -> Padic.t` |
| val | [`Prime`](../sig/MAGMA_RNG_LOC_A.md#val-prime) | `LocalField.field -> IntInf.int` |
| val | [`RamificationDegree`](../sig/MAGMA_RNG_LOC_A.md#val-ramificationdegree) | `LocalField.field -> int` |
| val | [`RamificationFiltration`](../sig/MAGMA_RNG_LOC_A.md#val-ramificationfiltration) | `LocalField.field -> ram_filtration` |
| val | [`ResidueClassField`](../sig/MAGMA_RNG_LOC_A.md#val-residueclassfield) | `LocalField.field -> FiniteField.field` |
| val | [`Subfields`](../sig/MAGMA_RNG_LOC_A.md#val-subfields) | `LocalField.field -> subfield_info list` |
| val | [`Trace`](../sig/MAGMA_RNG_LOC_A.md#val-trace) | `LocalField.field * PadicExt.elt -> Padic.t` |
| val | [`UniformizingElement`](../sig/MAGMA_RNG_LOC_A.md#val-uniformizingelement) | `LocalField.field -> PadicExt.elt` |
| val | [`UpperRamificationSubgroup`](../sig/MAGMA_RNG_LOC_A.md#val-upperramificationsubgroup) | `LocalField.field * Rational.t -> int list` |
| val | [`Valuation`](../sig/MAGMA_RNG_LOC_A.md#val-valuation) | `PadicExt.elt -> int` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc.sml; do not edit.</sub>
