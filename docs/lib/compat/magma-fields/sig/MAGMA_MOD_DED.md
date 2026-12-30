# signature MAGMA_MOD_DED

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_DED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_art\_rep\_sig.sml](../../../../../lib/compat/magma/fields/magma_art_rep_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_DED
structure MagmaModDed :> MAGMA_MOD_DED where type ('a, 'i) module = ('a, 'i) ModDed.t and type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModDed`](../str/MagmaModDed.md) | Magma V2.30 typed Modules over Dedekind Domains compatibility facade (`H61`). | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../../lib/compat/magma/fields/magma_art_rep.sml) |

Magma V2.30 Modules over Dedekind Domains compatibility facade (`H61`).

**Equivalents** Magma V2.30 H61 [`Module`](#val-module), [`PseudoMatrix`](#val-pseudomatrix), [`HermiteForm`](#val-hermiteform),
[`SmithForm`](#val-smithform), [`SteinitzForm`](#val-steinitzform), [`SteinitzClass`](#val-steinitzclass), [`ElementaryDivisors`](#val-elementarydivisors), [`Rank`](#val-rank),
[`IsFree`](#val-isfree), [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `quo`, `meet`, [`Hom`](#val-hom), [`Kernel`](#val-kernel), [`Image`](#val-image).

## Interface

<pre>
signature MAGMA_MOD_DED =
sig
  type ('a, 'i) <a href="#type-domain">domain</a> = ('a, 'i) ModDed.domain
  type ('a, 'i) <a href="#type-pseudo_mat">pseudo_mat</a> = ('a, 'i) ModDed.pseudo_mat
  type ('a, 'i) <a href="#type-snf_result">snf_result</a> = ('a, 'i) ModDed.snf_result
  type ('a, 'i) <a href="#type-module">module</a>
  type ('a, 'i) <a href="#type-mod_hom">mod_hom</a>
  type ('a, 'i) <a href="#type-hom_module">hom_module</a> = ('a, 'i) ModDed.hom_module
  val <a href="#val-nfdomain">NfDomain</a> : Nf.t -&gt; (Nf.elt, Ideal.t) domain
  val <a href="#val-bnfdomain">BnfDomain</a> : Bnf.t -&gt; (Nf.elt, Ideal.t) domain
  val <a href="#val-freemodule">FreeModule</a> : ('a, 'i) domain * int -&gt; ('a, 'i) module
  val <a href="#val-module">Module</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) module
  val <a href="#val-quotientmodule">QuotientModule</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -&gt; ('a, 'i) module
  val <a href="#val-pseudomatrix">PseudoMatrix</a> : ('a, 'i) module -&gt; ('a, 'i) pseudo_mat
  val <a href="#val-hermiteform">HermiteForm</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) pseudo_mat
  val <a href="#val-steinitzform">SteinitzForm</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) pseudo_mat * 'i
  val <a href="#val-smithform">SmithForm</a> : ('a, 'i) module -&gt; ('a, 'i) snf_result
  val <a href="#val-steinitzclass">SteinitzClass</a> : ('a, 'i) module -&gt; 'i
  val <a href="#val-invariantfactors">InvariantFactors</a> : ('a, 'i) module -&gt; 'i list
  val <a href="#val-elementarydivisors">ElementaryDivisors</a> : ('a, 'i) module -&gt; ('i * int) list
  val <a href="#val-rank">Rank</a> : ('a, 'i) module -&gt; int
  val <a href="#val-degree">Degree</a> : ('a, 'i) module -&gt; int
  val <a href="#val-isfree">IsFree</a> : ('a, 'i) module -&gt; bool
  val <a href="#val-iszero">IsZero</a> : ('a, 'i) module -&gt; bool
  val <a href="#val-ismember">IsMember</a> : ('a, 'i) module * 'a vector -&gt; bool
  val <a href="#val-submodule">Submodule</a> : ('a, 'i) module * ('a, 'i) pseudo_mat -&gt; ('a, 'i) module
  val <a href="#val-sum">Sum</a> : ('a, 'i) module * ('a, 'i) module -&gt; ('a, 'i) module
  val <a href="#val-meet">Meet</a> : ('a, 'i) module * ('a, 'i) module -&gt; ('a, 'i) module
  val <a href="#val-quotient">Quotient</a> : ('a, 'i) module * ('a, 'i) module -&gt; ('a, 'i) module * ('a, 'i) mod_hom
  val <a href="#val-homfrommatrix">HomFromMatrix</a> : ('a, 'i) module * ('a, 'i) module * 'a vector vector -&gt; ('a, 'i) mod_hom
  val <a href="#val-hom">Hom</a> : ('a, 'i) module * ('a, 'i) module -&gt; ('a, 'i) hom_module
  val <a href="#val-kernel">Kernel</a> : ('a, 'i) mod_hom -&gt; ('a, 'i) module
  val <a href="#val-image">Image</a> : ('a, 'i) mod_hom -&gt; ('a, 'i) module
end
</pre>

### <a name="type-domain"></a>`domain`

```sml
type ('a, 'i) domain = ('a, 'i) ModDed.domain
```

Dedekind domain arithmetic descriptor ([`ModDed.domain`](../../../math/nf/sig/MOD_DED.md#type-domain)).

### <a name="type-pseudo_mat"></a>`pseudo_mat`

```sml
type ('a, 'i) pseudo_mat = ('a, 'i) ModDed.pseudo_mat
```

Row-convention pseudomatrix ([`ModDed.pseudo_mat`](../../../math/nf/sig/MOD_DED.md#type-pseudo_mat)).

### <a name="type-snf_result"></a>`snf_result`

```sml
type ('a, 'i) snf_result = ('a, 'i) ModDed.snf_result
```

Smith normal form result ([`ModDed.snf_result`](../../../math/nf/sig/MOD_DED.md#type-snf_result)).

### <a name="type-module"></a>`module`

```sml
type ('a, 'i) module
```

Dedekind module handle ([`ModDed.t`](../../../math/nf/sig/MOD_DED.md#type-t)).

### <a name="type-mod_hom"></a>`mod_hom`

```sml
type ('a, 'i) mod_hom
```

Module homomorphism ([`ModDed.mod_hom`](../../../math/nf/sig/MOD_DED.md#type-mod_hom)).

### <a name="type-hom_module"></a>`hom_module`

```sml
type ('a, 'i) hom_module = ('a, 'i) ModDed.hom_module
```

Homomorphism module ([`ModDed.hom_module`](../../../math/nf/sig/MOD_DED.md#type-hom_module)).

### <a name="val-nfdomain"></a>`NfDomain`

```sml
val NfDomain : Nf.t -> (Nf.elt, Ideal.t) domain
```

`NfDomain k` constructs a Dedekind domain context for `O_k`.

### <a name="val-bnfdomain"></a>`BnfDomain`

```sml
val BnfDomain : Bnf.t -> (Nf.elt, Ideal.t) domain
```

`BnfDomain b` constructs a Dedekind domain context for `O_k` with exact principality testing.

### <a name="val-freemodule"></a>`FreeModule`

```sml
val FreeModule : ('a, 'i) domain * int -> ('a, 'i) module
```

`FreeModule (dom, n)` constructs the free module `R^n`.

### <a name="val-module"></a>`Module`

```sml
val Module : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) module
```

`Module (dom, pm)` constructs the projective module represented by pseudomatrix `pm`.

### <a name="val-quotientmodule"></a>`QuotientModule`

```sml
val QuotientModule : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) module
```

`QuotientModule (dom, amb, rels)` constructs `amb / rels`.

### <a name="val-pseudomatrix"></a>`PseudoMatrix`

```sml
val PseudoMatrix : ('a, 'i) module -> ('a, 'i) pseudo_mat
```

`PseudoMatrix m` returns the canonical generator pseudomatrix of `m`.

### <a name="val-hermiteform"></a>`HermiteForm`

```sml
val HermiteForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat
```

`HermiteForm (dom, pm)` computes Cohen's canonical row HNF of `pm`.

### <a name="val-steinitzform"></a>`SteinitzForm`

```sml
val SteinitzForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat * 'i
```

`SteinitzForm (dom, pm)` reduces `pm` to Steinitz normal form and returns `(sf, steinitzIdeal)`.

### <a name="val-smithform"></a>`SmithForm`

```sml
val SmithForm : ('a, 'i) module -> ('a, 'i) snf_result
```

`SmithForm m` computes the ascending Smith normal form of `m`.

### <a name="val-steinitzclass"></a>`SteinitzClass`

```sml
val SteinitzClass : ('a, 'i) module -> 'i
```

`SteinitzClass m` returns the Steinitz ideal class representative of `m`.

### <a name="val-invariantfactors"></a>`InvariantFactors`

```sml
val InvariantFactors : ('a, 'i) module -> 'i list
```

`InvariantFactors m` returns the ascending invariant factor ideals of `m`.

### <a name="val-elementarydivisors"></a>`ElementaryDivisors`

```sml
val ElementaryDivisors : ('a, 'i) module -> ('i * int) list
```

`ElementaryDivisors m` returns primary prime-ideal power factors `(P, e)` of `m`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : ('a, 'i) module -> int
```

`Rank m` returns the torsion-free rank of `m`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : ('a, 'i) module -> int
```

`Degree m` returns the ambient vector dimension of `m`.

### <a name="val-isfree"></a>`IsFree`

```sml
val IsFree : ('a, 'i) module -> bool
```

`IsFree m` tests whether `m` is free over `R`.

### <a name="val-iszero"></a>`IsZero`

```sml
val IsZero : ('a, 'i) module -> bool
```

`IsZero m` tests whether `m = 0`.

### <a name="val-ismember"></a>`IsMember`

```sml
val IsMember : ('a, 'i) module * 'a vector -> bool
```

`IsMember (m, v)` tests whether `v` belongs to the ambient module of `m`.

### <a name="val-submodule"></a>`Submodule`

```sml
val Submodule : ('a, 'i) module * ('a, 'i) pseudo_mat -> ('a, 'i) module
```

`Submodule (m, pm)` constructs the submodule spanned by `pm`.

### <a name="val-sum"></a>`Sum`

```sml
val Sum : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module
```

`Sum (m1, m2)` computes `m1 + m2`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module
```

`Meet (m1, m2)` computes `m1 cap m2`.

### <a name="val-quotient"></a>`Quotient`

```sml
val Quotient : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module * ('a, 'i) mod_hom
```

`Quotient (m, sub)` returns `(m / sub, projection)`.

### <a name="val-homfrommatrix"></a>`HomFromMatrix`

```sml
val HomFromMatrix : ('a, 'i) module * ('a, 'i) module * 'a vector vector -> ('a, 'i) mod_hom
```

`HomFromMatrix (src, dst, mat)` builds a module homomorphism acting by right multiplication.

### <a name="val-hom"></a>`Hom`

```sml
val Hom : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) hom_module
```

`Hom (m1, m2)` computes the homomorphism module `Hom_R(m1, m2)`.

### <a name="val-kernel"></a>`Kernel`

```sml
val Kernel : ('a, 'i) mod_hom -> ('a, 'i) module
```

`Kernel h` computes `ker(h)`.

### <a name="val-image"></a>`Image`

```sml
val Image : ('a, 'i) mod_hom -> ('a, 'i) module
```

`Image h` computes `im(h)`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_art\_rep\_sig.sml; do not edit.</sub>
