# signature MAGMA_GRP_BRD

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_BRD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_brd\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_brd_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_BRD
structure MagmaGrpBrd :> MAGMA_GRP_BRD where type grp = BraidGroup.t and type elt = BraidGroup.braid
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpBrd`](../str/MagmaGrpBrd.md) | Magma V2.30 typed braid group compatibility facade (`H82`), dispatching directly to [`BraidGroup`](#val-braidgroup). | [lib/compat/magma/group/magma\_grp\_brd.sml](../../../../../lib/compat/magma/group/magma_grp_brd.sml) |

Magma V2.30 typed braid group compatibility facade (`H82`).

Wraps [`BRAID_GROUP`](../../../math/group/sig/BRAID_GROUP.md) with Magma V2.30 intrinsic names for Artin and BKL
Garside normal forms, ultra-summit conjugacy, centralizers, and Burau /
Lawrence-Krammer matrix representations.

**Equivalents** Magma V2.30 `H82` (`Braid Groups`), [`BraidGroup`](#val-braidgroup), [`CFP`](#val-cfp),
`LeftNormalForm`, [`RightNormalForm`](#val-rightnormalform), [`FundamentalElement`](#val-fundamentalelement), [`Infimum`](#val-infimum),
[`Supremum`](#val-supremum), [`CanonicalLength`](#val-canonicallength), [`Cycle`](#val-cycle), [`Decycle`](#val-decycle), [`UltraSummitSet`](#val-ultrasummitset),
[`IsConjugate`](#val-isconjugate), [`Centralizer`](#val-centralizer), [`InducedPermutation`](#val-inducedpermutation), [`BurauRepresentation`](#val-buraurepresentation),
[`LawrenceKrammerRepresentation`](#val-lawrencekrammerrepresentation).

## Contents

[Types](#types) &middot;
[Construction and normal forms](#construction-and-normal-forms) &middot;
[Arithmetic, conjugacy, and representations](#arithmetic-conjugacy-and-representations)

## Interface

<pre>
signature MAGMA_GRP_BRD =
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
  type <a href="#type-grp">grp</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-garside_nf">garside_nf</a> = {
    <a href="#fld-garside_nf.infimum">infimum</a> : int,
    <a href="#fld-garside_nf.factors">factors</a> : Perm.t list
  }
  type <a href="#type-laurent_poly">laurent_poly</a> = (int * IntInf.int) list
  type <a href="#type-laurent2_poly">laurent2_poly</a> = (int * int * IntInf.int) list
  val <a href="#val-braidgroup">BraidGroup</a> : int -&gt; grp
  val <a href="#val-braidgroupbkl">BraidGroupBKL</a> : int -&gt; grp
  val <a href="#val-numberofstrings">NumberOfStrings</a> : grp -&gt; int
  val <a href="#val-id">Id</a> : grp -&gt; elt
  val <a href="#val-fundamentalelement">FundamentalElement</a> : grp -&gt; elt
  val <a href="#val-generators">Generators</a> : grp -&gt; elt list
  val <a href="#val-fromword">FromWord</a> : grp * int vector -&gt; elt
  val <a href="#val-word">Word</a> : grp * elt -&gt; int vector
  val <a href="#val-cfp">CFP</a> : grp * elt -&gt; garside_nf
  val <a href="#val-rightnormalform">RightNormalForm</a> : grp * elt -&gt; garside_nf
  val <a href="#val-infimum">Infimum</a> : grp * elt -&gt; int
  val <a href="#val-supremum">Supremum</a> : grp * elt -&gt; int
  val <a href="#val-canonicallength">CanonicalLength</a> : grp * elt -&gt; int
  val <a href="#val-mul">Mul</a> : grp * elt * elt -&gt; elt
  val <a href="#val-inv">Inv</a> : grp * elt -&gt; elt
  val <a href="#val-inducedpermutation">InducedPermutation</a> : grp * elt -&gt; Perm.t
  val <a href="#val-cycle">Cycle</a> : grp * elt -&gt; elt * elt
  val <a href="#val-decycle">Decycle</a> : grp * elt -&gt; elt * elt
  val <a href="#val-ultrasummitset">UltraSummitSet</a> : budget -&gt; grp * elt -&gt; (elt list, int) MathError.decision
  val <a href="#val-isconjugate">IsConjugate</a> : budget -&gt; grp * elt * elt -&gt; (elt option, int) MathError.decision
  val <a href="#val-centralizer">Centralizer</a> : budget -&gt; grp * elt -&gt; (elt list, int) MathError.decision
  val <a href="#val-buraurepresentation">BurauRepresentation</a> : {<a href="#fld-buraurepresentation.reduced">Reduced</a> : bool} -&gt; grp * elt -&gt; laurent_poly MatCtx.mat
  val <a href="#val-lawrencekrammerrepresentation">LawrenceKrammerRepresentation</a> : grp * elt -&gt; laurent2_poly MatCtx.mat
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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Braid group handle ([`BRAID_GROUP.t`](../../../math/group/sig/BRAID_GROUP.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Canonical braid element ([`BRAID_GROUP.braid`](../../../math/group/sig/BRAID_GROUP.md#type-braid), refined via `where type`).

### <a name="type-garside_nf"></a>`garside_nf`

```sml
type garside_nf = {
  infimum : int,
  factors : Perm.t list
}
```

Garside normal form matching [`BRAID_GROUP.garside_nf`](../../../math/group/sig/BRAID_GROUP.md#type-garside_nf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-garside_nf.infimum"></a>`infimum` | `int` |  |
| <a name="fld-garside_nf.factors"></a>`factors` | `Perm.t list` |  |

### <a name="type-laurent_poly"></a>`laurent_poly`

```sml
type laurent_poly = (int * IntInf.int) list
```

Sparse Laurent polynomial in `Z[t, t^-1]` matching [`BRAID_GROUP.laurent_poly`](../../../math/group/sig/BRAID_GROUP.md#type-laurent_poly).

### <a name="type-laurent2_poly"></a>`laurent2_poly`

```sml
type laurent2_poly = (int * int * IntInf.int) list
```

Sparse bivariate Laurent polynomial in `Z[q^+-1, t^+-1]` matching [`BRAID_GROUP.laurent2_poly`](../../../math/group/sig/BRAID_GROUP.md#type-laurent2_poly).

## Construction and normal forms

### <a name="val-braidgroup"></a>`BraidGroup`

```sml
val BraidGroup : int -> grp
```

`BraidGroup n` constructs `B_n` in the standard Artin presentation.

### <a name="val-braidgroupbkl"></a>`BraidGroupBKL`

```sml
val BraidGroupBKL : int -> grp
```

`BraidGroupBKL n` constructs `B_n` in the Birman-Ko-Lee dual presentation.

### <a name="val-numberofstrings"></a>`NumberOfStrings`

```sml
val NumberOfStrings : grp -> int
```

`NumberOfStrings g` returns strand count `n`.

### <a name="val-id"></a>`Id`

```sml
val Id : grp -> elt
```

`Id g` returns the identity braid in `g`.

### <a name="val-fundamentalelement"></a>`FundamentalElement`

```sml
val FundamentalElement : grp -> elt
```

`FundamentalElement g` returns the Garside fundamental element `Delta` (or `delta`).

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> elt list
```

`Generators g` returns the standard Artin generators `[sigma_1, ..., sigma_{n-1}]`.

### <a name="val-fromword"></a>`FromWord`

```sml
val FromWord : grp * int vector -> elt
```

`FromWord (g, w)` builds a braid from signed 1-based Artin word `w`.

### <a name="val-word"></a>`Word`

```sml
val Word : grp * elt -> int vector
```

`Word (g, b)` returns a signed 1-based Artin word representing `b`.

### <a name="val-cfp"></a>`CFP`

```sml
val CFP : grp * elt -> garside_nf
```

`CFP (g, b)` returns the canonical left-greedy Garside normal form of `b`.

### <a name="val-rightnormalform"></a>`RightNormalForm`

```sml
val RightNormalForm : grp * elt -> garside_nf
```

`RightNormalForm (g, b)` returns the canonical right-greedy Garside normal form of `b`.

### <a name="val-infimum"></a>`Infimum`

```sml
val Infimum : grp * elt -> int
```

`Infimum (g, b)` returns `inf(b)`.

### <a name="val-supremum"></a>`Supremum`

```sml
val Supremum : grp * elt -> int
```

`Supremum (g, b)` returns `sup(b)`.

### <a name="val-canonicallength"></a>`CanonicalLength`

```sml
val CanonicalLength : grp * elt -> int
```

`CanonicalLength (g, b)` returns `sup(b) - inf(b)`.

## Arithmetic, conjugacy, and representations

### <a name="val-mul"></a>`Mul`

```sml
val Mul : grp * elt * elt -> elt
```

`Mul (g, a, b)` multiplies braids `a * b`.

### <a name="val-inv"></a>`Inv`

```sml
val Inv : grp * elt -> elt
```

`Inv (g, a)` computes `a^-1`.

### <a name="val-inducedpermutation"></a>`InducedPermutation`

```sml
val InducedPermutation : grp * elt -> Perm.t
```

`InducedPermutation (g, b)` projects `b` to `S_n`.

### <a name="val-cycle"></a>`Cycle`

```sml
val Cycle : grp * elt -> elt * elt
```

`Cycle (g, b)` returns `(cycled, conjugator)` for one Garside cycling step.

### <a name="val-decycle"></a>`Decycle`

```sml
val Decycle : grp * elt -> elt * elt
```

`Decycle (g, b)` returns `(decycled, conjugator)` for one Garside decycling step.

### <a name="val-ultrasummitset"></a>`UltraSummitSet`

```sml
val UltraSummitSet : budget -> grp * elt -> (elt list, int) MathError.decision
```

`UltraSummitSet bdg (g, b)` computes Gebhardt's ultra-summit set within `bdg`.

### <a name="val-isconjugate"></a>`IsConjugate`

```sml
val IsConjugate : budget -> grp * elt * elt -> (elt option, int) MathError.decision
```

`IsConjugate bdg (g, u, v)` decides braid conjugacy returning `Decided (SOME c)` with `c^-1 * u * c = v`.

### <a name="val-centralizer"></a>`Centralizer`

```sml
val Centralizer : budget -> grp * elt -> (elt list, int) MathError.decision
```

`Centralizer bdg (g, b)` computes generators of `C_{B_n}(b)`.

### <a name="val-buraurepresentation"></a>`BurauRepresentation`

```sml
val BurauRepresentation : {Reduced : bool} -> grp * elt -> laurent_poly MatCtx.mat
```

`BurauRepresentation {Reduced} (g, b)` returns the Burau matrix over `Z[t, t^-1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buraurepresentation.reduced"></a>`Reduced` | `bool` |  |

### <a name="val-lawrencekrammerrepresentation"></a>`LawrenceKrammerRepresentation`

```sml
val LawrenceKrammerRepresentation : grp * elt -> laurent2_poly MatCtx.mat
```

`LawrenceKrammerRepresentation (g, b)` returns the Lawrence-Krammer matrix over `Z[q^+-1, t^+-1]`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_brd\_sig.sml; do not edit.</sub>
