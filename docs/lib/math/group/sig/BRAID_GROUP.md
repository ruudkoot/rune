# signature BRAID_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **BRAID_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/group/braid\_group\_sig.sml](../../../../../lib/math/group/braid_group_sig.sml) |

## Synopsis

```sml
signature BRAID_GROUP
structure BraidGroup :> BRAID_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BraidGroup`](../str/BraidGroup.md) | Artin braid groups `B_n` (Magma V2.30 Chapter `H82`) with Artin and Birman-Ko-Lee (BKL) dual Garside normal forms, Elrifai-Morton / Gebhardt ultra-summit conjugacy and centralizers, and Burau / Lawrence-Krammer representations. | [lib/math/group/braid\_group.sml](../../../../../lib/math/group/braid_group.sml) |

Artin braid groups `B_n` (`H82`) with Artin and BKL Garside normal forms,
ultra-summit conjugacy, and Burau / Lawrence-Krammer representations.

Supports left and right greedy normal forms (`CFP`), exact word problem,
Elrifai-Morton / Gebhardt ultra-summit conjugacy and centralizers, and
matrix representations over Laurent rings and arbitrary [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

**Equivalents** Magma V2.30 `H82` (`Braid Groups`), [`BraidGroup`](../str/BraidGroup.md), `CFP`,
`LeftNormalForm`, `RightNormalForm`, `FundamentalElement`, `Infimum`,
`Supremum`, `CanonicalLength`, `Cycle`, `Decycle`, `UltraSummitSet`,
`IsConjugate`, `Centralizer`, `InducedPermutation`, `BurauRepresentation`,
`LawrenceKrammerRepresentation`.

## Contents

[Types](#types) &middot;
[Construction and normal forms](#construction-and-normal-forms) &middot;
[Braid arithmetic and permutation projection](#braid-arithmetic-and-permutation-projection) &middot;
[Ultra-summit conjugacy and centralizer (Elrifai-Morton / Gebhardt)](#ultra-summit-conjugacy-and-centralizer-elrifai-morton--gebhardt) &middot;
[Burau and Lawrence-Krammer matrix representations](#burau-and-lawrence-krammer-matrix-representations)

## Interface

<pre>
signature BRAID_GROUP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  datatype <a href="#type-presentation">presentation</a> =
      <a href="#con-artin">Artin</a>
    | <a href="#con-bkl">Bkl</a>
  type <a href="#type-t">t</a>
  eqtype <a href="#type-braid">braid</a>
  type <a href="#type-garside_nf">garside_nf</a> = {
    <a href="#fld-garside_nf.infimum">infimum</a> : int,
    <a href="#fld-garside_nf.factors">factors</a> : Perm.t list
  }
  type <a href="#type-laurent_poly">laurent_poly</a> = (int * IntInf.int) list
  type <a href="#type-laurent2_poly">laurent2_poly</a> = (int * int * IntInf.int) list
  val <a href="#val-make">make</a> : int * presentation -&gt; t
  val <a href="#val-strands">strands</a> : t -&gt; int
  val <a href="#val-presentationkind">presentationKind</a> : t -&gt; presentation
  val <a href="#val-identity">identity</a> : t -&gt; braid
  val <a href="#val-fundamentalelement">fundamentalElement</a> : t -&gt; braid
  val <a href="#val-artingenerator">artinGenerator</a> : t * int -&gt; braid
  val <a href="#val-artingenerators">artinGenerators</a> : t -&gt; braid list
  val <a href="#val-bklgenerator">bklGenerator</a> : t * int * int -&gt; braid
  val <a href="#val-fromartinword">fromArtinWord</a> : t * int vector -&gt; braid
  val <a href="#val-toartinword">toArtinWord</a> : t * braid -&gt; int vector
  val <a href="#val-leftnormalform">leftNormalForm</a> : t * braid -&gt; garside_nf
  val <a href="#val-rightnormalform">rightNormalForm</a> : t * braid -&gt; garside_nf
  val <a href="#val-infimum">infimum</a> : t * braid -&gt; int
  val <a href="#val-supremum">supremum</a> : t * braid -&gt; int
  val <a href="#val-canonicallength">canonicalLength</a> : t * braid -&gt; int
  val <a href="#val-mul">mul</a> : t * braid * braid -&gt; braid
  val <a href="#val-inv">inv</a> : t * braid -&gt; braid
  val <a href="#val-pow">pow</a> : t * braid * IntInf.int -&gt; braid
  val <a href="#val-conjugate">conjugate</a> : t * braid * braid -&gt; braid
  val <a href="#val-commutator">commutator</a> : t * braid * braid -&gt; braid
  val <a href="#val-inducedperm">inducedPerm</a> : t * braid -&gt; Perm.t
  val <a href="#val-ispure">isPure</a> : t * braid -&gt; bool
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; braid RingCtx.group_ctx
  val <a href="#val-cycling">cycling</a> : t * braid -&gt; braid * braid
  val <a href="#val-decycling">decycling</a> : t * braid -&gt; braid * braid
  val <a href="#val-ultrasummitset">ultraSummitSet</a> : budget -&gt; t * braid -&gt; (braid list, int) MathError.decision
  val <a href="#val-isconjugate">isConjugate</a> : budget -&gt; t * braid * braid -&gt; (braid option, int) MathError.decision
  val <a href="#val-centralizer">centralizer</a> : budget -&gt; t * braid -&gt; (braid list, int) MathError.decision
  val <a href="#val-buraulaurent">burauLaurent</a> : {<a href="#fld-buraulaurent.reduced">reduced</a> : bool} -&gt; t * braid -&gt; laurent_poly MatCtx.mat
  val <a href="#val-burauat">burauAt</a> : {<a href="#fld-burauat.reduced">reduced</a> : bool} -&gt; 'a RingCtx.ring_ctx -&gt; t * braid * 'a -&gt; 'a MatCtx.mat
  val <a href="#val-lawrencekrammerlaurent">lawrenceKrammerLaurent</a> : t * braid -&gt; laurent2_poly MatCtx.mat
  val <a href="#val-lawrencekrammerat">lawrenceKrammerAt</a> : 'a RingCtx.ring_ctx -&gt; t * braid * 'a * 'a -&gt; 'a MatCtx.mat
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-presentation"></a>`presentation`

```sml
datatype presentation =
    Artin
  | Bkl
```

Choice of Garside presentation for `B_n`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-artin"></a>`Artin` |  | Classic Artin presentation with `n - 1` generators `sigma_1, ..., sigma_{n-1}` and half-twist `Delta`. |
| <a name="con-bkl"></a>`Bkl` |  | Birman-Ko-Lee dual presentation with band generators `a_{i,j}` and `delta`. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable braid group parent `B_n` on `n >= 2` strands.

### <a name="type-braid"></a>`braid`

```sml
eqtype braid
```

Immutable braid element stored in canonical left-greedy Garside normal form.

### <a name="type-garside_nf"></a>`garside_nf`

```sml
type garside_nf = {
  infimum : int,
  factors : Perm.t list
}
```

Canonical Garside normal form `Delta^infimum * p_1 * ... * p_k` (canonical simple factors as permutations).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-garside_nf.infimum"></a>`infimum` | `int` |  |
| <a name="fld-garside_nf.factors"></a>`factors` | `Perm.t list` |  |

### <a name="type-laurent_poly"></a>`laurent_poly`

```sml
type laurent_poly = (int * IntInf.int) list
```

Sparse Laurent polynomial in `Z[t, t^-1]` as strictly ascending `(exponent, nonzeroCoeff)` pairs.

### <a name="type-laurent2_poly"></a>`laurent2_poly`

```sml
type laurent2_poly = (int * int * IntInf.int) list
```

Sparse bivariate Laurent polynomial in `Z[q, q^-1, t, t^-1]` as sorted `(qExp, tExp, nonzeroCoeff)` triples.

## Construction and normal forms

### <a name="val-make"></a>`make`

```sml
val make : int * presentation -> t
```

`make (n, pres)` creates the braid group `B_n` (`n >= 2`) using presentation `pres`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 2`.

**Equivalents** Magma V2.30 `BraidGroup(n)`.

### <a name="val-strands"></a>`strands`

```sml
val strands : t -> int
```

`strands g` returns the strand count `n`.

### <a name="val-presentationkind"></a>`presentationKind`

```sml
val presentationKind : t -> presentation
```

`presentationKind g` returns [`Artin`](#con-artin) or [`Bkl`](#con-bkl).

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> braid
```

`identity g` returns the trivial braid in `g`.

### <a name="val-fundamentalelement"></a>`fundamentalElement`

```sml
val fundamentalElement : t -> braid
```

`fundamentalElement g` returns the Garside element `Delta` (Artin) or `delta` (BKL) of `g`.

**Equivalents** Magma V2.30 `FundamentalElement`.

### <a name="val-artingenerator"></a>`artinGenerator`

```sml
val artinGenerator : t * int -> braid
```

`artinGenerator (g, i)` returns the standard generator `sigma_i` (`1 <= i < strands g`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 1` or `i >= strands g`.

### <a name="val-artingenerators"></a>`artinGenerators`

```sml
val artinGenerators : t -> braid list
```

`artinGenerators g` returns `[sigma_1, ..., sigma_{n-1}]`.

### <a name="val-bklgenerator"></a>`bklGenerator`

```sml
val bklGenerator : t * int * int -> braid
```

`bklGenerator (g, i, j)` returns the BKL band generator `a_{i,j}` (`1 <= i < j <= strands g`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 1`, `j <= i`, or `j > strands g`.

### <a name="val-fromartinword"></a>`fromArtinWord`

```sml
val fromArtinWord : t * int vector -> braid
```

`fromArtinWord (g, word)` constructs a braid from signed 1-based Artin generator word `word`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is `0` or `|entry| >= strands g`.

### <a name="val-toartinword"></a>`toArtinWord`

```sml
val toArtinWord : t * braid -> int vector
```

`toArtinWord (g, b)` returns a signed 1-based Artin generator word representing `b`.

### <a name="val-leftnormalform"></a>`leftNormalForm`

```sml
val leftNormalForm : t * braid -> garside_nf
```

`leftNormalForm (g, b)` extracts the canonical left-greedy Garside normal form of `b`.

**Equivalents** Magma V2.30 `CFP`, `LeftNormalForm`.

### <a name="val-rightnormalform"></a>`rightNormalForm`

```sml
val rightNormalForm : t * braid -> garside_nf
```

`rightNormalForm (g, b)` extracts the canonical right-greedy Garside normal form of `b`.

**Equivalents** Magma V2.30 `RightNormalForm`.

### <a name="val-infimum"></a>`infimum`

```sml
val infimum : t * braid -> int
```

`infimum (g, b)` returns the Garside infimum `inf(b)`.

**Equivalents** Magma V2.30 `Infimum`.

### <a name="val-supremum"></a>`supremum`

```sml
val supremum : t * braid -> int
```

`supremum (g, b)` returns the Garside supremum `sup(b) = inf(b) + canonicalLength(b)`.

**Equivalents** Magma V2.30 `Supremum`.

### <a name="val-canonicallength"></a>`canonicalLength`

```sml
val canonicalLength : t * braid -> int
```

`canonicalLength (g, b)` returns the number of canonical simple factors `sup(b) - inf(b)`.

**Equivalents** Magma V2.30 `CanonicalLength`.

## Braid arithmetic and permutation projection

### <a name="val-mul"></a>`mul`

```sml
val mul : t * braid * braid -> braid
```

`mul (g, a, b)` multiplies braids `a * b` in `g`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * braid -> braid
```

`inv (g, a)` computes `a^-1` in `g`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * braid * IntInf.int -> braid
```

`pow (g, a, k)` computes `a^k` in `g`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : t * braid * braid -> braid
```

`conjugate (g, a, b)` computes `b^-1 * a * b` in `g`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : t * braid * braid -> braid
```

`commutator (g, a, b)` computes `a^-1 * b^-1 * a * b` in `g`.

### <a name="val-inducedperm"></a>`inducedPerm`

```sml
val inducedPerm : t * braid -> Perm.t
```

`inducedPerm (g, b)` computes the natural projection of `b` into the symmetric group `S_n`.

**Equivalents** Magma V2.30 `InducedPermutation`.

### <a name="val-ispure"></a>`isPure`

```sml
val isPure : t * braid -> bool
```

`isPure (g, b)` returns `true` iff `inducedPerm (g, b)` is the identity permutation.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> braid RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

## Ultra-summit conjugacy and centralizer (Elrifai-Morton / Gebhardt)

### <a name="val-cycling"></a>`cycling`

```sml
val cycling : t * braid -> braid * braid
```

`cycling (g, b)` performs one Garside cycling step returning `(cycled, conjugator)`.

**Equivalents** Magma V2.30 `Cycle`.

### <a name="val-decycling"></a>`decycling`

```sml
val decycling : t * braid -> braid * braid
```

`decycling (g, b)` performs one Garside decycling step returning `(decycled, conjugator)`.

**Equivalents** Magma V2.30 `Decycle`.

### <a name="val-ultrasummitset"></a>`ultraSummitSet`

```sml
val ultraSummitSet : budget -> t * braid -> (braid list, int) MathError.decision
```

`ultraSummitSet bdg (g, b)` computes Gebhardt's ultra-summit set of `b` within `bdg`.

**Equivalents** Magma V2.30 `UltraSummitSet`.

### <a name="val-isconjugate"></a>`isConjugate`

```sml
val isConjugate : budget -> t * braid * braid -> (braid option, int) MathError.decision
```

`isConjugate bdg (g, u, v)` solves the conjugacy search problem returning `Decided (SOME c)` with `c^-1 * u * c = v`, `Decided NONE`, or `Undetermined`.

**Equivalents** Magma V2.30 `IsConjugate` on `GrpBrd`.

### <a name="val-centralizer"></a>`centralizer`

```sml
val centralizer : budget -> t * braid -> (braid list, int) MathError.decision
```

`centralizer bdg (g, b)` computes a generating set of `C_{B_n}(b)` from the ultra-summit graph.

**Equivalents** Magma V2.30 `Centralizer` on `GrpBrd`.

## Burau and Lawrence-Krammer matrix representations

### <a name="val-buraulaurent"></a>`burauLaurent`

```sml
val burauLaurent : {reduced : bool} -> t * braid -> laurent_poly MatCtx.mat
```

`burauLaurent {reduced} (g, b)` evaluates the unreduced (`n x n`) or reduced (`(n-1) x (n-1)`) Burau matrix over `Z[t, t^-1]`.

**Equivalents** Magma V2.30 `BurauRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buraulaurent.reduced"></a>`reduced` | `bool` |  |

### <a name="val-burauat"></a>`burauAt`

```sml
val burauAt : {reduced : bool} -> 'a RingCtx.ring_ctx -> t * braid * 'a -> 'a MatCtx.mat
```

`burauAt {reduced} ctx (g, b, tVal)` evaluates the Burau representation specialized at unit `tVal` in `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `tVal` is not invertible in `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-burauat.reduced"></a>`reduced` | `bool` |  |

### <a name="val-lawrencekrammerlaurent"></a>`lawrenceKrammerLaurent`

```sml
val lawrenceKrammerLaurent : t * braid -> laurent2_poly MatCtx.mat
```

`lawrenceKrammerLaurent (g, b)` evaluates the faithful Lawrence-Krammer matrix over `Z[q^+-1, t^+-1]`.

**Equivalents** Magma V2.30 `LawrenceKrammerRepresentation`.

### <a name="val-lawrencekrammerat"></a>`lawrenceKrammerAt`

```sml
val lawrenceKrammerAt : 'a RingCtx.ring_ctx -> t * braid * 'a * 'a -> 'a MatCtx.mat
```

`lawrenceKrammerAt ctx (g, b, qVal, tVal)` evaluates Lawrence-Krammer specialized at units `(qVal, tVal)` in `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `qVal` or `tVal` is not invertible in `ctx`.

---

<sub>Generated by runedoc from lib/math/group/braid\_group\_sig.sml; do not edit.</sub>
