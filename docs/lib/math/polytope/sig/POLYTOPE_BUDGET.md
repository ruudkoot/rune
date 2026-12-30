# signature POLYTOPE_BUDGET

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **POLYTOPE_BUDGET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/polytope\_budget\_sig.sml](../../../../../lib/math/polytope/polytope_budget_sig.sml) |

## Synopsis

```sml
signature POLYTOPE_BUDGET
structure PolytopeBudget :> POLYTOPE_BUDGET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolytopeBudget`](../str/PolytopeBudget.md) | PolytopeBudget: resource ceilings for `lib/math/polytope`. | [lib/math/polytope/polytope\_budget.sml](../../../../../lib/math/polytope/polytope_budget.sml) |

Explicit resource budgets for polyhedral double description, lattice-point
enumeration, Hilbert-basis computation, and mixed-integer linear programming.

**Equivalents** Magma V2.30 H156 [`Polytope`](../str/Polytope.md), H173 `LPProcess` resource bounds.

## Contents

[Types](#types) &middot;
[Standard presets](#standard-presets) &middot;
[Validation and guard helpers](#validation-and-guard-helpers)

## Interface

<pre>
signature POLYTOPE_BUDGET =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.math">math</a> : MathBudget.t,
    <a href="#fld-t.maxvertices">maxVertices</a> : int,
    <a href="#fld-t.maxfacets">maxFacets</a> : int,
    <a href="#fld-t.maxlatticepoints">maxLatticePoints</a> : int,
    <a href="#fld-t.maxhilbertbasis">maxHilbertBasis</a> : int,
    <a href="#fld-t.maxbranchnodes">maxBranchNodes</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict16mib">strict16MiB</a> : t
  val <a href="#val-validate">validate</a> : t * string -&gt; unit
  val <a href="#val-checkvertices">checkVertices</a> : t * string * int -&gt; unit
  val <a href="#val-checkfacets">checkFacets</a> : t * string * int -&gt; unit
  val <a href="#val-checklatticepoints">checkLatticePoints</a> : t * string * int -&gt; unit
  val <a href="#val-checkhilbertbasis">checkHilbertBasis</a> : t * string * int -&gt; unit
  val <a href="#val-checkbranchnodes">checkBranchNodes</a> : t * string * int -&gt; unit
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  math : MathBudget.t,
  maxVertices : int,
  maxFacets : int,
  maxLatticePoints : int,
  maxHilbertBasis : int,
  maxBranchNodes : int
}
```

Explicit ceilings enforced by cone, polytope, polyhedron, and LP algorithms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.math"></a>`math` | `MathBudget.t` | Underlying general mathematical budget. |
| <a name="fld-t.maxvertices"></a>`maxVertices` | `int` | Maximum vertices or extreme rays allowed during double description. |
| <a name="fld-t.maxfacets"></a>`maxFacets` | `int` | Maximum facets or minimal inequalities allowed during double description. |
| <a name="fld-t.maxlatticepoints"></a>`maxLatticePoints` | `int` | Maximum lattice points enumerated by point or dilation queries. |
| <a name="fld-t.maxhilbertbasis"></a>`maxHilbertBasis` | `int` | Maximum Hilbert-basis elements or parallelepiped generators allowed. |
| <a name="fld-t.maxbranchnodes"></a>`maxBranchNodes` | `int` | Maximum branch-and-bound nodes explored by integer LP solvers. |

## Standard presets

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default workstation budget for interactive convex geometry and MILP.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : t
```

Tight budget proven safe inside a 16 MiB fixed-heap VM.

## Validation and guard helpers

### <a name="val-validate"></a>`validate`

```sml
val validate : t * string -> unit
```

`validate (b, oper)` checks that every limit field of `b` is non-negative.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any budget field is negative.

### <a name="val-checkvertices"></a>`checkVertices`

```sml
val checkVertices : t * string * int -> unit
```

`checkVertices (b, oper, n)` checks that vertex or ray count `n` is within `#maxVertices b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n > #maxVertices b`.

### <a name="val-checkfacets"></a>`checkFacets`

```sml
val checkFacets : t * string * int -> unit
```

`checkFacets (b, oper, n)` checks that facet count `n` is within `#maxFacets b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n > #maxFacets b`.

### <a name="val-checklatticepoints"></a>`checkLatticePoints`

```sml
val checkLatticePoints : t * string * int -> unit
```

`checkLatticePoints (b, oper, n)` checks that lattice-point count `n` is within `#maxLatticePoints b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n > #maxLatticePoints b`.

### <a name="val-checkhilbertbasis"></a>`checkHilbertBasis`

```sml
val checkHilbertBasis : t * string * int -> unit
```

`checkHilbertBasis (b, oper, n)` checks that Hilbert-basis size `n` is within `#maxHilbertBasis b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n > #maxHilbertBasis b`.

### <a name="val-checkbranchnodes"></a>`checkBranchNodes`

```sml
val checkBranchNodes : t * string * int -> unit
```

`checkBranchNodes (b, oper, n)` checks that branch-and-bound node count `n` is within `#maxBranchNodes b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `n > #maxBranchNodes b`.

---

<sub>Generated by runedoc from lib/math/polytope/polytope\_budget\_sig.sml; do not edit.</sub>
