# structure MagmaRngLoc

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngLoc**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_LOC`](../sig/MAGMA_RNG_LOC.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

## Synopsis

```sml
structure MagmaRngLoc :> MAGMA_RNG_LOC where type ext = PadicExt.ext and type elt = PadicExt.elt
```

Magma V2.30 typed compatibility facades for p-Adic Rings and Extensions
(`H49`), General Local Fields (`H50`), Series Rings over p-Adic Rings
(`H57`), and Local Galois Representations (`H58`).

## Members

What each means is on [`MAGMA_RNG_LOC`](../sig/MAGMA_RNG_LOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`artin_symbol`](../sig/MAGMA_RNG_LOC.md#type-artin_symbol) | `{applyOpt : (PadicExt.elt -> PadicExt.elt) option, frobExp : int, isTrivial : bool, rootOfUnity : PadicExt.elt}` |
| type | [`elt`](../sig/MAGMA_RNG_LOC.md#type-elt) | `PadicExt.elt` |
| type | [`ext`](../sig/MAGMA_RNG_LOC.md#type-ext) | `PadicExt.ext` |
| type | [`prec_mode`](../sig/MAGMA_RNG_LOC.md#type-prec_mode) | `PadicExt.prec_mode` |
| val | [`AbsolutePrecision`](../sig/MAGMA_RNG_LOC.md#val-absoluteprecision) | `PadicExt.elt -> int` |
| val | [`Add`](../sig/MAGMA_RNG_LOC.md#val-add) | `PadicExt.ext * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`ChangePrecision`](../sig/MAGMA_RNG_LOC.md#val-changeprecision) | `PadicExt.ext * PadicExt.elt * int -> PadicExt.elt` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_RNG_LOC.md#val-characteristicpolynomial) | `PadicExt.ext * PadicExt.elt -> Padic.t vector` |
| val | [`Degree`](../sig/MAGMA_RNG_LOC.md#val-degree) | `PadicExt.ext -> int` |
| val | [`ExactQuotient`](../sig/MAGMA_RNG_LOC.md#val-exactquotient) | `PadicExt.ext * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`Factorization`](../sig/MAGMA_RNG_LOC.md#val-factorization) | `PadicExt.ext * PadicExt.elt vector -> PadicExt.elt * (PadicExt.elt vector * int) list` |
| val | [`FrobeniusImage`](../sig/MAGMA_RNG_LOC.md#val-frobeniusimage) | `PadicExt.ext * PadicExt.elt * int -> PadicExt.elt` |
| val | [`FromInt`](../sig/MAGMA_RNG_LOC.md#val-fromint) | `PadicExt.ext * IntInf.int -> PadicExt.elt` |
| val | [`FromRat`](../sig/MAGMA_RNG_LOC.md#val-fromrat) | `PadicExt.ext * Rational.t -> PadicExt.elt` |
| val | [`HilbertSymbol`](../sig/MAGMA_RNG_LOC.md#val-hilbertsymbol) | `PadicExt.ext * PadicExt.elt * PadicExt.elt -> int` |
| val | [`InertiaDegree`](../sig/MAGMA_RNG_LOC.md#val-inertiadegree) | `PadicExt.ext -> int` |
| val | [`IsLocalNorm`](../sig/MAGMA_RNG_LOC.md#val-islocalnorm) | `PadicExt.ext * Padic.t -> bool` |
| val | [`LocalArtinSymbol`](../sig/MAGMA_RNG_LOC.md#val-localartinsymbol) | `PadicExt.ext * Padic.t -> artin_symbol` |
| val | [`LocalConductor`](../sig/MAGMA_RNG_LOC.md#val-localconductor) | `PadicExt.ext -> int` |
| val | [`MinimalPolynomial`](../sig/MAGMA_RNG_LOC.md#val-minimalpolynomial) | `PadicExt.ext * PadicExt.elt -> Padic.t vector` |
| val | [`Mul`](../sig/MAGMA_RNG_LOC.md#val-mul) | `PadicExt.ext * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`NewtonPolygon`](../sig/MAGMA_RNG_LOC.md#val-newtonpolygon) | `IntPoly.t * IntInf.int -> Rational.t list` |
| val | [`Norm`](../sig/MAGMA_RNG_LOC.md#val-norm) | `PadicExt.ext * PadicExt.elt -> Padic.t` |
| val | [`PadicFields`](../sig/MAGMA_RNG_LOC.md#val-padicfields) | `IntInf.int * int -> {definingPoly : IntPoly.t, discVal : int, inertiaDeg : int, numAuto : int, ramIndex : int} list` |
| val | [`Prime`](../sig/MAGMA_RNG_LOC.md#val-prime) | `PadicExt.ext -> IntInf.int` |
| val | [`RamificationIndex`](../sig/MAGMA_RNG_LOC.md#val-ramificationindex) | `PadicExt.ext -> int` |
| val | [`RelativePrecision`](../sig/MAGMA_RNG_LOC.md#val-relativeprecision) | `PadicExt.elt -> int` |
| val | [`ResidueClassField`](../sig/MAGMA_RNG_LOC.md#val-residueclassfield) | `PadicExt.ext -> FiniteField.field` |
| val | [`Roots`](../sig/MAGMA_RNG_LOC.md#val-roots) | `PadicExt.ext * PadicExt.elt vector -> (PadicExt.elt * int) list` |
| val | [`Sub`](../sig/MAGMA_RNG_LOC.md#val-sub) | `PadicExt.ext * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`TeichmullerLift`](../sig/MAGMA_RNG_LOC.md#val-teichmullerlift) | `PadicExt.ext * PadicExt.elt -> PadicExt.elt` |
| val | [`TotallyRamifiedExtension`](../sig/MAGMA_RNG_LOC.md#val-totallyramifiedextension) | `PadicExt.ext * IntPoly.t -> PadicExt.ext` |
| val | [`TotallyRamifiedExtensionOver`](../sig/MAGMA_RNG_LOC.md#val-totallyramifiedextensionover) | `PadicExt.ext * PadicExt.elt vector -> PadicExt.ext` |
| val | [`Trace`](../sig/MAGMA_RNG_LOC.md#val-trace) | `PadicExt.ext * PadicExt.elt -> Padic.t` |
| val | [`UniformizingElement`](../sig/MAGMA_RNG_LOC.md#val-uniformizingelement) | `PadicExt.ext -> PadicExt.elt` |
| val | [`UnramifiedExtension`](../sig/MAGMA_RNG_LOC.md#val-unramifiedextension) | `IntInf.int * int * PadicExt.prec_mode -> PadicExt.ext` |
| val | [`UnramifiedExtensionFromPoly`](../sig/MAGMA_RNG_LOC.md#val-unramifiedextensionfrompoly) | `IntInf.int * IntPoly.t * PadicExt.prec_mode -> PadicExt.ext` |
| val | [`Valuation`](../sig/MAGMA_RNG_LOC.md#val-valuation) | `PadicExt.elt -> int` |
| val | [`ValuationRingContext`](../sig/MAGMA_RNG_LOC.md#val-valuationringcontext) | `PadicExt.ext -> {divRem : PadicExt.elt * PadicExt.elt -> PadicExt.elt * PadicExt.elt, exactDiv : PadicExt.elt * PadicExt.elt -> PadicExt.elt option, gcd : PadicExt.elt * PadicExt.elt -> PadicExt.elt, gcdExt : PadicExt.elt * PadicExt.elt -> {g : PadicExt.elt, u : PadicExt.elt, v : PadicExt.elt}, ring : {add : PadicExt.elt * PadicExt.elt -> PadicExt.elt, characteristic : IntInf.int, compare : PadicExt.elt * PadicExt.elt -> order, equal : PadicExt.elt * PadicExt.elt -> bool, fromInt : IntInf.int -> PadicExt.elt, invOpt : PadicExt.elt -> PadicExt.elt option, isCommutative : bool, isZero : PadicExt.elt -> bool, mul : PadicExt.elt * PadicExt.elt -> PadicExt.elt, name : string, neg : PadicExt.elt -> PadicExt.elt, one : PadicExt.elt, sub : PadicExt.elt * PadicExt.elt -> PadicExt.elt, toString : PadicExt.elt -> string, zero : PadicExt.elt}, unitNormal : PadicExt.elt -> {canonical : PadicExt.elt, unitPart : PadicExt.elt}}` |
| val | [`pAdicBaseField`](../sig/MAGMA_RNG_LOC.md#val-padicbasefield) | `IntInf.int -> Padic.field` |
| val | [`pAdicField`](../sig/MAGMA_RNG_LOC.md#val-padicfield) | `IntInf.int * int -> PadicExt.ext` |
| val | [`pAdicFieldWithMode`](../sig/MAGMA_RNG_LOC.md#val-padicfieldwithmode) | `IntInf.int * PadicExt.prec_mode -> PadicExt.ext` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc.sml; do not edit.</sub>
