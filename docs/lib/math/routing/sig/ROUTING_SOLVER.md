# signature ROUTING_SOLVER

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_SOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_solver\_sig.sml](../../../../../lib/math/routing/routing_solver_sig.sml) |

## Synopsis

```sml
signature ROUTING_SOLVER
structure RoutingSolver :> ROUTING_SOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingSolver`](../str/RoutingSolver.md) | Unified vehicle routing solver with 16 first-solution strategies, 26 local search neighborhood operators, and 5 deterministic metaheuristics. | [lib/math/routing/routing\_solver.sml](../../../../../lib/math/routing/routing_solver.sml) |

Unified vehicle routing solver with 16 first-solution strategies, 26 local
search neighborhood operators, and 5 deterministic metaheuristics.

Supports Greedy Descent, Guided Local Search (GLS), Simulated Annealing,
Tabu Search, and Iterated Local Search (ILS) with an optional CP-SAT
subsolver hook ([`solveWithSat`](#val-solvewithsat)).

**Equivalents** Google OR-Tools v10.0 `ortools/routing/routing.h`,
`parameters.proto`, `enums.proto`, `ils.proto`.

## Interface

<pre>
signature ROUTING_SOLVER =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-notsolved">NotSolved</a>
    | <a href="#con-optimal">Optimal</a>
    | <a href="#con-success">Success</a>
    | <a href="#con-partiallocaloptnotreached">PartialLocalOptNotReached</a>
    | <a href="#con-fail">Fail</a>
    | <a href="#con-faillimit">FailLimit</a>
    | <a href="#con-invalid">Invalid</a>
    | <a href="#con-infeasible">Infeasible</a>
  datatype <a href="#type-first_solution_strategy">first_solution_strategy</a> =
      <a href="#con-automatic">Automatic</a>
    | <a href="#con-pathcheapestarc">PathCheapestArc</a>
    | <a href="#con-pathmostconstrainedarc">PathMostConstrainedArc</a>
    | <a href="#con-evaluatorstrategy">EvaluatorStrategy</a>
    | <a href="#con-savings">Savings</a>
    | <a href="#con-parallelsavings">ParallelSavings</a>
    | <a href="#con-sweep">Sweep</a>
    | <a href="#con-christofides">Christofides</a>
    | <a href="#con-allunperformed">AllUnperformed</a>
    | <a href="#con-bestinsertion">BestInsertion</a>
    | <a href="#con-parallelcheapestinsertion">ParallelCheapestInsertion</a>
    | <a href="#con-sequentialcheapestinsertion">SequentialCheapestInsertion</a>
    | <a href="#con-localcheapestinsertion">LocalCheapestInsertion</a>
    | <a href="#con-localcheapestcostinsertion">LocalCheapestCostInsertion</a>
    | <a href="#con-globalcheapestarc">GlobalCheapestArc</a>
    | <a href="#con-localcheapestarc">LocalCheapestArc</a>
    | <a href="#con-firstunboundminvalue">FirstUnboundMinValue</a>
  datatype <a href="#type-metaheuristic">metaheuristic</a> =
      <a href="#con-metaautomatic">MetaAutomatic</a>
    | <a href="#con-greedydescent">GreedyDescent</a>
    | <a href="#con-guidedlocalsearch">GuidedLocalSearch</a>
    | <a href="#con-simulatedannealing">SimulatedAnnealing</a>
    | <a href="#con-tabusearch">TabuSearch</a>
    | <a href="#con-generictabusearch">GenericTabuSearch</a>
    | <a href="#con-iteratedlocalsearch">IteratedLocalSearch</a>
  type <a href="#type-ls_operators">ls_operators</a> = {
    <a href="#fld-ls_operators.relocate">relocate</a> : bool,
    <a href="#fld-ls_operators.relocatepair">relocatePair</a> : bool,
    <a href="#fld-ls_operators.lightrelocatepair">lightRelocatePair</a> : bool,
    <a href="#fld-ls_operators.relocateneighbors">relocateNeighbors</a> : bool,
    <a href="#fld-ls_operators.relocatesubtrip">relocateSubtrip</a> : bool,
    <a href="#fld-ls_operators.exchange">exchange</a> : bool,
    <a href="#fld-ls_operators.exchangepair">exchangePair</a> : bool,
    <a href="#fld-ls_operators.exchangesubtrip">exchangeSubtrip</a> : bool,
    <a href="#fld-ls_operators.cross">cross</a> : bool,
    <a href="#fld-ls_operators.relocateexpensivechain">relocateExpensiveChain</a> : bool,
    <a href="#fld-ls_operators.twoopt">twoOpt</a> : bool,
    <a href="#fld-ls_operators.oropt">orOpt</a> : bool,
    <a href="#fld-ls_operators.linkernighan">linKernighan</a> : bool,
    <a href="#fld-ls_operators.tspopt">tspOpt</a> : bool,
    <a href="#fld-ls_operators.makeactive">makeActive</a> : bool,
    <a href="#fld-ls_operators.relocateandmakeactive">relocateAndMakeActive</a> : bool,
    <a href="#fld-ls_operators.makeinactive">makeInactive</a> : bool,
    <a href="#fld-ls_operators.makechaininactive">makeChainInactive</a> : bool,
    <a href="#fld-ls_operators.swapactive">swapActive</a> : bool,
    <a href="#fld-ls_operators.swapactivechain">swapActiveChain</a> : bool,
    <a href="#fld-ls_operators.extendedswapactive">extendedSwapActive</a> : bool,
    <a href="#fld-ls_operators.pathlns">pathLns</a> : bool,
    <a href="#fld-ls_operators.fullpathlns">fullPathLns</a> : bool,
    <a href="#fld-ls_operators.inactivelns">inactiveLns</a> : bool,
    <a href="#fld-ls_operators.insertionlns">insertionLns</a> : bool,
    <a href="#fld-ls_operators.globalcheapestinsertionlns">globalCheapestInsertionLns</a> : bool
  }
  datatype <a href="#type-cooling_schedule">cooling_schedule</a> =
      <a href="#con-exponentialcooling">ExponentialCooling</a>
    | <a href="#con-linearcooling">LinearCooling</a>
  datatype <a href="#type-ils_ruin">ils_ruin</a> =
      <a href="#con-sisrruin">SisrRuin</a> of {<a href="#fld-sisrruin.maxsequencesize">maxSequenceSize</a> : int, <a href="#fld-sisrruin.avgremovedvisits">avgRemovedVisits</a> : int, <a href="#fld-sisrruin.bypassfactor">bypassFactor</a> : real}
    | <a href="#con-randomwalkruin">RandomWalkRuin</a> of {<a href="#fld-randomwalkruin.numremovedvisits">numRemovedVisits</a> : int}
    | <a href="#con-spatiallycloseroutesruin">SpatiallyCloseRoutesRuin</a> of {<a href="#fld-spatiallycloseroutesruin.numruinedroutes">numRuinedRoutes</a> : int}
    | <a href="#con-worstremovalruin">WorstRemovalRuin</a> of {<a href="#fld-worstremovalruin.numremovedvisits">numRemovedVisits</a> : int}
  datatype <a href="#type-ils_recreate">ils_recreate</a> =
      <a href="#con-blinkinsertion">BlinkInsertion</a> of {<a href="#fld-blinkinsertion.blinkrate">blinkRate</a> : real}
    | <a href="#con-regretinsertion">RegretInsertion</a> of {<a href="#fld-regretinsertion.k">k</a> : int}
    | <a href="#con-localcheapestrecreate">LocalCheapestRecreate</a>
    | <a href="#con-globalcheapestrecreate">GlobalCheapestRecreate</a>
  datatype <a href="#type-ils_acceptance">ils_acceptance</a> =
      <a href="#con-greedyacceptance">GreedyAcceptance</a> of {<a href="#fld-greedyacceptance.lateacceptancewindow">lateAcceptanceWindow</a> : int}
    | <a href="#con-simulatedannealingacceptance">SimulatedAnnealingAcceptance</a> of {
        <a href="#fld-simulatedannealingacceptance.cooling">cooling</a> : cooling_schedule,
        <a href="#fld-simulatedannealingacceptance.initialtemp">initialTemp</a> : real,
        <a href="#fld-simulatedannealingacceptance.finaltemp">finalTemp</a> : real,
        <a href="#fld-simulatedannealingacceptance.automatictemp">automaticTemp</a> : bool
      }
    | <a href="#con-thresholdacceptance">ThresholdAcceptance</a> of {
        <a href="#fld-thresholdacceptance.cooling">cooling</a> : cooling_schedule,
        <a href="#fld-thresholdacceptance.initialthreshold">initialThreshold</a> : real,
        <a href="#fld-thresholdacceptance.finalthreshold">finalThreshold</a> : real
      }
    | <a href="#con-recordtorecordacceptance">RecordToRecordAcceptance</a> of {<a href="#fld-recordtorecordacceptance.deviation">deviation</a> : IntInf.int}
  type <a href="#type-ils_options">ils_options</a> = {
    <a href="#fld-ils_options.ruinstrategies">ruinStrategies</a> : ils_ruin list,
    <a href="#fld-ils_options.recreate">recreate</a> : ils_recreate,
    <a href="#fld-ils_options.improveperturbed">improvePerturbed</a> : bool,
    <a href="#fld-ils_options.acceptance">acceptance</a> : ils_acceptance,
    <a href="#fld-ils_options.maxiterations">maxIterations</a> : int
  }
  type <a href="#type-search_parameters">search_parameters</a> = {
    <a href="#fld-search_parameters.firstsolution">firstSolution</a> : first_solution_strategy,
    <a href="#fld-search_parameters.metaheuristic">metaheuristic</a> : metaheuristic,
    <a href="#fld-search_parameters.operators">operators</a> : ls_operators,
    <a href="#fld-search_parameters.ils">ils</a> : ils_options option,
    <a href="#fld-search_parameters.glslambda">glsLambda</a> : real,
    <a href="#fld-search_parameters.glsresetonnewbest">glsResetOnNewBest</a> : bool,
    <a href="#fld-search_parameters.sainitialtemp">saInitialTemp</a> : real,
    <a href="#fld-search_parameters.safinaltemp">saFinalTemp</a> : real,
    <a href="#fld-search_parameters.tabutenure">tabuTenure</a> : int,
    <a href="#fld-search_parameters.christofidesuseminmatching">christofidesUseMinMatching</a> : bool,
    <a href="#fld-search_parameters.usecpsat">useCpSat</a> : bool,
    <a href="#fld-search_parameters.maxlssteps">maxLsSteps</a> : int,
    <a href="#fld-search_parameters.maxsolutions">maxSolutions</a> : int,
    <a href="#fld-search_parameters.seed">seed</a> : Word64.word,
    <a href="#fld-search_parameters.limits">limits</a> : RoutingLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.routes">routes</a> : int list vector,
    <a href="#fld-solution.unperformed">unperformed</a> : int list,
    <a href="#fld-solution.totalcost">totalCost</a> : IntInf.int,
    <a href="#fld-solution.costs">costs</a> : RoutingChecker.cost_breakdown,
    <a href="#fld-solution.schedules">schedules</a> : RoutingChecker.dim_schedule list,
    <a href="#fld-solution.lssteps">lsSteps</a> : int,
    <a href="#fld-solution.solutionsfound">solutionsFound</a> : int
  }
  val <a href="#val-defaultoperators">defaultOperators</a> : ls_operators
  val <a href="#val-alloperatorsoff">allOperatorsOff</a> : ls_operators
  val <a href="#val-defaultilsoptions">defaultIlsOptions</a> : ils_options
  val <a href="#val-defaultparameters">defaultParameters</a> : search_parameters
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-strategytostring">strategyToString</a> : first_solution_strategy -&gt; string
  val <a href="#val-metaheuristictostring">metaheuristicToString</a> : metaheuristic -&gt; string
  val <a href="#val-solve">solve</a> : search_parameters -&gt; RoutingModel.t -&gt; solution
  val <a href="#val-solvewithsat">solveWithSat</a> : (RoutingModel.t -&gt; solution option) option -&gt; search_parameters -&gt; RoutingModel.t -&gt; solution
  val <a href="#val-solvefromroutes">solveFromRoutes</a> : search_parameters -&gt; RoutingModel.t * int list vector -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    NotSolved
  | Optimal
  | Success
  | PartialLocalOptNotReached
  | Fail
  | FailLimit
  | Invalid
  | Infeasible
```

Algebraic termination outcome mirroring OR-Tools `RoutingSearchStatus`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notsolved"></a>`NotSolved` |  | Search has not been invoked. |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal solution found (for example via exact subsolver). |
| <a name="con-success"></a>`Success` |  | Feasible solution found and local search reached a local optimum. |
| <a name="con-partiallocaloptnotreached"></a>`PartialLocalOptNotReached` |  | Feasible solution found before search step or solution limits expired. |
| <a name="con-fail"></a>`Fail` |  | No feasible solution was found by the selected strategy. |
| <a name="con-faillimit"></a>`FailLimit` |  | Resource or search limit expired before any feasible solution was found. |
| <a name="con-invalid"></a>`Invalid` |  | Model or search parameters failed validation. |
| <a name="con-infeasible"></a>`Infeasible` |  | Model was proven structurally infeasible. |

### <a name="type-first_solution_strategy"></a>`first_solution_strategy`

```sml
datatype first_solution_strategy =
    Automatic
  | PathCheapestArc
  | PathMostConstrainedArc
  | EvaluatorStrategy
  | Savings
  | ParallelSavings
  | Sweep
  | Christofides
  | AllUnperformed
  | BestInsertion
  | ParallelCheapestInsertion
  | SequentialCheapestInsertion
  | LocalCheapestInsertion
  | LocalCheapestCostInsertion
  | GlobalCheapestArc
  | LocalCheapestArc
  | FirstUnboundMinValue
```

First-solution construction heuristic mirroring OR-Tools `FirstSolutionStrategy`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-automatic"></a>`Automatic` |  | Selects a heuristic automatically from model structure. |
| <a name="con-pathcheapestarc"></a>`PathCheapestArc` |  | Extends each vehicle route by cheapest feasible next arc. |
| <a name="con-pathmostconstrainedarc"></a>`PathMostConstrainedArc` |  | Extends routes favoring fewest allowed vehicles and tightest windows. |
| <a name="con-evaluatorstrategy"></a>`EvaluatorStrategy` |  | Extends routes using [`RoutingModel.setFirstSolutionEvaluator`](../sig/ROUTING_MODEL.md#val-setfirstsolutionevaluator). |
| <a name="con-savings"></a>`Savings` |  | Sequential Clarke-Wright savings merge heuristic. |
| <a name="con-parallelsavings"></a>`ParallelSavings` |  | Parallel Clarke-Wright savings merge heuristic. |
| <a name="con-sweep"></a>`Sweep` |  | Wren-Holliday polar angle sweep around the depot. |
| <a name="con-christofides"></a>`Christofides` |  | Metric TSP tour via `GraphExact.christofides` split into vehicle routes. |
| <a name="con-allunperformed"></a>`AllUnperformed` |  | Leaves every visit unperformed (valid when all visits are optional). |
| <a name="con-bestinsertion"></a>`BestInsertion` |  | Global cheapest insertion using full exact model cost. |
| <a name="con-parallelcheapestinsertion"></a>`ParallelCheapestInsertion` |  | Parallel cheapest insertion across all routes by arc cost. |
| <a name="con-sequentialcheapestinsertion"></a>`SequentialCheapestInsertion` |  | Sequential vehicle-by-vehicle cheapest arc insertion. |
| <a name="con-localcheapestinsertion"></a>`LocalCheapestInsertion` |  | Priority-ordered farthest-first cheapest arc insertion. |
| <a name="con-localcheapestcostinsertion"></a>`LocalCheapestCostInsertion` |  | Priority-ordered farthest-first full model-cost insertion. |
| <a name="con-globalcheapestarc"></a>`GlobalCheapestArc` |  | Variable-based global cheapest arc chain construction. |
| <a name="con-localcheapestarc"></a>`LocalCheapestArc` |  | Index-ordered local cheapest successor construction. |
| <a name="con-firstunboundminvalue"></a>`FirstUnboundMinValue` |  | Index-ordered first feasible successor construction. |

### <a name="type-metaheuristic"></a>`metaheuristic`

```sml
datatype metaheuristic =
    MetaAutomatic
  | GreedyDescent
  | GuidedLocalSearch
  | SimulatedAnnealing
  | TabuSearch
  | GenericTabuSearch
  | IteratedLocalSearch
```

Local search metaheuristic selector mirroring OR-Tools `LocalSearchMetaheuristic` plus ILS.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-metaautomatic"></a>`MetaAutomatic` |  | Automatically selects Greedy Descent or Guided Local Search. |
| <a name="con-greedydescent"></a>`GreedyDescent` |  | Accepts strictly improving moves until reaching a local minimum. |
| <a name="con-guidedlocalsearch"></a>`GuidedLocalSearch` |  | Escapes local minima by penalizing high-utility arcs (`GLS`). |
| <a name="con-simulatedannealing"></a>`SimulatedAnnealing` |  | Probabilistic Boltzmann acceptance with geometric cooling (`SA`). |
| <a name="con-tabusearch"></a>`TabuSearch` |  | Arc-attribute tabu list with aspiration criterion. |
| <a name="con-generictabusearch"></a>`GenericTabuSearch` |  | Tabu search over route arc variables with aspiration criterion. |
| <a name="con-iteratedlocalsearch"></a>`IteratedLocalSearch` |  | Ruin-and-recreate perturbation with local search intensification (`ILS`). |

### <a name="type-ls_operators"></a>`ls_operators`

```sml
type ls_operators = {
  relocate : bool,
  relocatePair : bool,
  lightRelocatePair : bool,
  relocateNeighbors : bool,
  relocateSubtrip : bool,
  exchange : bool,
  exchangePair : bool,
  exchangeSubtrip : bool,
  cross : bool,
  relocateExpensiveChain : bool,
  twoOpt : bool,
  orOpt : bool,
  linKernighan : bool,
  tspOpt : bool,
  makeActive : bool,
  relocateAndMakeActive : bool,
  makeInactive : bool,
  makeChainInactive : bool,
  swapActive : bool,
  swapActiveChain : bool,
  extendedSwapActive : bool,
  pathLns : bool,
  fullPathLns : bool,
  inactiveLns : bool,
  insertionLns : bool,
  globalCheapestInsertionLns : bool
}
```

Individual enable/disable flags for all 26 local search neighborhood operators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ls_operators.relocate"></a>`relocate` | `bool` | Single-node inter- and intra-route relocate. |
| <a name="fld-ls_operators.relocatepair"></a>`relocatePair` | `bool` | Full pickup-and-delivery pair relocate. |
| <a name="fld-ls_operators.lightrelocatepair"></a>`lightRelocatePair` | `bool` | Pickup-and-delivery pair relocate adjacent to another pair. |
| <a name="fld-ls_operators.relocateneighbors"></a>`relocateNeighbors` | `bool` | Relocate short chain of nearby successor visits. |
| <a name="fld-ls_operators.relocatesubtrip"></a>`relocateSubtrip` | `bool` | Relocate a pickup-and-delivery-closed contiguous subtrip. |
| <a name="fld-ls_operators.exchange"></a>`exchange` | `bool` | Swap two single visits within or across routes. |
| <a name="fld-ls_operators.exchangepair"></a>`exchangePair` | `bool` | Swap two active pickup-and-delivery pairs across routes. |
| <a name="fld-ls_operators.exchangesubtrip"></a>`exchangeSubtrip` | `bool` | Swap two pickup-and-delivery-closed subtrips across routes. |
| <a name="fld-ls_operators.cross"></a>`cross` | `bool` | Inter-route 2-opt\* tail exchange between two routes. |
| <a name="fld-ls_operators.relocateexpensivechain"></a>`relocateExpensiveChain` | `bool` | Cut top expensive arcs and relocate the enclosed chain. |
| <a name="fld-ls_operators.twoopt"></a>`twoOpt` | `bool` | Intra-route segment reversal (`2-opt`). |
| <a name="fld-ls_operators.oropt"></a>`orOpt` | `bool` | Intra-route relocation of chains of length 1, 2, or 3. |
| <a name="fld-ls_operators.linkernighan"></a>`linKernighan` | `bool` | Intra-route variable-depth 2-opt/3-opt gain chains. |
| <a name="fld-ls_operators.tspopt"></a>`tspOpt` | `bool` | Exact sliding-window Held-Karp DP via `GraphExact.exactHamiltonianPath`. |
| <a name="fld-ls_operators.makeactive"></a>`makeActive` | `bool` | Insert an unperformed optional visit or P&amp;D pair. |
| <a name="fld-ls_operators.relocateandmakeactive"></a>`relocateAndMakeActive` | `bool` | Relocate an active visit while activating an unperformed visit. |
| <a name="fld-ls_operators.makeinactive"></a>`makeInactive` | `bool` | Drop an active optional visit or P&amp;D pair. |
| <a name="fld-ls_operators.makechaininactive"></a>`makeChainInactive` | `bool` | Drop a contiguous chain of active optional visits. |
| <a name="fld-ls_operators.swapactive"></a>`swapActive` | `bool` | Replace an active visit in-place with an inactive visit. |
| <a name="fld-ls_operators.swapactivechain"></a>`swapActiveChain` | `bool` | Replace a contiguous chain of active visits with an inactive visit. |
| <a name="fld-ls_operators.extendedswapactive"></a>`extendedSwapActive` | `bool` | Drop an active visit and insert an inactive visit anywhere. |
| <a name="fld-ls_operators.pathlns"></a>`pathLns` | `bool` | Destroy a random sub-path of a route and reinsert. |
| <a name="fld-ls_operators.fullpathlns"></a>`fullPathLns` | `bool` | Clear an entire route and reinsert its visits across the fleet. |
| <a name="fld-ls_operators.inactivelns"></a>`inactiveLns` | `bool` | Destroy neighbors of inactive visits and jointly reinsert. |
| <a name="fld-ls_operators.insertionlns"></a>`insertionLns` | `bool` | Destroy a close cluster around a random seed and reinsert. |
| <a name="fld-ls_operators.globalcheapestinsertionlns"></a>`globalCheapestInsertionLns` | `bool` | Destroy visits on expensive arcs and reinsert by global cost. |

### <a name="type-cooling_schedule"></a>`cooling_schedule`

```sml
datatype cooling_schedule =
    ExponentialCooling
  | LinearCooling
```

Cooling schedule profile for Simulated Annealing and Threshold acceptance.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exponentialcooling"></a>`ExponentialCooling` |  | Exponential decay `t0 * (t1 / t0)^p`. |
| <a name="con-linearcooling"></a>`LinearCooling` |  | Linear decay `t0 - p * (t0 - t1)`. |

### <a name="type-ils_ruin"></a>`ils_ruin`

```sml
datatype ils_ruin =
    SisrRuin of {maxSequenceSize : int, avgRemovedVisits : int, bypassFactor : real}
  | RandomWalkRuin of {numRemovedVisits : int}
  | SpatiallyCloseRoutesRuin of {numRuinedRoutes : int}
  | WorstRemovalRuin of {numRemovedVisits : int}
```

Ruin perturbation strategy for Iterated Local Search (ils.proto).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sisrruin"></a>`SisrRuin` | `{maxSequenceSize : int, avgRemovedVisits : int, bypassFactor : real}` | SISRs string removal. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sisrruin.maxsequencesize"></a>`maxSequenceSize` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sisrruin.avgremovedvisits"></a>`avgRemovedVisits` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sisrruin.bypassfactor"></a>`bypassFactor` | `real` |  |
| <a name="con-randomwalkruin"></a>`RandomWalkRuin` | `{numRemovedVisits : int}` | Random-walk removal jumping across nearby routes. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomwalkruin.numremovedvisits"></a>`numRemovedVisits` | `int` |  |
| <a name="con-spatiallycloseroutesruin"></a>`SpatiallyCloseRoutesRuin` | `{numRuinedRoutes : int}` | Removes spatially close complete routes. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spatiallycloseroutesruin.numruinedroutes"></a>`numRuinedRoutes` | `int` |  |
| <a name="con-worstremovalruin"></a>`WorstRemovalRuin` | `{numRemovedVisits : int}` | Removes visits with largest detour removal savings. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-worstremovalruin.numremovedvisits"></a>`numRemovedVisits` | `int` |  |

### <a name="type-ils_recreate"></a>`ils_recreate`

```sml
datatype ils_recreate =
    BlinkInsertion of {blinkRate : real}
  | RegretInsertion of {k : int}
  | LocalCheapestRecreate
  | GlobalCheapestRecreate
```

Recreate insertion strategy for Iterated Local Search.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-blinkinsertion"></a>`BlinkInsertion` | `{blinkRate : real}` | Randomized blink greedy cheapest insertion. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-blinkinsertion.blinkrate"></a>`blinkRate` | `real` |  |
| <a name="con-regretinsertion"></a>`RegretInsertion` | `{k : int}` | `k`\-regret insertion prioritizing high-opportunity-cost visits. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-regretinsertion.k"></a>`k` | `int` |  |
| <a name="con-localcheapestrecreate"></a>`LocalCheapestRecreate` |  | Parallel cheapest arc-cost reinsertion. |
| <a name="con-globalcheapestrecreate"></a>`GlobalCheapestRecreate` |  | Global full-model-cost reinsertion. |

### <a name="type-ils_acceptance"></a>`ils_acceptance`

```sml
datatype ils_acceptance =
    GreedyAcceptance of {lateAcceptanceWindow : int}
  | SimulatedAnnealingAcceptance of {
      cooling : cooling_schedule,
      initialTemp : real,
      finalTemp : real,
      automaticTemp : bool
    }
  | ThresholdAcceptance of {
      cooling : cooling_schedule,
      initialThreshold : real,
      finalThreshold : real
    }
  | RecordToRecordAcceptance of {deviation : IntInf.int}
```

Candidate acceptance criterion for Iterated Local Search (ils.proto).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-greedyacceptance"></a>`GreedyAcceptance` | `{lateAcceptanceWindow : int}` | Greedy descent or Late Acceptance Hill Climbing. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-greedyacceptance.lateacceptancewindow"></a>`lateAcceptanceWindow` | `int` |  |
| <a name="con-simulatedannealingacceptance"></a>`SimulatedAnnealingAcceptance` | `{ cooling : cooling_schedule, initialTemp : real, finalTemp : real, automaticTemp : bool }` | Probabilistic Boltzmann acceptance with configurable cooling. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simulatedannealingacceptance.cooling"></a>`cooling` | `cooling_schedule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simulatedannealingacceptance.initialtemp"></a>`initialTemp` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simulatedannealingacceptance.finaltemp"></a>`finalTemp` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simulatedannealingacceptance.automatictemp"></a>`automaticTemp` | `bool` |  |
| <a name="con-thresholdacceptance"></a>`ThresholdAcceptance` | `{ cooling : cooling_schedule, initialThreshold : real, finalThreshold : real }` | Deterministic threshold-accepting annealing. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thresholdacceptance.cooling"></a>`cooling` | `cooling_schedule` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thresholdacceptance.initialthreshold"></a>`initialThreshold` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thresholdacceptance.finalthreshold"></a>`finalThreshold` | `real` |  |
| <a name="con-recordtorecordacceptance"></a>`RecordToRecordAcceptance` | `{deviation : IntInf.int}` | Accepts solutions within `best + deviation`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-recordtorecordacceptance.deviation"></a>`deviation` | `IntInf.int` |  |

### <a name="type-ils_options"></a>`ils_options`

```sml
type ils_options = {
  ruinStrategies : ils_ruin list,
  recreate : ils_recreate,
  improvePerturbed : bool,
  acceptance : ils_acceptance,
  maxIterations : int
}
```

Iterated Local Search configuration mirroring `IteratedLocalSearchParameters`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ils_options.ruinstrategies"></a>`ruinStrategies` | `ils_ruin list` | One or more ruin operators applied cyclically across iterations. |
| <a name="fld-ils_options.recreate"></a>`recreate` | `ils_recreate` | Reinsertion operator repairing ruined routes. |
| <a name="fld-ils_options.improveperturbed"></a>`improvePerturbed` | `bool` | Whether to polish each perturbed candidate with Greedy Descent. |
| <a name="fld-ils_options.acceptance"></a>`acceptance` | `ils_acceptance` | Acceptance rule updating the ILS reference solution. |
| <a name="fld-ils_options.maxiterations"></a>`maxIterations` | `int` | Maximum number of ruin-and-recreate iterations (`> 0`). |

### <a name="type-search_parameters"></a>`search_parameters`

```sml
type search_parameters = {
  firstSolution : first_solution_strategy,
  metaheuristic : metaheuristic,
  operators : ls_operators,
  ils : ils_options option,
  glsLambda : real,
  glsResetOnNewBest : bool,
  saInitialTemp : real,
  saFinalTemp : real,
  tabuTenure : int,
  christofidesUseMinMatching : bool,
  useCpSat : bool,
  maxLsSteps : int,
  maxSolutions : int,
  seed : Word64.word,
  limits : RoutingLimits.t
}
```

Complete deterministic routing search configuration mirroring `RoutingSearchParameters`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-search_parameters.firstsolution"></a>`firstSolution` | `first_solution_strategy` | Construction strategy generating the initial solution. |
| <a name="fld-search_parameters.metaheuristic"></a>`metaheuristic` | `metaheuristic` | Local search metaheuristic guiding neighborhood improvement. |
| <a name="fld-search_parameters.operators"></a>`operators` | `ls_operators` | Toggle flags for all 26 local search operators. |
| <a name="fld-search_parameters.ils"></a>`ils` | `ils_options option` | Optional ILS settings (enables ILS when `SOME` or [`IteratedLocalSearch`](#con-iteratedlocalsearch)). |
| <a name="fld-search_parameters.glslambda"></a>`glsLambda` | `real` | Guided Local Search arc penalty scaling factor (`> 0.0`). |
| <a name="fld-search_parameters.glsresetonnewbest"></a>`glsResetOnNewBest` | `bool` | Whether GLS resets arc penalties on each new global best. |
| <a name="fld-search_parameters.sainitialtemp"></a>`saInitialTemp` | `real` | Initial Simulated Annealing temperature (`<= 0.0` for auto). |
| <a name="fld-search_parameters.safinaltemp"></a>`saFinalTemp` | `real` | Final Simulated Annealing temperature (`<= 0.0` for auto). |
| <a name="fld-search_parameters.tabutenure"></a>`tabuTenure` | `int` | Number of iterations a broken arc remains tabu (`>= 1`). |
| <a name="fld-search_parameters.christofidesuseminmatching"></a>`christofidesUseMinMatching` | `bool` | Whether [`Christofides`](#con-christofides) requests exact minimum matching. |
| <a name="fld-search_parameters.usecpsat"></a>`useCpSat` | `bool` | Whether to invoke an attached CP-SAT subsolver hook when supplied. |
| <a name="fld-search_parameters.maxlssteps"></a>`maxLsSteps` | `int` | Maximum local search candidate evaluations (`>= 0`). |
| <a name="fld-search_parameters.maxsolutions"></a>`maxSolutions` | `int` | Maximum improving solutions collected (`> 0`). |
| <a name="fld-search_parameters.seed"></a>`seed` | `Word64.word` | Explicit deterministic `Random` seed for SA, LNS, and ILS. |
| <a name="fld-search_parameters.limits"></a>`limits` | `RoutingLimits.t` | Resource caps bounding search steps, iterations, and sizes. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  routes : int list vector,
  unperformed : int list,
  totalCost : IntInf.int,
  costs : RoutingChecker.cost_breakdown,
  schedules : RoutingChecker.dim_schedule list,
  lsSteps : int,
  solutionsFound : int
}
```

Complete verified routing solution returned by [`solve`](#val-solve), [`solveWithSat`](#val-solvewithsat), and [`solveFromRoutes`](#val-solvefromroutes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Algebraic solver termination outcome. |
| <a name="fld-solution.routes"></a>`routes` | `int list vector` | Per-vehicle ordered visit index lists (excluding starts/ends). |
| <a name="fld-solution.unperformed"></a>`unperformed` | `int list` | Sorted list of visit indices left unperformed. |
| <a name="fld-solution.totalcost"></a>`totalCost` | `IntInf.int` | Exact total objective value (`0` when infeasible/failed). |
| <a name="fld-solution.costs"></a>`costs` | `RoutingChecker.cost_breakdown` | Detailed breakdown of arc, fixed, penalty, span, and soft costs. |
| <a name="fld-solution.schedules"></a>`schedules` | `RoutingChecker.dim_schedule list` | Verified per-dimension arrival and break schedules. |
| <a name="fld-solution.lssteps"></a>`lsSteps` | `int` | Total local search move evaluations executed. |
| <a name="fld-solution.solutionsfound"></a>`solutionsFound` | `int` | Total distinct feasible solutions discovered during search. |

### <a name="val-defaultoperators"></a>`defaultOperators`

```sml
val defaultOperators : ls_operators
```

Default local search operator suite with all 26 operators enabled.

### <a name="val-alloperatorsoff"></a>`allOperatorsOff`

```sml
val allOperatorsOff : ls_operators
```

Local search operator record with all 26 operators disabled.

### <a name="val-defaultilsoptions"></a>`defaultIlsOptions`

```sml
val defaultIlsOptions : ils_options
```

Default Iterated Local Search parameters (SISR + blink insertion + greedy polishing).

### <a name="val-defaultparameters"></a>`defaultParameters`

```sml
val defaultParameters : search_parameters
```

Default search parameters ([`Automatic`](#con-automatic), [`GuidedLocalSearch`](#con-guidedlocalsearch), deterministic seed `0w42`).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical ASCII name of status `st`.

### <a name="val-strategytostring"></a>`strategyToString`

```sml
val strategyToString : first_solution_strategy -> string
```

`strategyToString st` returns the canonical ASCII name of first-solution strategy `st`.

### <a name="val-metaheuristictostring"></a>`metaheuristicToString`

```sml
val metaheuristicToString : metaheuristic -> string
```

`metaheuristicToString mh` returns the canonical ASCII name of metaheuristic `mh`.

### <a name="val-solve"></a>`solve`

```sml
val solve : search_parameters -> RoutingModel.t -> solution
```

`solve params model` solves `model` deterministically under `params`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) only when `params` fails limit validation.

### <a name="val-solvewithsat"></a>`solveWithSat`

```sml
val solveWithSat : (RoutingModel.t -> solution option) option -> search_parameters -> RoutingModel.t -> solution
```

`solveWithSat satHook params model` solves `model`, invoking `satHook` first when `#useCpSat params` is `true`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) only when `params` fails limit validation.

### <a name="val-solvefromroutes"></a>`solveFromRoutes`

```sml
val solveFromRoutes : search_parameters -> RoutingModel.t * int list vector -> solution
```

`solveFromRoutes params (model, initRoutes)` improves feasible `initRoutes` via local search under `params`.

Returns `status = Invalid` if `initRoutes` violates any constraint of `model`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) only when `params` fails limit validation.

## See also

[`ROUTING_MODEL`](../sig/ROUTING_MODEL.md), [`ROUTING_CHECKER`](../sig/ROUTING_CHECKER.md), [`ROUTING_LIMITS`](../sig/ROUTING_LIMITS.md)

---

<sub>Generated by runedoc from lib/math/routing/routing\_solver\_sig.sml; do not edit.</sub>
