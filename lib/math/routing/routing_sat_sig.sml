(* Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver.

   Translates `RoutingModel.t` instances into exact `CpModel.t` formulations
   over `CpModel.Routes` with per-vehicle arc costs, vehicle fixed costs,
   optional-visit disjunctions, allowed-vehicle masks, pickup-and-delivery
   pairing/precedence/LIFO/FIFO, cumulative dimensions (hard bounds, slack,
   span, global span, soft linear and convex piecewise-linear costs), and
   driver breaks (`CpModel.NoOverlap`).

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/sat` (`RoutingSat`).

   See also: `ROUTING_MODEL`, `ROUTING_SOLVER`, `ROUTING_CHECKER`, `CP_MODEL`, `CP_SOLVER` *)
signature ROUTING_SAT =
sig
  (* Configuration options controlling exact CP-SAT routing solves and LNS polish. *)
  type options = {
    limits : RoutingLimits.t, (* Resource limits bounding model size and translation caps. *)
    maxConflicts : int,       (* Maximum CP-SAT CDCL conflicts (`> 0`). *)
    maxTimeSteps : int        (* Maximum CP-SAT branching decisions (`> 0`). *)
  }

  (* Default exact CP-SAT routing options using `RoutingLimits.default`. *)
  val defaultOptions : options

  (* Conservative CP-SAT routing options sized for a 16 MiB fixed-heap VM. *)
  val strictOptions : options

  (* Exact translation of a `RoutingModel.t` into a `CpModel.t` with decoding maps. *)
  type translation = {
    model : CpModel.t,                            (* Exact CP-SAT model encoding the routing problem. *)
    arcVars : (int * int * int * int) vector,     (* Directed arcs `(vehicle, fromIdx, toIdx, varId)`; `vehicle = ~1` for shared arcs. *)
    visitVars : int vector,                       (* Per-visit active indicator `varId` aligned with `RoutingIndex.visitIndices`. *)
    vehicleUsedVars : int vector,                 (* Per-vehicle activation indicator `varId` (`0 .. numVehicles - 1`). *)
    cumulVars : (string * int vector) list,       (* Per-dimension `(dimName, cumulVarIds)` indexed by internal routing index. *)
    breakVars : (string * int list vector) list   (* Per-dimension `(dimName, perVehicleBreakStartVarIds)` for mandatory breaks. *)
  }

  (* `toCpModel model` translates `model` into an exact `CpModel.t` and decoding maps.

     Raises: `RoutingError.Error` with `RoutingError.LimitExceeded` if `model` exceeds its configured limits. *)
  val toCpModel : RoutingModel.t -> translation

  (* `toCpModelWithLimits lim model` translates `model` into an exact `CpModel.t` enforcing `lim`.

     Raises: `RoutingError.Error` with `RoutingError.LimitExceeded` if `lim` is invalid or exceeded by `model`. *)
  val toCpModelWithLimits : RoutingLimits.t -> RoutingModel.t -> translation

  (* `decodeSolution (model, trans, cpSol)` decodes `cpSol` into a verified `RoutingSolver.solution`.

     Returns `NONE` if `cpSol` is empty, malformed, or fails independent
     `RoutingChecker.verifyWithSchedules` verification. *)
  val decodeSolution : RoutingModel.t * translation * IntInf.int vector -> RoutingSolver.solution option

  (* `solveExact opts model` solves `model` via `CpSolver.solve` and verifies the decoded solution.

     Returns `RoutingSolver.Optimal`, `RoutingSolver.PartialLocalOptNotReached`,
     `RoutingSolver.Infeasible`, `RoutingSolver.FailLimit`, or `RoutingSolver.Invalid`.

     Raises: `RoutingError.Error` with `RoutingError.InvalidConfig` or
     `RoutingError.LimitExceeded` if `opts` or `model` violates configured bounds. *)
  val solveExact : options -> RoutingModel.t -> RoutingSolver.solution

  (* `optimizeSubproblem opts (model, currentSol, freeVehicles)` re-optimizes `freeVehicles` via CP-SAT.

     Freezes all routes not listed in `freeVehicles` and solves the freed vehicles
     plus currently unperformed visits with CP-SAT warm-started from `currentSol`,
     accepting strictly improving verified solutions (or proving global optimality
     when all vehicles are free).

     Raises: `RoutingError.Error` on invalid options, exceeded limits, or out-of-range vehicle identifiers. *)
  val optimizeSubproblem : options -> RoutingModel.t * RoutingSolver.solution * int list -> RoutingSolver.solution

  (* `improveWithSat opts (model, currentSol)` polishes `currentSol` via deterministic CP-SAT LNS.

     Solves the full model with warm-start hint for small instances, or sweeps
     single-vehicle and pairwise vehicle subproblems for larger fleets, accepting
     strictly improving verified solutions.

     Raises: `RoutingError.Error` on invalid options or exceeded limits. *)
  val improveWithSat : options -> RoutingModel.t * RoutingSolver.solution -> RoutingSolver.solution

  (* `satCallback opts model` runs `solveExact opts model` as a `RoutingSolver.solveWithSat` hook.

     Returns `SOME sol` when CP-SAT proves `RoutingSolver.Optimal`, proves
     `RoutingSolver.Infeasible`, or finds a feasible solution, and `NONE` if the
     conflict or step budget expires without a solution so heuristic search runs.

     Raises: `RoutingError.Error` on invalid options or exceeded limits. *)
  val satCallback : options -> RoutingModel.t -> RoutingSolver.solution option
end
