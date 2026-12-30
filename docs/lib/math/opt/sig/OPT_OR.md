# signature OPT_OR

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_OR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_or\_sig.sml](../../../../../lib/math/opt/opt_or_sig.sml) |

## Synopsis

```sml
signature OPT_OR
structure OptOr :> OPT_OR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptOr`](../str/OptOr.md) | Combinatorial operations research solvers: transportation (`h03ab`, via `GraphFlow` network simplex), assignment (via `GraphMatch`), exact and heuristic TSP (`h03bb`, via `GraphExact` exact TSP + 2-opt/3-opt/ILS), exact branch-and-bound best-k-subset selection (`h05aa`/`h05ab`), and exact 0-1 / bounded knapsack (DP + Horowitz-Sahni B&amp;B). | [lib/math/opt/opt\_or.sml](../../../../../lib/math/opt/opt_or.sml) |

Combinatorial operations research solvers covering NAG Chapter `H` routines:
\- [`transportation`](#val-transportation) (`h03ab`) bridging [`GraphFlow`](../../../graph/str/GraphFlow.md) network simplex,
\- [`assignment`](#val-assignment) bridging [`GraphMatch`](../../../graph/str/GraphMatch.md) Hungarian and Jonker-Volgenant solvers,
\- [`tsp`](#val-tsp) (`h03bb`) bridging [`GraphExact`](../../../graph-exact/str/GraphExact.md) exact TSP (small/medium) plus
  2-opt / 3-opt / Lin-Kernighan iterated local search (larger instances),
\- [`bestSubset`](#val-bestsubset) (`h05aa`/`h05ab`) exact branch-and-bound best-k-subset
  selection over monotone user objectives,
\- [`knapsack01`](#val-knapsack01) and [`knapsackBounded`](#val-knapsackbounded) (exact dynamic programming and
  Horowitz-Sahni branch-and-bound).

**Equivalents** NAG Mark 31.1 `H` (`h03ab` transportation, `h03bb` TSP,
`h05aa`/`h05ab` best subset selection); `NetworkX`; SciPy
`scipy.optimize.linear_sum_assignment`; [`GraphFlow`](../../../graph/str/GraphFlow.md), [`GraphMatch`](../../../graph/str/GraphMatch.md), [`GraphExact`](../../../graph-exact/str/GraphExact.md).

## Interface

<pre>
signature OPT_OR =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-assign_method">assign_method</a> =
      <a href="#con-hungarian">Hungarian</a>
    | <a href="#con-jonkervolgenant">JonkerVolgenant</a>
    | <a href="#con-assignauto">AssignAuto</a>
  datatype <a href="#type-tsp_method">tsp_method</a> =
      <a href="#con-tspexact">TspExact</a>
    | <a href="#con-tspheuristic">TspHeuristic</a>
    | <a href="#con-tspauto">TspAuto</a>
  datatype <a href="#type-monotonicity">monotonicity</a> =
      <a href="#con-monotonedecreasing">MonotoneDecreasing</a>
    | <a href="#con-monotoneincreasing">MonotoneIncreasing</a>
  type <a href="#type-transport_result">transport_result</a> = {
    <a href="#fld-transport_result.status">status</a> : status,
    <a href="#fld-transport_result.totalcost">totalCost</a> : real,
    <a href="#fld-transport_result.flow">flow</a> : Tensor.f64,
    <a href="#fld-transport_result.udual">uDual</a> : RealVector.vector,
    <a href="#fld-transport_result.vdual">vDual</a> : RealVector.vector
  }
  type <a href="#type-assignment_result">assignment_result</a> = {
    <a href="#fld-assignment_result.totalcost">totalCost</a> : real,
    <a href="#fld-assignment_result.assignments">assignments</a> : (int * int) list,
    <a href="#fld-assignment_result.rowtocol">rowToCol</a> : int option vector,
    <a href="#fld-assignment_result.udual">uDual</a> : RealVector.vector,
    <a href="#fld-assignment_result.vdual">vDual</a> : RealVector.vector
  }
  type <a href="#type-tsp_result">tsp_result</a> = {
    <a href="#fld-tsp_result.status">status</a> : status,
    <a href="#fld-tsp_result.cost">cost</a> : real,
    <a href="#fld-tsp_result.tour">tour</a> : int list,
    <a href="#fld-tsp_result.isexact">isExact</a> : bool
  }
  type <a href="#type-subset_entry">subset_entry</a> = {
    <a href="#fld-subset_entry.indices">indices</a> : int list,
    <a href="#fld-subset_entry.score">score</a> : real
  }
  type <a href="#type-subset_result">subset_result</a> = {
    <a href="#fld-subset_result.status">status</a> : status,
    <a href="#fld-subset_result.subsets">subsets</a> : subset_entry list,
    <a href="#fld-subset_result.nodesexplored">nodesExplored</a> : int,
    <a href="#fld-subset_result.funcevals">funcEvals</a> : int
  }
  type <a href="#type-knapsack_result">knapsack_result</a> = {
    <a href="#fld-knapsack_result.status">status</a> : status,
    <a href="#fld-knapsack_result.totalvalue">totalValue</a> : real,
    <a href="#fld-knapsack_result.totalweight">totalWeight</a> : real,
    <a href="#fld-knapsack_result.counts">counts</a> : int vector,
    <a href="#fld-knapsack_result.nodesexplored">nodesExplored</a> : int
  }
  val <a href="#val-transportation">transportation</a> : {
    <a href="#fld-transportation.supply">supply</a> : RealVector.vector,
    <a href="#fld-transportation.demand">demand</a> : RealVector.vector,
    <a href="#fld-transportation.cost">cost</a> : Tensor.f64,
    <a href="#fld-transportation.limits">limits</a> : OptLimits.t option
  } -&gt; transport_result
  val <a href="#val-assignment">assignment</a> : {
    <a href="#fld-assignment.sense">sense</a> : sense,
    <a href="#fld-assignment.cost">cost</a> : Tensor.f64,
    <a href="#fld-assignment.method">method</a> : assign_method option,
    <a href="#fld-assignment.limits">limits</a> : OptLimits.t option
  } -&gt; assignment_result
  val <a href="#val-tsp">tsp</a> : {
    <a href="#fld-tsp.dist">dist</a> : Tensor.f64,
    <a href="#fld-tsp.method">method</a> : tsp_method option,
    <a href="#fld-tsp.limits">limits</a> : OptLimits.t option
  } -&gt; tsp_result
  val <a href="#val-bestsubset">bestSubset</a> : {
    <a href="#fld-bestsubset.n">n</a> : int,
    <a href="#fld-bestsubset.k">k</a> : int,
    <a href="#fld-bestsubset.numbest">numBest</a> : int,
    <a href="#fld-bestsubset.sense">sense</a> : sense,
    <a href="#fld-bestsubset.monotonicity">monotonicity</a> : monotonicity,
    <a href="#fld-bestsubset.eval">eval</a> : int list -&gt; real,
    <a href="#fld-bestsubset.limits">limits</a> : OptLimits.t option
  } -&gt; subset_result
  val <a href="#val-knapsack01">knapsack01</a> : {
    <a href="#fld-knapsack01.values">values</a> : RealVector.vector,
    <a href="#fld-knapsack01.weights">weights</a> : RealVector.vector,
    <a href="#fld-knapsack01.capacity">capacity</a> : real,
    <a href="#fld-knapsack01.limits">limits</a> : OptLimits.t option
  } -&gt; knapsack_result
  val <a href="#val-knapsackbounded">knapsackBounded</a> : {
    <a href="#fld-knapsackbounded.values">values</a> : RealVector.vector,
    <a href="#fld-knapsackbounded.weights">weights</a> : RealVector.vector,
    <a href="#fld-knapsackbounded.upper">upper</a> : int vector,
    <a href="#fld-knapsackbounded.capacity">capacity</a> : real,
    <a href="#fld-knapsackbounded.limits">limits</a> : OptLimits.t option
  } -&gt; knapsack_result
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-assign_method"></a>`assign_method`

```sml
datatype assign_method =
    Hungarian
  | JonkerVolgenant
  | AssignAuto
```

Algorithm selector for linear sum assignment ([`assignment`](#val-assignment)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hungarian"></a>`Hungarian` |  | Classic O(n^3) Kuhn-Munkres Hungarian method via `GraphMatch.hungarian`. |
| <a name="con-jonkervolgenant"></a>`JonkerVolgenant` |  | Shortest augmenting path Jonker-Volgenant method via `GraphMatch.jonkerVolgenant`. |
| <a name="con-assignauto"></a>`AssignAuto` |  | Automatically selects [`JonkerVolgenant`](#con-jonkervolgenant). |

### <a name="type-tsp_method"></a>`tsp_method`

```sml
datatype tsp_method =
    TspExact
  | TspHeuristic
  | TspAuto
```

Algorithm selector for the Traveling Salesman Problem ([`tsp`](#val-tsp), `h03bb`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tspexact"></a>`TspExact` |  | Exact Hamiltonian tour via `GraphExact.exactTsp`. |
| <a name="con-tspheuristic"></a>`TspHeuristic` |  | Multi-start construction + 2-opt / 3-opt / double-bridge ILS heuristic. |
| <a name="con-tspauto"></a>`TspAuto` |  | Exact for `n <= 14`, heuristic for larger instances. |

### <a name="type-monotonicity"></a>`monotonicity`

```sml
datatype monotonicity =
    MonotoneDecreasing
  | MonotoneIncreasing
```

Monotonicity property of the subset objective in [`bestSubset`](#val-bestsubset) (`h05aa`/`h05ab`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-monotonedecreasing"></a>`MonotoneDecreasing` |  | Adding elements never increases score (`f(A) <= f(B)` for `B subseteq A`, e.g., RSS). |
| <a name="con-monotoneincreasing"></a>`MonotoneIncreasing` |  | Adding elements never decreases score (`f(A) >= f(B)` for `B subseteq A`). |

### <a name="type-transport_result"></a>`transport_result`

```sml
type transport_result = {
  status : status,
  totalCost : real,
  flow : Tensor.f64,
  uDual : RealVector.vector,
  vDual : RealVector.vector
}
```

Transportation problem result returned by [`transportation`](#val-transportation) (`h03ab`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transport_result.status"></a>`status` | `status` | Solver status (`Optimal` or `Infeasible`). |
| <a name="fld-transport_result.totalcost"></a>`totalCost` | `real` | Minimum total shipping cost `sum_{i,j} cost[i,j] * flow[i,j]`. |
| <a name="fld-transport_result.flow"></a>`flow` | `Tensor.f64` | Optimal `[m, n]` shipment matrix. |
| <a name="fld-transport_result.udual"></a>`uDual` | `RealVector.vector` | Source dual potentials of length `m`. |
| <a name="fld-transport_result.vdual"></a>`vDual` | `RealVector.vector` | Destination dual potentials of length `n`. |

### <a name="type-assignment_result"></a>`assignment_result`

```sml
type assignment_result = {
  totalCost : real,
  assignments : (int * int) list,
  rowToCol : int option vector,
  uDual : RealVector.vector,
  vDual : RealVector.vector
}
```

Linear sum assignment result returned by [`assignment`](#val-assignment).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assignment_result.totalcost"></a>`totalCost` | `real` | Optimal total assignment cost or weight. |
| <a name="fld-assignment_result.assignments"></a>`assignments` | `(int * int) list` | Matched `(row, col)` pairs sorted by row. |
| <a name="fld-assignment_result.rowtocol"></a>`rowToCol` | `int option vector` | Assigned column index per row (`NONE` if unmatched). |
| <a name="fld-assignment_result.udual"></a>`uDual` | `RealVector.vector` | Left dual variables. |
| <a name="fld-assignment_result.vdual"></a>`vDual` | `RealVector.vector` | Right dual variables. |

### <a name="type-tsp_result"></a>`tsp_result`

```sml
type tsp_result = {
  status : status,
  cost : real,
  tour : int list,
  isExact : bool
}
```

Traveling Salesman Problem result returned by [`tsp`](#val-tsp) (`h03bb`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tsp_result.status"></a>`status` | `status` | Termination status (`Optimal`, `Suboptimal`, `Infeasible`, or `MaxNodes`). |
| <a name="fld-tsp_result.cost"></a>`cost` | `real` | Total length of the returned Hamiltonian tour. |
| <a name="fld-tsp_result.tour"></a>`tour` | `int list` | Ordered cyclic permutation of vertices `0 .. n-1`. |
| <a name="fld-tsp_result.isexact"></a>`isExact` | `bool` | `true` iff global optimality was proven by exact solve. |

### <a name="type-subset_entry"></a>`subset_entry`

```sml
type subset_entry = {
  indices : int list,
  score : real
}
```

Single ranked subset entry returned by [`bestSubset`](#val-bestsubset) (`h05aa`/`h05ab`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subset_entry.indices"></a>`indices` | `int list` | Sorted 0-based feature indices of cardinality `k`. |
| <a name="fld-subset_entry.score"></a>`score` | `real` | Objective score `eval indices`. |

### <a name="type-subset_result"></a>`subset_result`

```sml
type subset_result = {
  status : status,
  subsets : subset_entry list,
  nodesExplored : int,
  funcEvals : int
}
```

Best-k-subset branch-and-bound result returned by [`bestSubset`](#val-bestsubset) (`h05aa`/`h05ab`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subset_result.status"></a>`status` | `status` | `Optimal` if exhaustive/pruned search completed, `MaxNodes` if capped. |
| <a name="fld-subset_result.subsets"></a>`subsets` | `subset_entry list` | Up to `numBest` best subsets ordered from best to worst. |
| <a name="fld-subset_result.nodesexplored"></a>`nodesExplored` | `int` | Branch-and-bound search tree nodes visited. |
| <a name="fld-subset_result.funcevals"></a>`funcEvals` | `int` | Total calls to user callback `eval`. |

### <a name="type-knapsack_result"></a>`knapsack_result`

```sml
type knapsack_result = {
  status : status,
  totalValue : real,
  totalWeight : real,
  counts : int vector,
  nodesExplored : int
}
```

Knapsack solution record returned by [`knapsack01`](#val-knapsack01) and [`knapsackBounded`](#val-knapsackbounded).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-knapsack_result.status"></a>`status` | `status` | `Optimal` if exact optimum proven, else `MaxNodes`. |
| <a name="fld-knapsack_result.totalvalue"></a>`totalValue` | `real` | Optimal total value `sum v_i * counts[i]`. |
| <a name="fld-knapsack_result.totalweight"></a>`totalWeight` | `real` | Total weight `sum w_i * counts[i] <= capacity`. |
| <a name="fld-knapsack_result.counts"></a>`counts` | `int vector` | Chosen multiplicity per item (`0` or `1` for [`knapsack01`](#val-knapsack01), `0..upper[i]` for bounded). |
| <a name="fld-knapsack_result.nodesexplored"></a>`nodesExplored` | `int` | Branch-and-bound nodes visited (`0` when solved by exact DP). |

### <a name="val-transportation"></a>`transportation`

```sml
val transportation : {
  supply : RealVector.vector,
  demand : RealVector.vector,
  cost : Tensor.f64,
  limits : OptLimits.t option
} -> transport_result
```

`transportation spec` solves the transportation problem via [`GraphFlow`](../../../graph/str/GraphFlow.md) network simplex.

Handles balanced (`sum supply = sum demand`) and surplus-supply (`sum supply > sum demand`)
problems automatically; returns `Infeasible` if `sum supply < sum demand`.

**Equivalents** NAG `h03ab` (`nag_mip_transportation`); [`GraphFlow`](../../../graph/str/GraphFlow.md).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transportation.supply"></a>`supply` | `RealVector.vector` |  |
| <a name="fld-transportation.demand"></a>`demand` | `RealVector.vector` |  |
| <a name="fld-transportation.cost"></a>`cost` | `Tensor.f64` |  |
| <a name="fld-transportation.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-assignment"></a>`assignment`

```sml
val assignment : {
  sense : sense,
  cost : Tensor.f64,
  method : assign_method option,
  limits : OptLimits.t option
} -> assignment_result
```

`assignment spec` solves rectangular linear sum assignment via [`GraphMatch`](../../../graph/str/GraphMatch.md).

**Equivalents** SciPy `scipy.optimize.linear_sum_assignment`; [`GraphMatch.jonkerVolgenant`](../../../graph/sig/GRAPH_MATCH.md#val-jonkervolgenant).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assignment.sense"></a>`sense` | `sense` |  |
| <a name="fld-assignment.cost"></a>`cost` | `Tensor.f64` |  |
| <a name="fld-assignment.method"></a>`method` | `assign_method option` |  |
| <a name="fld-assignment.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-tsp"></a>`tsp`

```sml
val tsp : {
  dist : Tensor.f64,
  method : tsp_method option,
  limits : OptLimits.t option
} -> tsp_result
```

`tsp spec` solves symmetric or asymmetric TSP over `[n, n]` distance matrix `dist`.

**Equivalents** NAG `h03bb` (`nag_mip_tsp`); [`GraphExact.exactTsp`](../../../graph-exact/sig/GRAPH_EXACT.md#val-exacttsp).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tsp.dist"></a>`dist` | `Tensor.f64` |  |
| <a name="fld-tsp.method"></a>`method` | `tsp_method option` |  |
| <a name="fld-tsp.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-bestsubset"></a>`bestSubset`

```sml
val bestSubset : {
  n : int,
  k : int,
  numBest : int,
  sense : sense,
  monotonicity : monotonicity,
  eval : int list -> real,
  limits : OptLimits.t option
} -> subset_result
```

`bestSubset spec` finds the `numBest` optimal subsets of size `k` from `{0..n-1}` via branch-and-bound.

**Equivalents** NAG `h05aa` / `h05ab` (`nag_mip_best_subset_given_size`); Furnival-Wilson / Narendra-Fukunaga.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bestsubset.n"></a>`n` | `int` |  |
| <a name="fld-bestsubset.k"></a>`k` | `int` |  |
| <a name="fld-bestsubset.numbest"></a>`numBest` | `int` |  |
| <a name="fld-bestsubset.sense"></a>`sense` | `sense` |  |
| <a name="fld-bestsubset.monotonicity"></a>`monotonicity` | `monotonicity` |  |
| <a name="fld-bestsubset.eval"></a>`eval` | `int list -> real` |  |
| <a name="fld-bestsubset.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-knapsack01"></a>`knapsack01`

```sml
val knapsack01 : {
  values : RealVector.vector,
  weights : RealVector.vector,
  capacity : real,
  limits : OptLimits.t option
} -> knapsack_result
```

`knapsack01 spec` solves the exact 0-1 knapsack problem via DP (integer weights) or Horowitz-Sahni B&amp;B.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-knapsack01.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-knapsack01.weights"></a>`weights` | `RealVector.vector` |  |
| <a name="fld-knapsack01.capacity"></a>`capacity` | `real` |  |
| <a name="fld-knapsack01.limits"></a>`limits` | `OptLimits.t option` |  |

### <a name="val-knapsackbounded"></a>`knapsackBounded`

```sml
val knapsackBounded : {
  values : RealVector.vector,
  weights : RealVector.vector,
  upper : int vector,
  capacity : real,
  limits : OptLimits.t option
} -> knapsack_result
```

`knapsackBounded spec` solves the exact bounded integer knapsack problem (`0 <= x_i <= upper[i]`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-knapsackbounded.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-knapsackbounded.weights"></a>`weights` | `RealVector.vector` |  |
| <a name="fld-knapsackbounded.upper"></a>`upper` | `int vector` |  |
| <a name="fld-knapsackbounded.capacity"></a>`capacity` | `real` |  |
| <a name="fld-knapsackbounded.limits"></a>`limits` | `OptLimits.t option` |  |

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), `GRAPH_FLOW`, `GRAPH_MATCH`, `GRAPH_EXACT`

---

<sub>Generated by runedoc from lib/math/opt/opt\_or\_sig.sml; do not edit.</sub>
