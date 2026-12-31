(* Unified vehicle routing solver with 16 first-solution strategies, 26 local
   search neighborhood operators, and 5 deterministic metaheuristics.

   Supports Greedy Descent, Guided Local Search (GLS), Simulated Annealing,
   Tabu Search, and Iterated Local Search (ILS) with an optional CP-SAT
   subsolver hook (`solveWithSat`).

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/routing.h`,
   `parameters.proto`, `enums.proto`, `ils.proto`.

   See also: `ROUTING_MODEL`, `ROUTING_CHECKER`, `ROUTING_LIMITS` *)
signature ROUTING_SOLVER =
sig
  (* Algebraic termination outcome mirroring OR-Tools `RoutingSearchStatus`. *)
  datatype status =
      NotSolved                 (* Search has not been invoked. *)
    | Optimal                   (* Proven optimal solution found (for example via exact subsolver). *)
    | Success                   (* Feasible solution found and local search reached a local optimum. *)
    | PartialLocalOptNotReached (* Feasible solution found before search step or solution limits expired. *)
    | Fail                      (* No feasible solution was found by the selected strategy. *)
    | FailLimit                 (* Resource or search limit expired before any feasible solution was found. *)
    | Invalid                   (* Model or search parameters failed validation. *)
    | Infeasible                (* Model was proven structurally infeasible. *)

  (* First-solution construction heuristic mirroring OR-Tools `FirstSolutionStrategy`. *)
  datatype first_solution_strategy =
      Automatic                   (* Selects a heuristic automatically from model structure. *)
    | PathCheapestArc             (* Extends each vehicle route by cheapest feasible next arc. *)
    | PathMostConstrainedArc      (* Extends routes favoring fewest allowed vehicles and tightest windows. *)
    | EvaluatorStrategy           (* Extends routes using `RoutingModel.setFirstSolutionEvaluator`. *)
    | Savings                     (* Sequential Clarke-Wright savings merge heuristic. *)
    | ParallelSavings             (* Parallel Clarke-Wright savings merge heuristic. *)
    | Sweep                       (* Wren-Holliday polar angle sweep around the depot. *)
    | Christofides                (* Metric TSP tour via `GraphExact.christofides` split into vehicle routes. *)
    | AllUnperformed              (* Leaves every visit unperformed (valid when all visits are optional). *)
    | BestInsertion               (* Global cheapest insertion using full exact model cost. *)
    | ParallelCheapestInsertion   (* Parallel cheapest insertion across all routes by arc cost. *)
    | SequentialCheapestInsertion (* Sequential vehicle-by-vehicle cheapest arc insertion. *)
    | LocalCheapestInsertion      (* Priority-ordered farthest-first cheapest arc insertion. *)
    | LocalCheapestCostInsertion  (* Priority-ordered farthest-first full model-cost insertion. *)
    | GlobalCheapestArc           (* Variable-based global cheapest arc chain construction. *)
    | LocalCheapestArc            (* Index-ordered local cheapest successor construction. *)
    | FirstUnboundMinValue        (* Index-ordered first feasible successor construction. *)

  (* Local search metaheuristic selector mirroring OR-Tools `LocalSearchMetaheuristic` plus ILS. *)
  datatype metaheuristic =
      MetaAutomatic       (* Automatically selects Greedy Descent or Guided Local Search. *)
    | GreedyDescent       (* Accepts strictly improving moves until reaching a local minimum. *)
    | GuidedLocalSearch   (* Escapes local minima by penalizing high-utility arcs (`GLS`). *)
    | SimulatedAnnealing  (* Probabilistic Boltzmann acceptance with geometric cooling (`SA`). *)
    | TabuSearch          (* Arc-attribute tabu list with aspiration criterion. *)
    | GenericTabuSearch   (* Tabu search over route arc variables with aspiration criterion. *)
    | IteratedLocalSearch (* Ruin-and-recreate perturbation with local search intensification (`ILS`). *)

  (* Individual enable/disable flags for all 26 local search neighborhood operators. *)
  type ls_operators = {
    relocate : bool,                   (* Single-node inter- and intra-route relocate. *)
    relocatePair : bool,               (* Full pickup-and-delivery pair relocate. *)
    lightRelocatePair : bool,          (* Pickup-and-delivery pair relocate adjacent to another pair. *)
    relocateNeighbors : bool,          (* Relocate short chain of nearby successor visits. *)
    relocateSubtrip : bool,            (* Relocate a pickup-and-delivery-closed contiguous subtrip. *)
    exchange : bool,                   (* Swap two single visits within or across routes. *)
    exchangePair : bool,               (* Swap two active pickup-and-delivery pairs across routes. *)
    exchangeSubtrip : bool,            (* Swap two pickup-and-delivery-closed subtrips across routes. *)
    cross : bool,                      (* Inter-route 2-opt* tail exchange between two routes. *)
    relocateExpensiveChain : bool,     (* Cut top expensive arcs and relocate the enclosed chain. *)
    twoOpt : bool,                     (* Intra-route segment reversal (`2-opt`). *)
    orOpt : bool,                      (* Intra-route relocation of chains of length 1, 2, or 3. *)
    linKernighan : bool,               (* Intra-route variable-depth 2-opt/3-opt gain chains. *)
    tspOpt : bool,                     (* Exact sliding-window Held-Karp DP via `GraphExact.exactHamiltonianPath`. *)
    makeActive : bool,                 (* Insert an unperformed optional visit or P&D pair. *)
    relocateAndMakeActive : bool,      (* Relocate an active visit while activating an unperformed visit. *)
    makeInactive : bool,               (* Drop an active optional visit or P&D pair. *)
    makeChainInactive : bool,          (* Drop a contiguous chain of active optional visits. *)
    swapActive : bool,                 (* Replace an active visit in-place with an inactive visit. *)
    swapActiveChain : bool,            (* Replace a contiguous chain of active visits with an inactive visit. *)
    extendedSwapActive : bool,         (* Drop an active visit and insert an inactive visit anywhere. *)
    pathLns : bool,                    (* Destroy a random sub-path of a route and reinsert. *)
    fullPathLns : bool,                (* Clear an entire route and reinsert its visits across the fleet. *)
    inactiveLns : bool,                (* Destroy neighbors of inactive visits and jointly reinsert. *)
    insertionLns : bool,               (* Destroy a close cluster around a random seed and reinsert. *)
    globalCheapestInsertionLns : bool  (* Destroy visits on expensive arcs and reinsert by global cost. *)
  }

  (* Cooling schedule profile for Simulated Annealing and Threshold acceptance. *)
  datatype cooling_schedule =
      ExponentialCooling (* Exponential decay `t0 * (t1 / t0)^p`. *)
    | LinearCooling      (* Linear decay `t0 - p * (t0 - t1)`. *)

  (* Ruin perturbation strategy for Iterated Local Search (ils.proto). *)
  datatype ils_ruin =
      SisrRuin of {maxSequenceSize : int, avgRemovedVisits : int, bypassFactor : real} (* SISRs string removal. *)
    | RandomWalkRuin of {numRemovedVisits : int}       (* Random-walk removal jumping across nearby routes. *)
    | SpatiallyCloseRoutesRuin of {numRuinedRoutes : int} (* Removes spatially close complete routes. *)
    | WorstRemovalRuin of {numRemovedVisits : int}     (* Removes visits with largest detour removal savings. *)

  (* Recreate insertion strategy for Iterated Local Search. *)
  datatype ils_recreate =
      BlinkInsertion of {blinkRate : real} (* Randomized blink greedy cheapest insertion. *)
    | RegretInsertion of {k : int}         (* `k`-regret insertion prioritizing high-opportunity-cost visits. *)
    | LocalCheapestRecreate                (* Parallel cheapest arc-cost reinsertion. *)
    | GlobalCheapestRecreate               (* Global full-model-cost reinsertion. *)

  (* Candidate acceptance criterion for Iterated Local Search (ils.proto). *)
  datatype ils_acceptance =
      GreedyAcceptance of {lateAcceptanceWindow : int} (* Greedy descent or Late Acceptance Hill Climbing. *)
    | SimulatedAnnealingAcceptance of {
        cooling : cooling_schedule,
        initialTemp : real,
        finalTemp : real,
        automaticTemp : bool
      } (* Probabilistic Boltzmann acceptance with configurable cooling. *)
    | ThresholdAcceptance of {
        cooling : cooling_schedule,
        initialThreshold : real,
        finalThreshold : real
      } (* Deterministic threshold-accepting annealing. *)
    | RecordToRecordAcceptance of {deviation : IntInf.int} (* Accepts solutions within `best + deviation`. *)

  (* Iterated Local Search configuration mirroring `IteratedLocalSearchParameters`. *)
  type ils_options = {
    ruinStrategies : ils_ruin list, (* One or more ruin operators applied cyclically across iterations. *)
    recreate : ils_recreate,        (* Reinsertion operator repairing ruined routes. *)
    improvePerturbed : bool,        (* Whether to polish each perturbed candidate with Greedy Descent. *)
    acceptance : ils_acceptance,    (* Acceptance rule updating the ILS reference solution. *)
    maxIterations : int             (* Maximum number of ruin-and-recreate iterations (`> 0`). *)
  }

  (* Complete deterministic routing search configuration mirroring `RoutingSearchParameters`. *)
  type search_parameters = {
    firstSolution : first_solution_strategy, (* Construction strategy generating the initial solution. *)
    metaheuristic : metaheuristic,           (* Local search metaheuristic guiding neighborhood improvement. *)
    operators : ls_operators,                (* Toggle flags for all 26 local search operators. *)
    ils : ils_options option,                (* Optional ILS settings (enables ILS when `SOME` or `IteratedLocalSearch`). *)
    glsLambda : real,                        (* Guided Local Search arc penalty scaling factor (`> 0.0`). *)
    glsResetOnNewBest : bool,                (* Whether GLS resets arc penalties on each new global best. *)
    saInitialTemp : real,                    (* Initial Simulated Annealing temperature (`<= 0.0` for auto). *)
    saFinalTemp : real,                      (* Final Simulated Annealing temperature (`<= 0.0` for auto). *)
    tabuTenure : int,                        (* Number of iterations a broken arc remains tabu (`>= 1`). *)
    christofidesUseMinMatching : bool,       (* Whether `Christofides` requests exact minimum matching. *)
    useCpSat : bool,                         (* Whether to invoke an attached CP-SAT subsolver hook when supplied. *)
    maxLsSteps : int,                        (* Maximum local search candidate evaluations (`>= 0`). *)
    maxSolutions : int,                      (* Maximum improving solutions collected (`> 0`). *)
    seed : Word64.word,                      (* Explicit deterministic `Random` seed for SA, LNS, and ILS. *)
    limits : RoutingLimits.t                 (* Resource caps bounding search steps, iterations, and sizes. *)
  }

  (* Complete verified routing solution returned by `solve`, `solveWithSat`, and `solveFromRoutes`. *)
  type solution = {
    status : status,                        (* Algebraic solver termination outcome. *)
    routes : int list vector,               (* Per-vehicle ordered visit index lists (excluding starts/ends). *)
    unperformed : int list,                 (* Sorted list of visit indices left unperformed. *)
    totalCost : IntInf.int,                 (* Exact total objective value (`0` when infeasible/failed). *)
    costs : RoutingChecker.cost_breakdown,  (* Detailed breakdown of arc, fixed, penalty, span, and soft costs. *)
    schedules : RoutingChecker.dim_schedule list, (* Verified per-dimension arrival and break schedules. *)
    lsSteps : int,                          (* Total local search move evaluations executed. *)
    solutionsFound : int                    (* Total distinct feasible solutions discovered during search. *)
  }

  (* Default local search operator suite with all 26 operators enabled. *)
  val defaultOperators : ls_operators

  (* Local search operator record with all 26 operators disabled. *)
  val allOperatorsOff : ls_operators

  (* Default Iterated Local Search parameters (SISR + blink insertion + greedy polishing). *)
  val defaultIlsOptions : ils_options

  (* Default search parameters (`Automatic`, `GuidedLocalSearch`, deterministic seed `0w42`). *)
  val defaultParameters : search_parameters

  (* `statusToString st` returns the canonical ASCII name of status `st`. *)
  val statusToString : status -> string

  (* `strategyToString st` returns the canonical ASCII name of first-solution strategy `st`. *)
  val strategyToString : first_solution_strategy -> string

  (* `metaheuristicToString mh` returns the canonical ASCII name of metaheuristic `mh`. *)
  val metaheuristicToString : metaheuristic -> string

  (* `solve params model` solves `model` deterministically under `params`.

     Raises: `RoutingError.Error` only when `params` fails limit validation. *)
  val solve : search_parameters -> RoutingModel.t -> solution

  (* `solveWithSat satHook params model` solves `model`, invoking `satHook` first when `#useCpSat params` is `true`.

     Raises: `RoutingError.Error` only when `params` fails limit validation. *)
  val solveWithSat : (RoutingModel.t -> solution option) option -> search_parameters -> RoutingModel.t -> solution

  (* `solveFromRoutes params (model, initRoutes)` improves feasible `initRoutes` via local search under `params`.

     Returns `status = Invalid` if `initRoutes` violates any constraint of `model`.

     Raises: `RoutingError.Error` only when `params` fails limit validation. *)
  val solveFromRoutes : search_parameters -> RoutingModel.t * int list vector -> solution
end
