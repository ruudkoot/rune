# structure AbelianGroup

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AbelianGroup**

|  |  |
| --- | --- |
| Signature | [`ABELIAN_GROUP`](../sig/ABELIAN_GROUP.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/math/algebra/abelian\_group.sml](../../../../../lib/math/algebra/abelian_group.sml) |

## Synopsis

```sml
structure AbelianGroup :> ABELIAN_GROUP
```

## Members

What each means is on [`ABELIAN_GROUP`](../sig/ABELIAN_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`char_elem`](../sig/ABELIAN_GROUP.md#type-char_elem) | `IntInf.int list` |
| type | [`elt`](../sig/ABELIAN_GROUP.md#type-elt) | *a type of its own* |
| type | [`subgroup`](../sig/ABELIAN_GROUP.md#type-subgroup) | `{hnfRows : IntInf.int vector vector, index : IntInf.int option}` |
| type | [`t`](../sig/ABELIAN_GROUP.md#type-t) | `{freeRank : int, invariants : char_elem}` |
| val | [`add`](../sig/ABELIAN_GROUP.md#val-add) | `t * elt * elt -> elt` |
| val | [`charConj`](../sig/ABELIAN_GROUP.md#val-charconj) | `t * char_elem -> char_elem` |
| val | [`charDiv`](../sig/ABELIAN_GROUP.md#val-chardiv) | `t * char_elem * char_elem -> char_elem` |
| val | [`charEvalRational`](../sig/ABELIAN_GROUP.md#val-charevalrational) | `t * char_elem * char_elem -> Rational.t` |
| val | [`charGalois`](../sig/ABELIAN_GROUP.md#val-chargalois) | `t * char_elem -> char_elem list` |
| val | [`charKer`](../sig/ABELIAN_GROUP.md#val-charker) | `t * char_elem -> subgroup` |
| val | [`charMul`](../sig/ABELIAN_GROUP.md#val-charmul) | `t * char_elem * char_elem -> char_elem` |
| val | [`charOrder`](../sig/ABELIAN_GROUP.md#val-charorder) | `t * char_elem -> IntInf.int` |
| val | [`charPow`](../sig/ABELIAN_GROUP.md#val-charpow) | `t * char_elem * IntInf.int -> char_elem` |
| val | [`directSum`](../sig/ABELIAN_GROUP.md#val-directsum) | `t * t -> t` |
| val | [`elemOrderOpt`](../sig/ABELIAN_GROUP.md#val-elemorderopt) | `t * elt -> IntInf.int option` |
| val | [`freeAbelian`](../sig/ABELIAN_GROUP.md#val-freeabelian) | `int -> t` |
| val | [`freeRank`](../sig/ABELIAN_GROUP.md#val-freerank) | `t -> int` |
| val | [`fromCoords`](../sig/ABELIAN_GROUP.md#val-fromcoords) | `t * IntInf.int vector -> elt` |
| val | [`fromInvariants`](../sig/ABELIAN_GROUP.md#val-frominvariants) | `int * char_elem -> t` |
| val | [`fromRelations`](../sig/ABELIAN_GROUP.md#val-fromrelations) | `int * IntInf.int vector vector -> {group : t, lift : elt -> IntInf.int vector, project : IntInf.int vector -> elt}` |
| val | [`groupCtx`](../sig/ABELIAN_GROUP.md#val-groupctx) | `t -> {compare : elt * elt -> order, equal : elt * elt -> bool, identity : elt, inv : elt -> elt, isAbelian : bool, isIdentity : elt -> bool, mul : elt * elt -> elt, name : string, orderOpt : IntInf.int option, pow : elt * IntInf.int -> elt, randomOpt : (Random.gen -> elt * Random.gen) option, toString : elt -> string}` |
| val | [`homFromImages`](../sig/ABELIAN_GROUP.md#val-homfromimages) | `t * t * elt list -> {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}` |
| val | [`invariants`](../sig/ABELIAN_GROUP.md#val-invariants) | `t -> char_elem` |
| val | [`isFinite`](../sig/ABELIAN_GROUP.md#val-isfinite) | `t -> bool` |
| val | [`neg`](../sig/ABELIAN_GROUP.md#val-neg) | `t * elt -> elt` |
| val | [`order`](../sig/ABELIAN_GROUP.md#val-order) | `t -> IntInf.int` |
| val | [`orderOpt`](../sig/ABELIAN_GROUP.md#val-orderopt) | `t -> IntInf.int option` |
| val | [`primaryInvariants`](../sig/ABELIAN_GROUP.md#val-primaryinvariants) | `t -> char_elem` |
| val | [`quotient`](../sig/ABELIAN_GROUP.md#val-quotient) | `t * elt list -> {projection : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, quot : t}` |
| val | [`scale`](../sig/ABELIAN_GROUP.md#val-scale) | `t * IntInf.int * elt -> elt` |
| val | [`sub`](../sig/ABELIAN_GROUP.md#val-sub) | `t * elt * elt -> elt` |
| val | [`subgroup`](../sig/ABELIAN_GROUP.md#val-subgroup) | `t * elt list -> {inclusion : {imageGensOpt : elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : elt list option, kind : MathMap.hom_kind, map : {applyOpt : elt -> elt option, codomainName : string, domainName : string, preimageOpt : (elt -> elt option) option}}, sub : t}` |
| val | [`subgroupList`](../sig/ABELIAN_GROUP.md#val-subgrouplist) | `{bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list` |
| val | [`toCoords`](../sig/ABELIAN_GROUP.md#val-tocoords) | `elt -> IntInf.int vector` |
| val | [`torsionSubgroup`](../sig/ABELIAN_GROUP.md#val-torsionsubgroup) | `t -> t` |
| val | [`zero`](../sig/ABELIAN_GROUP.md#val-zero) | `t -> elt` |

---

<sub>Generated by runedoc from lib/math/algebra/abelian\_group.sml; do not edit.</sub>
