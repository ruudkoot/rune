# signature MAGMA_LAT_NF

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_LAT_NF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad_sig.sml) |

## Synopsis

```sml
signature MAGMA_LAT_NF
structure MagmaLatNF :> MAGMA_LAT_NF where type lat = NfLattice.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaLatNF`](../str/MagmaLatNF.md) | Magma V2.30 typed Lattices over Number Fields compatibility facade (`H32`). | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

Magma V2.30 Lattices over Number Fields compatibility facade (`H32`).

**Equivalents** Magma V2.30 `H32` ([`NumberFieldLattice`](#val-numberfieldlattice), `QuadraticLattice`,
[`HermitianLattice`](#val-hermitianlattice), [`PseudoBasis`](#val-pseudobasis), [`GramMatrix`](#val-grammatrix), [`Volume`](#val-volume), [`Scale`](#val-scale), [`Norm`](#val-norm),
[`Dual`](#val-dual), [`IsDefinite`](#val-isdefinite), [`TraceLattice`](#val-tracelattice), [`ShortVectors`](#val-shortvectors), [`AutomorphismGroup`](#val-automorphismgroup),
[`IsIsometric`](#val-isisometric), [`JordanDecomposition`](#val-jordandecomposition), [`Genus`](#val-genus), [`IsSameGenus`](#val-issamegenus), [`Mass`](#val-mass),
[`Neighbours`](#val-neighbours), [`GenusRepresentatives`](#val-genusrepresentatives)).

## Interface

<pre>
signature MAGMA_LAT_NF =
sig
  type <a href="#type-lat">lat</a>
  type <a href="#type-form_kind">form_kind</a> = NfLattice.form_kind
  type <a href="#type-prime_split">prime_split</a> = NfLattice.prime_split
  type <a href="#type-local_jordan_block">local_jordan_block</a> = NfLattice.local_jordan_block
  type <a href="#type-local_jordan">local_jordan</a> = NfLattice.local_jordan
  type <a href="#type-genus_symbol">genus_symbol</a> = NfLattice.genus_symbol
  type <a href="#type-auto_group">auto_group</a> = NfLattice.auto_group
  type <a href="#type-neighbor_opts">neighbor_opts</a> = NfLattice.neighbor_opts
  val <a href="#val-defaultneighboropts">DefaultNeighborOpts</a> : neighbor_opts
  val <a href="#val-numberfieldlattice">NumberFieldLattice</a> : {
    <a href="#fld-numberfieldlattice.nf">nf</a> : Nf.t,
    <a href="#fld-numberfieldlattice.gram">gram</a> : Nf.elt vector vector,
    <a href="#fld-numberfieldlattice.pseudobasis">pseudoBasis</a> : (Ideal.t * Nf.elt vector) list option
  } -&gt; lat
  val <a href="#val-hermitianlattice">HermitianLattice</a> : {
    <a href="#fld-hermitianlattice.nf">nf</a> : Nf.t,
    <a href="#fld-hermitianlattice.involution">involution</a> : Nf.elt -&gt; Nf.elt,
    <a href="#fld-hermitianlattice.gram">gram</a> : Nf.elt vector vector,
    <a href="#fld-hermitianlattice.pseudobasis">pseudoBasis</a> : (Ideal.t * Nf.elt vector) list option
  } -&gt; lat
  val <a href="#val-freequadraticlattice">FreeQuadraticLattice</a> : Nf.t * Nf.elt vector vector -&gt; lat
  val <a href="#val-freehermitianlattice">FreeHermitianLattice</a> : Nf.t * (Nf.elt -&gt; Nf.elt) * Nf.elt vector vector -&gt; lat
  val <a href="#val-rank">Rank</a> : lat -&gt; int
  val <a href="#val-basering">BaseRing</a> : lat -&gt; Nf.t
  val <a href="#val-formkind">FormKind</a> : lat -&gt; form_kind
  val <a href="#val-grammatrix">GramMatrix</a> : lat -&gt; Nf.elt vector vector
  val <a href="#val-pseudobasis">PseudoBasis</a> : lat -&gt; (Ideal.t * Nf.elt vector) list
  val <a href="#val-steinitzclass">SteinitzClass</a> : lat -&gt; Ideal.t
  val <a href="#val-isfree">IsFree</a> : lat -&gt; bool
  val <a href="#val-volume">Volume</a> : lat -&gt; Ideal.t
  val <a href="#val-scale">Scale</a> : lat -&gt; Ideal.t
  val <a href="#val-norm">Norm</a> : lat -&gt; Ideal.t
  val <a href="#val-isintegral">IsIntegral</a> : lat -&gt; bool
  val <a href="#val-ismodular">IsModular</a> : lat -&gt; bool
  val <a href="#val-isunimodular">IsUnimodular</a> : lat -&gt; bool
  val <a href="#val-dual">Dual</a> : lat -&gt; lat
  val <a href="#val-directsum">DirectSum</a> : lat * lat -&gt; lat
  val <a href="#val-rescale">Rescale</a> : lat * Nf.elt -&gt; lat
  val <a href="#val-scalebyideal">ScaleByIdeal</a> : lat * Ideal.t -&gt; lat
  val <a href="#val-isdefinite">IsDefinite</a> : lat -&gt; bool
  val <a href="#val-tracelattice">TraceLattice</a> : lat -&gt; LatticeExt.t
  val <a href="#val-shortvectors">ShortVectors</a> : {<a href="#fld-shortvectors.lattice">lattice</a> : lat, <a href="#fld-shortvectors.bound">bound</a> : Rational.t, <a href="#fld-shortvectors.maxvecs">maxVecs</a> : int option} -&gt; (Nf.elt vector * Rational.t) list
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : lat -&gt; auto_group
  val <a href="#val-automorphismorder">AutomorphismOrder</a> : lat -&gt; IntInf.int
  val <a href="#val-isisometric">IsIsometric</a> : lat * lat -&gt; bool * Nf.elt vector vector option
  val <a href="#val-jordandecomposition">JordanDecomposition</a> : lat * Nf.prime_ideal -&gt; local_jordan_block list
  val <a href="#val-genus">Genus</a> : lat -&gt; genus_symbol
  val <a href="#val-issamegenus">IsSameGenus</a> : lat * lat -&gt; bool
  val <a href="#val-mass">Mass</a> : lat -&gt; Rational.t
  val <a href="#val-neighbours">Neighbours</a> : lat * Nf.prime_ideal -&gt; lat list
  val <a href="#val-genusrepresentatives">GenusRepresentatives</a> : neighbor_opts -&gt; lat -&gt; (lat list, lat list) MathError.decision
end
</pre>

### <a name="type-lat"></a>`lat`

```sml
type lat
```

Number-field lattice handle ([`NfLattice.t`](../../../math/nf/sig/NF_LATTICE.md#type-t), refined via `where type`).

### <a name="type-form_kind"></a>`form_kind`

```sml
type form_kind = NfLattice.form_kind
```

Sesquilinear form kind ([`NfLattice.form_kind`](../../../math/nf/sig/NF_LATTICE.md#type-form_kind)).

### <a name="type-prime_split"></a>`prime_split`

```sml
type prime_split = NfLattice.prime_split
```

Prime splitting type ([`NfLattice.prime_split`](../../../math/nf/sig/NF_LATTICE.md#type-prime_split)).

### <a name="type-local_jordan_block"></a>`local_jordan_block`

```sml
type local_jordan_block = NfLattice.local_jordan_block
```

Local Jordan block ([`NfLattice.local_jordan_block`](../../../math/nf/sig/NF_LATTICE.md#type-local_jordan_block)).

### <a name="type-local_jordan"></a>`local_jordan`

```sml
type local_jordan = NfLattice.local_jordan
```

Local Jordan descriptor ([`NfLattice.local_jordan`](../../../math/nf/sig/NF_LATTICE.md#type-local_jordan)).

### <a name="type-genus_symbol"></a>`genus_symbol`

```sml
type genus_symbol = NfLattice.genus_symbol
```

Global genus symbol ([`NfLattice.genus_symbol`](../../../math/nf/sig/NF_LATTICE.md#type-genus_symbol)).

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = NfLattice.auto_group
```

Finite `O_K`\-linear automorphism group ([`NfLattice.auto_group`](../../../math/nf/sig/NF_LATTICE.md#type-auto_group)).

### <a name="type-neighbor_opts"></a>`neighbor_opts`

```sml
type neighbor_opts = NfLattice.neighbor_opts
```

Kneser `pr`\-neighbor enumeration budget ([`NfLattice.neighbor_opts`](../../../math/nf/sig/NF_LATTICE.md#type-neighbor_opts)).

### <a name="val-defaultneighboropts"></a>`DefaultNeighborOpts`

```sml
val DefaultNeighborOpts : neighbor_opts
```

Default Kneser neighbor budget ([`NfLattice.defaultNeighborOpts`](../../../math/nf/sig/NF_LATTICE.md#val-defaultneighboropts)).

### <a name="val-numberfieldlattice"></a>`NumberFieldLattice`

```sml
val NumberFieldLattice : {
  nf : Nf.t,
  gram : Nf.elt vector vector,
  pseudoBasis : (Ideal.t * Nf.elt vector) list option
} -> lat
```

`NumberFieldLattice spec` constructs a quadratic `O_K`\-lattice from `{nf, gram, pseudoBasis}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-numberfieldlattice.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-numberfieldlattice.gram"></a>`gram` | `Nf.elt vector vector` |  |
| <a name="fld-numberfieldlattice.pseudobasis"></a>`pseudoBasis` | `(Ideal.t * Nf.elt vector) list option` |  |

### <a name="val-hermitianlattice"></a>`HermitianLattice`

```sml
val HermitianLattice : {
  nf : Nf.t,
  involution : Nf.elt -> Nf.elt,
  gram : Nf.elt vector vector,
  pseudoBasis : (Ideal.t * Nf.elt vector) list option
} -> lat
```

`HermitianLattice spec` constructs a Hermitian `O_K`\-lattice from `{nf, involution, gram, pseudoBasis}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hermitianlattice.nf"></a>`nf` | `Nf.t` |  |
| <a name="fld-hermitianlattice.involution"></a>`involution` | `Nf.elt -> Nf.elt` |  |
| <a name="fld-hermitianlattice.gram"></a>`gram` | `Nf.elt vector vector` |  |
| <a name="fld-hermitianlattice.pseudobasis"></a>`pseudoBasis` | `(Ideal.t * Nf.elt vector) list option` |  |

### <a name="val-freequadraticlattice"></a>`FreeQuadraticLattice`

```sml
val FreeQuadraticLattice : Nf.t * Nf.elt vector vector -> lat
```

`FreeQuadraticLattice (nf, gram)` constructs the free quadratic lattice `O_K^n`.

### <a name="val-freehermitianlattice"></a>`FreeHermitianLattice`

```sml
val FreeHermitianLattice : Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> lat
```

`FreeHermitianLattice (nf, involution, gram)` constructs the free Hermitian lattice `O_K^n`.

### <a name="val-rank"></a>`Rank`

```sml
val Rank : lat -> int
```

`Rank l` returns the `O_K`\-rank of `l`.

### <a name="val-basering"></a>`BaseRing`

```sml
val BaseRing : lat -> Nf.t
```

`BaseRing l` returns the base number field `K` of `l`.

### <a name="val-formkind"></a>`FormKind`

```sml
val FormKind : lat -> form_kind
```

`FormKind l` returns `Quadratic` or `Hermitian`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : lat -> Nf.elt vector vector
```

`GramMatrix l` returns the ambient Gram matrix of `l`.

### <a name="val-pseudobasis"></a>`PseudoBasis`

```sml
val PseudoBasis : lat -> (Ideal.t * Nf.elt vector) list
```

`PseudoBasis l` returns the Dedekind pseudobasis `[(a_i, v_i)]` of `l`.

### <a name="val-steinitzclass"></a>`SteinitzClass`

```sml
val SteinitzClass : lat -> Ideal.t
```

`SteinitzClass l` returns a fractional ideal representing the Steinitz class of `l`.

### <a name="val-isfree"></a>`IsFree`

```sml
val IsFree : lat -> bool
```

`IsFree l` tests whether `l` is a free `O_K`\-module.

### <a name="val-volume"></a>`Volume`

```sml
val Volume : lat -> Ideal.t
```

`Volume l` computes the exact volume fractional ideal of `l`.

### <a name="val-scale"></a>`Scale`

```sml
val Scale : lat -> Ideal.t
```

`Scale l` computes the exact scale fractional ideal of `l`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : lat -> Ideal.t
```

`Norm l` computes the exact norm fractional ideal of `l`.

### <a name="val-isintegral"></a>`IsIntegral`

```sml
val IsIntegral : lat -> bool
```

`IsIntegral l` tests whether `Scale l` lies in `O_K`.

### <a name="val-ismodular"></a>`IsModular`

```sml
val IsModular : lat -> bool
```

`IsModular l` tests whether `l` is `Scale l`\-modular.

### <a name="val-isunimodular"></a>`IsUnimodular`

```sml
val IsUnimodular : lat -> bool
```

`IsUnimodular l` tests whether `l` is integral with unit volume ideal.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : lat -> lat
```

`Dual l` computes the dual lattice `l^#`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : lat * lat -> lat
```

`DirectSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`.

### <a name="val-rescale"></a>`Rescale`

```sml
val Rescale : lat * Nf.elt -> lat
```

`Rescale (l, alpha)` rescales the ambient Gram matrix by `alpha`.

### <a name="val-scalebyideal"></a>`ScaleByIdeal`

```sml
val ScaleByIdeal : lat * Ideal.t -> lat
```

`ScaleByIdeal (l, a)` replaces `l` by `a * l`.

### <a name="val-isdefinite"></a>`IsDefinite`

```sml
val IsDefinite : lat -> bool
```

`IsDefinite l` certifies whether `l` is totally positive definite.

### <a name="val-tracelattice"></a>`TraceLattice`

```sml
val TraceLattice : lat -> LatticeExt.t
```

`TraceLattice l` builds the rational `Z`\-trace lattice of definite `l`.

### <a name="val-shortvectors"></a>`ShortVectors`

```sml
val ShortVectors : {lattice : lat, bound : Rational.t, maxVecs : int option} -> (Nf.elt vector * Rational.t) list
```

`ShortVectors spec` enumerates half-space short vectors of trace norm `<= bound`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shortvectors.lattice"></a>`lattice` | `lat` |  |
| <a name="fld-shortvectors.bound"></a>`bound` | `Rational.t` |  |
| <a name="fld-shortvectors.maxvecs"></a>`maxVecs` | `int option` |  |

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : lat -> auto_group
```

`AutomorphismGroup l` computes the finite `O_K`\-linear automorphism group of definite `l`.

### <a name="val-automorphismorder"></a>`AutomorphismOrder`

```sml
val AutomorphismOrder : lat -> IntInf.int
```

`AutomorphismOrder l` returns `|Aut_{O_K}(l)|` for definite `l`.

### <a name="val-isisometric"></a>`IsIsometric`

```sml
val IsIsometric : lat * lat -> bool * Nf.elt vector vector option
```

`IsIsometric (l1, l2)` returns `(true, SOME U)` if definite `l1` and `l2` are `O_K`\-isometric, else `(false, NONE)`.

### <a name="val-jordandecomposition"></a>`JordanDecomposition`

```sml
val JordanDecomposition : lat * Nf.prime_ideal -> local_jordan_block list
```

`JordanDecomposition (l, pr)` computes the local `pr`\-adic Jordan blocks of `l`.

### <a name="val-genus"></a>`Genus`

```sml
val Genus : lat -> genus_symbol
```

`Genus l` computes the global genus descriptor of `l`.

### <a name="val-issamegenus"></a>`IsSameGenus`

```sml
val IsSameGenus : lat * lat -> bool
```

`IsSameGenus (l1, l2)` tests whether `l1` and `l2` lie in the same global genus.

### <a name="val-mass"></a>`Mass`

```sml
val Mass : lat -> Rational.t
```

`Mass l` computes the exact Kirschmer-Shimura-Siegel mass of definite `l`.

### <a name="val-neighbours"></a>`Neighbours`

```sml
val Neighbours : lat * Nf.prime_ideal -> lat list
```

`Neighbours (l, pr)` returns distinct Kneser `pr`\-neighbors of `l`.

### <a name="val-genusrepresentatives"></a>`GenusRepresentatives`

```sml
val GenusRepresentatives : neighbor_opts -> lat -> (lat list, lat list) MathError.decision
```

`GenusRepresentatives opts l` enumerates all isometry classes in `Genus l` certified by `Mass l`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml; do not edit.</sub>
