# signature P_MODULE

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **P_MODULE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/pmodule\_sig.sml](../../../../../lib/math/commalg/pmodule_sig.sml) |

## Synopsis

```sml
signature P_MODULE
structure PModule :> P_MODULE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PModule`](../str/PModule.md) |  | [lib/math/commalg/pmodule.sml](../../../../../lib/math/commalg/pmodule.sml) |

Graded and free modules over multivariate polynomial rings `P = K[x_1, ..., x_n]`
with TOP/POT monomial orders, module Groebner bases, Schreyer syzygies,
La Scala-Stillman minimal free resolutions, graded Betti tables, regularity,
projective dimension, Auslander-Buchsbaum depth, Hilbert series, `Hom`,
`Ext`, `Tor`, annihilators, and Fitting ideals.

**Equivalents** Magma `FreeModule`, `Submodule`, `QuotientModule`,
`SyzygyModule`, `MinimalFreeResolution`, `BettiTable`, `Regularity`,
`HomologicalDimension`, `Depth`, `Hom`, `Ext`, `Tor`, `Annihilator`,
`FittingIdeal`; Singular `syz`, `mres`, `betti`, `Ext`, `Tor`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Module Groebner bases, membership, and algebraic operations](#module-groebner-bases-membership-and-algebraic-operations) &middot;
[Syzygies, minimal free resolutions, Betti tables, and homological algebra](#syzygies-minimal-free-resolutions-betti-tables-and-homological-algebra)

## Interface

<pre>
signature P_MODULE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  datatype <a href="#type-module_order">module_order</a> =
      <a href="#con-top">TOP</a> of GroebnerCtx.mono_order
    | <a href="#con-pot">POT</a> of GroebnerCtx.mono_order
  type 'a <a href="#type-mod_elt">mod_elt</a> = 'a MPoly.mpoly vector
  type 'a <a href="#type-pmodule">pmodule</a>
  type <a href="#type-betti_table">betti_table</a> = {
    <a href="#fld-betti_table.minshift">minShift</a> : int,
    <a href="#fld-betti_table.maxshift">maxShift</a> : int,
    <a href="#fld-betti_table.maxhomdeg">maxHomDeg</a> : int,
    <a href="#fld-betti_table.entries">entries</a> : int vector vector
  }
  type 'a <a href="#type-free_resolution">free_resolution</a> = {
    <a href="#fld-free_resolution.ranks">ranks</a> : int vector,
    <a href="#fld-free_resolution.shifts">shifts</a> : int vector vector,
    <a href="#fld-free_resolution.differentials">differentials</a> : 'a MPoly.mpoly vector vector vector,
    <a href="#fld-free_resolution.betti">betti</a> : betti_table,
    <a href="#fld-free_resolution.isminimal">isMinimal</a> : bool
  }
  val <a href="#val-free">free</a> : 'a RingCtx.field_ctx * MPoly.ring_spec * module_order * int vector -&gt; 'a pmodule
  val <a href="#val-submodule">submodule</a> : 'a pmodule * 'a mod_elt list -&gt; 'a pmodule
  val <a href="#val-quotient">quotient</a> : 'a pmodule * 'a mod_elt list -&gt; 'a pmodule
  val <a href="#val-rank">rank</a> : 'a pmodule -&gt; int
  val <a href="#val-shifts">shifts</a> : 'a pmodule -&gt; int vector
  val <a href="#val-gens">gens</a> : 'a pmodule -&gt; 'a mod_elt list
  val <a href="#val-relations">relations</a> : 'a pmodule -&gt; 'a mod_elt list
  val <a href="#val-groebnerbasis">groebnerBasis</a> :
      budget -&gt; 'a pmodule
      -&gt; ('a pmodule * 'a mod_elt list, 'a mod_elt list) MathError.decision
  val <a href="#val-normalform">normalForm</a> :
      budget -&gt; 'a pmodule * 'a mod_elt
      -&gt; ('a mod_elt, 'a mod_elt list) MathError.decision
  val <a href="#val-ismember">isMember</a> : budget -&gt; 'a pmodule * 'a mod_elt -&gt; bool
  val <a href="#val-iszero">isZero</a> : budget -&gt; 'a pmodule -&gt; bool
  val <a href="#val-equal">equal</a> : budget -&gt; 'a pmodule * 'a pmodule -&gt; bool
  val <a href="#val-sum">sum</a> : 'a pmodule * 'a pmodule -&gt; 'a pmodule
  val <a href="#val-intersect">intersect</a> :
      budget -&gt; 'a pmodule * 'a pmodule
      -&gt; ('a pmodule, 'a mod_elt list) MathError.decision
  val <a href="#val-annihilator">annihilator</a> :
      budget -&gt; 'a pmodule
      -&gt; ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision
  val <a href="#val-fittingideal">fittingIdeal</a> :
      budget -&gt; 'a pmodule * int
      -&gt; ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision
  val <a href="#val-syzygymodule">syzygyModule</a> :
      budget -&gt; 'a pmodule
      -&gt; ('a pmodule, 'a mod_elt list) MathError.decision
  val <a href="#val-minimalfreeresolution">minimalFreeResolution</a> :
      budget -&gt; 'a pmodule
      -&gt; ('a free_resolution, 'a mod_elt list) MathError.decision
  val <a href="#val-verifyresolutionexact">verifyResolutionExact</a> : budget -&gt; 'a RingCtx.field_ctx * 'a free_resolution -&gt; bool
  val <a href="#val-bettitable">bettiTable</a> : budget -&gt; 'a pmodule -&gt; (betti_table, 'a mod_elt list) MathError.decision
  val <a href="#val-regularity">regularity</a> : budget -&gt; 'a pmodule -&gt; (int, 'a mod_elt list) MathError.decision
  val <a href="#val-projectivedimension">projectiveDimension</a> : budget -&gt; 'a pmodule -&gt; (int, 'a mod_elt list) MathError.decision
  val <a href="#val-depth">depth</a> : budget -&gt; 'a pmodule -&gt; (int, 'a mod_elt list) MathError.decision
  val <a href="#val-hilbertseries">hilbertSeries</a> :
      budget -&gt; 'a pmodule
      -&gt; ({<a href="#fld-hilbertseries.numerator">numerator</a> : IntPoly.t, <a href="#fld-hilbertseries.denominatorexp">denominatorExp</a> : int}, 'a mod_elt list) MathError.decision
  val <a href="#val-hommodule">homModule</a> :
      budget -&gt; 'a pmodule * 'a pmodule
      -&gt; ('a pmodule, 'a mod_elt list) MathError.decision
  val <a href="#val-extmodule">extModule</a> :
      budget -&gt; int * 'a pmodule * 'a pmodule
      -&gt; ('a pmodule, 'a mod_elt list) MathError.decision
  val <a href="#val-tormodule">torModule</a> :
      budget -&gt; int * 'a pmodule * 'a pmodule
      -&gt; ('a pmodule, 'a mod_elt list) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-module_order"></a>`module_order`

```sml
datatype module_order =
    TOP of GroebnerCtx.mono_order
  | POT of GroebnerCtx.mono_order
```

Module monomial ordering lifting a polynomial monomial order onto free-module components.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-top"></a>`TOP` | `GroebnerCtx.mono_order` | Term-over-position ordering. |
| <a name="con-pot"></a>`POT` | `GroebnerCtx.mono_order` | Position-over-term ordering. |

### <a name="type-mod_elt"></a>`mod_elt`

```sml
type 'a mod_elt = 'a MPoly.mpoly vector
```

Element of a rank-`r` free `P`\-module represented as a length-`r` polynomial vector.

### <a name="type-pmodule"></a>`pmodule`

```sml
type 'a pmodule
```

Immutable graded `P`\-module handle (free, embedded submodule, or quotient presentation `F / M`).

### <a name="type-betti_table"></a>`betti_table`

```sml
type betti_table = {
  minShift : int,
  maxShift : int,
  maxHomDeg : int,
  entries : int vector vector
}
```

Graded Betti table `entries[row][col] = beta_{col, col + row + minShift}` (Macaulay2 / Magma display).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betti_table.minshift"></a>`minShift` | `int` |  |
| <a name="fld-betti_table.maxshift"></a>`maxShift` | `int` |  |
| <a name="fld-betti_table.maxhomdeg"></a>`maxHomDeg` | `int` |  |
| <a name="fld-betti_table.entries"></a>`entries` | `int vector vector` |  |

### <a name="type-free_resolution"></a>`free_resolution`

```sml
type 'a free_resolution = {
  ranks : int vector,
  shifts : int vector vector,
  differentials : 'a MPoly.mpoly vector vector vector,
  betti : betti_table,
  isMinimal : bool
}
```

Free resolution `0 <- M <- F_0 <- F_1 <- ... <- F_p <- 0` with differential matrices over `P`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-free_resolution.ranks"></a>`ranks` | `int vector` |  |
| <a name="fld-free_resolution.shifts"></a>`shifts` | `int vector vector` |  |
| <a name="fld-free_resolution.differentials"></a>`differentials` | `'a MPoly.mpoly vector vector vector` |  |
| <a name="fld-free_resolution.betti"></a>`betti` | `betti_table` |  |
| <a name="fld-free_resolution.isminimal"></a>`isMinimal` | `bool` |  |

## Construction and inspection

### <a name="val-free"></a>`free`

```sml
val free : 'a RingCtx.field_ctx * MPoly.ring_spec * module_order * int vector -> 'a pmodule
```

`free (fctx, spec, order, shifts)` constructs the graded free `P`\-module of rank `length shifts` with component degree shifts `shifts`.

**Equivalents** Magma `FreeModule(P, shifts)`.

### <a name="val-submodule"></a>`submodule`

```sml
val submodule : 'a pmodule * 'a mod_elt list -> 'a pmodule
```

`submodule (ambient, gens)` constructs the `P`\-submodule generated by `gens` inside `ambient`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `RingMismatch` on invalid generators.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'a pmodule * 'a mod_elt list -> 'a pmodule
```

`quotient (ambient, rels)` constructs the quotient `P`\-module `ambient / <rels>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `RingMismatch` on invalid relations.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a pmodule -> int
```

`rank m` returns the ambient free rank of `m`.

### <a name="val-shifts"></a>`shifts`

```sml
val shifts : 'a pmodule -> int vector
```

`shifts m` returns the component grading shifts of `m`.

### <a name="val-gens"></a>`gens`

```sml
val gens : 'a pmodule -> 'a mod_elt list
```

`gens m` returns the generating vectors of `m`.

### <a name="val-relations"></a>`relations`

```sml
val relations : 'a pmodule -> 'a mod_elt list
```

`relations m` returns the defining relation vectors of `m` (empty for free/embedded modules).

## Module Groebner bases, membership, and algebraic operations

### <a name="val-groebnerbasis"></a>`groebnerBasis`

```sml
val groebnerBasis :
    budget -> 'a pmodule
    -> ('a pmodule * 'a mod_elt list, 'a mod_elt list) MathError.decision
```

`groebnerBasis bdg m` computes the reduced module Groebner basis of `m`.

### <a name="val-normalform"></a>`normalForm`

```sml
val normalForm :
    budget -> 'a pmodule * 'a mod_elt
    -> ('a mod_elt, 'a mod_elt list) MathError.decision
```

`normalForm bdg (m, v)` reduces vector `v` modulo the Groebner basis of `m`.

### <a name="val-ismember"></a>`isMember`

```sml
val isMember : budget -> 'a pmodule * 'a mod_elt -> bool
```

`isMember bdg (m, v)` tests whether `v` lies in submodule `m`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : budget -> 'a pmodule -> bool
```

`isZero bdg m` tests whether `m` is the zero module.

### <a name="val-equal"></a>`equal`

```sml
val equal : budget -> 'a pmodule * 'a pmodule -> bool
```

`equal bdg (m1, m2)` tests equality of submodules `m1` and `m2` in the same ambient free module.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'a pmodule * 'a pmodule -> 'a pmodule
```

`sum (m1, m2)` returns the submodule sum `m1 + m2`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect :
    budget -> 'a pmodule * 'a pmodule
    -> ('a pmodule, 'a mod_elt list) MathError.decision
```

`intersect bdg (m1, m2)` computes submodule intersection `m1 cap m2`.

### <a name="val-annihilator"></a>`annihilator`

```sml
val annihilator :
    budget -> 'a pmodule
    -> ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision
```

`annihilator bdg m` computes the annihilator ideal `Ann_P(m) = {f in P : f * m = 0}`.

**Equivalents** Magma `Annihilator`.

### <a name="val-fittingideal"></a>`fittingIdeal`

```sml
val fittingIdeal :
    budget -> 'a pmodule * int
    -> ('a MPoly.mpoly list, 'a mod_elt list) MathError.decision
```

`fittingIdeal bdg (m, k)` computes the `k`\-th Fitting ideal `Fitt_k(m)` generated by `(r - k)`\-minors of a presentation matrix of `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

**Equivalents** Magma `FittingIdeal`.

## Syzygies, minimal free resolutions, Betti tables, and homological algebra

### <a name="val-syzygymodule"></a>`syzygyModule`

```sml
val syzygyModule :
    budget -> 'a pmodule
    -> ('a pmodule, 'a mod_elt list) MathError.decision
```

`syzygyModule bdg m` computes a generating set of the first syzygy module `Syz(m)` via Schreyer's theorem.

**Equivalents** Magma `SyzygyModule`; Singular `syz`.

### <a name="val-minimalfreeresolution"></a>`minimalFreeResolution`

```sml
val minimalFreeResolution :
    budget -> 'a pmodule
    -> ('a free_resolution, 'a mod_elt list) MathError.decision
```

`minimalFreeResolution bdg m` computes the minimal graded free resolution of `m` (La Scala-Stillman / Schreyer minimization).

**Equivalents** Magma `MinimalFreeResolution`; Singular `mres`.

### <a name="val-verifyresolutionexact"></a>`verifyResolutionExact`

```sml
val verifyResolutionExact : budget -> 'a RingCtx.field_ctx * 'a free_resolution -> bool
```

`verifyResolutionExact bdg (fctx, res)` independently checks `d_{i} * d_{i+1} = 0` and exactness of `res`.

### <a name="val-bettitable"></a>`bettiTable`

```sml
val bettiTable : budget -> 'a pmodule -> (betti_table, 'a mod_elt list) MathError.decision
```

`bettiTable bdg m` computes the graded Betti table of `m`.

**Equivalents** Magma `BettiTable`; Singular `betti`.

### <a name="val-regularity"></a>`regularity`

```sml
val regularity : budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision
```

`regularity bdg m` computes the Castelnuovo-Mumford regularity of graded module `m`.

**Equivalents** Magma `Regularity`.

### <a name="val-projectivedimension"></a>`projectiveDimension`

```sml
val projectiveDimension : budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision
```

`projectiveDimension bdg m` returns the length of the minimal free resolution of `m`.

**Equivalents** Magma `HomologicalDimension`.

### <a name="val-depth"></a>`depth`

```sml
val depth : budget -> 'a pmodule -> (int, 'a mod_elt list) MathError.decision
```

`depth bdg m` computes the depth of graded module `m` via the Auslander-Buchsbaum formula.

**Equivalents** Magma `Depth`.

### <a name="val-hilbertseries"></a>`hilbertSeries`

```sml
val hilbertSeries :
    budget -> 'a pmodule
    -> ({numerator : IntPoly.t, denominatorExp : int}, 'a mod_elt list) MathError.decision
```

`hilbertSeries bdg m` computes the graded Hilbert numerator and denominator exponent of `m`.

**Equivalents** Magma `HilbertSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbertseries.numerator"></a>`numerator` | `IntPoly.t` |  |
| <a name="fld-hilbertseries.denominatorexp"></a>`denominatorExp` | `int` |  |

### <a name="val-hommodule"></a>`homModule`

```sml
val homModule :
    budget -> 'a pmodule * 'a pmodule
    -> ('a pmodule, 'a mod_elt list) MathError.decision
```

`homModule bdg (m, n)` computes a presentation of `Hom_P(m, n)`.

**Equivalents** Magma `Hom`.

### <a name="val-extmodule"></a>`extModule`

```sml
val extModule :
    budget -> int * 'a pmodule * 'a pmodule
    -> ('a pmodule, 'a mod_elt list) MathError.decision
```

`extModule bdg (k, m, n)` computes a presentation of `Ext^k_P(m, n)` (`k >= 0`).

**Equivalents** Magma `Ext`; Singular `Ext`.

### <a name="val-tormodule"></a>`torModule`

```sml
val torModule :
    budget -> int * 'a pmodule * 'a pmodule
    -> ('a pmodule, 'a mod_elt list) MathError.decision
```

`torModule bdg (k, m, n)` computes a presentation of `Tor_k^P(m, n)` (`k >= 0`).

**Equivalents** Magma `Tor`; Singular `Tor`.

---

<sub>Generated by runedoc from lib/math/commalg/pmodule\_sig.sml; do not edit.</sub>
