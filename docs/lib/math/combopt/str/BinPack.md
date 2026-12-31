# structure BinPack

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **BinPack**

|  |  |
| --- | --- |
| Signature | [`BIN_PACK`](../sig/BIN_PACK.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/math/combopt/bin\_pack.sml](../../../../../lib/math/combopt/bin_pack.sml) |

## Synopsis

```sml
structure BinPack :> BIN_PACK
```

Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing.

## Members

What each means is on [`BIN_PACK`](../sig/BIN_PACK.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`arc_flow_arc`](../sig/BIN_PACK.md#type-arc_flow_arc) | `{destination : int, itemIndex : int option, source : int}` |
| type | [`arc_flow_graph`](../sig/BIN_PACK.md#type-arc_flow_graph) | `{arcs : arc_flow_arc vector, nodes : IntInf.int vector vector, numDpStates : int}` |
| type | [`pack2d_check_report`](../sig/BIN_PACK.md#type-pack2d_check_report) | `{feasible : bool, numBinsUsed : int, violations : string list}` |
| type | [`pack2d_options`](../sig/BIN_PACK.md#type-pack2d_options) | `{limits : {maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int}}` |
| type | [`pack2d_placement`](../sig/BIN_PACK.md#type-pack2d_placement) | `{binIndex : int, copyIndex : int, height : IntInf.int, itemIndex : int, shapeIndex : int, width : IntInf.int, x : IntInf.int, y : IntInf.int}` |
| type | [`pack2d_problem`](../sig/BIN_PACK.md#type-pack2d_problem) | `{binHeight : IntInf.int, binWidth : IntInf.int, items : rect_item vector, maxBins : int option, name : string}` |
| type | [`pack2d_solution`](../sig/BIN_PACK.md#type-pack2d_solution) | `{numBinsUsed : int, placements : pack2d_placement vector, solverInfo : string, status : status}` |
| type | [`rect_item`](../sig/BIN_PACK.md#type-rect_item) | `{demand : int, shapes : rect_shape vector, value : IntInf.int}` |
| type | [`rect_shape`](../sig/BIN_PACK.md#type-rect_shape) | `{height : IntInf.int, width : IntInf.int}` |
| datatype | [`status`](../sig/BIN_PACK.md#type-status) | `Unspecified` &#124; `Optimal` &#124; `Feasible` &#124; `Infeasible` &#124; `Invalid` |
| datatype | [`vbp_backend`](../sig/BIN_PACK.md#type-vbp_backend) | `VbpAuto` &#124; `VbpMilp` &#124; `VbpCpSat` |
| type | [`vbp_bin`](../sig/BIN_PACK.md#type-vbp_bin) | `{itemCopies : int vector, itemIndices : int vector}` |
| type | [`vbp_check_report`](../sig/BIN_PACK.md#type-vbp_check_report) | `{feasible : bool, numBinsUsed : int, objectiveValue : real, violations : string list}` |
| type | [`vbp_item`](../sig/BIN_PACK.md#type-vbp_item) | `{maxCopiesPerBin : int, name : string, numCopies : int, numOptionalCopies : int, penaltyPerMissingCopy : real, resourceUsage : IntInf.int vector}` |
| type | [`vbp_options`](../sig/BIN_PACK.md#type-vbp_options) | `{backend : vbp_backend, limits : {maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int}}` |
| type | [`vbp_problem`](../sig/BIN_PACK.md#type-vbp_problem) | `{costPerBin : real option, items : vbp_item vector, maxBins : int, name : string, resourceCapacity : IntInf.int vector, resourceNames : string vector}` |
| type | [`vbp_solution`](../sig/BIN_PACK.md#type-vbp_solution) | `{arcFlowArcs : int, arcFlowNodes : int, bins : vbp_bin vector, dpStatesExplored : int, missingOptionalCopies : int vector, numBinsUsed : int, objectiveValue : real, solverInfo : string, status : status}` |
| val | [`buildArcFlowGraph`](../sig/BIN_PACK.md#val-buildarcflowgraph) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> vbp_problem -> arc_flow_graph` |
| val | [`check2dSolution`](../sig/BIN_PACK.md#val-check2dsolution) | `pack2d_problem * pack2d_placement vector -> pack2d_check_report` |
| val | [`checkVbpSolution`](../sig/BIN_PACK.md#val-checkvbpsolution) | `vbp_problem * vbp_bin vector -> vbp_check_report` |
| val | [`defaultPack2dOptions`](../sig/BIN_PACK.md#val-defaultpack2doptions) | `pack2d_options` |
| val | [`defaultVbpOptions`](../sig/BIN_PACK.md#val-defaultvbpoptions) | `vbp_options` |
| val | [`solve2d`](../sig/BIN_PACK.md#val-solve2d) | `pack2d_options -> pack2d_problem -> pack2d_solution` |
| val | [`solveVbp`](../sig/BIN_PACK.md#val-solvevbp) | `vbp_options -> vbp_problem -> vbp_solution` |
| val | [`statusToString`](../sig/BIN_PACK.md#val-statustostring) | `status -> string` |
| val | [`validatePack2dProblem`](../sig/BIN_PACK.md#val-validatepack2dproblem) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> pack2d_problem -> unit` |
| val | [`validateVbpProblem`](../sig/BIN_PACK.md#val-validatevbpproblem) | `{maxArcFlowStates : int, maxBytes : IntInf.int, maxCapacityDp : int, maxElements : int, maxHorizon : int, maxItems : int, maxIterations : int, maxJobs : int, maxQapN : int, maxSubsets : int, maxTasks : int} -> vbp_problem -> unit` |

---

<sub>Generated by runedoc from lib/math/combopt/bin\_pack.sml; do not edit.</sub>
