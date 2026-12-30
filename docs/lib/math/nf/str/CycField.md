# structure CycField

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CycField**

|  |  |
| --- | --- |
| Signature | [`CYC_FIELD`](../sig/CYC_FIELD.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/math/nf/cyc\_field.sml](../../../../../lib/math/nf/cyc_field.sml) |

## Synopsis

```sml
structure CycField :> CYC_FIELD
```

## Members

What each means is on [`CYC_FIELD`](../sig/CYC_FIELD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elt`](../sig/CYC_FIELD.md#type-elt) | *a type of its own* |
| type | [`field`](../sig/CYC_FIELD.md#type-field) | *a type of its own* |
| type | [`real_subfield`](../sig/CYC_FIELD.md#type-real_subfield) | `{embed : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> Nf.elt option) option}}, generator : elt, nf : Nf.t, poly : IntPoly.t}` |
| val | [`add`](../sig/CYC_FIELD.md#val-add) | `field * elt * elt -> elt` |
| val | [`allComplexEmbeddings`](../sig/CYC_FIELD.md#val-allcomplexembeddings) | `int -> field * elt -> (int * ComplexBall.t) list` |
| val | [`charPoly`](../sig/CYC_FIELD.md#val-charpoly) | `field * elt -> RatPoly.t` |
| val | [`compare`](../sig/CYC_FIELD.md#val-compare) | `elt * elt -> order` |
| val | [`complexConjugate`](../sig/CYC_FIELD.md#val-complexconjugate) | `field * elt -> elt` |
| val | [`complexEmbedding`](../sig/CYC_FIELD.md#val-complexembedding) | `int -> field * int * elt -> ComplexBall.t` |
| val | [`conductor`](../sig/CYC_FIELD.md#val-conductor) | `field * elt -> int` |
| val | [`cycloPoly`](../sig/CYC_FIELD.md#val-cyclopoly) | `field -> IntPoly.t` |
| val | [`degree`](../sig/CYC_FIELD.md#val-degree) | `field -> int` |
| val | [`divF`](../sig/CYC_FIELD.md#val-divf) | `field * elt * elt -> elt` |
| val | [`embedElem`](../sig/CYC_FIELD.md#val-embedelem) | `field * field * elt -> elt` |
| val | [`embedInHigher`](../sig/CYC_FIELD.md#val-embedinhigher) | `field * field -> {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}` |
| val | [`equal`](../sig/CYC_FIELD.md#val-equal) | `elt * elt -> bool` |
| val | [`fieldConductor`](../sig/CYC_FIELD.md#val-fieldconductor) | `field -> int` |
| val | [`fieldCtx`](../sig/CYC_FIELD.md#val-fieldctx) | `field -> {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}` |
| val | [`fromInt`](../sig/CYC_FIELD.md#val-fromint) | `field * IntInf.int -> elt` |
| val | [`fromPoly`](../sig/CYC_FIELD.md#val-frompoly) | `field * RatPoly.t -> elt` |
| val | [`fromRat`](../sig/CYC_FIELD.md#val-fromrat) | `field * Rational.t -> elt` |
| val | [`fromSparse`](../sig/CYC_FIELD.md#val-fromsparse) | `field * (int * Rational.t) list -> elt` |
| val | [`galoisAut`](../sig/CYC_FIELD.md#val-galoisaut) | `field * int -> elt -> elt` |
| val | [`galoisAutHom`](../sig/CYC_FIELD.md#val-galoisauthom) | `field * int -> {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}` |
| val | [`galoisGroupExps`](../sig/CYC_FIELD.md#val-galoisgroupexps) | `field -> int list` |
| val | [`init`](../sig/CYC_FIELD.md#val-init) | `int -> field` |
| val | [`inv`](../sig/CYC_FIELD.md#val-inv) | `field * elt -> elt` |
| val | [`isRational`](../sig/CYC_FIELD.md#val-isrational) | `field * elt -> bool` |
| val | [`isReal`](../sig/CYC_FIELD.md#val-isreal) | `field * elt -> bool` |
| val | [`isZero`](../sig/CYC_FIELD.md#val-iszero) | `elt -> bool` |
| val | [`minPoly`](../sig/CYC_FIELD.md#val-minpoly) | `field * elt -> RatPoly.t` |
| val | [`minimizeConductor`](../sig/CYC_FIELD.md#val-minimizeconductor) | `field * elt -> field * elt` |
| val | [`mul`](../sig/CYC_FIELD.md#val-mul) | `field * elt * elt -> elt` |
| val | [`neg`](../sig/CYC_FIELD.md#val-neg) | `field * elt -> elt` |
| val | [`norm`](../sig/CYC_FIELD.md#val-norm) | `field * elt -> Rational.t` |
| val | [`one`](../sig/CYC_FIELD.md#val-one) | `field -> elt` |
| val | [`order`](../sig/CYC_FIELD.md#val-order) | `field -> int` |
| val | [`pow`](../sig/CYC_FIELD.md#val-pow) | `field * elt * IntInf.int -> elt` |
| val | [`realSubfield`](../sig/CYC_FIELD.md#val-realsubfield) | `field * int -> real_subfield` |
| val | [`scale`](../sig/CYC_FIELD.md#val-scale) | `field * Rational.t * elt -> elt` |
| val | [`sub`](../sig/CYC_FIELD.md#val-sub) | `field * elt * elt -> elt` |
| val | [`toNf`](../sig/CYC_FIELD.md#val-tonf) | `field * int -> {iso : {backward : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> elt option) option}}}, nf : Nf.t}` |
| val | [`toPoly`](../sig/CYC_FIELD.md#val-topoly) | `elt -> RatPoly.t` |
| val | [`toRationalOpt`](../sig/CYC_FIELD.md#val-torationalopt) | `field * elt -> Rational.t option` |
| val | [`toSparse`](../sig/CYC_FIELD.md#val-tosparse) | `elt -> (int * Rational.t) list` |
| val | [`toString`](../sig/CYC_FIELD.md#val-tostring) | `field * elt -> string` |
| val | [`trace`](../sig/CYC_FIELD.md#val-trace) | `field * elt -> Rational.t` |
| val | [`zero`](../sig/CYC_FIELD.md#val-zero) | `field -> elt` |
| val | [`zeta`](../sig/CYC_FIELD.md#val-zeta) | `field -> elt` |
| val | [`zetaPow`](../sig/CYC_FIELD.md#val-zetapow) | `field * int -> elt` |

---

<sub>Generated by runedoc from lib/math/nf/cyc\_field.sml; do not edit.</sub>
