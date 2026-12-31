# structure SetCover

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **SetCover**

|  |  |
| --- | --- |
| Signature | [`SET_COVER`](../sig/SET_COVER.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/math/combopt/set\_cover.sml](../../../../../lib/math/combopt/set_cover.sml) |

## Synopsis

```sml
structure SetCover :> SET_COVER
```

Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers.

## Members

What each means is on [`SET_COVER`](../sig/SET_COVER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`capacity_constraint`](../sig/SET_COVER.md#type-capacity_constraint) | `{maxCapacity : IntInf.int option, minCapacity : IntInf.int option, terms : capacity_term vector}` |
| type | [`capacity_term`](../sig/SET_COVER.md#type-capacity_term) | `{element : int, subset : int, weight : IntInf.int}` |
| type | [`cft_options`](../sig/SET_COVER.md#type-cft_options) | `{initialStepSize : real, maxCoreMultiplier : int, maxPricingRounds : int, maxSubgradientIters : int}` |
| type | [`check_report`](../sig/SET_COVER.md#type-check_report) | `{cost : real, feasible : bool, uncoveredElements : int list, violatedCapacities : int list, violations : string list}` |
| type | [`model`](../sig/SET_COVER.md#type-model) | *a type of its own* |
| type | [`model_view`](../sig/SET_COVER.md#type-model_view) | `{capacities : capacity_constraint vector, elementRows : int vector vector, isUnicost : bool, limits : {maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int}, name : string, numElements : int, numSubsets : int, subsetCosts : real vector, subsets : int vector vector}` |
| type | [`options`](../sig/SET_COVER.md#type-options) | `{cft : cft_options, glsLambda : real, limits : {maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int}, maxIterations : int, pruneAfter : bool, solver : solver_kind, tabuTenure : int}` |
| type | [`solution`](../sig/SET_COVER.md#type-solution) | `{algorithmName : string, cardinality : int, cost : real, isOptimal : bool, isUnicost : bool, iterations : int, lowerBound : real, selected : bool vector, selectedSubsets : int list, status : status}` |
| datatype | [`solver_kind`](../sig/SET_COVER.md#type-solver_kind) | `Trivial` &#124; `Random` &#124; `Greedy` &#124; `LazyElementDegree` &#124; `ElementDegreeScaledGreedy` &#124; `SteepestSearch` &#124; `GuidedLocalSearch` &#124; `GuidedTabuSearch` &#124; `Cft` &#124; `ExactMilp` &#124; `ExactCpSat` |
| datatype | [`status`](../sig/SET_COVER.md#type-status) | `Undefined` &#124; `Optimal` &#124; `Feasible` &#124; `Infeasible` &#124; `Invalid` |
| val | [`addCapacityConstraint`](../sig/SET_COVER.md#val-addcapacityconstraint) | `capacity_constraint -> model -> model` |
| val | [`addSubset`](../sig/SET_COVER.md#val-addsubset) | `{cost : real, elements : int list} -> model -> int * model` |
| val | [`checkSolution`](../sig/SET_COVER.md#val-checksolution) | `model * bool vector -> check_report` |
| val | [`defaultCftOptions`](../sig/SET_COVER.md#val-defaultcftoptions) | `cft_options` |
| val | [`defaultOptions`](../sig/SET_COVER.md#val-defaultoptions) | `options` |
| val | [`empty`](../sig/SET_COVER.md#val-empty) | `unit -> model` |
| val | [`fromSubsets`](../sig/SET_COVER.md#val-fromsubsets) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> {capacities : capacity_constraint list, name : string, numElements : int option, subsets : (real * int list) list} -> model` |
| val | [`inspect`](../sig/SET_COVER.md#val-inspect) | `model -> model_view` |
| val | [`isUnicost`](../sig/SET_COVER.md#val-isunicost) | `model -> bool` |
| val | [`numElements`](../sig/SET_COVER.md#val-numelements) | `model -> int` |
| val | [`numNonzeros`](../sig/SET_COVER.md#val-numnonzeros) | `model -> int` |
| val | [`numSubsets`](../sig/SET_COVER.md#val-numsubsets) | `model -> int` |
| val | [`pruneRedundant`](../sig/SET_COVER.md#val-pruneredundant) | `model * bool vector -> bool vector` |
| val | [`reducedCosts`](../sig/SET_COVER.md#val-reducedcosts) | `model * real vector -> real vector` |
| val | [`solve`](../sig/SET_COVER.md#val-solve) | `options -> model -> solution` |
| val | [`solveFromInitial`](../sig/SET_COVER.md#val-solvefrominitial) | `options -> Random.gen -> model * bool vector -> solution * Random.gen` |
| val | [`solveSubmodel`](../sig/SET_COVER.md#val-solvesubmodel) | `options -> Random.gen -> model * int vector * bool vector -> solution * Random.gen` |
| val | [`solveWithRng`](../sig/SET_COVER.md#val-solvewithrng) | `options -> Random.gen -> model -> solution * Random.gen` |
| val | [`solverToString`](../sig/SET_COVER.md#val-solvertostring) | `solver_kind -> string` |
| val | [`statusToString`](../sig/SET_COVER.md#val-statustostring) | `status -> string` |
| val | [`withLimits`](../sig/SET_COVER.md#val-withlimits) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} * model -> model` |
| val | [`withName`](../sig/SET_COVER.md#val-withname) | `string * model -> model` |

---

<sub>Generated by runedoc from lib/math/combopt/set\_cover.sml; do not edit.</sub>
