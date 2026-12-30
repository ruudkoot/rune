# structure LocalField

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LocalField**

|  |  |
| --- | --- |
| Signature | [`LOCAL_FIELD`](../sig/LOCAL_FIELD.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/math/padic/local\_field.sml](../../../../../lib/math/padic/local_field.sml) |

## Synopsis

```sml
structure LocalField :> LOCAL_FIELD
```

## Members

What each means is on [`LOCAL_FIELD`](../sig/LOCAL_FIELD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto`](../sig/LOCAL_FIELD.md#type-auto) | *a type of its own* |
| type | [`auto_group`](../sig/LOCAL_FIELD.md#type-auto_group) | `{elements : auto vector, isGalois : bool, mulTable : int vector vector, order : int, permElements : Perm.t vector, permGens : Perm.t list}` |
| type | [`completion_info`](../sig/LOCAL_FIELD.md#type-completion_info) | `{embed : RatPoly.t -> PadicExt.elt, factor : Padic.t vector, inertiaDeg : int, localField : field, ramIndex : int}` |
| type | [`elt`](../sig/LOCAL_FIELD.md#type-elt) | `PadicExt.elt` |
| type | [`field`](../sig/LOCAL_FIELD.md#type-field) | *a type of its own* |
| type | [`ram_filtration`](../sig/LOCAL_FIELD.md#type-ram_filtration) | `{conductorExpOpt : int option, inertiaDeg : int, inertiaIndices : int list, isGalois : bool, lowerJumps : int list, ramIndex : int, steps : ram_step list, upperJumps : Rational.t list, wildInertiaIndices : int list}` |
| type | [`ram_step`](../sig/LOCAL_FIELD.md#type-ram_step) | `{lowerIndex : int, order : int, subgroupIndices : int list, upperIndex : Rational.t}` |
| type | [`subfield_info`](../sig/LOCAL_FIELD.md#type-subfield_info) | `{definingPoly : RatPoly.t, degree : int, embedding : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}, primitiveElt : PadicExt.elt, subfield : field}` |
| val | [`add`](../sig/LOCAL_FIELD.md#val-add) | `field * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`autoApply`](../sig/LOCAL_FIELD.md#val-autoapply) | `auto * PadicExt.elt -> PadicExt.elt` |
| val | [`autoGenImage`](../sig/LOCAL_FIELD.md#val-autogenimage) | `auto -> PadicExt.elt` |
| val | [`autoToHom`](../sig/LOCAL_FIELD.md#val-autotohom) | `field * auto -> {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}` |
| val | [`automorphismGroup`](../sig/LOCAL_FIELD.md#val-automorphismgroup) | `field -> auto_group` |
| val | [`completionsAtPrime`](../sig/LOCAL_FIELD.md#val-completionsatprime) | `IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list` |
| val | [`definingPoly`](../sig/LOCAL_FIELD.md#val-definingpoly) | `field -> RatPoly.t` |
| val | [`degree`](../sig/LOCAL_FIELD.md#val-degree) | `field -> int` |
| val | [`differentVal`](../sig/LOCAL_FIELD.md#val-differentval) | `field -> int` |
| val | [`discVal`](../sig/LOCAL_FIELD.md#val-discval) | `field -> int` |
| val | [`fieldCtx`](../sig/LOCAL_FIELD.md#val-fieldctx) | `field -> {divF : PadicExt.elt * PadicExt.elt -> PadicExt.elt, fromRational : Rational.t -> PadicExt.elt, inv : PadicExt.elt -> PadicExt.elt, ring : {add : PadicExt.elt * PadicExt.elt -> PadicExt.elt, characteristic : IntInf.int, compare : PadicExt.elt * PadicExt.elt -> order, equal : PadicExt.elt * PadicExt.elt -> bool, fromInt : IntInf.int -> PadicExt.elt, invOpt : PadicExt.elt -> PadicExt.elt option, isCommutative : bool, isZero : PadicExt.elt -> bool, mul : PadicExt.elt * PadicExt.elt -> PadicExt.elt, name : string, neg : PadicExt.elt -> PadicExt.elt, one : PadicExt.elt, sub : PadicExt.elt * PadicExt.elt -> PadicExt.elt, toString : PadicExt.elt -> string, zero : PadicExt.elt}}` |
| val | [`fromIntPoly`](../sig/LOCAL_FIELD.md#val-fromintpoly) | `IntInf.int * IntPoly.t * PadicExt.prec_mode -> field` |
| val | [`fromPadic`](../sig/LOCAL_FIELD.md#val-frompadic) | `field * Padic.t -> PadicExt.elt` |
| val | [`fromPadicPoly`](../sig/LOCAL_FIELD.md#val-frompadicpoly) | `Padic.field * Padic.t vector * PadicExt.prec_mode -> field` |
| val | [`fromRatPoly`](../sig/LOCAL_FIELD.md#val-fromratpoly) | `IntInf.int * RatPoly.t * PadicExt.prec_mode -> field` |
| val | [`fromRatPolyElt`](../sig/LOCAL_FIELD.md#val-fromratpolyelt) | `field * RatPoly.t -> PadicExt.elt` |
| val | [`fromTower`](../sig/LOCAL_FIELD.md#val-fromtower) | `PadicExt.ext -> field` |
| val | [`gen`](../sig/LOCAL_FIELD.md#val-gen) | `field -> PadicExt.elt` |
| val | [`herbrandPhi`](../sig/LOCAL_FIELD.md#val-herbrandphi) | `field * Rational.t -> Rational.t` |
| val | [`herbrandPsi`](../sig/LOCAL_FIELD.md#val-herbrandpsi) | `field * Rational.t -> Rational.t` |
| val | [`inertiaDeg`](../sig/LOCAL_FIELD.md#val-inertiadeg) | `field -> int` |
| val | [`integralBasis`](../sig/LOCAL_FIELD.md#val-integralbasis) | `field -> RatPoly.t vector` |
| val | [`integralBasisElts`](../sig/LOCAL_FIELD.md#val-integralbasiselts) | `field -> PadicExt.elt vector` |
| val | [`inv`](../sig/LOCAL_FIELD.md#val-inv) | `field * PadicExt.elt -> PadicExt.elt` |
| val | [`isIsomorphic`](../sig/LOCAL_FIELD.md#val-isisomorphic) | `field * field -> bool` |
| val | [`isomorphismOpt`](../sig/LOCAL_FIELD.md#val-isomorphismopt) | `field * field -> {backward : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}, forward : {imageGensOpt : PadicExt.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : PadicExt.elt list option, kind : MathMap.hom_kind, map : {applyOpt : PadicExt.elt -> PadicExt.elt option, codomainName : string, domainName : string, preimageOpt : (PadicExt.elt -> PadicExt.elt option) option}}} option` |
| val | [`minPoly`](../sig/LOCAL_FIELD.md#val-minpoly) | `field * PadicExt.elt -> Padic.t vector` |
| val | [`mul`](../sig/LOCAL_FIELD.md#val-mul) | `field * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`norm`](../sig/LOCAL_FIELD.md#val-norm) | `field * PadicExt.elt -> Padic.t` |
| val | [`prime`](../sig/LOCAL_FIELD.md#val-prime) | `field -> IntInf.int` |
| val | [`ramIndex`](../sig/LOCAL_FIELD.md#val-ramindex) | `field -> int` |
| val | [`ramificationFiltration`](../sig/LOCAL_FIELD.md#val-ramificationfiltration) | `field -> ram_filtration` |
| val | [`ramificationIndexOf`](../sig/LOCAL_FIELD.md#val-ramificationindexof) | `field * auto -> int option` |
| val | [`residueField`](../sig/LOCAL_FIELD.md#val-residuefield) | `field -> FiniteField.field` |
| val | [`sub`](../sig/LOCAL_FIELD.md#val-sub) | `field * PadicExt.elt * PadicExt.elt -> PadicExt.elt` |
| val | [`subfields`](../sig/LOCAL_FIELD.md#val-subfields) | `field -> subfield_info list` |
| val | [`tower`](../sig/LOCAL_FIELD.md#val-tower) | `field -> PadicExt.ext` |
| val | [`trace`](../sig/LOCAL_FIELD.md#val-trace) | `field * PadicExt.elt -> Padic.t` |
| val | [`uniformizer`](../sig/LOCAL_FIELD.md#val-uniformizer) | `field -> PadicExt.elt` |
| val | [`upperSubgroup`](../sig/LOCAL_FIELD.md#val-uppersubgroup) | `field * Rational.t -> int list` |
| val | [`valuation`](../sig/LOCAL_FIELD.md#val-valuation) | `PadicExt.elt -> int` |
| val | [`valuedFieldCtx`](../sig/LOCAL_FIELD.md#val-valuedfieldctx) | `field -> {field : {divF : PadicExt.elt * PadicExt.elt -> PadicExt.elt, fromRational : Rational.t -> PadicExt.elt, inv : PadicExt.elt -> PadicExt.elt, ring : {add : PadicExt.elt * PadicExt.elt -> PadicExt.elt, characteristic : IntInf.int, compare : PadicExt.elt * PadicExt.elt -> order, equal : PadicExt.elt * PadicExt.elt -> bool, fromInt : IntInf.int -> PadicExt.elt, invOpt : PadicExt.elt -> PadicExt.elt option, isCommutative : bool, isZero : PadicExt.elt -> bool, mul : PadicExt.elt * PadicExt.elt -> PadicExt.elt, name : string, neg : PadicExt.elt -> PadicExt.elt, one : PadicExt.elt, sub : PadicExt.elt * PadicExt.elt -> PadicExt.elt, toString : PadicExt.elt -> string, zero : PadicExt.elt}}, precision : PadicExt.elt -> int option, valuation : PadicExt.elt -> int option}` |

---

<sub>Generated by runedoc from lib/math/padic/local\_field.sml; do not edit.</sub>
