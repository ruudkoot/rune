# signature MAGMA_FLD_AB

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_AB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_ab\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_ab_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_AB
structure MagmaFldAb :> MAGMA_FLD_AB where type rcg = Bnr.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldAb`](../str/MagmaFldAb.md) | Magma V2.30 typed compatibility facades for Class Field Theory (`H41`), Etale Algebras over `Q` (`H42`), and Dirichlet and Hecke Characters (`H43`). | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../../lib/compat/magma/fields/magma_fld_ab.sml) |

Magma V2.30 Class Field Theory compatibility facade (`H41`).

**Equivalents** Magma V2.30 H41 [`RayClassGroup`](#val-rayclassgroup), [`AbelianExtension`](#val-abelianextension),
[`Conductor`](#val-conductor), [`Discriminant`](#val-discriminant), [`Degree`](#val-degree), [`GaloisGroup`](#val-galoisgroup), [`ArtinMap`](#val-artinmap),
[`NormGroup`](#val-normgroup), [`DefiningEquations`](#val-definingequations), [`IsAbelian`](#val-isabelian), [`IsGalois`](#val-isgalois), [`KummerExtension`](#val-kummerextension),
[`StarkUnits`](#val-starkunits), [`Compositum`](#val-compositum), [`RayClassNumber`](#val-rayclassnumber).

## Interface

<pre>
signature MAGMA_FLD_AB =
sig
  type <a href="#type-rcg">rcg</a>
  type <a href="#type-fld_ab">fld_ab</a> = NfExt.abelian_ext
  val <a href="#val-rayclassgroup">RayClassGroup</a> : Bnf.t * Ideal.modulus -&gt; rcg
  val <a href="#val-rayclassgroupabelian">RayClassGroupAbelian</a> : rcg -&gt; AbelianGroup.t
  val <a href="#val-rayclassnumber">RayClassNumber</a> : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -&gt; IntInf.int
  val <a href="#val-abelianextension">AbelianExtension</a> : rcg * AbelianGroup.subgroup option -&gt; fld_ab
  val <a href="#val-conductor">Conductor</a> : fld_ab -&gt; Ideal.modulus
  val <a href="#val-discriminant">Discriminant</a> : fld_ab -&gt; {<a href="#fld-discriminant.degree">degree</a> : IntInf.int, <a href="#fld-discriminant.r1">r1</a> : int, <a href="#fld-discriminant.absdisc">absDisc</a> : IntInf.int}
  val <a href="#val-degree">Degree</a> : fld_ab -&gt; IntInf.int
  val <a href="#val-galoisgroup">GaloisGroup</a> : fld_ab -&gt; AbelianGroup.t
  val <a href="#val-artinmap">ArtinMap</a> : fld_ab * Ideal.t -&gt; AbelianGroup.elt
  val <a href="#val-definingequations">DefiningEquations</a> : fld_ab -&gt; Nf.elt PolyCtx.poly list
  val <a href="#val-normgroup">NormGroup</a> : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -&gt; AbelianGroup.subgroup
  val <a href="#val-isabelian">IsAbelian</a> : Nf.t * Nf.elt PolyCtx.poly -&gt; bool
  val <a href="#val-isgalois">IsGalois</a> : rcg * AbelianGroup.subgroup -&gt; bool
  val <a href="#val-kummerextension">KummerExtension</a> : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-starkunits">StarkUnits</a> : int -&gt; rcg * AbelianGroup.subgroup option -&gt; RealBall.t list
  val <a href="#val-compositum">Compositum</a> : rcg * AbelianGroup.subgroup * rcg * AbelianGroup.subgroup -&gt; rcg * AbelianGroup.subgroup
  val <a href="#val-grunwaldwang">GrunwaldWang</a> : {<a href="#fld-grunwaldwang.basenf">baseNf</a> : Nf.t, <a href="#fld-grunwaldwang.localexps">localExps</a> : (Nf.prime_ideal * int) list, <a href="#fld-grunwaldwang.degree">degree</a> : int} -&gt; Nf.elt PolyCtx.poly
end
</pre>

### <a name="type-rcg"></a>`rcg`

```sml
type rcg
```

Ray class group handle ([`Bnr.t`](../../../math/nf/sig/BNR.md#type-t)).

### <a name="type-fld_ab"></a>`fld_ab`

```sml
type fld_ab = NfExt.abelian_ext
```

Abelian class-field extension descriptor ([`NfExt.abelian_ext`](../../../math/nf/sig/NF_EXT.md#type-abelian_ext)).

### <a name="val-rayclassgroup"></a>`RayClassGroup`

```sml
val RayClassGroup : Bnf.t * Ideal.modulus -> rcg
```

`RayClassGroup (bnf, modl)` computes the ray class group `Cl_modl(K)`.

### <a name="val-rayclassgroupabelian"></a>`RayClassGroupAbelian`

```sml
val RayClassGroupAbelian : rcg -> AbelianGroup.t
```

`RayClassGroupAbelian r` returns the abstract finite abelian group of `r`.

### <a name="val-rayclassnumber"></a>`RayClassNumber`

```sml
val RayClassNumber : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -> IntInf.int
```

`RayClassNumber (bnf, modl, subOpt)` returns `|Cl_modl(K) / sub|`.

### <a name="val-abelianextension"></a>`AbelianExtension`

```sml
val AbelianExtension : rcg * AbelianGroup.subgroup option -> fld_ab
```

`AbelianExtension (r, subOpt)` builds the abelian class field corresponding to subgroup `subOpt`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : fld_ab -> Ideal.modulus
```

`Conductor ext` returns the exact Artin conductor modulus of `ext`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : fld_ab -> {degree : IntInf.int, r1 : int, absDisc : IntInf.int}
```

`Discriminant ext` returns `{degree, r1, absDisc}` of `ext`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-discriminant.degree"></a>`degree` | `IntInf.int` |  |
| <a name="fld-discriminant.r1"></a>`r1` | `int` |  |
| <a name="fld-discriminant.absdisc"></a>`absDisc` | `IntInf.int` |  |

### <a name="val-degree"></a>`Degree`

```sml
val Degree : fld_ab -> IntInf.int
```

`Degree ext` returns `[L : K]`.

### <a name="val-galoisgroup"></a>`GaloisGroup`

```sml
val GaloisGroup : fld_ab -> AbelianGroup.t
```

`GaloisGroup ext` returns `Gal(L / K)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-artinmap"></a>`ArtinMap`

```sml
val ArtinMap : fld_ab * Ideal.t -> AbelianGroup.elt
```

`ArtinMap (ext, idl)` evaluates the Artin reciprocity symbol `(idl, L / K)`.

### <a name="val-definingequations"></a>`DefiningEquations`

```sml
val DefiningEquations : fld_ab -> Nf.elt PolyCtx.poly list
```

`DefiningEquations ext` computes explicit defining polynomials for `ext`.

### <a name="val-normgroup"></a>`NormGroup`

```sml
val NormGroup : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -> AbelianGroup.subgroup
```

`NormGroup (bnf, modl, relPoly)` computes the norm subgroup of `L / K` inside `Cl_modl(K)`.

### <a name="val-isabelian"></a>`IsAbelian`

```sml
val IsAbelian : Nf.t * Nf.elt PolyCtx.poly -> bool
```

`IsAbelian (k, relPoly)` tests whether `K[y]/(relPoly)` is abelian over `K`.

### <a name="val-isgalois"></a>`IsGalois`

```sml
val IsGalois : rcg * AbelianGroup.subgroup -> bool
```

`IsGalois (r, sub)` tests whether the class field for `sub` is Galois over `Q`.

### <a name="val-kummerextension"></a>`KummerExtension`

```sml
val KummerExtension : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -> Nf.elt PolyCtx.poly
```

`KummerExtension (bnf, modl, sub)` builds a prime-degree cyclic Kummer defining polynomial.

### <a name="val-starkunits"></a>`StarkUnits`

```sml
val StarkUnits : int -> rcg * AbelianGroup.subgroup option -> RealBall.t list
```

`StarkUnits prec (r, subOpt)` computes numerical Rank-1 Stark units over totally real `K`.

### <a name="val-compositum"></a>`Compositum`

```sml
val Compositum : rcg * AbelianGroup.subgroup * rcg * AbelianGroup.subgroup -> rcg * AbelianGroup.subgroup
```

`Compositum (r1, s1, r2, s2)` computes the ray class group and norm subgroup of the compositum.

### <a name="val-grunwaldwang"></a>`GrunwaldWang`

```sml
val GrunwaldWang : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int} -> Nf.elt PolyCtx.poly
```

`GrunwaldWang spec` builds a cyclic extension matching prescribed local degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grunwaldwang.basenf"></a>`baseNf` | `Nf.t` |  |
| <a name="fld-grunwaldwang.localexps"></a>`localExps` | `(Nf.prime_ideal * int) list` |  |
| <a name="fld-grunwaldwang.degree"></a>`degree` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_ab\_sig.sml; do not edit.</sub>
