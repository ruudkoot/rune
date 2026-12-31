# signature KNAPSACK

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **KNAPSACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/knapsack\_sig.sml](../../../../../lib/math/combopt/knapsack_sig.sml) |

## Synopsis

```sml
signature KNAPSACK
structure Knapsack :> KNAPSACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Knapsack`](../str/Knapsack.md) | Exact single- and multi-dimensional 0-1 integer knapsack solver over `IntInf.int`. | [lib/math/combopt/knapsack.sml](../../../../../lib/math/combopt/knapsack.sml) |

Exact single- and multi-dimensional 0-1 integer knapsack solver over [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int).

Implements all six Google OR-Tools v10.0 knapsack algorithms: Brute Force,
64-Item Branch-and-Bound, Dynamic Programming, Hirschberg linear-space
Divide-and-Conquer DP, Multi-Dimensional Branch-and-Bound with single-dim
and surrogate bounds, and CP-SAT / MILP dispatch, plus trivial capacity and
item reduction and independent verification.

**Equivalents** Google OR-Tools v10.0 `ortools/algorithms/knapsack_solver.h`
(`KnapsackSolver`).

## Interface

<pre>
signature KNAPSACK =
sig
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-bruteforce">BruteForce</a>
    | <a href="#con-branchandbound64">BranchAndBound64</a>
    | <a href="#con-dynamicprogramming">DynamicProgramming</a>
    | <a href="#con-divideandconquer">DivideAndConquer</a>
    | <a href="#con-multidimbranchandbound">MultiDimBranchAndBound</a>
    | <a href="#con-cpsat">CpSat</a>
    | <a href="#con-milp">Milp</a>
    | <a href="#con-auto">Auto</a>
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-limitreached">LimitReached</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.profits">profits</a> : IntInf.int vector,
    <a href="#fld-problem.weights">weights</a> : IntInf.int vector vector,
    <a href="#fld-problem.capacities">capacities</a> : IntInf.int vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-options.usereduction">useReduction</a> : bool,
    <a href="#fld-options.maxnodes">maxNodes</a> : int,
    <a href="#fld-options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.profit">profit</a> : IntInf.int,
    <a href="#fld-solution.upperbound">upperBound</a> : IntInf.int,
    <a href="#fld-solution.selected">selected</a> : bool vector,
    <a href="#fld-solution.selecteditems">selectedItems</a> : int list,
    <a href="#fld-solution.algorithmused">algorithmUsed</a> : algorithm,
    <a href="#fld-solution.nodesexplored">nodesExplored</a> : int
  }
  type <a href="#type-check_report">check_report</a> = {
    <a href="#fld-check_report.feasible">feasible</a> : bool,
    <a href="#fld-check_report.profit">profit</a> : IntInf.int,
    <a href="#fld-check_report.usedcapacities">usedCapacities</a> : IntInf.int vector,
    <a href="#fld-check_report.violations">violations</a> : string list
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-algorithmtostring">algorithmToString</a> : algorithm -&gt; string
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-validateproblem">validateProblem</a> : CombOptLimits.t -&gt; problem -&gt; unit
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-checksolution">checkSolution</a> : problem * bool vector -&gt; check_report
end
</pre>

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    BruteForce
  | BranchAndBound64
  | DynamicProgramming
  | DivideAndConquer
  | MultiDimBranchAndBound
  | CpSat
  | Milp
  | Auto
```

Exact knapsack algorithm selector matching OR-Tools `KnapsackSolver::SolverType`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bruteforce"></a>`BruteForce` |  | Exact 1D subset enumeration for up to 30 items. |
| <a name="con-branchandbound64"></a>`BranchAndBound64` |  | Specialized 1D branch-and-bound with Dantzig bound for up to 64 items. |
| <a name="con-dynamicprogramming"></a>`DynamicProgramming` |  | Exact 1D `O(n C)` table DP guarded by `maxCapacityDp`. |
| <a name="con-divideandconquer"></a>`DivideAndConquer` |  | Exact 1D linear-space `O(C + n)` Hirschberg DP. |
| <a name="con-multidimbranchandbound"></a>`MultiDimBranchAndBound` |  | Exact d-dimensional B&amp;B with single-constraint and surrogate bounds. |
| <a name="con-cpsat"></a>`CpSat` |  | Exact d-dimensional solve via `CpSolver`. |
| <a name="con-milp"></a>`Milp` |  | Exact d-dimensional solve via `OptMilp`. |
| <a name="con-auto"></a>`Auto` |  | Automatically picks the most suitable exact solver for `(n, d, C)`. |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Feasible
  | LimitReached
```

Termination status of a knapsack solve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven exact optimal item subset found. |
| <a name="con-feasible"></a>`Feasible` |  | Feasible subset found without proven optimality. |
| <a name="con-limitreached"></a>`LimitReached` |  | Iteration or node ceiling reached before proving optimality. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  profits : IntInf.int vector,
  weights : IntInf.int vector vector,
  capacities : IntInf.int vector
}
```

Exact arbitrary-precision d-dimensional 0-1 knapsack problem specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.profits"></a>`profits` | `IntInf.int vector` | Non-negative item profits of length `n`. |
| <a name="fld-problem.weights"></a>`weights` | `IntInf.int vector vector` | `d` non-negative weight rows, each of length `n`. |
| <a name="fld-problem.capacities"></a>`capacities` | `IntInf.int vector` | `d` non-negative knapsack capacities. |

### <a name="type-options"></a>`options`

```sml
type options = {
  algorithm : algorithm,
  useReduction : bool,
  maxNodes : int,
  limits : CombOptLimits.t
}
```

Configuration options for [`solve`](#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.algorithm"></a>`algorithm` | `algorithm` | Concrete algorithm or [`Auto`](#con-auto). |
| <a name="fld-options.usereduction"></a>`useReduction` | `bool` | Enable trivial capacity and item reduction prior to solving. |
| <a name="fld-options.maxnodes"></a>`maxNodes` | `int` | Maximum B&amp;B nodes or enumerations (capped by `limits.maxIterations`). |
| <a name="fld-options.limits"></a>`limits` | `CombOptLimits.t` | Pre-allocation and DP capacity ceilings. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  profit : IntInf.int,
  upperBound : IntInf.int,
  selected : bool vector,
  selectedItems : int list,
  algorithmUsed : algorithm,
  nodesExplored : int
}
```

Complete exact solution returned by [`solve`](#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Termination outcome. |
| <a name="fld-solution.profit"></a>`profit` | `IntInf.int` | Exact total profit of selected items. |
| <a name="fld-solution.upperbound"></a>`upperBound` | `IntInf.int` | Exact proven upper bound on optimal profit. |
| <a name="fld-solution.selected"></a>`selected` | `bool vector` | Selection mask of length `n`. |
| <a name="fld-solution.selecteditems"></a>`selectedItems` | `int list` | Sorted 0-based indices of selected items. |
| <a name="fld-solution.algorithmused"></a>`algorithmUsed` | `algorithm` | Concrete algorithm executed. |
| <a name="fld-solution.nodesexplored"></a>`nodesExplored` | `int` | Search nodes or DP steps evaluated. |

### <a name="type-check_report"></a>`check_report`

```sml
type check_report = {
  feasible : bool,
  profit : IntInf.int,
  usedCapacities : IntInf.int vector,
  violations : string list
}
```

Independent feasibility and profit verification report returned by [`checkSolution`](#val-checksolution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_report.feasible"></a>`feasible` | `bool` | `true` iff every capacity constraint is satisfied. |
| <a name="fld-check_report.profit"></a>`profit` | `IntInf.int` | Exact recomputed profit of the selection. |
| <a name="fld-check_report.usedcapacities"></a>`usedCapacities` | `IntInf.int vector` | Exact total weight consumed in each dimension. |
| <a name="fld-check_report.violations"></a>`violations` | `string list` | Human-readable diagnostic messages if infeasible. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default knapsack options ([`Auto`](#con-auto), reduction enabled, `maxNodes = 200000`, [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-algorithmtostring"></a>`algorithmToString`

```sml
val algorithmToString : algorithm -> string
```

`algorithmToString alg` returns the canonical ASCII name of `alg`.

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical ASCII name of `st`.

### <a name="val-validateproblem"></a>`validateProblem`

```sml
val validateProblem : CombOptLimits.t -> problem -> unit
```

`validateProblem lim prob` checks dimensions, non-negativity, and `lim` caps on `prob`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` or `LimitExceeded`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves multi-dimensional 0-1 knapsack `prob` under options `opts`.

**Equivalents** Google OR-Tools `KnapsackSolver::Solve`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options, malformed models, unsupported dimensions, or exceeded limits.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : problem * bool vector -> check_report
```

`checkSolution (prob, selected)` independently verifies capacity feasibility and exact profit.

## See also

[`COMBOPT_ERROR`](../sig/COMBOPT_ERROR.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md), `CP_SOLVER`, `OPT_MILP`

---

<sub>Generated by runedoc from lib/math/combopt/knapsack\_sig.sml; do not edit.</sub>
