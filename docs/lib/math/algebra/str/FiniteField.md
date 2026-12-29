# structure FiniteField

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FiniteField**

|  |  |
| --- | --- |
| Signature | [`FINITE_FIELD_MOD`](../sig/FINITE_FIELD_MOD.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/math/algebra/finite\_field.sml](../../../../../lib/math/algebra/finite_field.sml) |

## Synopsis

```sml
structure FiniteField :> FINITE_FIELD_MOD
```

## Members

What each means is on [`FINITE_FIELD_MOD`](../sig/FINITE_FIELD_MOD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conway_hook`](../sig/FINITE_FIELD_MOD.md#type-conway_hook) | `IntInf.int * int -> IntInf.int vector option` |
| type | [`elt`](../sig/FINITE_FIELD_MOD.md#type-elt) | *a type of its own* |
| type | [`field`](../sig/FINITE_FIELD_MOD.md#type-field) | *a type of its own* |
| type | [`morphism`](../sig/FINITE_FIELD_MOD.md#type-morphism) | *a type of its own* |
| val | [`add`](../sig/FINITE_FIELD_MOD.md#val-add) | `field * elt * elt -> elt` |
| val | [`applyMap`](../sig/FINITE_FIELD_MOD.md#val-applymap) | `morphism * elt -> elt` |
| val | [`charPoly`](../sig/FINITE_FIELD_MOD.md#val-charpoly) | `field * elt -> IntInf.int vector` |
| val | [`compoMap`](../sig/FINITE_FIELD_MOD.md#val-compomap) | `morphism * morphism -> morphism` |
| val | [`degree`](../sig/FINITE_FIELD_MOD.md#val-degree) | `field -> int` |
| val | [`divF`](../sig/FINITE_FIELD_MOD.md#val-divf) | `field * elt * elt -> elt` |
| val | [`dlog`](../sig/FINITE_FIELD_MOD.md#val-dlog) | `field * elt * elt * (IntInf.int * int) list option -> IntInf.int option` |
| val | [`elemOrder`](../sig/FINITE_FIELD_MOD.md#val-elemorder) | `field * elt * (IntInf.int * int) list option -> IntInf.int` |
| val | [`embed`](../sig/FINITE_FIELD_MOD.md#val-embed) | `field * field -> morphism` |
| val | [`extend`](../sig/FINITE_FIELD_MOD.md#val-extend) | `field * elt vector -> field * morphism` |
| val | [`fieldCtx`](../sig/FINITE_FIELD_MOD.md#val-fieldctx) | `field -> {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}` |
| val | [`finiteFieldCtx`](../sig/FINITE_FIELD_MOD.md#val-finitefieldctx) | `field -> {degree : int, field : {divF : elt * elt -> elt, fromRational : Rational.t -> elt, inv : elt -> elt, ring : {add : elt * elt -> elt, characteristic : IntInf.int, compare : elt * elt -> order, equal : elt * elt -> bool, fromInt : IntInf.int -> elt, invOpt : elt -> elt option, isCommutative : bool, isZero : elt -> bool, mul : elt * elt -> elt, name : string, neg : elt -> elt, one : elt, sub : elt * elt -> elt, toString : elt -> string, zero : elt}}, frobenius : elt * int -> elt, order : IntInf.int, primRoot : elt, prime : IntInf.int}` |
| val | [`frobenius`](../sig/FINITE_FIELD_MOD.md#val-frobenius) | `field * elt * int -> elt` |
| val | [`fromCoeffs`](../sig/FINITE_FIELD_MOD.md#val-fromcoeffs) | `field * IntInf.int vector -> elt` |
| val | [`fromPoly`](../sig/FINITE_FIELD_MOD.md#val-frompoly) | `IntInf.int * IntInf.int vector -> field` |
| val | [`gen`](../sig/FINITE_FIELD_MOD.md#val-gen) | `field -> elt` |
| val | [`init`](../sig/FINITE_FIELD_MOD.md#val-init) | `IntInf.int * int -> field` |
| val | [`initSparse`](../sig/FINITE_FIELD_MOD.md#val-initsparse) | `IntInf.int * int -> field` |
| val | [`initWithHook`](../sig/FINITE_FIELD_MOD.md#val-initwithhook) | `conway_hook -> IntInf.int * int -> field` |
| val | [`inv`](../sig/FINITE_FIELD_MOD.md#val-inv) | `field * elt -> elt` |
| val | [`invMap`](../sig/FINITE_FIELD_MOD.md#val-invmap) | `morphism -> morphism` |
| val | [`isConway`](../sig/FINITE_FIELD_MOD.md#val-isconway) | `field -> bool` |
| val | [`isZero`](../sig/FINITE_FIELD_MOD.md#val-iszero) | `elt -> bool` |
| val | [`mapRel`](../sig/FINITE_FIELD_MOD.md#val-maprel) | `morphism * elt vector -> elt vector` |
| val | [`minPoly`](../sig/FINITE_FIELD_MOD.md#val-minpoly) | `field * elt -> IntInf.int vector` |
| val | [`modulusPoly`](../sig/FINITE_FIELD_MOD.md#val-moduluspoly) | `field -> IntInf.int vector` |
| val | [`mul`](../sig/FINITE_FIELD_MOD.md#val-mul) | `field * elt * elt -> elt` |
| val | [`nbIrred`](../sig/FINITE_FIELD_MOD.md#val-nbirred) | `IntInf.int * int -> IntInf.int` |
| val | [`neg`](../sig/FINITE_FIELD_MOD.md#val-neg) | `field * elt -> elt` |
| val | [`norm`](../sig/FINITE_FIELD_MOD.md#val-norm) | `field * elt -> IntInf.int` |
| val | [`ofInt`](../sig/FINITE_FIELD_MOD.md#val-ofint) | `field * IntInf.int -> elt` |
| val | [`one`](../sig/FINITE_FIELD_MOD.md#val-one) | `field -> elt` |
| val | [`order`](../sig/FINITE_FIELD_MOD.md#val-order) | `field -> IntInf.int` |
| val | [`pow`](../sig/FINITE_FIELD_MOD.md#val-pow) | `field * elt * IntInf.int -> elt` |
| val | [`primRoot`](../sig/FINITE_FIELD_MOD.md#val-primroot) | `field -> {gen : elt, groupOrderFactors : (IntInf.int * int) list}` |
| val | [`prime`](../sig/FINITE_FIELD_MOD.md#val-prime) | `field -> IntInf.int` |
| val | [`sqrtOpt`](../sig/FINITE_FIELD_MOD.md#val-sqrtopt) | `field * elt -> elt option` |
| val | [`sub`](../sig/FINITE_FIELD_MOD.md#val-sub) | `field * elt * elt -> elt` |
| val | [`toCoeffs`](../sig/FINITE_FIELD_MOD.md#val-tocoeffs) | `field * elt -> IntInf.int vector` |
| val | [`toMathHom`](../sig/FINITE_FIELD_MOD.md#val-tomathhom) | `morphism -> {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}` |
| val | [`toString`](../sig/FINITE_FIELD_MOD.md#val-tostring) | `field * string * elt -> string` |
| val | [`trace`](../sig/FINITE_FIELD_MOD.md#val-trace) | `field * elt -> IntInf.int` |
| val | [`zero`](../sig/FINITE_FIELD_MOD.md#val-zero) | `field -> elt` |

---

<sub>Generated by runedoc from lib/math/algebra/finite\_field.sml; do not edit.</sub>
