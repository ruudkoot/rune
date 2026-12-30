# signature MOD_DED

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_DED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/mod\_ded\_sig.sml](../../../../../lib/math/nf/mod_ded_sig.sml) |

## Synopsis

```sml
signature MOD_DED
structure ModDed :> MOD_DED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModDed`](../str/ModDed.md) |  | [lib/math/nf/mod\_ded.sml](../../../../../lib/math/nf/mod_ded.sml) |

Generic finitely generated modules over Dedekind domains via row-convention
pseudomatrices `(M, [I_1, ..., I_r])`: Cohen's pseudomatrix row HNF and
ascending SNF, Steinitz classes, elementary divisors, submodules, sums,
intersections, quotients, `Hom` spaces, and [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) module maps.

Parameterized by `('a, 'i) RingCtx.dedekind_ctx` wrapped with fraction-field
and fractional-ideal operations in `('a, 'i) domain`, with ready-made
adapters for [`Nf.t`](../sig/NF.md#type-t) and [`Bnf.t`](../sig/BNF.md#type-t) maximal orders and direct reuse by
`lib/math/funfield`. Follows Rune's global Magma/GAP row-vector and
ascending-SNF conventions.

**Equivalents** Magma V2.30 H61 `Module`, `PseudoMatrix`, `HermiteForm`,
`SmithForm`, `SteinitzClass`, `SteinitzForm`, `ElementaryDivisors`, `Rank`,
`IsFree`, [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `quo`, `meet`, `Hom`; PARI/GP `nfhnf`, `nfsnf`.

## Contents

[Types](#types) &middot;
[Built-in domain adapters](#built-in-domain-adapters) &middot;
[Pseudomatrix normal forms (row convention)](#pseudomatrix-normal-forms-row-convention) &middot;
[Module construction and inspection](#module-construction-and-inspection) &middot;
[Submodules, sums, intersections, and quotients](#submodules-sums-intersections-and-quotients) &middot;
[Module homomorphisms and Hom\_R(M\_1, M\_2)](#module-homomorphisms-and-homrm1-m2)

## Interface

<pre>
signature MOD_DED =
sig
  type ('a, 'i) <a href="#type-domain">domain</a> = {
    <a href="#fld-domain.dedekind">dedekind</a> : ('a, 'i) RingCtx.dedekind_ctx,
    <a href="#fld-domain.field">field</a> : 'a RingCtx.field_ctx,
    <a href="#fld-domain.idealzero">idealZero</a> : 'i,
    <a href="#fld-domain.idealone">idealOne</a> : 'i,
    <a href="#fld-domain.idealiszero">idealIsZero</a> : 'i -&gt; bool,
    <a href="#fld-domain.idealequal">idealEqual</a> : 'i * 'i -&gt; bool,
    <a href="#fld-domain.idealinv">idealInv</a> : 'i -&gt; 'i,
    <a href="#fld-domain.idealdiv">idealDiv</a> : 'i * 'i -&gt; 'i,
    <a href="#fld-domain.idealintersect">idealIntersect</a> : 'i * 'i -&gt; 'i,
    <a href="#fld-domain.idealaddtoone">idealAddToOne</a> : 'i * 'i -&gt; 'a * 'a,
    <a href="#fld-domain.idealcoprime">idealCoprime</a> : 'i * 'i -&gt; 'a,
    <a href="#fld-domain.idealcontains">idealContains</a> : 'i * 'a -&gt; bool,
    <a href="#fld-domain.reducemodideal">reduceModIdeal</a> : 'a * 'i -&gt; 'a * 'a,
    <a href="#fld-domain.idealcomparesize">idealCompareSize</a> : 'i * 'i -&gt; order,
    <a href="#fld-domain.idealtostring">idealToString</a> : 'i -&gt; string
  }
  type ('a, 'i) <a href="#type-pseudo_mat">pseudo_mat</a> = {
    <a href="#fld-pseudo_mat.rows">rows</a> : 'a vector vector,
    <a href="#fld-pseudo_mat.ideals">ideals</a> : 'i vector
  }
  type ('a, 'i) <a href="#type-snf_result">snf_result</a> = {
    <a href="#fld-snf_result.invariantfactors">invariantFactors</a> : 'i list,
    <a href="#fld-snf_result.alldivisors">allDivisors</a> : 'i list,
    <a href="#fld-snf_result.freeideals">freeIdeals</a> : 'i list,
    <a href="#fld-snf_result.basisrows">basisRows</a> : 'a vector vector,
    <a href="#fld-snf_result.basisideals">basisIdeals</a> : 'i vector,
    <a href="#fld-snf_result.torsionmultipliers">torsionMultipliers</a> : 'i option vector
  }
  type ('a, 'i) <a href="#type-t">t</a>
  type ('a, 'i) <a href="#type-mod_hom">mod_hom</a>
  type ('a, 'i) <a href="#type-hom_module">hom_module</a> = {
    <a href="#fld-hom_module.domain">domain</a> : ('a, 'i) t,
    <a href="#fld-hom_module.codomain">codomain</a> : ('a, 'i) t,
    <a href="#fld-hom_module.module">module</a> : ('a, 'i) t,
    <a href="#fld-hom_module.tohom">toHom</a> : 'a vector -&gt; ('a, 'i) mod_hom,
    <a href="#fld-hom_module.basishoms">basisHoms</a> : ('a, 'i) mod_hom list
  }
  val <a href="#val-nfdedekindctx">nfDedekindCtx</a> : Nf.t -&gt; (Nf.elt, Ideal.t) RingCtx.dedekind_ctx
  val <a href="#val-bnfdedekindctx">bnfDedekindCtx</a> : Bnf.t -&gt; (Nf.elt, Ideal.t) RingCtx.dedekind_ctx
  val <a href="#val-nfdomain">nfDomain</a> : Nf.t -&gt; (Nf.elt, Ideal.t) domain
  val <a href="#val-bnfdomain">bnfDomain</a> : Bnf.t -&gt; (Nf.elt, Ideal.t) domain
  val <a href="#val-pseudohnf">pseudoHnf</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) pseudo_mat
  val <a href="#val-steinitzform">steinitzForm</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) pseudo_mat * 'i
  val <a href="#val-pseudosnf">pseudoSnf</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -&gt; ('a, 'i) snf_result
  val <a href="#val-free">free</a> : ('a, 'i) domain * int -&gt; ('a, 'i) t
  val <a href="#val-frompseudomat">fromPseudoMat</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat -&gt; ('a, 'i) t
  val <a href="#val-fromquotient">fromQuotient</a> : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -&gt; ('a, 'i) t
  val <a href="#val-domainof">domainOf</a> : ('a, 'i) t -&gt; ('a, 'i) domain
  val <a href="#val-degree">degree</a> : ('a, 'i) t -&gt; int
  val <a href="#val-generatorpseudomat">generatorPseudoMat</a> : ('a, 'i) t -&gt; ('a, 'i) pseudo_mat
  val <a href="#val-relationpseudomat">relationPseudoMat</a> : ('a, 'i) t -&gt; ('a, 'i) pseudo_mat
  val <a href="#val-snf">snf</a> : ('a, 'i) t -&gt; ('a, 'i) snf_result
  val <a href="#val-invariantfactors">invariantFactors</a> : ('a, 'i) t -&gt; 'i list
  val <a href="#val-elementarydivisors">elementaryDivisors</a> : ('a, 'i) t -&gt; ('i * int) list
  val <a href="#val-steinitzclass">steinitzClass</a> : ('a, 'i) t -&gt; 'i
  val <a href="#val-rank">rank</a> : ('a, 'i) t -&gt; int
  val <a href="#val-isfree">isFree</a> : ('a, 'i) t -&gt; bool
  val <a href="#val-iszero">isZero</a> : ('a, 'i) t -&gt; bool
  val <a href="#val-equal">equal</a> : ('a, 'i) t * ('a, 'i) t -&gt; bool
  val <a href="#val-member">member</a> : ('a, 'i) t * 'a vector -&gt; bool
  val <a href="#val-equalelem">equalElem</a> : ('a, 'i) t * 'a vector * 'a vector -&gt; bool
  val <a href="#val-submodule">submodule</a> : ('a, 'i) t * ('a, 'i) pseudo_mat -&gt; ('a, 'i) t
  val <a href="#val-issubmodule">isSubmodule</a> : ('a, 'i) t * ('a, 'i) t -&gt; bool
  val <a href="#val-sum">sum</a> : ('a, 'i) t * ('a, 'i) t -&gt; ('a, 'i) t
  val <a href="#val-intersect">intersect</a> : ('a, 'i) t * ('a, 'i) t -&gt; ('a, 'i) t
  val <a href="#val-quotient">quotient</a> : ('a, 'i) t * ('a, 'i) t -&gt; {<a href="#fld-quotient.quot">quot</a> : ('a, 'i) t, <a href="#fld-quotient.projection">projection</a> : ('a, 'i) mod_hom}
  val <a href="#val-homfrommatrix">homFromMatrix</a> : ('a, 'i) t * ('a, 'i) t * 'a vector vector -&gt; ('a, 'i) mod_hom
  val <a href="#val-applyhom">applyHom</a> : ('a, 'i) mod_hom * 'a vector -&gt; 'a vector
  val <a href="#val-composehom">composeHom</a> : ('a, 'i) mod_hom * ('a, 'i) mod_hom -&gt; ('a, 'i) mod_hom
  val <a href="#val-tomathhom">toMathHom</a> : ('a, 'i) mod_hom -&gt; ('a vector, 'a vector) MathMap.hom
  val <a href="#val-kernel">kernel</a> : ('a, 'i) mod_hom -&gt; ('a, 'i) t
  val <a href="#val-image">image</a> : ('a, 'i) mod_hom -&gt; ('a, 'i) t
  val <a href="#val-homspace">homSpace</a> : ('a, 'i) t * ('a, 'i) t -&gt; ('a, 'i) hom_module
end
</pre>

## Types

### <a name="type-domain"></a>`domain`

```sml
type ('a, 'i) domain = {
  dedekind : ('a, 'i) RingCtx.dedekind_ctx,
  field : 'a RingCtx.field_ctx,
  idealZero : 'i,
  idealOne : 'i,
  idealIsZero : 'i -> bool,
  idealEqual : 'i * 'i -> bool,
  idealInv : 'i -> 'i,
  idealDiv : 'i * 'i -> 'i,
  idealIntersect : 'i * 'i -> 'i,
  idealAddToOne : 'i * 'i -> 'a * 'a,
  idealCoprime : 'i * 'i -> 'a,
  idealContains : 'i * 'a -> bool,
  reduceModIdeal : 'a * 'i -> 'a * 'a,
  idealCompareSize : 'i * 'i -> order,
  idealToString : 'i -> string
}
```

Complete Dedekind domain arithmetic context extending [`RingCtx.dedekind_ctx`](../../algebra/sig/RING_CTX.md#type-dedekind_ctx) with fractional ideal operations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-domain.dedekind"></a>`dedekind` | `('a, 'i) RingCtx.dedekind_ctx` | Core `RingCtx.dedekind_ctx` dictionary. |
| <a name="fld-domain.field"></a>`field` | `'a RingCtx.field_ctx` | Fraction field `K = Frac(R)`. |
| <a name="fld-domain.idealzero"></a>`idealZero` | `'i` | Zero ideal `(0)`. |
| <a name="fld-domain.idealone"></a>`idealOne` | `'i` | Unit ideal `R`. |
| <a name="fld-domain.idealiszero"></a>`idealIsZero` | `'i -> bool` | Tests whether an ideal is `(0)`. |
| <a name="fld-domain.idealequal"></a>`idealEqual` | `'i * 'i -> bool` | Exact equality of fractional ideals. |
| <a name="fld-domain.idealinv"></a>`idealInv` | `'i -> 'i` | Inverse `I^-1` of nonzero fractional ideal `I`. |
| <a name="fld-domain.idealdiv"></a>`idealDiv` | `'i * 'i -> 'i` | Quotient `I * J^-1` of fractional ideals. |
| <a name="fld-domain.idealintersect"></a>`idealIntersect` | `'i * 'i -> 'i` | Intersection `I cap J` of fractional ideals. |
| <a name="fld-domain.idealaddtoone"></a>`idealAddToOne` | `'i * 'i -> 'a * 'a` | Finds `(u, v)` in `A x B` with `u + v = 1` for coprime integral `A, B`. |
| <a name="fld-domain.idealcoprime"></a>`idealCoprime` | `'i * 'i -> 'a` | Finds `beta in K^*` with `beta * I` integral and coprime to integral `J`. |
| <a name="fld-domain.idealcontains"></a>`idealContains` | `'i * 'a -> bool` | Tests `a in I`. |
| <a name="fld-domain.reducemodideal"></a>`reduceModIdeal` | `'a * 'i -> 'a * 'a` | Splits `a = q + r` with `q in I` and canonical reduced `r`. |
| <a name="fld-domain.idealcomparesize"></a>`idealCompareSize` | `'i * 'i -> order` | Deterministic size ordering on nonzero ideals for pivot selection. |
| <a name="fld-domain.idealtostring"></a>`idealToString` | `'i -> string` | Human-readable ASCII formatter for ideals. |

### <a name="type-pseudo_mat"></a>`pseudo_mat`

```sml
type ('a, 'i) pseudo_mat = {
  rows : 'a vector vector,
  ideals : 'i vector
}
```

Row-convention pseudomatrix `(rows, ideals)` representing `sum_i ideals[i] * rows[i] <= K^n`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pseudo_mat.rows"></a>`rows` | `'a vector vector` | `r`\-by-`n` matrix over fraction field `K`. |
| <a name="fld-pseudo_mat.ideals"></a>`ideals` | `'i vector` | Length-`r` vector of coefficient fractional ideals `[I_0, ..., I_{r-1}]`. |

### <a name="type-snf_result"></a>`snf_result`

```sml
type ('a, 'i) snf_result = {
  invariantFactors : 'i list,
  allDivisors : 'i list,
  freeIdeals : 'i list,
  basisRows : 'a vector vector,
  basisIdeals : 'i vector,
  torsionMultipliers : 'i option vector
}
```

Result of Cohen's ascending pseudomatrix Smith Normal Form for `N <= M`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snf_result.invariantfactors"></a>`invariantFactors` | `'i list` | Ascending non-unit integral invariant ideals `d_1 \| d_2 \| ... \| d_k`. |
| <a name="fld-snf_result.alldivisors"></a>`allDivisors` | `'i list` | Full diagonal divisor ideals (including unit ideals) in ascending order. |
| <a name="fld-snf_result.freeideals"></a>`freeIdeals` | `'i list` | Coefficient ideals `[c_1, ..., c_r]` of the torsion-free direct summands. |
| <a name="fld-snf_result.basisrows"></a>`basisRows` | `'a vector vector` | Smith pseudo-basis rows of the ambient module `M`. |
| <a name="fld-snf_result.basisideals"></a>`basisIdeals` | `'i vector` | Coefficient ideals of `basisRows` (`M = (+) basisIdeals[j] * basisRows[j]`). |
| <a name="fld-snf_result.torsionmultipliers"></a>`torsionMultipliers` | `'i option vector` | `SOME d_j` for torsion summand `basisIdeals[j] / (d_j * basisIdeals[j])`, `NONE` for free summand. |

### <a name="type-t"></a>`t`

```sml
type ('a, 'i) t
```

Finitely generated Dedekind module `S / Q` (`Q <= S <= K^n`) in canonical row-HNF pseudomatrices.

### <a name="type-mod_hom"></a>`mod_hom`

```sml
type ('a, 'i) mod_hom
```

`R`\-module homomorphism `M_1 -> M_2` between Dedekind modules.

### <a name="type-hom_module"></a>`hom_module`

```sml
type ('a, 'i) hom_module = {
  domain : ('a, 'i) t,
  codomain : ('a, 'i) t,
  module : ('a, 'i) t,
  toHom : 'a vector -> ('a, 'i) mod_hom,
  basisHoms : ('a, 'i) mod_hom list
}
```

Homomorphism module `Hom_R(M_1, M_2)` with explicit constructors back to [`mod_hom`](#type-mod_hom).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom_module.domain"></a>`domain` | `('a, 'i) t` | Domain module `M_1`. |
| <a name="fld-hom_module.codomain"></a>`codomain` | `('a, 'i) t` | Codomain module `M_2`. |
| <a name="fld-hom_module.module"></a>`module` | `('a, 'i) t` | Dedekind module structure of `Hom_R(M_1, M_2)`. |
| <a name="fld-hom_module.tohom"></a>`toHom` | `'a vector -> ('a, 'i) mod_hom` | Converts an element of `module` into an explicit [`mod_hom`](#type-mod_hom). |
| <a name="fld-hom_module.basishoms"></a>`basisHoms` | `('a, 'i) mod_hom list` | Generating homomorphisms of `Hom_R(M_1, M_2)`. |

## Built-in domain adapters

### <a name="val-nfdedekindctx"></a>`nfDedekindCtx`

```sml
val nfDedekindCtx : Nf.t -> (Nf.elt, Ideal.t) RingCtx.dedekind_ctx
```

`nfDedekindCtx k` builds a [`RingCtx.dedekind_ctx`](../../algebra/sig/RING_CTX.md#type-dedekind_ctx) for `O_K` (using basic principality detection).

### <a name="val-bnfdedekindctx"></a>`bnfDedekindCtx`

```sml
val bnfDedekindCtx : Bnf.t -> (Nf.elt, Ideal.t) RingCtx.dedekind_ctx
```

`bnfDedekindCtx b` builds a [`RingCtx.dedekind_ctx`](../../algebra/sig/RING_CTX.md#type-dedekind_ctx) for `O_K` with exact [`Bnf.isPrincipal`](../sig/BNF.md#val-isprincipal) testing.

### <a name="val-nfdomain"></a>`nfDomain`

```sml
val nfDomain : Nf.t -> (Nf.elt, Ideal.t) domain
```

`nfDomain k` builds a [`ModDed.domain`](#type-domain) for maximal order `O_K` of `k`.

### <a name="val-bnfdomain"></a>`bnfDomain`

```sml
val bnfDomain : Bnf.t -> (Nf.elt, Ideal.t) domain
```

`bnfDomain b` builds a [`ModDed.domain`](#type-domain) for `O_K` equipped with exact class-group principality via `b`.

## Pseudomatrix normal forms (row convention)

### <a name="val-pseudohnf"></a>`pseudoHnf`

```sml
val pseudoHnf : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat
```

`pseudoHnf (dom, pm)` computes Cohen's canonical upper-echelon row HNF of pseudomatrix `pm`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on ragged rows or mismatched ideal count.

**Equivalents** Magma V2.30 H61 `HermiteForm`; PARI/GP `nfhnf` (transposed to rows).

### <a name="val-steinitzform"></a>`steinitzForm`

```sml
val steinitzForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat * 'i
```

`steinitzForm (dom, pm)` reduces full-rank pseudomatrix `pm` to Steinitz form `R*w_0 (+) ... (+) R*w_{k-2} (+) s*w_{k-1}`.

**Equivalents** Magma V2.30 H61 `SteinitzForm`.

### <a name="val-pseudosnf"></a>`pseudoSnf`

```sml
val pseudoSnf : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) snf_result
```

`pseudoSnf (dom, ambient, sub)` computes ascending pseudomatrix Smith Normal Form of `sub <= ambient`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `sub` is not contained in `ambient`.

**Equivalents** Magma V2.30 H61 `SmithForm`, `ElementaryDivisors`; PARI/GP `nfsnf` (ascending order).

## Module construction and inspection

### <a name="val-free"></a>`free`

```sml
val free : ('a, 'i) domain * int -> ('a, 'i) t
```

`free (dom, n)` constructs the free Dedekind module `R^n` (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 H61 `Module`.

### <a name="val-frompseudomat"></a>`fromPseudoMat`

```sml
val fromPseudoMat : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) t
```

`fromPseudoMat (dom, pm)` constructs the torsion-free projective `R`\-module represented by `pm`.

**Equivalents** Magma V2.30 H61 `Module`.

### <a name="val-fromquotient"></a>`fromQuotient`

```sml
val fromQuotient : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) t
```

`fromQuotient (dom, ambient, rels)` constructs the finitely generated quotient module `ambient / rels`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `rels` is not contained in `ambient`.

**Equivalents** Magma V2.30 H61 `quo`.

### <a name="val-domainof"></a>`domainOf`

```sml
val domainOf : ('a, 'i) t -> ('a, 'i) domain
```

`domainOf m` returns the underlying Dedekind domain descriptor of `m`.

### <a name="val-degree"></a>`degree`

```sml
val degree : ('a, 'i) t -> int
```

`degree m` returns the ambient vector dimension `n` of `m = S / Q <= K^n / Q`.

### <a name="val-generatorpseudomat"></a>`generatorPseudoMat`

```sml
val generatorPseudoMat : ('a, 'i) t -> ('a, 'i) pseudo_mat
```

`generatorPseudoMat m` returns the canonical row-HNF pseudomatrix of `S`.

### <a name="val-relationpseudomat"></a>`relationPseudoMat`

```sml
val relationPseudoMat : ('a, 'i) t -> ('a, 'i) pseudo_mat
```

`relationPseudoMat m` returns the canonical row-HNF pseudomatrix of `Q`.

### <a name="val-snf"></a>`snf`

```sml
val snf : ('a, 'i) t -> ('a, 'i) snf_result
```

`snf m` computes the ascending Smith Normal Form decomposition of `m = S / Q`.

**Equivalents** Magma V2.30 H61 `SmithForm`.

### <a name="val-invariantfactors"></a>`invariantFactors`

```sml
val invariantFactors : ('a, 'i) t -> 'i list
```

`invariantFactors m` returns the ascending non-unit invariant factor ideals `d_1 | ... | d_k` of `m`.

**Equivalents** Magma V2.30 H61 `Invariants`, `ElementaryDivisors`.

### <a name="val-elementarydivisors"></a>`elementaryDivisors`

```sml
val elementaryDivisors : ('a, 'i) t -> ('i * int) list
```

`elementaryDivisors m` returns primary prime-ideal power factors `(P, e)` of all invariant factors of `m`.

**Equivalents** Magma V2.30 H61 `ElementaryDivisors`.

### <a name="val-steinitzclass"></a>`steinitzClass`

```sml
val steinitzClass : ('a, 'i) t -> 'i
```

`steinitzClass m` returns the Steinitz ideal class representative of the torsion-free quotient `m / T(m)`.

**Equivalents** Magma V2.30 H61 `SteinitzClass`.

### <a name="val-rank"></a>`rank`

```sml
val rank : ('a, 'i) t -> int
```

`rank m` returns the torsion-free rank `dim_K(m (x)_R K)` of `m`.

**Equivalents** Magma V2.30 H61 `Rank`.

### <a name="val-isfree"></a>`isFree`

```sml
val isFree : ('a, 'i) t -> bool
```

`isFree m` returns `true` iff `m` is torsion-free and its Steinitz class is principal (or `rank m = 0`).

**Equivalents** Magma V2.30 H61 `IsFree`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : ('a, 'i) t -> bool
```

`isZero m` returns `true` iff `rank m = 0` and `invariantFactors m = []`.

### <a name="val-equal"></a>`equal`

```sml
val equal : ('a, 'i) t * ('a, 'i) t -> bool
```

`equal (m1, m2)` tests whether `m1` and `m2` represent the same ambient submodule and relation lattice.

### <a name="val-member"></a>`member`

```sml
val member : ('a, 'i) t * 'a vector -> bool
```

`member (m, v)` returns `true` iff row vector `v in K^n` belongs to the ambient module `S` of `m = S / Q`.

**Equivalents** Magma V2.30 H61 `in`.

### <a name="val-equalelem"></a>`equalElem`

```sml
val equalElem : ('a, 'i) t * 'a vector * 'a vector -> bool
```

`equalElem (m, u, v)` tests whether `u` and `v` lie in `S` and represent the same coset modulo `Q`.

## Submodules, sums, intersections, and quotients

### <a name="val-submodule"></a>`submodule`

```sml
val submodule : ('a, 'i) t * ('a, 'i) pseudo_mat -> ('a, 'i) t
```

`submodule (m, pm)` constructs the submodule of `m` spanned by pseudomatrix `pm`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if any generator lies outside `m`.

**Equivalents** Magma V2.30 H61 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus).

### <a name="val-issubmodule"></a>`isSubmodule`

```sml
val isSubmodule : ('a, 'i) t * ('a, 'i) t -> bool
```

`isSubmodule (sub, m)` returns `true` iff `sub` is a submodule of `m` with the same relation lattice.

### <a name="val-sum"></a>`sum`

```sml
val sum : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) t
```

`sum (m1, m2)` computes the submodule sum `m1 + m2` inside a common ambient quotient.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if ambient quotients differ.

**Equivalents** Magma V2.30 H61 `+`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) t
```

`intersect (m1, m2)` computes the exact submodule intersection `m1 cap m2` via block pseudomatrix row HNF.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if ambient quotients differ.

**Equivalents** Magma V2.30 H61 `meet`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : ('a, 'i) t * ('a, 'i) t -> {quot : ('a, 'i) t, projection : ('a, 'i) mod_hom}
```

`quotient (m, sub)` constructs `m / sub` together with the canonical projection homomorphism.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a submodule of `m`.

**Equivalents** Magma V2.30 H61 `quo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `('a, 'i) t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `('a, 'i) mod_hom` |  |

## Module homomorphisms and Hom\_R(M\_1, M\_2)

### <a name="val-homfrommatrix"></a>`homFromMatrix`

```sml
val homFromMatrix : ('a, 'i) t * ('a, 'i) t * 'a vector vector -> ('a, 'i) mod_hom
```

`homFromMatrix (src, dst, mat)` builds an `R`\-module homomorphism acting by right multiplication `v |-> v * mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `mat` does not map `src` into `dst` preserving relations.

**Equivalents** Magma V2.30 H61 `hom`.

### <a name="val-applyhom"></a>`applyHom`

```sml
val applyHom : ('a, 'i) mod_hom * 'a vector -> 'a vector
```

`applyHom (h, v)` applies module homomorphism `h` to element `v` of its domain.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v` does not belong to the domain of `h`.

### <a name="val-composehom"></a>`composeHom`

```sml
val composeHom : ('a, 'i) mod_hom * ('a, 'i) mod_hom -> ('a, 'i) mod_hom
```

`composeHom (h1, h2)` returns the diagrammatic composite `v |-> h2 (h1 v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if codomain of `h1` differs from domain of `h2`.

### <a name="val-tomathhom"></a>`toMathHom`

```sml
val toMathHom : ('a, 'i) mod_hom -> ('a vector, 'a vector) MathMap.hom
```

`toMathHom h` lifts [`mod_hom`](#type-mod_hom) `h` into a first-class `ModuleHom` [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-kernel"></a>`kernel`

```sml
val kernel : ('a, 'i) mod_hom -> ('a, 'i) t
```

`kernel h` computes the exact kernel submodule `ker(h) <= domain(h)`.

**Equivalents** Magma V2.30 H61 `Kernel`.

### <a name="val-image"></a>`image`

```sml
val image : ('a, 'i) mod_hom -> ('a, 'i) t
```

`image h` computes the exact image submodule `im(h) <= codomain(h)`.

**Equivalents** Magma V2.30 H61 `Image`.

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) hom_module
```

`homSpace (m1, m2)` computes `Hom_R(m1, m2)` via ascending Smith decompositions of `m1` and `m2`.

**Equivalents** Magma V2.30 H61 `Hom`.

---

<sub>Generated by runedoc from lib/math/nf/mod\_ded\_sig.sml; do not edit.</sub>
