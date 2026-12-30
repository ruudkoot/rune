# signature GROUP_BUDGET

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/group/group\_budget\_sig.sml](../../../../../lib/math/group/group_budget_sig.sml) |

## Synopsis

```sml
signature GROUP_BUDGET
structure GroupBudget :> GROUP_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupBudget`](../str/GroupBudget.md) | Resource budgets for group-theoretic algorithms paired with `MathBudget.t`. | [lib/math/group/group\_budget.sml](../../../../../lib/math/group/group_budget.sml) |

Resource budgets for group-theoretic algorithms paired with [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t).

Caps coset tables, partition-backtrack search nodes, Knuth-Bendix rewrite
rules, automatic-group FSA states, enumerated subgroups, and composition-tree
depth to guarantee bounded memory inside a 16 MiB fixed-heap VM.

**Equivalents** Magma V2.30 `CosetLimit`, `MaxRelationLength`, `MaxStates`.

## Contents

[Budget record](#budget-record) &middot;
[Builders and guards](#builders-and-guards)

## Interface

<pre>
signature GROUP_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxcosets">maxCosets</a> : int,
    <a href="#fld-t.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-t.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-t.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-t.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-t.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-withmath">withMath</a> : t * MathBudget.t -&gt; t
  val <a href="#val-checkcosets">checkCosets</a> : t * string * int -&gt; unit
  val <a href="#val-checkbacktracknodes">checkBacktrackNodes</a> : t * string * int -&gt; unit
  val <a href="#val-checkrewriterules">checkRewriteRules</a> : t * string * int -&gt; unit
  val <a href="#val-checkfsastates">checkFsaStates</a> : t * string * int -&gt; unit
  val <a href="#val-checksubgroups">checkSubgroups</a> : t * string * int -&gt; unit
  val <a href="#val-checkcomptreedepth">checkCompTreeDepth</a> : t * string * int -&gt; unit
end
</pre>

## Budget record

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit ceilings enforced across permutation, matrix, soluble, and FP group algorithms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying arithmetic, polynomial, and dense matrix budget. |
| <a name="fld-t.maxcosets"></a>`maxCosets` | `int` | Maximum active cosets in Todd-Coxeter and low-index enumeration. |
| <a name="fld-t.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` | Maximum search tree nodes in Leon partition backtrack and lattice searches. |
| <a name="fld-t.maxrewriterules"></a>`maxRewriteRules` | `int` | Maximum rewrite rules retained during Knuth-Bendix completion. |
| <a name="fld-t.maxfsastates"></a>`maxFsaStates` | `int` | Maximum finite-state automaton states in automatic-group construction. |
| <a name="fld-t.maxsubgroups"></a>`maxSubgroups` | `int` | Maximum subgroups or conjugacy classes enumerated in one query. |
| <a name="fld-t.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` | Maximum recursion depth in Aschbacher composition-tree construction. |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget balanced for interactive and library group theory.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`).

## Builders and guards

### <a name="val-withmath"></a>`withMath`

```sml
val withMath : t * MathBudget.t -> t
```

`withMath (b, m)` replaces the underlying [`MathBudget.t`](../../algebra/sig/MATH_BUDGET.md#type-t) field of `b` with `m`.

### <a name="val-checkcosets"></a>`checkCosets`

```sml
val checkCosets : t * string * int -> unit
```

`checkCosets (b, oper, n)` checks `0 <= n <= #maxCosets b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxCosets b`.

### <a name="val-checkbacktracknodes"></a>`checkBacktrackNodes`

```sml
val checkBacktrackNodes : t * string * int -> unit
```

`checkBacktrackNodes (b, oper, n)` checks `0 <= n <= #maxBacktrackNodes b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxBacktrackNodes b`.

### <a name="val-checkrewriterules"></a>`checkRewriteRules`

```sml
val checkRewriteRules : t * string * int -> unit
```

`checkRewriteRules (b, oper, n)` checks `0 <= n <= #maxRewriteRules b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxRewriteRules b`.

### <a name="val-checkfsastates"></a>`checkFsaStates`

```sml
val checkFsaStates : t * string * int -> unit
```

`checkFsaStates (b, oper, n)` checks `0 <= n <= #maxFsaStates b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxFsaStates b`.

### <a name="val-checksubgroups"></a>`checkSubgroups`

```sml
val checkSubgroups : t * string * int -> unit
```

`checkSubgroups (b, oper, n)` checks `0 <= n <= #maxSubgroups b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n < 0` or `n > #maxSubgroups b`.

### <a name="val-checkcomptreedepth"></a>`checkCompTreeDepth`

```sml
val checkCompTreeDepth : t * string * int -> unit
```

`checkCompTreeDepth (b, oper, d)` checks `0 <= d <= #maxCompTreeDepth b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `d < 0` or `d > #maxCompTreeDepth b`.

---

<sub>Generated by runedoc from lib/math/group/group\_budget\_sig.sml; do not edit.</sub>
