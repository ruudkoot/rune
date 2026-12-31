# signature SET_COVER

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SET_COVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/set\_cover\_sig.sml](../../../../../lib/math/combopt/set_cover_sig.sml) |

## Synopsis

```sml
signature SET_COVER
structure SetCover :> SET_COVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SetCover`](../str/SetCover.md) | Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers. | [lib/math/combopt/set\_cover.sml](../../../../../lib/math/combopt/set_cover.sml) |

Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers.

Provides a CSR/CSC weighted set cover model with optional side capacity
constraints, constructive and local search heuristics (Trivial, Random,
Greedy, Lazy Element Degree, Element-Degree-Scaled Greedy, Steepest Search,
Guided Local Search, Guided Tabu Search), Caprara-Fischetti-Toth (CFT)
Lagrangian dual and core pricing, submodel solving, exact MILP/CP-SAT,
redundant-subset pruning, and independent verification.

**Equivalents** Google OR-Tools v10.0 `ortools/set_cover` (`SetCoverModel`,
`CapacityModel`, `SetCoverHeuristics`, `SetCoverCft`, `SetCoverMip`).

## Interface

<pre>
signature SET_COVER =
sig
  type <a href="#type-model">model</a>
  type <a href="#type-capacity_term">capacity_term</a> = {
    <a href="#fld-capacity_term.subset">subset</a> : int,
    <a href="#fld-capacity_term.element">element</a> : int,
    <a href="#fld-capacity_term.weight">weight</a> : IntInf.int
  }
  type <a href="#type-capacity_constraint">capacity_constraint</a> = {
    <a href="#fld-capacity_constraint.terms">terms</a> : capacity_term vector,
    <a href="#fld-capacity_constraint.mincapacity">minCapacity</a> : IntInf.int option,
    <a href="#fld-capacity_constraint.maxcapacity">maxCapacity</a> : IntInf.int option
  }
  datatype <a href="#type-status">status</a> =
      <a href="#con-undefined">Undefined</a>
    | <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-invalid">Invalid</a>
  datatype <a href="#type-solver_kind">solver_kind</a> =
      <a href="#con-trivial">Trivial</a>
    | <a href="#con-random">Random</a>
    | <a href="#con-greedy">Greedy</a>
    | <a href="#con-lazyelementdegree">LazyElementDegree</a>
    | <a href="#con-elementdegreescaledgreedy">ElementDegreeScaledGreedy</a>
    | <a href="#con-steepestsearch">SteepestSearch</a>
    | <a href="#con-guidedlocalsearch">GuidedLocalSearch</a>
    | <a href="#con-guidedtabusearch">GuidedTabuSearch</a>
    | <a href="#con-cft">Cft</a>
    | <a href="#con-exactmilp">ExactMilp</a>
    | <a href="#con-exactcpsat">ExactCpSat</a>
  type <a href="#type-cft_options">cft_options</a> = {
    <a href="#fld-cft_options.maxsubgradientiters">maxSubgradientIters</a> : int,
    <a href="#fld-cft_options.initialstepsize">initialStepSize</a> : real,
    <a href="#fld-cft_options.maxpricingrounds">maxPricingRounds</a> : int,
    <a href="#fld-cft_options.maxcoremultiplier">maxCoreMultiplier</a> : int
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.solver">solver</a> : solver_kind,
    <a href="#fld-options.maxiterations">maxIterations</a> : int,
    <a href="#fld-options.glslambda">glsLambda</a> : real,
    <a href="#fld-options.tabutenure">tabuTenure</a> : int,
    <a href="#fld-options.pruneafter">pruneAfter</a> : bool,
    <a href="#fld-options.cft">cft</a> : cft_options,
    <a href="#fld-options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.selected">selected</a> : bool vector,
    <a href="#fld-solution.selectedsubsets">selectedSubsets</a> : int list,
    <a href="#fld-solution.cost">cost</a> : real,
    <a href="#fld-solution.lowerbound">lowerBound</a> : real,
    <a href="#fld-solution.isoptimal">isOptimal</a> : bool,
    <a href="#fld-solution.isunicost">isUnicost</a> : bool,
    <a href="#fld-solution.cardinality">cardinality</a> : int,
    <a href="#fld-solution.algorithmname">algorithmName</a> : string,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-model_view">model_view</a> = {
    <a href="#fld-model_view.name">name</a> : string,
    <a href="#fld-model_view.numelements">numElements</a> : int,
    <a href="#fld-model_view.numsubsets">numSubsets</a> : int,
    <a href="#fld-model_view.subsetcosts">subsetCosts</a> : real vector,
    <a href="#fld-model_view.subsets">subsets</a> : int vector vector,
    <a href="#fld-model_view.elementrows">elementRows</a> : int vector vector,
    <a href="#fld-model_view.capacities">capacities</a> : capacity_constraint vector,
    <a href="#fld-model_view.isunicost">isUnicost</a> : bool,
    <a href="#fld-model_view.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-check_report">check_report</a> = {
    <a href="#fld-check_report.feasible">feasible</a> : bool,
    <a href="#fld-check_report.cost">cost</a> : real,
    <a href="#fld-check_report.uncoveredelements">uncoveredElements</a> : int list,
    <a href="#fld-check_report.violatedcapacities">violatedCapacities</a> : int list,
    <a href="#fld-check_report.violations">violations</a> : string list
  }
  val <a href="#val-defaultcftoptions">defaultCftOptions</a> : cft_options
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-solvertostring">solverToString</a> : solver_kind -&gt; string
  val <a href="#val-empty">empty</a> : unit -&gt; model
  val <a href="#val-withname">withName</a> : string * model -&gt; model
  val <a href="#val-withlimits">withLimits</a> : CombOptLimits.t * model -&gt; model
  val <a href="#val-fromsubsets">fromSubsets</a> : CombOptLimits.t -&gt; {
    <a href="#fld-fromsubsets.name">name</a> : string,
    <a href="#fld-fromsubsets.numelements">numElements</a> : int option,
    <a href="#fld-fromsubsets.subsets">subsets</a> : (real * int list) list,
    <a href="#fld-fromsubsets.capacities">capacities</a> : capacity_constraint list
  } -&gt; model
  val <a href="#val-addsubset">addSubset</a> : {<a href="#fld-addsubset.cost">cost</a> : real, <a href="#fld-addsubset.elements">elements</a> : int list} -&gt; model -&gt; int * model
  val <a href="#val-addcapacityconstraint">addCapacityConstraint</a> : capacity_constraint -&gt; model -&gt; model
  val <a href="#val-numelements">numElements</a> : model -&gt; int
  val <a href="#val-numsubsets">numSubsets</a> : model -&gt; int
  val <a href="#val-numnonzeros">numNonzeros</a> : model -&gt; int
  val <a href="#val-isunicost">isUnicost</a> : model -&gt; bool
  val <a href="#val-inspect">inspect</a> : model -&gt; model_view
  val <a href="#val-reducedcosts">reducedCosts</a> : model * real vector -&gt; real vector
  val <a href="#val-pruneredundant">pruneRedundant</a> : model * bool vector -&gt; bool vector
  val <a href="#val-solve">solve</a> : options -&gt; model -&gt; solution
  val <a href="#val-solvewithrng">solveWithRng</a> : options -&gt; Random.gen -&gt; model -&gt; solution * Random.gen
  val <a href="#val-solvefrominitial">solveFromInitial</a> : options -&gt; Random.gen -&gt; model * bool vector -&gt; solution * Random.gen
  val <a href="#val-solvesubmodel">solveSubmodel</a> : options -&gt; Random.gen -&gt; model * int vector * bool vector -&gt; solution * Random.gen
  val <a href="#val-checksolution">checkSolution</a> : model * bool vector -&gt; check_report
end
</pre>

### <a name="type-model"></a>`model`

```sml
type model
```

Abstract immutable weighted and optionally capacitated set cover model.

### <a name="type-capacity_term"></a>`capacity_term`

```sml
type capacity_term = {
  subset : int,
  element : int,
  weight : IntInf.int
}
```

Single `(subset, element, weight)` term inside a capacity constraint.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-capacity_term.subset"></a>`subset` | `int` | 0-based subset index. |
| <a name="fld-capacity_term.element"></a>`element` | `int` | 0-based element index. |
| <a name="fld-capacity_term.weight"></a>`weight` | `IntInf.int` | Signed integer resource weight. |

### <a name="type-capacity_constraint"></a>`capacity_constraint`

```sml
type capacity_constraint = {
  terms : capacity_term vector,
  minCapacity : IntInf.int option,
  maxCapacity : IntInf.int option
}
```

Side capacity constraint matching OR-Tools CapacityConstraintProto.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-capacity_constraint.terms"></a>`terms` | `capacity_term vector` | Canonical `(subset, element, weight)` terms. |
| <a name="fld-capacity_constraint.mincapacity"></a>`minCapacity` | `IntInf.int option` | Optional minimum total weight (`NONE` if unbounded below). |
| <a name="fld-capacity_constraint.maxcapacity"></a>`maxCapacity` | `IntInf.int option` | Optional maximum total weight (`NONE` if unbounded above). |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Undefined
  | Optimal
  | Feasible
  | Infeasible
  | Invalid
```

Solver termination outcome aligned with OR-Tools SetCoverSolutionResponse status.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-undefined"></a>`Undefined` |  | Solver status unspecified. |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal feasible cover found. |
| <a name="con-feasible"></a>`Feasible` |  | Feasible cover found without optimality proof. |
| <a name="con-infeasible"></a>`Infeasible` |  | No feasible cover exists (uncoverable element or violated capacities). |
| <a name="con-invalid"></a>`Invalid` |  | Model failed structural validation. |

### <a name="type-solver_kind"></a>`solver_kind`

```sml
datatype solver_kind =
    Trivial
  | Random
  | Greedy
  | LazyElementDegree
  | ElementDegreeScaledGreedy
  | SteepestSearch
  | GuidedLocalSearch
  | GuidedTabuSearch
  | Cft
  | ExactMilp
  | ExactCpSat
```

Set cover heuristic, Lagrangian dual, or exact solver selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trivial"></a>`Trivial` |  | Trivial sequential subset selection. |
| <a name="con-random"></a>`Random` |  | Randomized covering driven by explicit `Random.gen`. |
| <a name="con-greedy"></a>`Greedy` |  | Chvatal greedy minimizing cost per newly covered element. |
| <a name="con-lazyelementdegree"></a>`LazyElementDegree` |  | Lazy priority-queue greedy updating marginal gains on demand. |
| <a name="con-elementdegreescaledgreedy"></a>`ElementDegreeScaledGreedy` |  | Greedy weighting elements by inverse cover frequency. |
| <a name="con-steepestsearch"></a>`SteepestSearch` |  | Steepest-descent 1-to-k swap local search. |
| <a name="con-guidedlocalsearch"></a>`GuidedLocalSearch` |  | Guided Local Search (GLS) with adaptive subset cost penalties. |
| <a name="con-guidedtabusearch"></a>`GuidedTabuSearch` |  | Guided Tabu Search with aspiration and recency tenure. |
| <a name="con-cft"></a>`Cft` |  | Caprara-Fischetti-Toth Lagrangian dual, core pricing, and primal greedy. |
| <a name="con-exactmilp"></a>`ExactMilp` |  | Exact branch-and-cut MILP solve via `OptMilp`. |
| <a name="con-exactcpsat"></a>`ExactCpSat` |  | Exact hybrid CP-SAT solve via `CpSolver`. |

### <a name="type-cft_options"></a>`cft_options`

```sml
type cft_options = {
  maxSubgradientIters : int,
  initialStepSize : real,
  maxPricingRounds : int,
  maxCoreMultiplier : int
}
```

Configuration parameters for the Caprara-Fischetti-Toth ([`Cft`](#con-cft)) solver.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cft_options.maxsubgradientiters"></a>`maxSubgradientIters` | `int` | Maximum subgradient ascent iterations per pricing phase. |
| <a name="fld-cft_options.initialstepsize"></a>`initialStepSize` | `real` | Initial Polyak step-size scaling factor (`> 0.0`). |
| <a name="fld-cft_options.maxpricingrounds"></a>`maxPricingRounds` | `int` | Maximum core pricing and column-fixing outer rounds (`>= 1`). |
| <a name="fld-cft_options.maxcoremultiplier"></a>`maxCoreMultiplier` | `int` | Target core size multiplier relative to [`numElements`](#val-numelements) (`>= 1`). |

### <a name="type-options"></a>`options`

```sml
type options = {
  solver : solver_kind,
  maxIterations : int,
  glsLambda : real,
  tabuTenure : int,
  pruneAfter : bool,
  cft : cft_options,
  limits : CombOptLimits.t
}
```

Solver configuration options for [`solve`](#val-solve), [`solveWithRng`](#val-solvewithrng), and [`solveSubmodel`](#val-solvesubmodel).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.solver"></a>`solver` | `solver_kind` | Selected heuristic or exact algorithm. |
| <a name="fld-options.maxiterations"></a>`maxIterations` | `int` | Maximum search iterations (capped by `limits.maxIterations`). |
| <a name="fld-options.glslambda"></a>`glsLambda` | `real` | Guided Local Search penalty scaling coefficient (`>= 0.0`). |
| <a name="fld-options.tabutenure"></a>`tabuTenure` | `int` | Tabu tenure in iterations for [`GuidedTabuSearch`](#con-guidedtabusearch) (`>= 1`). |
| <a name="fld-options.pruneafter"></a>`pruneAfter` | `bool` | Run [`pruneRedundant`](#val-pruneredundant) on heuristic solutions before returning. |
| <a name="fld-options.cft"></a>`cft` | `cft_options` | Caprara-Fischetti-Toth subgradient and pricing parameters. |
| <a name="fld-options.limits"></a>`limits` | `CombOptLimits.t` | Pre-allocation and iteration resource limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  selected : bool vector,
  selectedSubsets : int list,
  cost : real,
  lowerBound : real,
  isOptimal : bool,
  isUnicost : bool,
  cardinality : int,
  algorithmName : string,
  iterations : int
}
```

Complete set cover solution carrying proven lower bound and diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.selected"></a>`selected` | `bool vector` | Boolean subset selection vector of length [`numSubsets`](#val-numsubsets). |
| <a name="fld-solution.selectedsubsets"></a>`selectedSubsets` | `int list` | Sorted 0-based indices of selected subsets. |
| <a name="fld-solution.cost"></a>`cost` | `real` | Total cost of selected subsets. |
| <a name="fld-solution.lowerbound"></a>`lowerBound` | `real` | Proven lower bound (`0.0` if none computed). |
| <a name="fld-solution.isoptimal"></a>`isOptimal` | `bool` | `true` iff optimality was proven. |
| <a name="fld-solution.isunicost"></a>`isUnicost` | `bool` | `true` iff all subset costs equal `1.0`. |
| <a name="fld-solution.cardinality"></a>`cardinality` | `int` | Number of selected subsets. |
| <a name="fld-solution.algorithmname"></a>`algorithmName` | `string` | Canonical name of the algorithm executed. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Number of solver iterations performed. |

### <a name="type-model_view"></a>`model_view`

```sml
type model_view = {
  name : string,
  numElements : int,
  numSubsets : int,
  subsetCosts : real vector,
  subsets : int vector vector,
  elementRows : int vector vector,
  capacities : capacity_constraint vector,
  isUnicost : bool,
  limits : CombOptLimits.t
}
```

Read-only structural snapshot of an immutable [`SetCover.model`](#type-model).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_view.name"></a>`name` | `string` | Model name. |
| <a name="fld-model_view.numelements"></a>`numElements` | `int` | Number of elements (rows). |
| <a name="fld-model_view.numsubsets"></a>`numSubsets` | `int` | Number of subsets (columns). |
| <a name="fld-model_view.subsetcosts"></a>`subsetCosts` | `real vector` | Non-negative cost of each subset. |
| <a name="fld-model_view.subsets"></a>`subsets` | `int vector vector` | CSC view: sorted element indices per subset. |
| <a name="fld-model_view.elementrows"></a>`elementRows` | `int vector vector` | CSR view: sorted subset indices covering each element. |
| <a name="fld-model_view.capacities"></a>`capacities` | `capacity_constraint vector` | Attached capacity side-constraints. |
| <a name="fld-model_view.isunicost"></a>`isUnicost` | `bool` | `true` iff all subset costs equal `1.0`. |
| <a name="fld-model_view.limits"></a>`limits` | `CombOptLimits.t` | Active resource limits. |

### <a name="type-check_report"></a>`check_report`

```sml
type check_report = {
  feasible : bool,
  cost : real,
  uncoveredElements : int list,
  violatedCapacities : int list,
  violations : string list
}
```

Independent feasibility and cost verification report returned by [`checkSolution`](#val-checksolution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check_report.feasible"></a>`feasible` | `bool` | `true` iff all elements are covered and all capacities hold. |
| <a name="fld-check_report.cost"></a>`cost` | `real` | Recomputed total cost of selected subsets. |
| <a name="fld-check_report.uncoveredelements"></a>`uncoveredElements` | `int list` | Sorted 0-based indices of uncovered elements. |
| <a name="fld-check_report.violatedcapacities"></a>`violatedCapacities` | `int list` | Sorted 0-based indices of violated capacity constraints. |
| <a name="fld-check_report.violations"></a>`violations` | `string list` | Human-readable violation messages. |

### <a name="val-defaultcftoptions"></a>`defaultCftOptions`

```sml
val defaultCftOptions : cft_options
```

Default Caprara-Fischetti-Toth parameters.

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default set cover options ([`Cft`](#con-cft), `pruneAfter = true`, [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase status name of `st`.

### <a name="val-solvertostring"></a>`solverToString`

```sml
val solverToString : solver_kind -> string
```

`solverToString k` returns the canonical ASCII name of solver kind `k`.

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> model
```

`empty ()` creates an empty set cover model with [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default).

### <a name="val-withname"></a>`withName`

```sml
val withName : string * model -> model
```

`withName (name, m)` returns a copy of `m` with model name set to `name`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : CombOptLimits.t * model -> model
```

`withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `LimitExceeded` if `lim` is invalid or exceeded by `m`.

### <a name="val-fromsubsets"></a>`fromSubsets`

```sml
val fromSubsets : CombOptLimits.t -> {
  name : string,
  numElements : int option,
  subsets : (real * int list) list,
  capacities : capacity_constraint list
} -> model
```

`fromSubsets lim spec` builds an immutable CSR/CSC set cover model from subset list `spec`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid costs, negative indices, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsubsets.name"></a>`name` | `string` |  |
| <a name="fld-fromsubsets.numelements"></a>`numElements` | `int option` |  |
| <a name="fld-fromsubsets.subsets"></a>`subsets` | `(real * int list) list` |  |
| <a name="fld-fromsubsets.capacities"></a>`capacities` | `capacity_constraint list` |  |

### <a name="val-addsubset"></a>`addSubset`

```sml
val addSubset : {cost : real, elements : int list} -> model -> int * model
```

`addSubset {cost, elements} m` appends a subset to `m`, returning `(subsetIdx, m')`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid cost, negative element, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsubset.cost"></a>`cost` | `real` |  |
| <a name="fld-addsubset.elements"></a>`elements` | `int list` |  |

### <a name="val-addcapacityconstraint"></a>`addCapacityConstraint`

```sml
val addCapacityConstraint : capacity_constraint -> model -> model
```

`addCapacityConstraint cap m` attaches capacity side-constraint `cap` to `m`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid bounds, out-of-range subset/element, or duplicate terms.

### <a name="val-numelements"></a>`numElements`

```sml
val numElements : model -> int
```

`numElements m` returns the number of elements (rows) in `m`.

### <a name="val-numsubsets"></a>`numSubsets`

```sml
val numSubsets : model -> int
```

`numSubsets m` returns the number of subsets (columns) in `m`.

### <a name="val-numnonzeros"></a>`numNonzeros`

```sml
val numNonzeros : model -> int
```

`numNonzeros m` returns the total number of `(element, subset)` incidences in `m`.

### <a name="val-isunicost"></a>`isUnicost`

```sml
val isUnicost : model -> bool
```

`isUnicost m` returns `true` iff every subset in `m` has cost `1.0`.

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : model -> model_view
```

`inspect m` returns a complete read-only [`model_view`](#type-model_view) snapshot of `m`.

### <a name="val-reducedcosts"></a>`reducedCosts`

```sml
val reducedCosts : model * real vector -> real vector
```

`reducedCosts (m, duals)` computes Lagrangian reduced costs `c_j - sum_{i in S_j} duals[i]`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` if `Vector.length duals <> numElements m`.

### <a name="val-pruneredundant"></a>`pruneRedundant`

```sml
val pruneRedundant : model * bool vector -> bool vector
```

`pruneRedundant (m, selected)` removes redundant subsets in decreasing cost order preserving feasibility.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` if `Vector.length selected <> numSubsets m`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> model -> solution
```

`solve opts m` solves `m` deterministically using a fixed default RNG seed.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options or exceeded limits.

### <a name="val-solvewithrng"></a>`solveWithRng`

```sml
val solveWithRng : options -> Random.gen -> model -> solution * Random.gen
```

`solveWithRng opts rng m` solves `m` using explicit `rng` and returns `(solution, rng')`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options or exceeded limits.

### <a name="val-solvefrominitial"></a>`solveFromInitial`

```sml
val solveFromInitial : options -> Random.gen -> model * bool vector -> solution * Random.gen
```

`solveFromInitial opts rng (m, initSel)` improves or repairs initial selection `initSel` on `m`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options, mismatched selection length, or exceeded limits.

### <a name="val-solvesubmodel"></a>`solveSubmodel`

```sml
val solveSubmodel : options -> Random.gen -> model * int vector * bool vector -> solution * Random.gen
```

`solveSubmodel opts rng (m, focusSubsets, fixedSel)` optimizes only `focusSubsets` keeping other subsets fixed to `fixedSel`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid options, out-of-range focus indices, or exceeded limits.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : model * bool vector -> check_report
```

`checkSolution (m, selected)` independently verifies full element coverage, capacities, and total cost.

## See also

[`COMBOPT_ERROR`](../sig/COMBOPT_ERROR.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md), `OPT_MILP`, `CP_SOLVER`

---

<sub>Generated by runedoc from lib/math/combopt/set\_cover\_sig.sml; do not edit.</sub>
