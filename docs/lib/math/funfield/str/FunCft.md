# structure FunCft

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **FunCft**

|  |  |
| --- | --- |
| Signature | [`FUN_CFT`](../sig/FUN_CFT.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/math/funfield/fun\_cft.sml](../../../../../lib/math/funfield/fun_cft.sml) |

## Synopsis

```sml
structure FunCft :> FUN_CFT
```

## Members

What each means is on [`FUN_CFT`](../sig/FUN_CFT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`abelian_ext`](../sig/FUN_CFT.md#type-abelian_ext) | `{artinMap : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a Divisor.divisor list option, kind : MathMap.hom_kind, map : {applyOpt : 'a Divisor.divisor -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> 'a Divisor.divisor option) option}}, baseField : 'a AlgFunField.field, conductor : 'a Divisor.divisor, degree : int, exactConstDeg : int, galoisGroup : {freeRank : int, invariants : IntInf.int list}, genus : int, modulus : 'a Divisor.divisor}` |
| type | [`ray_class_group`](../sig/FUN_CFT.md#type-ray_class_group) | `{field : 'a AlgFunField.field, finitePart : {freeRank : int, invariants : IntInf.int list}, fromDivisor : {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a Divisor.divisor list option, kind : MathMap.hom_kind, map : {applyOpt : 'a Divisor.divisor -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> 'a Divisor.divisor option) option}}, group : {freeRank : int, invariants : IntInf.int list}, modulus : 'a Divisor.divisor, toDivisor : {imageGensOpt : 'a Divisor.divisor list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> 'a Divisor.divisor option, codomainName : string, domainName : string, preimageOpt : ('a Divisor.divisor -> AbelianGroup.elt option) option}}}` |
| val | [`abelianExtension`](../sig/FUN_CFT.md#val-abelianextension) | `'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext` |
| val | [`artinMap`](../sig/FUN_CFT.md#val-artinmap) | `'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt` |
| val | [`artinSchreierExtension`](../sig/FUN_CFT.md#val-artinschreierextension) | `'a AlgFunField.field * 'a AlgFunField.elt * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`conductor`](../sig/FUN_CFT.md#val-conductor) | `'a abelian_ext -> 'a Divisor.divisor` |
| val | [`explicitAbelianField`](../sig/FUN_CFT.md#val-explicitabelianfield) | `'a abelian_ext * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`kummerExtension`](../sig/FUN_CFT.md#val-kummerextension) | `'a AlgFunField.field * int * 'a AlgFunField.elt * string -> {baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt}` |
| val | [`normGroup`](../sig/FUN_CFT.md#val-normgroup) | `{baseField : 'a AlgFunField.field, embed : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a AlgFunField.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a AlgFunField.elt -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a AlgFunField.elt option) option}}, extField : 'a AlgFunField.field, relDegree : int, relGen : 'a AlgFunField.elt} * 'a Divisor.divisor -> {normSubgroup : {hnfRows : IntInf.int vector vector, index : IntInf.int option}, rcg : 'a ray_class_group}` |
| val | [`rayClassGroup`](../sig/FUN_CFT.md#val-rayclassgroup) | `'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group` |
| val | [`rayResidueRing`](../sig/FUN_CFT.md#val-rayresiduering) | `'a AlgFunField.field * 'a Divisor.divisor -> {freeRank : int, invariants : IntInf.int list}` |

---

<sub>Generated by runedoc from lib/math/funfield/fun\_cft.sml; do not edit.</sub>
