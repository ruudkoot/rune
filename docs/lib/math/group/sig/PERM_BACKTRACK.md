# signature PERM_BACKTRACK

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **PERM_BACKTRACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/group/perm\_backtrack\_sig.sml](../../../../../lib/math/group/perm_backtrack_sig.sml) |

## Synopsis

```sml
signature PERM_BACKTRACK
structure PermBacktrack :> PERM_BACKTRACK where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PermBacktrack`](../str/PermBacktrack.md) | Leon partition-refinement backtrack search (`H65`) for permutation groups: set/partition stabilizers and transporters, element and subgroup centralizers, center, normalizers, intersections, element and subgroup conjugacy, double cosets, and Kantor/Butler-Cannon Sylow `p`\-subgroups. | [lib/math/group/perm\_backtrack.sml](../../../../../lib/math/group/perm_backtrack.sml) |

Leon partition-refinement backtrack search (`H65`) for permutation groups:
stabilizers, centralizers, normalizers, conjugacy, and Sylow subgroups.

Computes set and ordered-partition stabilizers and transporters, element and
subgroup centralizers, normalizers, intersections, conjugacy, double cosets,
and Sylow `p`\-subgroups via Kantor / Butler-Cannon reduction.

**Equivalents** Magma V2.30 `Stabilizer`, `Centralizer`, `Centre`,
`Normalizer`, `meet`, `IsConjugate`, `SylowSubgroup`, `DoubleCosetRepresentatives`;
GAP 4.12.1 `Stabilizer`, `Centralizer`, `Normalizer`, `Intersection`,
`RepresentativeAction`, `SylowSubgroup`.

## Contents

[Types](#types) &middot;
[Set and partition stabilizers and transporters](#set-and-partition-stabilizers-and-transporters) &middot;
[Centralizers, normalizers, intersection, conjugacy, double cosets, and Sylow](#centralizers-normalizers-intersection-conjugacy-double-cosets-and-sylow)

## Interface

<pre>
signature PERM_BACKTRACK =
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
  type <a href="#type-ordered_partition">ordered_partition</a> = int list list
  val <a href="#val-setstabilizer">setStabilizer</a> : budget -&gt; perm_group * int list -&gt; perm_group
  val <a href="#val-partitionstabilizer">partitionStabilizer</a> : budget -&gt; perm_group * ordered_partition -&gt; perm_group
  val <a href="#val-settransporter">setTransporter</a> : budget -&gt; perm_group * int list * int list -&gt; Perm.t option
  val <a href="#val-partitiontransporter">partitionTransporter</a> : budget -&gt; perm_group * ordered_partition * ordered_partition -&gt; Perm.t option
  val <a href="#val-centralizerelem">centralizerElem</a> : budget -&gt; perm_group * Perm.t -&gt; perm_group
  val <a href="#val-centralizersubgroup">centralizerSubgroup</a> : budget -&gt; perm_group * perm_group -&gt; perm_group
  val <a href="#val-center">center</a> : budget -&gt; perm_group -&gt; perm_group
  val <a href="#val-normalizer">normalizer</a> : budget -&gt; perm_group * perm_group -&gt; perm_group
  val <a href="#val-intersection">intersection</a> : budget -&gt; perm_group * perm_group -&gt; perm_group
  val <a href="#val-conjugatingelement">conjugatingElement</a> : budget -&gt; perm_group * Perm.t * Perm.t -&gt; Perm.t option
  val <a href="#val-isconjugate">isConjugate</a> : budget -&gt; perm_group * Perm.t * Perm.t -&gt; bool
  val <a href="#val-conjugatingsubgroup">conjugatingSubgroup</a> : budget -&gt; perm_group * perm_group * perm_group -&gt; Perm.t option
  val <a href="#val-isconjugatesubgroup">isConjugateSubgroup</a> : budget -&gt; perm_group * perm_group * perm_group -&gt; bool
  val <a href="#val-sylowsubgroup">sylowSubgroup</a> : budget -&gt; perm_group * IntInf.int -&gt; perm_group
  val <a href="#val-doublecosetreps">doubleCosetReps</a> : budget -&gt; perm_group * perm_group * perm_group -&gt; Perm.t list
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

### <a name="type-ordered_partition"></a>`ordered_partition`

```sml
type ordered_partition = int list list
```

Ordered partition of `{1, ..., n}` represented as disjoint nonempty sorted cell lists.

## Set and partition stabilizers and transporters

### <a name="val-setstabilizer"></a>`setStabilizer`

```sml
val setStabilizer : budget -> perm_group * int list -> perm_group
```

`setStabilizer bdg (g, pts)` computes the setwise stabilizer `{x in g : pts^x = pts}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any point in `pts` is out of range, or `Budget` on node overflow.

**Equivalents** Magma V2.30 `Stabilizer(G, S)`.

### <a name="val-partitionstabilizer"></a>`partitionStabilizer`

```sml
val partitionStabilizer : budget -> perm_group * ordered_partition -> perm_group
```

`partitionStabilizer bdg (g, part)` computes the ordered-partition stabilizer preserving every cell of `part`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `part` is not a valid partition of `{1, ..., n}`.

### <a name="val-settransporter"></a>`setTransporter`

```sml
val setTransporter : budget -> perm_group * int list * int list -> Perm.t option
```

`setTransporter bdg (g, s1, s2)` finds `x in g` with `s1^x = s2`, or `NONE`.

**Equivalents** Magma V2.30 `IsConjugate(G, S1, S2)`.

### <a name="val-partitiontransporter"></a>`partitionTransporter`

```sml
val partitionTransporter : budget -> perm_group * ordered_partition * ordered_partition -> Perm.t option
```

`partitionTransporter bdg (g, p1, p2)` finds `x in g` sending ordered partition `p1` to `p2`, or `NONE`.

## Centralizers, normalizers, intersection, conjugacy, double cosets, and Sylow

### <a name="val-centralizerelem"></a>`centralizerElem`

```sml
val centralizerElem : budget -> perm_group * Perm.t -> perm_group
```

`centralizerElem bdg (g, x)` computes `C_g(x) = {y in g : y^-1 * x * y = x}`.

**Equivalents** Magma V2.30 `Centralizer(G, x)`.

### <a name="val-centralizersubgroup"></a>`centralizerSubgroup`

```sml
val centralizerSubgroup : budget -> perm_group * perm_group -> perm_group
```

`centralizerSubgroup bdg (g, h)` computes `C_g(h)` for subgroup `h`.

**Equivalents** Magma V2.30 `Centralizer(G, H)`.

### <a name="val-center"></a>`center`

```sml
val center : budget -> perm_group -> perm_group
```

`center bdg g` computes the center `Z(g) = C_g(g)`.

**Equivalents** Magma V2.30 `Centre`, `Center`.

### <a name="val-normalizer"></a>`normalizer`

```sml
val normalizer : budget -> perm_group * perm_group -> perm_group
```

`normalizer bdg (g, h)` computes `N_g(h) = {x in g : x^-1 * h * x = h}`.

**Equivalents** Magma V2.30 `Normalizer(G, H)`.

### <a name="val-intersection"></a>`intersection`

```sml
val intersection : budget -> perm_group * perm_group -> perm_group
```

`intersection bdg (g, h)` computes the exact subgroup intersection `g cap h`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

**Equivalents** Magma V2.30 `G meet H`.

### <a name="val-conjugatingelement"></a>`conjugatingElement`

```sml
val conjugatingElement : budget -> perm_group * Perm.t * Perm.t -> Perm.t option
```

`conjugatingElement bdg (g, x, y)` finds `c in g` satisfying `c^-1 * x * c = y`, or `NONE`.

**Equivalents** Magma V2.30 `IsConjugate(G, x, y)`.

### <a name="val-isconjugate"></a>`isConjugate`

```sml
val isConjugate : budget -> perm_group * Perm.t * Perm.t -> bool
```

`isConjugate bdg (g, x, y)` returns `true` iff `x` and `y` are conjugate in `g`.

### <a name="val-conjugatingsubgroup"></a>`conjugatingSubgroup`

```sml
val conjugatingSubgroup : budget -> perm_group * perm_group * perm_group -> Perm.t option
```

`conjugatingSubgroup bdg (g, h1, h2)` finds `c in g` with `c^-1 * h1 * c = h2`, or `NONE`.

**Equivalents** Magma V2.30 `IsConjugate(G, H1, H2)`.

### <a name="val-isconjugatesubgroup"></a>`isConjugateSubgroup`

```sml
val isConjugateSubgroup : budget -> perm_group * perm_group * perm_group -> bool
```

`isConjugateSubgroup bdg (g, h1, h2)` returns `true` iff subgroups `h1` and `h2` are conjugate in `g`.

### <a name="val-sylowsubgroup"></a>`sylowSubgroup`

```sml
val sylowSubgroup : budget -> perm_group * IntInf.int -> perm_group
```

`sylowSubgroup bdg (g, p)` computes a Sylow `p`\-subgroup of `g` via Kantor / Butler-Cannon reduction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 `SylowSubgroup`, `Sylow`.

### <a name="val-doublecosetreps"></a>`doubleCosetReps`

```sml
val doubleCosetReps : budget -> perm_group * perm_group * perm_group -> Perm.t list
```

`doubleCosetReps bdg (g, h, k)` returns exact representatives of double cosets `h \ g / k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` or `k` is not a subgroup of `g`.

**Equivalents** Magma V2.30 `DoubleCosetRepresentatives`.

---

<sub>Generated by runedoc from lib/math/group/perm\_backtrack\_sig.sml; do not edit.</sub>
