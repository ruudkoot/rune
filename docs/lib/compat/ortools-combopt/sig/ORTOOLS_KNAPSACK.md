# signature ORTOOLS_KNAPSACK

[Google OR-Tools Combinatorial OR Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_KNAPSACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/combopt/ortools\_knapsack\_sig.sml](../../../../../lib/compat/ortools/combopt/ortools_knapsack_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_KNAPSACK
structure OrToolsKnapsack :> ORTOOLS_KNAPSACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsKnapsack`](../str/OrToolsKnapsack.md) | Shallow vendor-isolated Google OR-Tools v10.0 `KnapsackSolver` facade. | [lib/compat/ortools/combopt/ortools\_knapsack.sml](../../../../../lib/compat/ortools/combopt/ortools_knapsack.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 `KnapsackSolver` facade.

Provides pure immutable handle-passing adapters mirroring OR-Tools
`KnapsackSolver` (`SolverType`, `Init`, `Solve`, `BestSolutionContains`,
`IsSolutionOptimal`), delegating all solving to [`Knapsack`](../../../math/combopt/str/Knapsack.md).

**Equivalents** Google OR-Tools v10.0 `ortools/algorithms/knapsack_solver.h`
(`KnapsackSolver`).

## Interface

<pre>
signature ORTOOLS_KNAPSACK =
sig
  datatype <a href="#type-solver_type">solver_type</a> =
      <a href="#con-knapsack_brute_force_solver">KNAPSACK_BRUTE_FORCE_SOLVER</a>
    | <a href="#con-knapsack_64items_solver">KNAPSACK_64ITEMS_SOLVER</a>
    | <a href="#con-knapsack_dynamic_programming_solver">KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER</a>
    | <a href="#con-knapsack_divide_and_conquer_solver">KNAPSACK_DIVIDE_AND_CONQUER_SOLVER</a>
    | <a href="#con-knapsack_multidimension_branch_and_bound_solver">KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER</a>
    | <a href="#con-knapsack_multidimension_cp_sat_solver">KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER</a>
    | <a href="#con-knapsack_multidimension_milp_solver">KNAPSACK_MULTIDIMENSION_MILP_SOLVER</a>
  type <a href="#type-solver">solver</a>
  type <a href="#type-result">result</a>
  val <a href="#val-create">create</a> : solver_type * string -&gt; solver
  val <a href="#val-withlimits">withLimits</a> : CombOptLimits.t * solver -&gt; solver
  val <a href="#val-setusereduction">setUseReduction</a> : bool * solver -&gt; solver
  val <a href="#val-init">init</a> : {
    <a href="#fld-init.profits">profits</a> : IntInf.int vector,
    <a href="#fld-init.weights">weights</a> : IntInf.int vector vector,
    <a href="#fld-init.capacities">capacities</a> : IntInf.int vector
  } -&gt; solver -&gt; solver
  val <a href="#val-getname">getName</a> : solver -&gt; string
  val <a href="#val-solve">solve</a> : solver -&gt; result
  val <a href="#val-objectivevalue">objectiveValue</a> : result -&gt; IntInf.int
  val <a href="#val-bestsolutioncontains">bestSolutionContains</a> : result * int -&gt; bool
  val <a href="#val-issolutionoptimal">isSolutionOptimal</a> : result -&gt; bool
  val <a href="#val-underlyingsolution">underlyingSolution</a> : result -&gt; Knapsack.solution
end
</pre>

### <a name="type-solver_type"></a>`solver_type`

```sml
datatype solver_type =
    KNAPSACK_BRUTE_FORCE_SOLVER
  | KNAPSACK_64ITEMS_SOLVER
  | KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER
  | KNAPSACK_DIVIDE_AND_CONQUER_SOLVER
  | KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER
  | KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER
  | KNAPSACK_MULTIDIMENSION_MILP_SOLVER
```

Solver type enum mirroring OR-Tools `KnapsackSolver::SolverType`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-knapsack_brute_force_solver"></a>`KNAPSACK_BRUTE_FORCE_SOLVER` |  | 1D brute force (`n <= 30`). |
| <a name="con-knapsack_64items_solver"></a>`KNAPSACK_64ITEMS_SOLVER` |  | 1D specialized 64-item B&amp;B. |
| <a name="con-knapsack_dynamic_programming_solver"></a>`KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER` |  | 1D `O(n C)` table DP. |
| <a name="con-knapsack_divide_and_conquer_solver"></a>`KNAPSACK_DIVIDE_AND_CONQUER_SOLVER` |  | 1D linear-space Hirschberg DP. |
| <a name="con-knapsack_multidimension_branch_and_bound_solver"></a>`KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER` |  | Generic d-dimensional B&amp;B. |
| <a name="con-knapsack_multidimension_cp_sat_solver"></a>`KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER` |  | d-dimensional CP-SAT backend. |
| <a name="con-knapsack_multidimension_milp_solver"></a>`KNAPSACK_MULTIDIMENSION_MILP_SOLVER` |  | d-dimensional MILP backend. |

### <a name="type-solver"></a>`solver`

```sml
type solver
```

Pure immutable knapsack solver handle (zero mutable state).

### <a name="type-result"></a>`result`

```sml
type result
```

Pure immutable solved knapsack result handle.

### <a name="val-create"></a>`create`

```sml
val create : solver_type * string -> solver
```

`create (solverType, name)` creates a fresh immutable `KnapsackSolver` handle.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : CombOptLimits.t * solver -> solver
```

`withLimits (lim, s)` returns a copy of `s` enforcing resource limits `lim`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) with `LimitExceeded` if `lim` is invalid.

### <a name="val-setusereduction"></a>`setUseReduction`

```sml
val setUseReduction : bool * solver -> solver
```

`setUseReduction (enabled, s)` enables or disables trivial capacity/item reduction on `s`.

### <a name="val-init"></a>`init`

```sml
val init : {
  profits : IntInf.int vector,
  weights : IntInf.int vector vector,
  capacities : IntInf.int vector
} -> solver -> solver
```

`init {profits, weights, capacities} s` attaches a multi-dimensional knapsack problem to `s`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) on invalid dimensions, negative entries, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.profits"></a>`profits` | `IntInf.int vector` |  |
| <a name="fld-init.weights"></a>`weights` | `IntInf.int vector vector` |  |
| <a name="fld-init.capacities"></a>`capacities` | `IntInf.int vector` |  |

### <a name="val-getname"></a>`getName`

```sml
val getName : solver -> string
```

`getName s` returns the user-provided name of solver `s`.

### <a name="val-solve"></a>`solve`

```sml
val solve : solver -> result
```

`solve s` solves the initialized problem in `s` via [`Knapsack.solve`](../../../math/combopt/sig/KNAPSACK.md#val-solve), returning a [`result`](#type-result).

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) if `s` is uninitialized, unsupported for `solverType`, or exceeds limits.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : result -> IntInf.int
```

`objectiveValue res` returns the exact total profit of `res`.

### <a name="val-bestsolutioncontains"></a>`bestSolutionContains`

```sml
val bestSolutionContains : result * int -> bool
```

`bestSolutionContains (res, itemId)` returns `true` iff item `itemId` is packed in `res`.

**Raises** [`CombOptError.Error`](../../../math/combopt/sig/COMBOPT_ERROR.md#exn-error) with `InvalidIndex` if `itemId` is out of range.

### <a name="val-issolutionoptimal"></a>`isSolutionOptimal`

```sml
val isSolutionOptimal : result -> bool
```

`isSolutionOptimal res` returns `true` iff `res` was proven optimal.

### <a name="val-underlyingsolution"></a>`underlyingSolution`

```sml
val underlyingSolution : result -> Knapsack.solution
```

`underlyingSolution res` extracts the underlying Layer 1 [`Knapsack.solution`](../../../math/combopt/sig/KNAPSACK.md#type-solution).

## See also

`KNAPSACK`, `COMBOPT_LIMITS`, `COMBOPT_ERROR`

---

<sub>Generated by runedoc from lib/compat/ortools/combopt/ortools\_knapsack\_sig.sml; do not edit.</sub>
