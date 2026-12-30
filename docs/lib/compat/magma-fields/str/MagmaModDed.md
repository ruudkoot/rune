# structure MagmaModDed

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModDed**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_DED`](../sig/MAGMA_MOD_DED.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../../lib/compat/magma/fields/magma_art_rep.sml) |

## Synopsis

```sml
structure MagmaModDed :> MAGMA_MOD_DED where type ('a, 'i) module = ('a, 'i) ModDed.t and type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom
```

Magma V2.30 typed Modules over Dedekind Domains compatibility facade (`H61`).

## Members

What each means is on [`MAGMA_MOD_DED`](../sig/MAGMA_MOD_DED.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`domain`](../sig/MAGMA_MOD_DED.md#type-domain) | `{dedekind : {domain : {exactDiv : 'a * 'a -> 'a option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}, idealAdd : 'b * 'b -> 'b, idealFactor : 'b -> ('b * int) list, idealFromGens : 'a list -> 'b, idealMul : 'b * 'b -> 'b, isPrincipal : 'b -> 'a option}, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, idealAddToOne : 'b * 'b -> 'a * 'a, idealCompareSize : 'b * 'b -> order, idealContains : 'b * 'a -> bool, idealCoprime : 'b * 'b -> 'a, idealDiv : 'b * 'b -> 'b, idealEqual : 'b * 'b -> bool, idealIntersect : 'b * 'b -> 'b, idealInv : 'b -> 'b, idealIsZero : 'b -> bool, idealOne : 'b, idealToString : 'b -> string, idealZero : 'b, reduceModIdeal : 'a * 'b -> 'a * 'a}` |
| type | [`hom_module`](../sig/MAGMA_MOD_DED.md#type-hom_module) | `{basisHoms : ('a, 'b) ModDed.mod_hom list, codomain : ('a, 'b) ModDed.t, domain : ('a, 'b) ModDed.t, module : ('a, 'b) ModDed.t, toHom : 'a vector -> ('a, 'b) ModDed.mod_hom}` |
| type | [`mod_hom`](../sig/MAGMA_MOD_DED.md#type-mod_hom) | `('a, 'b) ModDed.mod_hom` |
| type | [`module`](../sig/MAGMA_MOD_DED.md#type-module) | `('a, 'b) ModDed.t` |
| type | [`pseudo_mat`](../sig/MAGMA_MOD_DED.md#type-pseudo_mat) | `{ideals : 'b vector, rows : 'a vector vector}` |
| type | [`snf_result`](../sig/MAGMA_MOD_DED.md#type-snf_result) | `{allDivisors : 'b list, basisIdeals : 'b vector, basisRows : 'a vector vector, freeIdeals : 'b list, invariantFactors : 'b list, torsionMultipliers : 'b option vector}` |
| val | [`BnfDomain`](../sig/MAGMA_MOD_DED.md#val-bnfdomain) | `Bnf.t -> (Nf.elt, Ideal.t) domain` |
| val | [`Degree`](../sig/MAGMA_MOD_DED.md#val-degree) | `('a, 'b) ModDed.t -> int` |
| val | [`ElementaryDivisors`](../sig/MAGMA_MOD_DED.md#val-elementarydivisors) | `('a, 'b) ModDed.t -> ('b * int) list` |
| val | [`FreeModule`](../sig/MAGMA_MOD_DED.md#val-freemodule) | `('a, 'b) domain * int -> ('a, 'b) ModDed.t` |
| val | [`HermiteForm`](../sig/MAGMA_MOD_DED.md#val-hermiteform) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) pseudo_mat` |
| val | [`Hom`](../sig/MAGMA_MOD_DED.md#val-hom) | `('a, 'b) ModDed.t * ('a, 'b) ModDed.t -> ('a, 'b) hom_module` |
| val | [`HomFromMatrix`](../sig/MAGMA_MOD_DED.md#val-homfrommatrix) | `('a, 'b) ModDed.t * ('a, 'b) ModDed.t * 'a vector vector -> ('a, 'b) ModDed.mod_hom` |
| val | [`Image`](../sig/MAGMA_MOD_DED.md#val-image) | `('a, 'b) ModDed.mod_hom -> ('a, 'b) ModDed.t` |
| val | [`InvariantFactors`](../sig/MAGMA_MOD_DED.md#val-invariantfactors) | `('a, 'b) ModDed.t -> 'b list` |
| val | [`IsFree`](../sig/MAGMA_MOD_DED.md#val-isfree) | `('a, 'b) ModDed.t -> bool` |
| val | [`IsMember`](../sig/MAGMA_MOD_DED.md#val-ismember) | `('a, 'b) ModDed.t * 'a vector -> bool` |
| val | [`IsZero`](../sig/MAGMA_MOD_DED.md#val-iszero) | `('a, 'b) ModDed.t -> bool` |
| val | [`Kernel`](../sig/MAGMA_MOD_DED.md#val-kernel) | `('a, 'b) ModDed.mod_hom -> ('a, 'b) ModDed.t` |
| val | [`Meet`](../sig/MAGMA_MOD_DED.md#val-meet) | `('a, 'b) ModDed.t * ('a, 'b) ModDed.t -> ('a, 'b) ModDed.t` |
| val | [`Module`](../sig/MAGMA_MOD_DED.md#val-module) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) ModDed.t` |
| val | [`NfDomain`](../sig/MAGMA_MOD_DED.md#val-nfdomain) | `Nf.t -> (Nf.elt, Ideal.t) domain` |
| val | [`PseudoMatrix`](../sig/MAGMA_MOD_DED.md#val-pseudomatrix) | `('a, 'b) ModDed.t -> ('a, 'b) pseudo_mat` |
| val | [`Quotient`](../sig/MAGMA_MOD_DED.md#val-quotient) | `('a, 'b) ModDed.t * ('a, 'b) ModDed.t -> ('a, 'b) ModDed.t * ('a, 'b) ModDed.mod_hom` |
| val | [`QuotientModule`](../sig/MAGMA_MOD_DED.md#val-quotientmodule) | `('a, 'b) domain * ('a, 'b) pseudo_mat * ('a, 'b) pseudo_mat -> ('a, 'b) ModDed.t` |
| val | [`Rank`](../sig/MAGMA_MOD_DED.md#val-rank) | `('a, 'b) ModDed.t -> int` |
| val | [`SmithForm`](../sig/MAGMA_MOD_DED.md#val-smithform) | `('a, 'b) ModDed.t -> ('a, 'b) snf_result` |
| val | [`SteinitzClass`](../sig/MAGMA_MOD_DED.md#val-steinitzclass) | `('a, 'b) ModDed.t -> 'b` |
| val | [`SteinitzForm`](../sig/MAGMA_MOD_DED.md#val-steinitzform) | `('a, 'b) domain * ('a, 'b) pseudo_mat -> ('a, 'b) pseudo_mat * 'b` |
| val | [`Submodule`](../sig/MAGMA_MOD_DED.md#val-submodule) | `('a, 'b) ModDed.t * ('a, 'b) pseudo_mat -> ('a, 'b) ModDed.t` |
| val | [`Sum`](../sig/MAGMA_MOD_DED.md#val-sum) | `('a, 'b) ModDed.t * ('a, 'b) ModDed.t -> ('a, 'b) ModDed.t` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_art\_rep.sml; do not edit.</sub>
