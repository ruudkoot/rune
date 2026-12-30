# structure NfExt

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NfExt**

|  |  |
| --- | --- |
| Signature | [`NF_EXT`](../sig/NF_EXT.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/nf/nf\_ext.sml](../../../../../lib/math/nf/nf_ext.sml) |

## Synopsis

```sml
structure NfExt :> NF_EXT
```

## Members

What each means is on [`NF_EXT`](../sig/NF_EXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`abelian_ext`](../sig/NF_EXT.md#type-abelian_ext) | `{artinMap : Ideal.t -> AbelianGroup.elt, bnr : Bnr.t, conductor : Ideal.t * bool vector, degree : IntInf.int, disc : {absDisc : IntInf.int, degree : IntInf.int, r1 : int}, galoisGroup : {freeRank : int, invariants : hecke_char}, subgroup : {hnfRows : IntInf.int vector vector, index : IntInf.int option}}` |
| type | [`compositum_entry`](../sig/NF_EXT.md#type-compositum_entry) | `{emb1 : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, emb2 : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, field : Nf.t, poly : IntPoly.t}` |
| type | [`dirichlet_char`](../sig/NF_EXT.md#type-dirichlet_char) | `ZnStar.dchar` |
| type | [`dirichlet_group`](../sig/NF_EXT.md#type-dirichlet_group) | `ZnStar.group` |
| type | [`hecke_char`](../sig/NF_EXT.md#type-hecke_char) | `IntInf.int list` |
| type | [`hecke_group`](../sig/NF_EXT.md#type-hecke_group) | `{bnr : Bnr.t, group : {freeRank : int, invariants : hecke_char}}` |
| type | [`quad_cf`](../sig/NF_EXT.md#type-quad_cf) | `{disc : IntInf.int, period : hecke_char, periodLength : int, preperiod : hecke_char}` |
| type | [`quad_fund_unit`](../sig/NF_EXT.md#type-quad_fund_unit) | `{a : IntInf.int, b : IntInf.int, disc : IntInf.int, nfElt : Nf.elt, norm : int, quadElt : QuadField.quad_elt}` |
| type | [`relative_tower`](../sig/NF_EXT.md#type-relative_tower) | `{absDegree : int, absToRel : Nf.elt -> Rnf.rel_elt, absolute : Nf.t, base : Nf.t, baseEmbed : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, relDegree : int, relToAbs : Rnf.rel_elt -> Nf.elt, rnf : Rnf.t}` |
| type | [`sunit_group`](../sig/NF_EXT.md#type-sunit_group) | `{bnf : Bnf.t, freeGens : Nf.elt list, fromCoords : IntInf.int vector -> Nf.elt, group : {freeRank : int, invariants : hecke_char}, hom : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> AbelianGroup.elt option) option}}, primes : {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list, toCoords : Nf.elt -> IntInf.int vector option, torsionGen : Nf.elt, torsionOrder : int}` |
| val | [`abelianDefiningPolys`](../sig/NF_EXT.md#val-abeliandefiningpolys) | `abelian_ext -> Nf.elt vector list` |
| val | [`abelianExtension`](../sig/NF_EXT.md#val-abelianextension) | `Bnr.t * {hnfRows : IntInf.int vector vector, index : IntInf.int option} option -> abelian_ext` |
| val | [`automorphisms`](../sig/NF_EXT.md#val-automorphisms) | `Nf.t -> {backward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}} list` |
| val | [`compositum`](../sig/NF_EXT.md#val-compositum) | `Nf.t * Nf.t * int -> compositum_entry list` |
| val | [`dirichletConductor`](../sig/NF_EXT.md#val-dirichletconductor) | `ZnStar.group * ZnStar.dchar -> IntInf.int` |
| val | [`dirichletElements`](../sig/NF_EXT.md#val-dirichletelements) | `ZnStar.group -> ZnStar.dchar list` |
| val | [`dirichletEval`](../sig/NF_EXT.md#val-dirichleteval) | `int -> ZnStar.group * ZnStar.dchar * IntInf.int -> ComplexBall.t` |
| val | [`dirichletEvalRat`](../sig/NF_EXT.md#val-dirichletevalrat) | `ZnStar.group * ZnStar.dchar * IntInf.int -> Rational.t option` |
| val | [`dirichletFromConrey`](../sig/NF_EXT.md#val-dirichletfromconrey) | `ZnStar.group * IntInf.int -> ZnStar.dchar` |
| val | [`dirichletGroup`](../sig/NF_EXT.md#val-dirichletgroup) | `IntInf.int -> ZnStar.group` |
| val | [`dirichletIsPrimitive`](../sig/NF_EXT.md#val-dirichletisprimitive) | `ZnStar.group * ZnStar.dchar -> bool` |
| val | [`dirichletOrder`](../sig/NF_EXT.md#val-dirichletorder) | `ZnStar.group * ZnStar.dchar -> IntInf.int` |
| val | [`embeddings`](../sig/NF_EXT.md#val-embeddings) | `Nf.t * Nf.t -> {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}} list` |
| val | [`heckeConductor`](../sig/NF_EXT.md#val-heckeconductor) | `hecke_group * hecke_char -> Ideal.t * bool vector` |
| val | [`heckeConj`](../sig/NF_EXT.md#val-heckeconj) | `hecke_group * hecke_char -> hecke_char` |
| val | [`heckeElements`](../sig/NF_EXT.md#val-heckeelements) | `hecke_group -> hecke_char list` |
| val | [`heckeEval`](../sig/NF_EXT.md#val-heckeeval) | `int -> hecke_group * hecke_char * Ideal.t -> ComplexBall.t` |
| val | [`heckeEvalRat`](../sig/NF_EXT.md#val-heckeevalrat) | `hecke_group * hecke_char * Ideal.t -> Rational.t option` |
| val | [`heckeGroup`](../sig/NF_EXT.md#val-heckegroup) | `Bnf.t * (Ideal.t * bool vector) -> hecke_group` |
| val | [`heckeMul`](../sig/NF_EXT.md#val-heckemul) | `hecke_group * hecke_char * hecke_char -> hecke_char` |
| val | [`heckeOrder`](../sig/NF_EXT.md#val-heckeorder) | `hecke_group * hecke_char -> IntInf.int` |
| val | [`heckeRootNumber`](../sig/NF_EXT.md#val-heckerootnumber) | `int -> hecke_group * hecke_char -> ComplexBall.t` |
| val | [`isIsomorphic`](../sig/NF_EXT.md#val-isisomorphic) | `Nf.t * Nf.t -> {backward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}} option` |
| val | [`isSubfield`](../sig/NF_EXT.md#val-issubfield) | `Nf.t * Nf.t -> {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}} option` |
| val | [`quadContinuedFraction`](../sig/NF_EXT.md#val-quadcontinuedfraction) | `IntInf.int -> quad_cf` |
| val | [`quadFundamentalUnit`](../sig/NF_EXT.md#val-quadfundamentalunit) | `IntInf.int * int -> quad_fund_unit` |
| val | [`quadNormEquation`](../sig/NF_EXT.md#val-quadnormequation) | `IntInf.int * IntInf.int * int -> {field : Nf.t, solutions : Nf.elt list}` |
| val | [`relativeTower`](../sig/NF_EXT.md#val-relativetower) | `Nf.t * Nf.elt vector -> relative_tower` |
| val | [`sUnitGroup`](../sig/NF_EXT.md#val-sunitgroup) | `Bnf.t * {antiUniformizer : Nf.elt, e : int, f : int, gen : Nf.elt, p : IntInf.int} list -> sunit_group` |

---

<sub>Generated by runedoc from lib/math/nf/nf\_ext.sml; do not edit.</sub>
