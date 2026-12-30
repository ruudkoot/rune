# structure MagmaFldCyc

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaFldCyc**

|  |  |
| --- | --- |
| Signature | [`MAGMA_FLD_CYC`](../sig/MAGMA_FLD_CYC.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../../lib/compat/magma/fields/magma_fld_num.sml) |

## Synopsis

```sml
structure MagmaFldCyc :> MAGMA_FLD_CYC where type fld = CycField.field and type elt = CycField.elt
```

Magma V2.30 typed Cyclotomic Fields compatibility facade (`H38`).

## Members

What each means is on [`MAGMA_FLD_CYC`](../sig/MAGMA_FLD_CYC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt`](../sig/MAGMA_FLD_CYC.md#type-elt) | `CycField.elt` |
| type | [`fld`](../sig/MAGMA_FLD_CYC.md#type-fld) | `CycField.field` |
| type | [`real_subfield`](../sig/MAGMA_FLD_CYC.md#type-real_subfield) | `{embed : {imageGensOpt : CycField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> CycField.elt option, codomainName : string, domainName : string, preimageOpt : (CycField.elt -> Nf.elt option) option}}, generator : CycField.elt, nf : Nf.t, poly : IntPoly.t}` |
| val | [`Add`](../sig/MAGMA_FLD_CYC.md#val-add) | `CycField.field * CycField.elt * CycField.elt -> CycField.elt` |
| val | [`Automorphism`](../sig/MAGMA_FLD_CYC.md#val-automorphism) | `CycField.field * int -> {imageGensOpt : CycField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : CycField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : CycField.elt -> CycField.elt option, codomainName : string, domainName : string, preimageOpt : (CycField.elt -> CycField.elt option) option}}` |
| val | [`Automorphisms`](../sig/MAGMA_FLD_CYC.md#val-automorphisms) | `CycField.field -> {imageGensOpt : CycField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : CycField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : CycField.elt -> CycField.elt option, codomainName : string, domainName : string, preimageOpt : (CycField.elt -> CycField.elt option) option}} list` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_FLD_CYC.md#val-characteristicpolynomial) | `CycField.field * CycField.elt -> RatPoly.t` |
| val | [`ComplexConjugate`](../sig/MAGMA_FLD_CYC.md#val-complexconjugate) | `CycField.field * CycField.elt -> CycField.elt` |
| val | [`Conductor`](../sig/MAGMA_FLD_CYC.md#val-conductor) | `CycField.field -> int` |
| val | [`Conjugates`](../sig/MAGMA_FLD_CYC.md#val-conjugates) | `int -> CycField.field * CycField.elt -> (int * ComplexBall.t) list` |
| val | [`CyclotomicField`](../sig/MAGMA_FLD_CYC.md#val-cyclotomicfield) | `int -> CycField.field` |
| val | [`CyclotomicOrder`](../sig/MAGMA_FLD_CYC.md#val-cyclotomicorder) | `CycField.field -> int` |
| val | [`CyclotomicPolynomial`](../sig/MAGMA_FLD_CYC.md#val-cyclotomicpolynomial) | `CycField.field -> IntPoly.t` |
| val | [`Degree`](../sig/MAGMA_FLD_CYC.md#val-degree) | `CycField.field -> int` |
| val | [`ElementConductor`](../sig/MAGMA_FLD_CYC.md#val-elementconductor) | `CycField.field * CycField.elt -> int` |
| val | [`Embed`](../sig/MAGMA_FLD_CYC.md#val-embed) | `CycField.field * CycField.field -> {imageGensOpt : CycField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : CycField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : CycField.elt -> CycField.elt option, codomainName : string, domainName : string, preimageOpt : (CycField.elt -> CycField.elt option) option}}` |
| val | [`ExactQuotient`](../sig/MAGMA_FLD_CYC.md#val-exactquotient) | `CycField.field * CycField.elt * CycField.elt -> CycField.elt` |
| val | [`FieldContext`](../sig/MAGMA_FLD_CYC.md#val-fieldcontext) | `CycField.field -> {divF : CycField.elt * CycField.elt -> CycField.elt, fromRational : Rational.t -> CycField.elt, inv : CycField.elt -> CycField.elt, ring : {add : CycField.elt * CycField.elt -> CycField.elt, characteristic : IntInf.int, compare : CycField.elt * CycField.elt -> order, equal : CycField.elt * CycField.elt -> bool, fromInt : IntInf.int -> CycField.elt, invOpt : CycField.elt -> CycField.elt option, isCommutative : bool, isZero : CycField.elt -> bool, mul : CycField.elt * CycField.elt -> CycField.elt, name : string, neg : CycField.elt -> CycField.elt, one : CycField.elt, sub : CycField.elt * CycField.elt -> CycField.elt, toString : CycField.elt -> string, zero : CycField.elt}}` |
| val | [`FromPoly`](../sig/MAGMA_FLD_CYC.md#val-frompoly) | `CycField.field * RatPoly.t -> CycField.elt` |
| val | [`FromRat`](../sig/MAGMA_FLD_CYC.md#val-fromrat) | `CycField.field * Rational.t -> CycField.elt` |
| val | [`FromSparse`](../sig/MAGMA_FLD_CYC.md#val-fromsparse) | `CycField.field * (int * Rational.t) list -> CycField.elt` |
| val | [`IsRational`](../sig/MAGMA_FLD_CYC.md#val-isrational) | `CycField.field * CycField.elt -> bool` |
| val | [`IsReal`](../sig/MAGMA_FLD_CYC.md#val-isreal) | `CycField.field * CycField.elt -> bool` |
| val | [`MinimalPolynomial`](../sig/MAGMA_FLD_CYC.md#val-minimalpolynomial) | `CycField.field * CycField.elt -> RatPoly.t` |
| val | [`MinimizeConductor`](../sig/MAGMA_FLD_CYC.md#val-minimizeconductor) | `CycField.field * CycField.elt -> CycField.field * CycField.elt` |
| val | [`Mul`](../sig/MAGMA_FLD_CYC.md#val-mul) | `CycField.field * CycField.elt * CycField.elt -> CycField.elt` |
| val | [`Norm`](../sig/MAGMA_FLD_CYC.md#val-norm) | `CycField.field * CycField.elt -> Rational.t` |
| val | [`NumberField`](../sig/MAGMA_FLD_CYC.md#val-numberfield) | `CycField.field -> {iso : {backward : {imageGensOpt : CycField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> CycField.elt option, codomainName : string, domainName : string, preimageOpt : (CycField.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : CycField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : CycField.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> CycField.elt option) option}}}, nf : Nf.t}` |
| val | [`Pow`](../sig/MAGMA_FLD_CYC.md#val-pow) | `CycField.field * CycField.elt * IntInf.int -> CycField.elt` |
| val | [`RealSubfield`](../sig/MAGMA_FLD_CYC.md#val-realsubfield) | `CycField.field -> real_subfield` |
| val | [`RootOfUnity`](../sig/MAGMA_FLD_CYC.md#val-rootofunity) | `CycField.field -> CycField.elt` |
| val | [`RootOfUnityPower`](../sig/MAGMA_FLD_CYC.md#val-rootofunitypower) | `CycField.field * int -> CycField.elt` |
| val | [`Sub`](../sig/MAGMA_FLD_CYC.md#val-sub) | `CycField.field * CycField.elt * CycField.elt -> CycField.elt` |
| val | [`Trace`](../sig/MAGMA_FLD_CYC.md#val-trace) | `CycField.field * CycField.elt -> Rational.t` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_num.sml; do not edit.</sub>
