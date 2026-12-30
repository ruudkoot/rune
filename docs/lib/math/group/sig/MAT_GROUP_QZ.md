# signature MAT_GROUP_QZ

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MAT_GROUP_QZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_qz\_sig.sml](../../../../../lib/math/group/mat_group_qz_sig.sml) |

## Synopsis

```sml
signature MAT_GROUP_QZ
structure MatGroupQZ :> MAT_GROUP_QZ where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MatGroupQZ`](../str/MatGroupQZ.md) | Matrix groups over `Q` and `Z` (`H69`): Minkowski finiteness and exact orders, Reynolds-averaged positive-definite invariant Gram forms, symmetric invariant form bases, integral conjugates, Bravais groups via `Lattice.qfAuto`, and Kirschmer-Souvignier / Plesken-Souvignier `GL(n, Z)` &amp; `GL(n, Q)` conjugacy, normalizers, centralizers, and faithful permutation reps. | [lib/math/group/mat\_group\_qz.sml](../../../../../lib/math/group/mat_group_qz.sml) |

Matrix groups over `Q` and `Z` (`H69`): invariant Gram forms, Bravais
groups, and `GL(n, Z)` / `GL(n, Q)` conjugacy and normalizers.

Computes Reynolds-averaged positive-definite invariant Gram matrices,
integral conjugates into `GL(n, Z)`, Bravais groups via [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto),
and Kirschmer-Souvignier `GL(n, Z)` conjugacy and normalizers via [`Lattice.qfIsom`](../../linalg/sig/LATTICE.md#val-qfisom).

**Equivalents** Magma V2.30 `H69` (`Matrix Groups over Q and Z`),
`PositiveDefiniteForm`, `InvariantForms`, `IntegralGroup`, `BravaisGroup`,
`IsGLZConjugate`, `IsGLQConjugate`, `NormalizerGLZ`, `CentralizerGLZ`;
GAP 4.12.1 `BravaisGroup`, `NormalizerInGLnZ`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Invariant positive-definite forms, finiteness, and Bravais groups](#invariant-positive-definite-forms-finiteness-and-bravais-groups) &middot;
[GL(n, Z) / GL(n, Q) conjugacy, normalizer, centralizer, and perm rep](#gln-z--gln-q-conjugacy-normalizer-centralizer-and-perm-rep)

## Interface

<pre>
signature MAT_GROUP_QZ =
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
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-int_mat_group">int_mat_group</a>
  type <a href="#type-rat_mat_group">rat_mat_group</a>
  val <a href="#val-fromintgens">fromIntGens</a> : int * IntMat.t list -&gt; int_mat_group
  val <a href="#val-fromratgens">fromRatGens</a> : int * RatMat.t list -&gt; rat_mat_group
  val <a href="#val-degreeint">degreeInt</a> : int_mat_group -&gt; int
  val <a href="#val-degreerat">degreeRat</a> : rat_mat_group -&gt; int
  val <a href="#val-generatorsint">generatorsInt</a> : int_mat_group -&gt; IntMat.t list
  val <a href="#val-generatorsrat">generatorsRat</a> : rat_mat_group -&gt; RatMat.t list
  val <a href="#val-invariantgramint">invariantGramInt</a> : budget -&gt; int_mat_group -&gt; IntMat.t option
  val <a href="#val-invariantgramrat">invariantGramRat</a> : budget -&gt; rat_mat_group -&gt; IntMat.t option
  val <a href="#val-invariantformsbasis">invariantFormsBasis</a> : budget -&gt; int_mat_group -&gt; IntMat.t list
  val <a href="#val-integralconjugate">integralConjugate</a> : budget -&gt; rat_mat_group -&gt; {<a href="#fld-integralconjugate.intgroup">intGroup</a> : int_mat_group, <a href="#fld-integralconjugate.conjmat">conjMat</a> : RatMat.t} option
  val <a href="#val-isfiniteint">isFiniteInt</a> : budget -&gt; int_mat_group -&gt; bool
  val <a href="#val-orderint">orderInt</a> : budget -&gt; int_mat_group -&gt; IntInf.int option
  val <a href="#val-orderrat">orderRat</a> : budget -&gt; rat_mat_group -&gt; IntInf.int option
  val <a href="#val-bravaisgroup">bravaisGroup</a> : budget -&gt; int_mat_group -&gt; int_mat_group
  val <a href="#val-isconjugateglz">isConjugateGLZ</a> : budget -&gt; int_mat_group * int_mat_group -&gt; IntMat.t option
  val <a href="#val-isconjugateglq">isConjugateGLQ</a> : budget -&gt; rat_mat_group * rat_mat_group -&gt; RatMat.t option
  val <a href="#val-normalizerglz">normalizerGLZ</a> : budget -&gt; int_mat_group -&gt; int_mat_group
  val <a href="#val-centralizerglz">centralizerGLZ</a> : budget -&gt; int_mat_group -&gt; int_mat_group
  val <a href="#val-topermgroupint">toPermGroupInt</a> : budget -&gt; int_mat_group -&gt; {<a href="#fld-topermgroupint.group">group</a> : perm_group, <a href="#fld-topermgroupint.iso">iso</a> : (IntMat.t, Perm.t) MathMap.iso} option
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

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-int_mat_group"></a>`int_mat_group`

```sml
type int_mat_group
```

Matrix group generated by unimodular integer matrices in `GL(n, Z)`.

### <a name="type-rat_mat_group"></a>`rat_mat_group`

```sml
type rat_mat_group
```

Matrix group generated by invertible rational matrices in `GL(n, Q)`.

## Construction and inspection

### <a name="val-fromintgens"></a>`fromIntGens`

```sml
val fromIntGens : int * IntMat.t list -> int_mat_group
```

`fromIntGens (deg, gens)` validates unimodular `det = +/- 1` generators in `GL(deg, Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any matrix has wrong size or `|det| <> 1`.

### <a name="val-fromratgens"></a>`fromRatGens`

```sml
val fromRatGens : int * RatMat.t list -> rat_mat_group
```

`fromRatGens (deg, gens)` validates invertible generators in `GL(deg, Q)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if any matrix is singular or wrong size.

### <a name="val-degreeint"></a>`degreeInt`

```sml
val degreeInt : int_mat_group -> int
```

`degreeInt g` returns the dimension `n` of `g <= GL(n, Z)`.

### <a name="val-degreerat"></a>`degreeRat`

```sml
val degreeRat : rat_mat_group -> int
```

`degreeRat g` returns the dimension `n` of `g <= GL(n, Q)`.

### <a name="val-generatorsint"></a>`generatorsInt`

```sml
val generatorsInt : int_mat_group -> IntMat.t list
```

`generatorsInt g` returns the unimodular generating matrices of `g`.

### <a name="val-generatorsrat"></a>`generatorsRat`

```sml
val generatorsRat : rat_mat_group -> RatMat.t list
```

`generatorsRat g` returns the rational generating matrices of `g`.

## Invariant positive-definite forms, finiteness, and Bravais groups

### <a name="val-invariantgramint"></a>`invariantGramInt`

```sml
val invariantGramInt : budget -> int_mat_group -> IntMat.t option
```

`invariantGramInt bdg g` computes a positive-definite `g`\-invariant Gram matrix `G` (`x * G * x^T = G`), or `NONE` if infinite.

**Equivalents** Magma V2.30 `PositiveDefiniteForm`.

### <a name="val-invariantgramrat"></a>`invariantGramRat`

```sml
val invariantGramRat : budget -> rat_mat_group -> IntMat.t option
```

`invariantGramRat bdg g` computes a positive-definite invariant Gram matrix for finite `g <= GL(n, Q)`, or `NONE` if infinite.

### <a name="val-invariantformsbasis"></a>`invariantFormsBasis`

```sml
val invariantFormsBasis : budget -> int_mat_group -> IntMat.t list
```

`invariantFormsBasis bdg g` returns a Z-basis of all symmetric `g`\-invariant bilinear forms.

**Equivalents** Magma V2.30 `SymmetricForms`.

### <a name="val-integralconjugate"></a>`integralConjugate`

```sml
val integralConjugate : budget -> rat_mat_group -> {intGroup : int_mat_group, conjMat : RatMat.t} option
```

`integralConjugate bdg g` conjugates finite `g <= GL(n, Q)` into `GL(n, Z)` via a `g`\-invariant lattice.

**Equivalents** Magma V2.30 `IntegralGroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integralconjugate.intgroup"></a>`intGroup` | `int_mat_group` |  |
| <a name="fld-integralconjugate.conjmat"></a>`conjMat` | `RatMat.t` |  |

### <a name="val-isfiniteint"></a>`isFiniteInt`

```sml
val isFiniteInt : budget -> int_mat_group -> bool
```

`isFiniteInt bdg g` returns `true` iff `g <= GL(n, Z)` is finite.

### <a name="val-orderint"></a>`orderInt`

```sml
val orderInt : budget -> int_mat_group -> IntInf.int option
```

`orderInt bdg g` returns `SOME |g|` if finite, or `NONE` if infinite.

### <a name="val-orderrat"></a>`orderRat`

```sml
val orderRat : budget -> rat_mat_group -> IntInf.int option
```

`orderRat bdg g` returns `SOME |g|` if finite, or `NONE` if infinite.

### <a name="val-bravaisgroup"></a>`bravaisGroup`

```sml
val bravaisGroup : budget -> int_mat_group -> int_mat_group
```

`bravaisGroup bdg g` computes the Bravais group of finite `g <= GL(n, Z)` via [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma V2.30 `BravaisGroup`.

## GL(n, Z) / GL(n, Q) conjugacy, normalizer, centralizer, and perm rep

### <a name="val-isconjugateglz"></a>`isConjugateGLZ`

```sml
val isConjugateGLZ : budget -> int_mat_group * int_mat_group -> IntMat.t option
```

`isConjugateGLZ bdg (g1, g2)` finds `U in GL(n, Z)` with `U^-1 * g1 * U = g2` via [`Lattice.qfIsom`](../../linalg/sig/LATTICE.md#val-qfisom), or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either group is infinite.

**Equivalents** Magma V2.30 `IsGLZConjugate`.

### <a name="val-isconjugateglq"></a>`isConjugateGLQ`

```sml
val isConjugateGLQ : budget -> rat_mat_group * rat_mat_group -> RatMat.t option
```

`isConjugateGLQ bdg (g1, g2)` finds `P in GL(n, Q)` with `P^-1 * g1 * P = g2`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either group is infinite.

**Equivalents** Magma V2.30 `IsGLQConjugate`.

### <a name="val-normalizerglz"></a>`normalizerGLZ`

```sml
val normalizerGLZ : budget -> int_mat_group -> int_mat_group
```

`normalizerGLZ bdg g` computes `N_{GL(n, Z)}(g)` for finite `g <= GL(n, Z)` (Kirschmer-Souvignier).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma V2.30 `NormalizerGLZ`.

### <a name="val-centralizerglz"></a>`centralizerGLZ`

```sml
val centralizerGLZ : budget -> int_mat_group -> int_mat_group
```

`centralizerGLZ bdg g` computes `C_{GL(n, Z)}(g)` for finite `g <= GL(n, Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma V2.30 `CentralizerGLZ`.

### <a name="val-topermgroupint"></a>`toPermGroupInt`

```sml
val toPermGroupInt : budget -> int_mat_group -> {group : perm_group, iso : (IntMat.t, Perm.t) MathMap.iso} option
```

`toPermGroupInt bdg g` constructs a faithful permutation representation of finite `g <= GL(n, Z)` on short vectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topermgroupint.group"></a>`group` | `perm_group` |  |
| <a name="fld-topermgroupint.iso"></a>`iso` | `(IntMat.t, Perm.t) MathMap.iso` |  |

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_qz\_sig.sml; do not edit.</sub>
