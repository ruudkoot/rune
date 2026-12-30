# signature NF_EXT

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **NF_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/nf\_ext\_sig.sml](../../../../../lib/math/nf/nf_ext_sig.sml) |

## Synopsis

```sml
signature NF_EXT
structure NfExt :> NF_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NfExt`](../str/NfExt.md) |  | [lib/math/nf/nf\_ext.sml](../../../../../lib/math/nf/nf_ext.sml) |

Magma V2.30 parity extensions for number fields, quadratic fields, S-unit
groups, class field theory abelian extensions, and Dirichlet/Hecke character
groups (`H36`\-`H37`, `H39`, `H41`, `H43`).

Provides first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) field embeddings, subfield/isomorphism
tests, composita, relative towers, periodic quadratic continued fractions,
quadratic norm equation solving, [`AbelianGroup`](../../algebra/str/AbelianGroup.md)\-backed S-unit groups,
`FldAb`\-style abelian extensions with Artin reciprocity maps over [`Bnr`](../str/Bnr.md), and
unified Dirichlet and finite-order Hecke character wrappers.

**Equivalents** Magma V2.30 H36 `Compositum`, `Embeddings`, `IsSubfield`,
`RelativeField`; H37 `ContinuedFraction`, `FundamentalUnit`, `NormEquation`;
H39 `SUnitGroup`; H41 `AbelianExtension`, `ArtinMap`, `NormGroup`,
`DefiningEquations`; H43 `DirichletGroup`, `HeckeCharacterGroup`,
`Conductor`.

## Contents

[Types](#types) &middot;
[Field embeddings, subfields, composita, and relative towers (\`H36\`)](#field-embeddings-subfields-composita-and-relative-towers-h36) &middot;
[Quadratic continued fractions, fundamental units, and norm equations (\`H37\`)](#quadratic-continued-fractions-fundamental-units-and-norm-equations-h37) &middot;
[S-unit groups (\`H39\` ext)](#s-unit-groups-h39-ext) &middot;
[Class field theory abelian extensions (\`H41\`)](#class-field-theory-abelian-extensions-h41) &middot;
[Dirichlet and finite-order Hecke characters (\`H43\`)](#dirichlet-and-finite-order-hecke-characters-h43)

## Interface

<pre>
signature NF_EXT =
sig
  type <a href="#type-compositum_entry">compositum_entry</a> = {
    <a href="#fld-compositum_entry.poly">poly</a> : IntPoly.t,
    <a href="#fld-compositum_entry.field">field</a> : Nf.t,
    <a href="#fld-compositum_entry.emb1">emb1</a> : (Nf.elt, Nf.elt) MathMap.hom,
    <a href="#fld-compositum_entry.emb2">emb2</a> : (Nf.elt, Nf.elt) MathMap.hom
  }
  type <a href="#type-relative_tower">relative_tower</a> = {
    <a href="#fld-relative_tower.rnf">rnf</a> : Rnf.t,
    <a href="#fld-relative_tower.base">base</a> : Nf.t,
    <a href="#fld-relative_tower.absolute">absolute</a> : Nf.t,
    <a href="#fld-relative_tower.reldegree">relDegree</a> : int,
    <a href="#fld-relative_tower.absdegree">absDegree</a> : int,
    <a href="#fld-relative_tower.baseembed">baseEmbed</a> : (Nf.elt, Nf.elt) MathMap.hom,
    <a href="#fld-relative_tower.abstorel">absToRel</a> : Nf.elt -&gt; Rnf.rel_elt,
    <a href="#fld-relative_tower.reltoabs">relToAbs</a> : Rnf.rel_elt -&gt; Nf.elt
  }
  type <a href="#type-quad_cf">quad_cf</a> = {
    <a href="#fld-quad_cf.disc">disc</a> : IntInf.int,
    <a href="#fld-quad_cf.preperiod">preperiod</a> : IntInf.int list,
    <a href="#fld-quad_cf.period">period</a> : IntInf.int list,
    <a href="#fld-quad_cf.periodlength">periodLength</a> : int
  }
  type <a href="#type-quad_fund_unit">quad_fund_unit</a> = {
    <a href="#fld-quad_fund_unit.disc">disc</a> : IntInf.int,
    <a href="#fld-quad_fund_unit.a">a</a> : IntInf.int,
    <a href="#fld-quad_fund_unit.b">b</a> : IntInf.int,
    <a href="#fld-quad_fund_unit.norm">norm</a> : int,
    <a href="#fld-quad_fund_unit.nfelt">nfElt</a> : Nf.elt,
    <a href="#fld-quad_fund_unit.quadelt">quadElt</a> : QuadField.quad_elt
  }
  type <a href="#type-sunit_group">sunit_group</a> = {
    <a href="#fld-sunit_group.bnf">bnf</a> : Bnf.t,
    <a href="#fld-sunit_group.primes">primes</a> : Nf.prime_ideal list,
    <a href="#fld-sunit_group.group">group</a> : AbelianGroup.t,
    <a href="#fld-sunit_group.torsionorder">torsionOrder</a> : int,
    <a href="#fld-sunit_group.torsiongen">torsionGen</a> : Nf.elt,
    <a href="#fld-sunit_group.freegens">freeGens</a> : Nf.elt list,
    <a href="#fld-sunit_group.tocoords">toCoords</a> : Nf.elt -&gt; IntInf.int vector option,
    <a href="#fld-sunit_group.fromcoords">fromCoords</a> : IntInf.int vector -&gt; Nf.elt,
    <a href="#fld-sunit_group.hom">hom</a> : (AbelianGroup.elt, Nf.elt) MathMap.hom
  }
  type <a href="#type-abelian_ext">abelian_ext</a> = {
    <a href="#fld-abelian_ext.bnr">bnr</a> : Bnr.t,
    <a href="#fld-abelian_ext.subgroup">subgroup</a> : AbelianGroup.subgroup,
    <a href="#fld-abelian_ext.galoisgroup">galoisGroup</a> : AbelianGroup.t,
    <a href="#fld-abelian_ext.conductor">conductor</a> : Ideal.modulus,
    <a href="#fld-abelian_ext.degree">degree</a> : IntInf.int,
    <a href="#fld-abelian_ext.disc">disc</a> : {degree : IntInf.int, r1 : int, absDisc : IntInf.int},
    <a href="#fld-abelian_ext.artinmap">artinMap</a> : Ideal.t -&gt; AbelianGroup.elt
  }
  type <a href="#type-dirichlet_group">dirichlet_group</a> = ZnStar.group
  type <a href="#type-dirichlet_char">dirichlet_char</a> = ZnStar.dchar
  type <a href="#type-hecke_group">hecke_group</a> = {
    <a href="#fld-hecke_group.bnr">bnr</a> : Bnr.t,
    <a href="#fld-hecke_group.group">group</a> : AbelianGroup.t
  }
  type <a href="#type-hecke_char">hecke_char</a> = Bnr.ray_char
  val <a href="#val-embeddings">embeddings</a> : Nf.t * Nf.t -&gt; (Nf.elt, Nf.elt) MathMap.hom list
  val <a href="#val-automorphisms">automorphisms</a> : Nf.t -&gt; (Nf.elt, Nf.elt) MathMap.iso list
  val <a href="#val-issubfield">isSubfield</a> : Nf.t * Nf.t -&gt; (Nf.elt, Nf.elt) MathMap.hom option
  val <a href="#val-isisomorphic">isIsomorphic</a> : Nf.t * Nf.t -&gt; (Nf.elt, Nf.elt) MathMap.iso option
  val <a href="#val-compositum">compositum</a> : Nf.t * Nf.t * int -&gt; compositum_entry list
  val <a href="#val-relativetower">relativeTower</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; relative_tower
  val <a href="#val-quadcontinuedfraction">quadContinuedFraction</a> : IntInf.int -&gt; quad_cf
  val <a href="#val-quadfundamentalunit">quadFundamentalUnit</a> : IntInf.int * int -&gt; quad_fund_unit
  val <a href="#val-quadnormequation">quadNormEquation</a> : IntInf.int * IntInf.int * int -&gt; {<a href="#fld-quadnormequation.field">field</a> : Nf.t, <a href="#fld-quadnormequation.solutions">solutions</a> : Nf.elt list}
  val <a href="#val-sunitgroup">sUnitGroup</a> : Bnf.t * Nf.prime_ideal list -&gt; sunit_group
  val <a href="#val-abelianextension">abelianExtension</a> : Bnr.t * AbelianGroup.subgroup option -&gt; abelian_ext
  val <a href="#val-abeliandefiningpolys">abelianDefiningPolys</a> : abelian_ext -&gt; Nf.elt PolyCtx.poly list
  val <a href="#val-dirichletgroup">dirichletGroup</a> : IntInf.int -&gt; dirichlet_group
  val <a href="#val-dirichletfromconrey">dirichletFromConrey</a> : dirichlet_group * IntInf.int -&gt; dirichlet_char
  val <a href="#val-dirichletelements">dirichletElements</a> : dirichlet_group -&gt; dirichlet_char list
  val <a href="#val-dirichletconductor">dirichletConductor</a> : dirichlet_group * dirichlet_char -&gt; IntInf.int
  val <a href="#val-dirichletorder">dirichletOrder</a> : dirichlet_group * dirichlet_char -&gt; IntInf.int
  val <a href="#val-dirichletisprimitive">dirichletIsPrimitive</a> : dirichlet_group * dirichlet_char -&gt; bool
  val <a href="#val-dirichleteval">dirichletEval</a> : int -&gt; dirichlet_group * dirichlet_char * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-dirichletevalrat">dirichletEvalRat</a> : dirichlet_group * dirichlet_char * IntInf.int -&gt; Rational.t option
  val <a href="#val-heckegroup">heckeGroup</a> : Bnf.t * Ideal.modulus -&gt; hecke_group
  val <a href="#val-heckeelements">heckeElements</a> : hecke_group -&gt; hecke_char list
  val <a href="#val-heckeconductor">heckeConductor</a> : hecke_group * hecke_char -&gt; Ideal.modulus
  val <a href="#val-heckeorder">heckeOrder</a> : hecke_group * hecke_char -&gt; IntInf.int
  val <a href="#val-heckemul">heckeMul</a> : hecke_group * hecke_char * hecke_char -&gt; hecke_char
  val <a href="#val-heckeconj">heckeConj</a> : hecke_group * hecke_char -&gt; hecke_char
  val <a href="#val-heckeevalrat">heckeEvalRat</a> : hecke_group * hecke_char * Ideal.t -&gt; Rational.t option
  val <a href="#val-heckeeval">heckeEval</a> : int -&gt; hecke_group * hecke_char * Ideal.t -&gt; ComplexBall.t
  val <a href="#val-heckerootnumber">heckeRootNumber</a> : int -&gt; hecke_group * hecke_char -&gt; ComplexBall.t
end
</pre>

## Types

### <a name="type-compositum_entry"></a>`compositum_entry`

```sml
type compositum_entry = {
  poly : IntPoly.t,
  field : Nf.t,
  emb1 : (Nf.elt, Nf.elt) MathMap.hom,
  emb2 : (Nf.elt, Nf.elt) MathMap.hom
}
```

Irreducible compositum `L = K_1 * K_2` with explicit field embeddings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositum_entry.poly"></a>`poly` | `IntPoly.t` | Monic irreducible defining polynomial of `L`. |
| <a name="fld-compositum_entry.field"></a>`field` | `Nf.t` | Initialized compositum number field `L`. |
| <a name="fld-compositum_entry.emb1"></a>`emb1` | `(Nf.elt, Nf.elt) MathMap.hom` | Field embedding `K_1 -> L`. |
| <a name="fld-compositum_entry.emb2"></a>`emb2` | `(Nf.elt, Nf.elt) MathMap.hom` | Field embedding `K_2 -> L`. |

### <a name="type-relative_tower"></a>`relative_tower`

```sml
type relative_tower = {
  rnf : Rnf.t,
  base : Nf.t,
  absolute : Nf.t,
  relDegree : int,
  absDegree : int,
  baseEmbed : (Nf.elt, Nf.elt) MathMap.hom,
  absToRel : Nf.elt -> Rnf.rel_elt,
  relToAbs : Rnf.rel_elt -> Nf.elt
}
```

Relative number field tower `L / K` bridging [`Nf`](../str/Nf.md) and [`Rnf`](../str/Rnf.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relative_tower.rnf"></a>`rnf` | `Rnf.t` | Underlying [`Rnf.t`](../sig/RNF.md#type-t) relative extension. |
| <a name="fld-relative_tower.base"></a>`base` | `Nf.t` | Base field `K`. |
| <a name="fld-relative_tower.absolute"></a>`absolute` | `Nf.t` | Absolute field `L / Q`. |
| <a name="fld-relative_tower.reldegree"></a>`relDegree` | `int` | Relative degree `[L : K]`. |
| <a name="fld-relative_tower.absdegree"></a>`absDegree` | `int` | Absolute degree `[L : Q]`. |
| <a name="fld-relative_tower.baseembed"></a>`baseEmbed` | `(Nf.elt, Nf.elt) MathMap.hom` | Canonical inclusion `K -> L`. |
| <a name="fld-relative_tower.abstorel"></a>`absToRel` | `Nf.elt -> Rnf.rel_elt` | Converts absolute element of `L` to relative form over `K`. |
| <a name="fld-relative_tower.reltoabs"></a>`relToAbs` | `Rnf.rel_elt -> Nf.elt` | Converts relative element to absolute `L`. |

### <a name="type-quad_cf"></a>`quad_cf`

```sml
type quad_cf = {
  disc : IntInf.int,
  preperiod : IntInf.int list,
  period : IntInf.int list,
  periodLength : int
}
```

Periodic simple continued fraction of quadratic irrational `(b + sqrt(d)) / 2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_cf.disc"></a>`disc` | `IntInf.int` | Positive non-square quadratic discriminant `d`. |
| <a name="fld-quad_cf.preperiod"></a>`preperiod` | `IntInf.int list` | Initial non-periodic partial quotients. |
| <a name="fld-quad_cf.period"></a>`period` | `IntInf.int list` | Minimal repeating periodic block. |
| <a name="fld-quad_cf.periodlength"></a>`periodLength` | `int` | Length of `period`. |

### <a name="type-quad_fund_unit"></a>`quad_fund_unit`

```sml
type quad_fund_unit = {
  disc : IntInf.int,
  a : IntInf.int,
  b : IntInf.int,
  norm : int,
  nfElt : Nf.elt,
  quadElt : QuadField.quad_elt
}
```

Fundamental unit of a real quadratic field `Q(sqrt(d))` with exact coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_fund_unit.disc"></a>`disc` | `IntInf.int` | Fundamental positive discriminant `d`. |
| <a name="fld-quad_fund_unit.a"></a>`a` | `IntInf.int` | Constant coordinate in `a + b * w_d`. |
| <a name="fld-quad_fund_unit.b"></a>`b` | `IntInf.int` | Generator coordinate in `a + b * w_d`. |
| <a name="fld-quad_fund_unit.norm"></a>`norm` | `int` | Unit norm `N(epsilon) in {~1, 1}`. |
| <a name="fld-quad_fund_unit.nfelt"></a>`nfElt` | `Nf.elt` | Fundamental unit as an element of [`Nf.t`](../sig/NF.md#type-t). |
| <a name="fld-quad_fund_unit.quadelt"></a>`quadElt` | `QuadField.quad_elt` | Fundamental unit as a [`QuadField.quad_elt`](../sig/QUAD_FIELD.md#type-quad_elt). |

### <a name="type-sunit_group"></a>`sunit_group`

```sml
type sunit_group = {
  bnf : Bnf.t,
  primes : Nf.prime_ideal list,
  group : AbelianGroup.t,
  torsionOrder : int,
  torsionGen : Nf.elt,
  freeGens : Nf.elt list,
  toCoords : Nf.elt -> IntInf.int vector option,
  fromCoords : IntInf.int vector -> Nf.elt,
  hom : (AbelianGroup.elt, Nf.elt) MathMap.hom
}
```

Finitely generated S-unit group `U_{K,S} = mu(K) x Z^(r1 + r2 - 1 + |S|)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sunit_group.bnf"></a>`bnf` | `Bnf.t` | Underlying [`Bnf.t`](../sig/BNF.md#type-t). |
| <a name="fld-sunit_group.primes"></a>`primes` | `Nf.prime_ideal list` | Finite prime set `S`. |
| <a name="fld-sunit_group.group"></a>`group` | `AbelianGroup.t` | Abstract finitely generated abelian group `U_{K,S}`. |
| <a name="fld-sunit_group.torsionorder"></a>`torsionOrder` | `int` | Order `w = \|mu(K)\|`. |
| <a name="fld-sunit_group.torsiongen"></a>`torsionGen` | `Nf.elt` | Generator `zeta_w` of `mu(K)`. |
| <a name="fld-sunit_group.freegens"></a>`freeGens` | `Nf.elt list` | Multiplicative free generators `[u_1, ..., u_r, s_1, ..., s_k]`. |
| <a name="fld-sunit_group.tocoords"></a>`toCoords` | `Nf.elt -> IntInf.int vector option` | Exact decomposition into `[e_free..., e_tors]` coordinates. |
| <a name="fld-sunit_group.fromcoords"></a>`fromCoords` | `IntInf.int vector -> Nf.elt` | Reconstructs S-unit from `[e_free..., e_tors]` coordinates. |
| <a name="fld-sunit_group.hom"></a>`hom` | `(AbelianGroup.elt, Nf.elt) MathMap.hom` | Group homomorphism `U_{K,S} -> K^*`. |

### <a name="type-abelian_ext"></a>`abelian_ext`

```sml
type abelian_ext = {
  bnr : Bnr.t,
  subgroup : AbelianGroup.subgroup,
  galoisGroup : AbelianGroup.t,
  conductor : Ideal.modulus,
  degree : IntInf.int,
  disc : {degree : IntInf.int, r1 : int, absDisc : IntInf.int},
  artinMap : Ideal.t -> AbelianGroup.elt
}
```

Class-field-theoretic abelian extension `L / K` defined by a congruence subgroup of `Cl_m(K)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abelian_ext.bnr"></a>`bnr` | `Bnr.t` | Ambient ray class group `Cl_m(K)`. |
| <a name="fld-abelian_ext.subgroup"></a>`subgroup` | `AbelianGroup.subgroup` | Norm subgroup `H <= Cl_m(K)`. |
| <a name="fld-abelian_ext.galoisgroup"></a>`galoisGroup` | `AbelianGroup.t` | Galois group `Gal(L/K) = Cl_m(K) / H`. |
| <a name="fld-abelian_ext.conductor"></a>`conductor` | `Ideal.modulus` | Exact Artin conductor modulus of `L / K`. |
| <a name="fld-abelian_ext.degree"></a>`degree` | `IntInf.int` | Relative degree `[L : K] = [Cl_m(K) : H]`. |
| <a name="fld-abelian_ext.disc"></a>`disc` | `{degree : IntInf.int, r1 : int, absDisc : IntInf.int}` | Relative discriminant invariants. |
| <a name="fld-abelian_ext.artinmap"></a>`artinMap` | `Ideal.t -> AbelianGroup.elt` | Artin reciprocity map `I \|-> (I, L/K) in Gal(L/K)`. |

### <a name="type-dirichlet_group"></a>`dirichlet_group`

```sml
type dirichlet_group = ZnStar.group
```

Dirichlet character group modulo `N` over `Q`.

### <a name="type-dirichlet_char"></a>`dirichlet_char`

```sml
type dirichlet_char = ZnStar.dchar
```

Dirichlet character modulo `N`.

### <a name="type-hecke_group"></a>`hecke_group`

```sml
type hecke_group = {
  bnr : Bnr.t,
  group : AbelianGroup.t
}
```

Finite-order Hecke (ray class) character group over number field `K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hecke_group.bnr"></a>`bnr` | `Bnr.t` | Underlying ray class group `Cl_m(K)`. |
| <a name="fld-hecke_group.group"></a>`group` | `AbelianGroup.t` | Abstract dual group `Cl_m(K)^`. |

### <a name="type-hecke_char"></a>`hecke_char`

```sml
type hecke_char = Bnr.ray_char
```

Finite-order Hecke (ray class) character on `Cl_m(K)`.

## Field embeddings, subfields, composita, and relative towers (\`H36\`)

### <a name="val-embeddings"></a>`embeddings`

```sml
val embeddings : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.hom list
```

`embeddings (k1, k2)` returns all field embeddings `K_1 -> K_2` as first-class `FieldHom` [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) values.

**Equivalents** Magma V2.30 H36 `Embeddings`.

### <a name="val-automorphisms"></a>`automorphisms`

```sml
val automorphisms : Nf.t -> (Nf.elt, Nf.elt) MathMap.iso list
```

`automorphisms k` returns all Q-automorphisms of `k` as first-class [`MathMap.iso`](../../algebra/sig/MATH_MAP.md#type-iso) bijections.

**Equivalents** Magma V2.30 H36 `Automorphisms`.

### <a name="val-issubfield"></a>`isSubfield`

```sml
val isSubfield : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.hom option
```

`isSubfield (k1, k2)` returns `SOME emb` if `K_1` embeds into `K_2`, else `NONE`.

**Equivalents** Magma V2.30 H36 `IsSubfield`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : Nf.t * Nf.t -> (Nf.elt, Nf.elt) MathMap.iso option
```

`isIsomorphic (k1, k2)` returns `SOME iso` if `K_1` and `K_2` are Q-isomorphic, else `NONE`.

**Equivalents** Magma V2.30 H36 `IsIsomorphic`.

### <a name="val-compositum"></a>`compositum`

```sml
val compositum : Nf.t * Nf.t * int -> compositum_entry list
```

`compositum (k1, k2, prec)` computes all irreducible composita of `K_1` and `K_2` with verified embeddings.

**Equivalents** Magma V2.30 H36 `Compositum`.

### <a name="val-relativetower"></a>`relativeTower`

```sml
val relativeTower : Nf.t * Nf.elt PolyCtx.poly -> relative_tower
```

`relativeTower (base, relPoly)` constructs a relative number field tower `L = base[y]/(relPoly)` with inclusion and conversion maps.

**Equivalents** Magma V2.30 H36 `RelativeField`.

## Quadratic continued fractions, fundamental units, and norm equations (\`H37\`)

### <a name="val-quadcontinuedfraction"></a>`quadContinuedFraction`

```sml
val quadContinuedFraction : IntInf.int -> quad_cf
```

`quadContinuedFraction d` computes the exact periodic simple continued fraction of `w_d = ((d mod 2) + sqrt(d)) / 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d <= 0`, `d` is square, or `d mod 4` is not `0` or `1`.

**Equivalents** Magma V2.30 H37 `ContinuedFraction`.

### <a name="val-quadfundamentalunit"></a>`quadFundamentalUnit`

```sml
val quadFundamentalUnit : IntInf.int * int -> quad_fund_unit
```

`quadFundamentalUnit (d, prec)` computes the fundamental unit `epsilon > 1` of real quadratic discriminant `d > 0` via continued fractions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d <= 0`, `d` is square, or `d mod 4` is not `0` or `1`.

**Equivalents** Magma V2.30 H37 `FundamentalUnit`.

### <a name="val-quadnormequation"></a>`quadNormEquation`

```sml
val quadNormEquation : IntInf.int * IntInf.int * int -> {field : Nf.t, solutions : Nf.elt list}
```

`quadNormEquation (d, m, prec)` finds all integral solutions `alpha in O_K` (up to units) with `N_{K/Q}(alpha) = m` for fundamental discriminant `d`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d` is not a fundamental quadratic discriminant.

**Equivalents** Magma V2.30 H37 `NormEquation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quadnormequation.field"></a>`field` | `Nf.t` |  |
| <a name="fld-quadnormequation.solutions"></a>`solutions` | `Nf.elt list` |  |

## S-unit groups (\`H39\` ext)

### <a name="val-sunitgroup"></a>`sUnitGroup`

```sml
val sUnitGroup : Bnf.t * Nf.prime_ideal list -> sunit_group
```

`sUnitGroup (bnf, primes)` computes the full S-unit group `U_{K,S}` with abelian group structure and [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

**Equivalents** Magma V2.30 H39 `SUnitGroup`.

## Class field theory abelian extensions (\`H41\`)

### <a name="val-abelianextension"></a>`abelianExtension`

```sml
val abelianExtension : Bnr.t * AbelianGroup.subgroup option -> abelian_ext
```

`abelianExtension (bnr, subOpt)` constructs the abelian extension `L / K` corresponding to `subOpt` (trivial subgroup when `NONE`).

**Equivalents** Magma V2.30 H41 `AbelianExtension`, `ArtinMap`, `NormGroup`.

### <a name="val-abeliandefiningpolys"></a>`abelianDefiningPolys`

```sml
val abelianDefiningPolys : abelian_ext -> Nf.elt PolyCtx.poly list
```

`abelianDefiningPolys ext` computes defining relative polynomials for `ext` via [`Bnr.classField`](../sig/BNR.md#val-classfield).

**Equivalents** Magma V2.30 H41 `DefiningEquations`.

## Dirichlet and finite-order Hecke characters (\`H43\`)

### <a name="val-dirichletgroup"></a>`dirichletGroup`

```sml
val dirichletGroup : IntInf.int -> dirichlet_group
```

`dirichletGroup n` initializes the Dirichlet character group modulo `n >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 H43 `DirichletGroup`.

### <a name="val-dirichletfromconrey"></a>`dirichletFromConrey`

```sml
val dirichletFromConrey : dirichlet_group * IntInf.int -> dirichlet_char
```

`dirichletFromConrey (g, m)` returns the Conrey Dirichlet character `chi_m` modulo `N`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `gcd (m, N) <> 1`.

### <a name="val-dirichletelements"></a>`dirichletElements`

```sml
val dirichletElements : dirichlet_group -> dirichlet_char list
```

`dirichletElements g` lists all `phi(N)` Dirichlet characters in `g`.

### <a name="val-dirichletconductor"></a>`dirichletConductor`

```sml
val dirichletConductor : dirichlet_group * dirichlet_char -> IntInf.int
```

`dirichletConductor (g, chi)` returns the exact conductor `f | N` of `chi`.

**Equivalents** Magma V2.30 H43 `Conductor`.

### <a name="val-dirichletorder"></a>`dirichletOrder`

```sml
val dirichletOrder : dirichlet_group * dirichlet_char -> IntInf.int
```

`dirichletOrder (g, chi)` returns the exact multiplicative order of `chi`.

### <a name="val-dirichletisprimitive"></a>`dirichletIsPrimitive`

```sml
val dirichletIsPrimitive : dirichlet_group * dirichlet_char -> bool
```

`dirichletIsPrimitive (g, chi)` returns `true` iff `dirichletConductor (g, chi) = ZnStar.modulus g`.

### <a name="val-dirichleteval"></a>`dirichletEval`

```sml
val dirichletEval : int -> dirichlet_group * dirichlet_char * IntInf.int -> ComplexBall.t
```

`dirichletEval prec (g, chi, a)` evaluates `chi(a)` as a certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t).

### <a name="val-dirichletevalrat"></a>`dirichletEvalRat`

```sml
val dirichletEvalRat : dirichlet_group * dirichlet_char * IntInf.int -> Rational.t option
```

`dirichletEvalRat (g, chi, a)` returns `SOME r` (`chi(a) = exp(2*pi*i*r)`) if `gcd (a, N) = 1`, else `NONE`.

### <a name="val-heckegroup"></a>`heckeGroup`

```sml
val heckeGroup : Bnf.t * Ideal.modulus -> hecke_group
```

`heckeGroup (bnf, modl)` initializes the finite-order Hecke character group of modulus `modl`.

**Equivalents** Magma V2.30 H43 `HeckeCharacterGroup`.

### <a name="val-heckeelements"></a>`heckeElements`

```sml
val heckeElements : hecke_group -> hecke_char list
```

`heckeElements hg` returns all finite-order Hecke characters in `hg`.

### <a name="val-heckeconductor"></a>`heckeConductor`

```sml
val heckeConductor : hecke_group * hecke_char -> Ideal.modulus
```

`heckeConductor (hg, chi)` returns the exact conductor modulus of Hecke character `chi`.

**Equivalents** Magma V2.30 H43 `Conductor`.

### <a name="val-heckeorder"></a>`heckeOrder`

```sml
val heckeOrder : hecke_group * hecke_char -> IntInf.int
```

`heckeOrder (hg, chi)` returns the exact multiplicative order of `chi`.

### <a name="val-heckemul"></a>`heckeMul`

```sml
val heckeMul : hecke_group * hecke_char * hecke_char -> hecke_char
```

`heckeMul (hg, c1, c2)` multiplies two Hecke characters in `hg`.

### <a name="val-heckeconj"></a>`heckeConj`

```sml
val heckeConj : hecke_group * hecke_char -> hecke_char
```

`heckeConj (hg, c)` returns the complex-conjugate (inverse) Hecke character `c^-1`.

### <a name="val-heckeevalrat"></a>`heckeEvalRat`

```sml
val heckeEvalRat : hecke_group * hecke_char * Ideal.t -> Rational.t option
```

`heckeEvalRat (hg, chi, idl)` returns `SOME r` (`chi(idl) = exp(2*pi*i*r)`) when `idl` is coprime to the modulus, else `NONE`.

### <a name="val-heckeeval"></a>`heckeEval`

```sml
val heckeEval : int -> hecke_group * hecke_char * Ideal.t -> ComplexBall.t
```

`heckeEval prec (hg, chi, idl)` evaluates `chi(idl)` as a certified [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) (`0` if not coprime to the modulus).

### <a name="val-heckerootnumber"></a>`heckeRootNumber`

```sml
val heckeRootNumber : int -> hecke_group * hecke_char -> ComplexBall.t
```

`heckeRootNumber prec (hg, chi)` returns the Artin root number `W(chi)` via [`Bnr.rootNumber`](../sig/BNR.md#val-rootnumber).

---

<sub>Generated by runedoc from lib/math/nf/nf\_ext\_sig.sml; do not edit.</sub>
