# structure ModDed

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ModDed**

|  |  |
| --- | --- |
| Signature | [`MOD_DED`](../sig/MOD_DED.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/math/nf/mod\_ded.sml](../../../../../lib/math/nf/mod_ded.sml) |

## Synopsis

```sml
structure ModDed :> MOD_DED
```

## Members

What each means is on [`MOD_DED`](../sig/MOD_DED.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`domain`](../sig/MOD_DED.md#type-domain) | `{dedekind : {domain : {exactDiv : 'a * 'a -> 'a option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}, idealAdd : 'b * 'b -> 'b, idealFactor : 'b -> ('b * int) list, idealFromGens : 'a list -> 'b, idealMul : 'b * 'b -> 'b, isPrincipal : 'b -> 'a option}, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, idealAddToOne : 'b * 'b -> 'a * 'a, idealCompareSize : 'b * 'b -> order, idealContains : 'b * 'a -> bool, idealCoprime : 'b * 'b -> 'a, idealDiv : 'b * 'b -> 'b, idealEqual : 'b * 'b -> bool, idealIntersect : 'b * 'b -> 'b, idealInv : 'b -> 'b, idealIsZero : 'b -> bool, idealOne : 'b, idealToString : 'b -> string, idealZero : 'b, reduceModIdeal : 'a * 'b -> 'a * 'a}` |
| type | [`hom_module`](../sig/MOD_DED.md#type-hom_module) | `{basisHoms : ('a, 'b) mod_hom list, codomain : ('a, 'b) t, domain : ('a, 'b) t, module : ('a, 'b) t, toHom : 'a vector -> ('a, 'b) mod_hom}` |
| type | [`mod_hom`](../sig/MOD_DED.md#type-mod_hom) | *a type of its own* |
| type | [`pseudo_mat`](../sig/MOD_DED.md#type-pseudo_mat) | `{ideals : 'b vector, rows : 'a vector vector}` |
| type | [`snf_result`](../sig/MOD_DED.md#type-snf_result) | `{allDivisors : 'b list, basisIdeals : 'b vector, basisRows : 'a vector vector, freeIdeals : 'b list, invariantFactors : 'b list, torsionMultipliers : 'b option vector}` |
| type | [`t`](../sig/MOD_DED.md#type-t) | *a type of its own* |
| val | [`applyHom`](../sig/MOD_DED.md#val-applyhom) | `('a, 'b) mod_hom * 'a vector -> 'a vector` |
| val | [`bnfDedekindCtx`](../sig/MOD_DED.md#val-bnfdedekindctx) | `Bnf.t -> {domain : {exactDiv : Nf.elt * Nf.elt -> Nf.elt option, ring : {add : Nf.elt * Nf.elt -> Nf.elt, characteristic : IntInf.int, compare : Nf.elt * Nf.elt -> order, equal : Nf.elt * Nf.elt -> bool, fromInt : IntInf.int -> Nf.elt, invOpt : Nf.elt -> Nf.elt option, isCommutative : bool, isZero : Nf.elt -> bool, mul : Nf.elt * Nf.elt -> Nf.elt, name : string, neg : Nf.elt -> Nf.elt, one : Nf.elt, sub : Nf.elt * Nf.elt -> Nf.elt, toString : Nf.elt -> string, zero : Nf.elt}, unitNormal : Nf.elt -> {canonical : Nf.elt, unitPart : Nf.elt}}, idealAdd : Ideal.t * Ideal.t -> Ideal.t, idealFactor : Ideal.t -> (Ideal.t * int) list, idealFromGens : Nf.elt list -> Ideal.t, idealMul : Ideal.t * Ideal.t -> Ideal.t, isPrincipal : Ideal.t -> Nf.elt option}` |
| val | [`bnfDomain`](../sig/MOD_DED.md#val-bnfdomain) | `Bnf.t -> (Nf.elt, Ideal.t) domain` |
| val | [`composeHom`](../sig/MOD_DED.md#val-composehom) | `('a, 'b) mod_hom * ('a, 'b) mod_hom -> ('a, 'b) mod_hom` |
| val | [`degree`](../sig/MOD_DED.md#val-degree) | `('a, 'b) t -> int` |
| val | [`domainOf`](../sig/MOD_DED.md#val-domainof) | `('a, 'b) t -> ('a, 'b) domain` |
| val | [`elementaryDivisors`](../sig/MOD_DED.md#val-elementarydivisors) | `('a, 'b) t -> ('b * int) list` |
| val | [`equal`](../sig/MOD_DED.md#val-equal) | `('a, 'b) t * ('a, 'b) t -> bool` |
| val | [`equalElem`](../sig/MOD_DED.md#val-equalelem) | `('a, 'b) t * 'a vector * 'a vector -> bool` |
| val | [`free`](../sig/MOD_DED.md#val-free) | `('a, 'b) domain * int -> ('a, 'b) t` |
| val | [`fromPseudoMat`](../sig/MOD_DED.md#val-frompseudomat) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) t` |
| val | [`fromQuotient`](../sig/MOD_DED.md#val-fromquotient) | `('a, 'b) domain * ('a, 'b) pseudo_mat * ('a, 'b) pseudo_mat -> ('a, 'b) t` |
| val | [`generatorPseudoMat`](../sig/MOD_DED.md#val-generatorpseudomat) | `('a, 'b) t -> ('a, 'b) pseudo_mat` |
| val | [`homFromMatrix`](../sig/MOD_DED.md#val-homfrommatrix) | `('a, 'b) t * ('a, 'b) t * 'a vector vector -> ('a, 'b) mod_hom` |
| val | [`homSpace`](../sig/MOD_DED.md#val-homspace) | `('a, 'b) t * ('a, 'b) t -> ('a, 'b) hom_module` |
| val | [`image`](../sig/MOD_DED.md#val-image) | `('a, 'b) mod_hom -> ('a, 'b) t` |
| val | [`intersect`](../sig/MOD_DED.md#val-intersect) | `('a, 'b) t * ('a, 'b) t -> ('a, 'b) t` |
| val | [`invariantFactors`](../sig/MOD_DED.md#val-invariantfactors) | `('a, 'b) t -> 'b list` |
| val | [`isFree`](../sig/MOD_DED.md#val-isfree) | `('a, 'b) t -> bool` |
| val | [`isSubmodule`](../sig/MOD_DED.md#val-issubmodule) | `('a, 'b) t * ('a, 'b) t -> bool` |
| val | [`isZero`](../sig/MOD_DED.md#val-iszero) | `('a, 'b) t -> bool` |
| val | [`kernel`](../sig/MOD_DED.md#val-kernel) | `('a, 'b) mod_hom -> ('a, 'b) t` |
| val | [`member`](../sig/MOD_DED.md#val-member) | `('a, 'b) t * 'a vector -> bool` |
| val | [`nfDedekindCtx`](../sig/MOD_DED.md#val-nfdedekindctx) | `Nf.t -> {domain : {exactDiv : Nf.elt * Nf.elt -> Nf.elt option, ring : {add : Nf.elt * Nf.elt -> Nf.elt, characteristic : IntInf.int, compare : Nf.elt * Nf.elt -> order, equal : Nf.elt * Nf.elt -> bool, fromInt : IntInf.int -> Nf.elt, invOpt : Nf.elt -> Nf.elt option, isCommutative : bool, isZero : Nf.elt -> bool, mul : Nf.elt * Nf.elt -> Nf.elt, name : string, neg : Nf.elt -> Nf.elt, one : Nf.elt, sub : Nf.elt * Nf.elt -> Nf.elt, toString : Nf.elt -> string, zero : Nf.elt}, unitNormal : Nf.elt -> {canonical : Nf.elt, unitPart : Nf.elt}}, idealAdd : Ideal.t * Ideal.t -> Ideal.t, idealFactor : Ideal.t -> (Ideal.t * int) list, idealFromGens : Nf.elt list -> Ideal.t, idealMul : Ideal.t * Ideal.t -> Ideal.t, isPrincipal : Ideal.t -> Nf.elt option}` |
| val | [`nfDomain`](../sig/MOD_DED.md#val-nfdomain) | `Nf.t -> (Nf.elt, Ideal.t) domain` |
| val | [`pseudoHnf`](../sig/MOD_DED.md#val-pseudohnf) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) pseudo_mat` |
| val | [`pseudoSnf`](../sig/MOD_DED.md#val-pseudosnf) | `('a, 'b) domain * ('a, 'b) pseudo_mat * ('a, 'b) pseudo_mat -> ('a, 'b) snf_result` |
| val | [`quotient`](../sig/MOD_DED.md#val-quotient) | `('a, 'b) t * ('a, 'b) t -> {projection : ('a, 'b) mod_hom, quot : ('a, 'b) t}` |
| val | [`rank`](../sig/MOD_DED.md#val-rank) | `('a, 'b) t -> int` |
| val | [`relationPseudoMat`](../sig/MOD_DED.md#val-relationpseudomat) | `('a, 'b) t -> ('a, 'b) pseudo_mat` |
| val | [`snf`](../sig/MOD_DED.md#val-snf) | `('a, 'b) t -> ('a, 'b) snf_result` |
| val | [`steinitzClass`](../sig/MOD_DED.md#val-steinitzclass) | `('a, 'b) t -> 'b` |
| val | [`steinitzForm`](../sig/MOD_DED.md#val-steinitzform) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) pseudo_mat * 'b` |
| val | [`submodule`](../sig/MOD_DED.md#val-submodule) | `('a, 'b) t * ('a, 'b) pseudo_mat -> ('a, 'b) t` |
| val | [`sum`](../sig/MOD_DED.md#val-sum) | `('a, 'b) t * ('a, 'b) t -> ('a, 'b) t` |
| val | [`toMathHom`](../sig/MOD_DED.md#val-tomathhom) | `('a, 'b) mod_hom -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |

---

<sub>Generated by runedoc from lib/math/nf/mod\_ded.sml; do not edit.</sub>
