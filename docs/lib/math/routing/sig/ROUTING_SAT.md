# signature ROUTING_SAT

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_SAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_sat\_sig.sml](../../../../../lib/math/routing/routing_sat_sig.sml) |

## Synopsis

```sml
signature ROUTING_SAT
structure RoutingSat :> ROUTING_SAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingSat`](../str/RoutingSat.md) | Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver. | [lib/math/routing/routing\_sat.sml](../../../../../lib/math/routing/routing_sat.sml) |

Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver.

Translates [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t) instances into exact [`CpModel.t`](../../cpsat/sig/CP_MODEL.md#type-t) formulations
over [`CpModel.Routes`](../../cpsat/sig/CP_MODEL.md#con-routes) with per-vehicle arc costs, vehicle fixed costs,
optional-visit disjunctions, allowed-vehicle masks, pickup-and-delivery
pairing/precedence/LIFO/FIFO, cumulative dimensions (hard bounds, slack,
span, global span, soft linear and convex piecewise-linear costs), and
driver breaks ([`CpModel.NoOverlap`](../../cpsat/sig/CP_MODEL.md#con-nooverlap)).

**Equivalents** Google OR-Tools v10.0 `ortools/routing/sat` ([`RoutingSat`](../str/RoutingSat.md)).

## Interface

<pre>
signature ROUTING_SAT =
sig
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.limits">limits</a> : RoutingLimits.t,
    <a href="#fld-options.maxconflicts">maxConflicts</a> : int,
    <a href="#fld-options.maxtimesteps">maxTimeSteps</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-strictoptions">strictOptions</a> : options
  type <a href="#type-translation">translation</a> = {
    <a href="#fld-translation.model">model</a> : CpModel.t,
    <a href="#fld-translation.arcvars">arcVars</a> : (int * int * int * int) vector,
    <a href="#fld-translation.visitvars">visitVars</a> : int vector,
    <a href="#fld-translation.vehicleusedvars">vehicleUsedVars</a> : int vector,
    <a href="#fld-translation.cumulvars">cumulVars</a> : (string * int vector) list,
    <a href="#fld-translation.breakvars">breakVars</a> : (string * int list vector) list
  }
  val <a href="#val-tocpmodel">toCpModel</a> : RoutingModel.t -&gt; translation
  val <a href="#val-tocpmodelwithlimits">toCpModelWithLimits</a> : RoutingLimits.t -&gt; RoutingModel.t -&gt; translation
  val <a href="#val-decodesolution">decodeSolution</a> : RoutingModel.t * translation * IntInf.int vector -&gt; RoutingSolver.solution option
  val <a href="#val-solveexact">solveExact</a> : options -&gt; RoutingModel.t -&gt; RoutingSolver.solution
  val <a href="#val-optimizesubproblem">optimizeSubproblem</a> : options -&gt; RoutingModel.t * RoutingSolver.solution * int list -&gt; RoutingSolver.solution
  val <a href="#val-improvewithsat">improveWithSat</a> : options -&gt; RoutingModel.t * RoutingSolver.solution -&gt; RoutingSolver.solution
  val <a href="#val-satcallback">satCallback</a> : options -&gt; RoutingModel.t -&gt; RoutingSolver.solution option
end
</pre>

### <a name="type-options"></a>`options`

```sml
type options = {
  limits : RoutingLimits.t,
  maxConflicts : int,
  maxTimeSteps : int
}
```

Configuration options controlling exact CP-SAT routing solves and LNS polish.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.limits"></a>`limits` | `RoutingLimits.t` | Resource limits bounding model size and translation caps. |
| <a name="fld-options.maxconflicts"></a>`maxConflicts` | `int` | Maximum CP-SAT CDCL conflicts (`> 0`). |
| <a name="fld-options.maxtimesteps"></a>`maxTimeSteps` | `int` | Maximum CP-SAT branching decisions (`> 0`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default exact CP-SAT routing options using [`RoutingLimits.default`](../sig/ROUTING_LIMITS.md#val-default).

### <a name="val-strictoptions"></a>`strictOptions`

```sml
val strictOptions : options
```

Conservative CP-SAT routing options sized for a 16 MiB fixed-heap VM.

### <a name="type-translation"></a>`translation`

```sml
type translation = {
  model : CpModel.t,
  arcVars : (int * int * int * int) vector,
  visitVars : int vector,
  vehicleUsedVars : int vector,
  cumulVars : (string * int vector) list,
  breakVars : (string * int list vector) list
}
```

Exact translation of a [`RoutingModel.t`](../sig/ROUTING_MODEL.md#type-t) into a [`CpModel.t`](../../cpsat/sig/CP_MODEL.md#type-t) with decoding maps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-translation.model"></a>`model` | `CpModel.t` | Exact CP-SAT model encoding the routing problem. |
| <a name="fld-translation.arcvars"></a>`arcVars` | `(int * int * int * int) vector` | Directed arcs `(vehicle, fromIdx, toIdx, varId)`; `vehicle = ~1` for shared arcs. |
| <a name="fld-translation.visitvars"></a>`visitVars` | `int vector` | Per-visit active indicator `varId` aligned with [`RoutingIndex.visitIndices`](../sig/ROUTING_INDEX.md#val-visitindices). |
| <a name="fld-translation.vehicleusedvars"></a>`vehicleUsedVars` | `int vector` | Per-vehicle activation indicator `varId` (`0 .. numVehicles - 1`). |
| <a name="fld-translation.cumulvars"></a>`cumulVars` | `(string * int vector) list` | Per-dimension `(dimName, cumulVarIds)` indexed by internal routing index. |
| <a name="fld-translation.breakvars"></a>`breakVars` | `(string * int list vector) list` | Per-dimension `(dimName, perVehicleBreakStartVarIds)` for mandatory breaks. |

### <a name="val-tocpmodel"></a>`toCpModel`

```sml
val toCpModel : RoutingModel.t -> translation
```

`toCpModel model` translates `model` into an exact [`CpModel.t`](../../cpsat/sig/CP_MODEL.md#type-t) and decoding maps.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with [`RoutingError.LimitExceeded`](../sig/ROUTING_ERROR.md#con-limitexceeded) if `model` exceeds its configured limits.

### <a name="val-tocpmodelwithlimits"></a>`toCpModelWithLimits`

```sml
val toCpModelWithLimits : RoutingLimits.t -> RoutingModel.t -> translation
```

`toCpModelWithLimits lim model` translates `model` into an exact [`CpModel.t`](../../cpsat/sig/CP_MODEL.md#type-t) enforcing `lim`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with [`RoutingError.LimitExceeded`](../sig/ROUTING_ERROR.md#con-limitexceeded) if `lim` is invalid or exceeded by `model`.

### <a name="val-decodesolution"></a>`decodeSolution`

```sml
val decodeSolution : RoutingModel.t * translation * IntInf.int vector -> RoutingSolver.solution option
```

`decodeSolution (model, trans, cpSol)` decodes `cpSol` into a verified [`RoutingSolver.solution`](../sig/ROUTING_SOLVER.md#type-solution).

Returns `NONE` if `cpSol` is empty, malformed, or fails independent
[`RoutingChecker.verifyWithSchedules`](../sig/ROUTING_CHECKER.md#val-verifywithschedules) verification.

### <a name="val-solveexact"></a>`solveExact`

```sml
val solveExact : options -> RoutingModel.t -> RoutingSolver.solution
```

`solveExact opts model` solves `model` via [`CpSolver.solve`](../../cpsat/sig/CP_SOLVER.md#val-solve) and verifies the decoded solution.

Returns [`RoutingSolver.Optimal`](../sig/ROUTING_SOLVER.md#con-optimal), [`RoutingSolver.PartialLocalOptNotReached`](../sig/ROUTING_SOLVER.md#con-partiallocaloptnotreached),
[`RoutingSolver.Infeasible`](../sig/ROUTING_SOLVER.md#con-infeasible), [`RoutingSolver.FailLimit`](../sig/ROUTING_SOLVER.md#con-faillimit), or [`RoutingSolver.Invalid`](../sig/ROUTING_SOLVER.md#con-invalid).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with [`RoutingError.InvalidConfig`](../sig/ROUTING_ERROR.md#con-invalidconfig) or
[`RoutingError.LimitExceeded`](../sig/ROUTING_ERROR.md#con-limitexceeded) if `opts` or `model` violates configured bounds.

### <a name="val-optimizesubproblem"></a>`optimizeSubproblem`

```sml
val optimizeSubproblem : options -> RoutingModel.t * RoutingSolver.solution * int list -> RoutingSolver.solution
```

`optimizeSubproblem opts (model, currentSol, freeVehicles)` re-optimizes `freeVehicles` via CP-SAT.

Freezes all routes not listed in `freeVehicles` and solves the freed vehicles
plus currently unperformed visits with CP-SAT warm-started from `currentSol`,
accepting strictly improving verified solutions (or proving global optimality
when all vehicles are free).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid options, exceeded limits, or out-of-range vehicle identifiers.

### <a name="val-improvewithsat"></a>`improveWithSat`

```sml
val improveWithSat : options -> RoutingModel.t * RoutingSolver.solution -> RoutingSolver.solution
```

`improveWithSat opts (model, currentSol)` polishes `currentSol` via deterministic CP-SAT LNS.

Solves the full model with warm-start hint for small instances, or sweeps
single-vehicle and pairwise vehicle subproblems for larger fleets, accepting
strictly improving verified solutions.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid options or exceeded limits.

### <a name="val-satcallback"></a>`satCallback`

```sml
val satCallback : options -> RoutingModel.t -> RoutingSolver.solution option
```

`satCallback opts model` runs `solveExact opts model` as a [`RoutingSolver.solveWithSat`](../sig/ROUTING_SOLVER.md#val-solvewithsat) hook.

Returns `SOME sol` when CP-SAT proves [`RoutingSolver.Optimal`](../sig/ROUTING_SOLVER.md#con-optimal), proves
[`RoutingSolver.Infeasible`](../sig/ROUTING_SOLVER.md#con-infeasible), or finds a feasible solution, and `NONE` if the
conflict or step budget expires without a solution so heuristic search runs.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid options or exceeded limits.

## See also

[`ROUTING_MODEL`](../sig/ROUTING_MODEL.md), [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md), [`ROUTING_CHECKER`](../sig/ROUTING_CHECKER.md), `CP_MODEL`, `CP_SOLVER`

---

<sub>Generated by runedoc from lib/math/routing/routing\_sat\_sig.sml; do not edit.</sub>
