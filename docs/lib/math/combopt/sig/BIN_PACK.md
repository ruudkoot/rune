# signature BIN_PACK

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BIN_PACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/bin\_pack\_sig.sml](../../../../../lib/math/combopt/bin_pack_sig.sml) |

## Synopsis

```sml
signature BIN_PACK
structure BinPack :> BIN_PACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinPack`](../str/BinPack.md) | Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing. | [lib/math/combopt/bin\_pack.sml](../../../../../lib/math/combopt/bin_pack.sml) |

Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing.

Constructs compressed multi-dimensional Arc-Flow DAGs (forward reachability
guarded by `maxArcFlowStates`, backward and forward step compression, and
symmetry-breaking item ordering), solves exact flow-conservation MIP/CP-SAT
models with required/optional copies, missing penalties, per-bin copy caps,
and bin costs, decomposes integer flows into explicit bins, and solves 2D
orthogonal rectangle bin packing via CP-SAT `NoOverlap2D`.

**Equivalents** Google OR-Tools v10.0 `ortools/packing` (`ArcFlowBuilder`,
`SolveVectorBinPackingWithArcFlow`, `MultipleDimensionsBinPackingProblem`).

## Contents

[Vector Bin Packing (Brandao-Pedroso Arc-Flow)](#vector-bin-packing-brandao-pedroso-arc-flow) &middot;
[2D Orthogonal Bin Packing](#2d-orthogonal-bin-packing)

## Interface

<pre>
signature BIN_PACK =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-unspecified">Unspecified</a>
    | <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-invalid">Invalid</a>
  datatype <a href="#type-vbp_backend">vbp_backend</a> =
      <a href="#con-vbpauto">VbpAuto</a>
    | <a href="#con-vbpmilp">VbpMilp</a>
    | <a href="#con-vbpcpsat">VbpCpSat</a>
  type <a href="#type-vbp_item">vbp_item</a> = {
    <a href="#fld-vbp_item.name">name</a> : string,
    <a href="#fld-vbp_item.resourceusage">resourceUsage</a> : IntInf.int vector,
    <a href="#fld-vbp_item.numcopies">numCopies</a> : int,
    <a href="#fld-vbp_item.numoptionalcopies">numOptionalCopies</a> : int,
    <a href="#fld-vbp_item.maxcopiesperbin">maxCopiesPerBin</a> : int,
    <a href="#fld-vbp_item.penaltypermissingcopy">penaltyPerMissingCopy</a> : real
  }
  type <a href="#type-vbp_problem">vbp_problem</a> = {
    <a href="#fld-vbp_problem.name">name</a> : string,
    <a href="#fld-vbp_problem.resourcecapacity">resourceCapacity</a> : IntInf.int vector,
    <a href="#fld-vbp_problem.resourcenames">resourceNames</a> : string vector,
    <a href="#fld-vbp_problem.items">items</a> : vbp_item vector,
    <a href="#fld-vbp_problem.maxbins">maxBins</a> : int,
    <a href="#fld-vbp_problem.costperbin">costPerBin</a> : real option
  }
  type <a href="#type-arc_flow_arc">arc_flow_arc</a> = {
    <a href="#fld-arc_flow_arc.source">source</a> : int,
    <a href="#fld-arc_flow_arc.destination">destination</a> : int,
    <a href="#fld-arc_flow_arc.itemindex">itemIndex</a> : int option
  }
  type <a href="#type-arc_flow_graph">arc_flow_graph</a> = {
    <a href="#fld-arc_flow_graph.nodes">nodes</a> : IntInf.int vector vector,
    <a href="#fld-arc_flow_graph.arcs">arcs</a> : arc_flow_arc vector,
    <a href="#fld-arc_flow_graph.numdpstates">numDpStates</a> : int
  }
  type <a href="#type-vbp_bin">vbp_bin</a> = {
    <a href="#fld-vbp_bin.itemindices">itemIndices</a> : int vector,
    <a href="#fld-vbp_bin.itemcopies">itemCopies</a> : int vector
  }
  type <a href="#type-vbp_options">vbp_options</a> = {
    <a href="#fld-vbp_options.backend">backend</a> : vbp_backend,
    <a href="#fld-vbp_options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-vbp_solution">vbp_solution</a> = {
    <a href="#fld-vbp_solution.status">status</a> : status,
    <a href="#fld-vbp_solution.bins">bins</a> : vbp_bin vector,
    <a href="#fld-vbp_solution.objectivevalue">objectiveValue</a> : real,
    <a href="#fld-vbp_solution.numbinsused">numBinsUsed</a> : int,
    <a href="#fld-vbp_solution.missingoptionalcopies">missingOptionalCopies</a> : int vector,
    <a href="#fld-vbp_solution.arcflownodes">arcFlowNodes</a> : int,
    <a href="#fld-vbp_solution.arcflowarcs">arcFlowArcs</a> : int,
    <a href="#fld-vbp_solution.dpstatesexplored">dpStatesExplored</a> : int,
    <a href="#fld-vbp_solution.solverinfo">solverInfo</a> : string
  }
  type <a href="#type-vbp_check_report">vbp_check_report</a> = {
    <a href="#fld-vbp_check_report.feasible">feasible</a> : bool,
    <a href="#fld-vbp_check_report.objectivevalue">objectiveValue</a> : real,
    <a href="#fld-vbp_check_report.numbinsused">numBinsUsed</a> : int,
    <a href="#fld-vbp_check_report.violations">violations</a> : string list
  }
  type <a href="#type-rect_shape">rect_shape</a> = {
    <a href="#fld-rect_shape.width">width</a> : IntInf.int,
    <a href="#fld-rect_shape.height">height</a> : IntInf.int
  }
  type <a href="#type-rect_item">rect_item</a> = {
    <a href="#fld-rect_item.shapes">shapes</a> : rect_shape vector,
    <a href="#fld-rect_item.value">value</a> : IntInf.int,
    <a href="#fld-rect_item.demand">demand</a> : int
  }
  type <a href="#type-pack2d_problem">pack2d_problem</a> = {
    <a href="#fld-pack2d_problem.name">name</a> : string,
    <a href="#fld-pack2d_problem.binwidth">binWidth</a> : IntInf.int,
    <a href="#fld-pack2d_problem.binheight">binHeight</a> : IntInf.int,
    <a href="#fld-pack2d_problem.items">items</a> : rect_item vector,
    <a href="#fld-pack2d_problem.maxbins">maxBins</a> : int option
  }
  type <a href="#type-pack2d_placement">pack2d_placement</a> = {
    <a href="#fld-pack2d_placement.itemindex">itemIndex</a> : int,
    <a href="#fld-pack2d_placement.copyindex">copyIndex</a> : int,
    <a href="#fld-pack2d_placement.binindex">binIndex</a> : int,
    <a href="#fld-pack2d_placement.shapeindex">shapeIndex</a> : int,
    <a href="#fld-pack2d_placement.x">x</a> : IntInf.int,
    <a href="#fld-pack2d_placement.y">y</a> : IntInf.int,
    <a href="#fld-pack2d_placement.width">width</a> : IntInf.int,
    <a href="#fld-pack2d_placement.height">height</a> : IntInf.int
  }
  type <a href="#type-pack2d_options">pack2d_options</a> = {
    <a href="#fld-pack2d_options.limits">limits</a> : CombOptLimits.t
  }
  type <a href="#type-pack2d_solution">pack2d_solution</a> = {
    <a href="#fld-pack2d_solution.status">status</a> : status,
    <a href="#fld-pack2d_solution.numbinsused">numBinsUsed</a> : int,
    <a href="#fld-pack2d_solution.placements">placements</a> : pack2d_placement vector,
    <a href="#fld-pack2d_solution.solverinfo">solverInfo</a> : string
  }
  type <a href="#type-pack2d_check_report">pack2d_check_report</a> = {
    <a href="#fld-pack2d_check_report.feasible">feasible</a> : bool,
    <a href="#fld-pack2d_check_report.numbinsused">numBinsUsed</a> : int,
    <a href="#fld-pack2d_check_report.violations">violations</a> : string list
  }
  val <a href="#val-defaultvbpoptions">defaultVbpOptions</a> : vbp_options
  val <a href="#val-defaultpack2doptions">defaultPack2dOptions</a> : pack2d_options
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-validatevbpproblem">validateVbpProblem</a> : CombOptLimits.t -&gt; vbp_problem -&gt; unit
  val <a href="#val-buildarcflowgraph">buildArcFlowGraph</a> : CombOptLimits.t -&gt; vbp_problem -&gt; arc_flow_graph
  val <a href="#val-solvevbp">solveVbp</a> : vbp_options -&gt; vbp_problem -&gt; vbp_solution
  val <a href="#val-checkvbpsolution">checkVbpSolution</a> : vbp_problem * vbp_bin vector -&gt; vbp_check_report
  val <a href="#val-validatepack2dproblem">validatePack2dProblem</a> : CombOptLimits.t -&gt; pack2d_problem -&gt; unit
  val <a href="#val-solve2d">solve2d</a> : pack2d_options -&gt; pack2d_problem -&gt; pack2d_solution
  val <a href="#val-check2dsolution">check2dSolution</a> : pack2d_problem * pack2d_placement vector -&gt; pack2d_check_report
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    Unspecified
  | Optimal
  | Feasible
  | Infeasible
  | Invalid
```

Termination status shared by vector and 2D bin packing solvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unspecified"></a>`Unspecified` |  | Solver status unspecified. |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal packing found. |
| <a name="con-feasible"></a>`Feasible` |  | Feasible packing found without proven optimality. |
| <a name="con-infeasible"></a>`Infeasible` |  | No feasible packing exists within capacity and bin limits. |
| <a name="con-invalid"></a>`Invalid` |  | Problem failed structural validation. |

## Vector Bin Packing (Brandao-Pedroso Arc-Flow)

### <a name="type-vbp_backend"></a>`vbp_backend`

```sml
datatype vbp_backend =
    VbpAuto
  | VbpMilp
  | VbpCpSat
```

Integer solver backend for the Arc-Flow flow-conservation formulation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vbpauto"></a>`VbpAuto` |  | Automatically selects [`VbpCpSat`](#con-vbpcpsat) or [`VbpMilp`](#con-vbpmilp). |
| <a name="con-vbpmilp"></a>`VbpMilp` |  | Solves the Arc-Flow MIP via `OptMilp`. |
| <a name="con-vbpcpsat"></a>`VbpCpSat` |  | Solves the Arc-Flow IP via `CpSolver`. |

### <a name="type-vbp_item"></a>`vbp_item`

```sml
type vbp_item = {
  name : string,
  resourceUsage : IntInf.int vector,
  numCopies : int,
  numOptionalCopies : int,
  maxCopiesPerBin : int,
  penaltyPerMissingCopy : real
}
```

Single item type in a multi-dimensional vector bin packing problem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_item.name"></a>`name` | `string` | Optional display name. |
| <a name="fld-vbp_item.resourceusage"></a>`resourceUsage` | `IntInf.int vector` | Non-negative resource consumption vector of length `d`. |
| <a name="fld-vbp_item.numcopies"></a>`numCopies` | `int` | Number of required copies (`>= 0`). |
| <a name="fld-vbp_item.numoptionalcopies"></a>`numOptionalCopies` | `int` | Number of extra optional copies (`>= 0`). |
| <a name="fld-vbp_item.maxcopiesperbin"></a>`maxCopiesPerBin` | `int` | Max copies per bin (`0` means no extra limit). |
| <a name="fld-vbp_item.penaltypermissingcopy"></a>`penaltyPerMissingCopy` | `real` | Penalty paid per unplaced optional copy (`>= 0.0`). |

### <a name="type-vbp_problem"></a>`vbp_problem`

```sml
type vbp_problem = {
  name : string,
  resourceCapacity : IntInf.int vector,
  resourceNames : string vector,
  items : vbp_item vector,
  maxBins : int,
  costPerBin : real option
}
```

Multi-dimensional Vector Bin Packing problem aligned with VectorBinPackingProblem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_problem.name"></a>`name` | `string` | Optional problem name. |
| <a name="fld-vbp_problem.resourcecapacity"></a>`resourceCapacity` | `IntInf.int vector` | Strictly positive bin capacities (`d >= 1`). |
| <a name="fld-vbp_problem.resourcenames"></a>`resourceNames` | `string vector` | Empty or resource names of length `d`. |
| <a name="fld-vbp_problem.items"></a>`items` | `vbp_item vector` | Item types to pack. |
| <a name="fld-vbp_problem.maxbins"></a>`maxBins` | `int` | Maximum bins available (`0` means unlimited). |
| <a name="fld-vbp_problem.costperbin"></a>`costPerBin` | `real option` | Per-bin objective cost (`NONE` treated as `1.0`). |

### <a name="type-arc_flow_arc"></a>`arc_flow_arc`

```sml
type arc_flow_arc = {
  source : int,
  destination : int,
  itemIndex : int option
}
```

Directed edge in a compressed Brandao-Pedroso Arc-Flow DAG.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arc_flow_arc.source"></a>`source` | `int` | Source state node index (`0..numNodes-1`). |
| <a name="fld-arc_flow_arc.destination"></a>`destination` | `int` | Target state node index (`0..numNodes-1`). |
| <a name="fld-arc_flow_arc.itemindex"></a>`itemIndex` | `int option` | `SOME i` for packing item type `i`; `NONE` for loss/padding arc. |

### <a name="type-arc_flow_graph"></a>`arc_flow_graph`

```sml
type arc_flow_graph = {
  nodes : IntInf.int vector vector,
  arcs : arc_flow_arc vector,
  numDpStates : int
}
```

Compressed directed acyclic Arc-Flow graph (`0` \= source, `numNodes-1` \= sink).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arc_flow_graph.nodes"></a>`nodes` | `IntInf.int vector vector` | Compressed state load vectors. |
| <a name="fld-arc_flow_graph.arcs"></a>`arcs` | `arc_flow_arc vector` | Unique sorted directed item and loss arcs. |
| <a name="fld-arc_flow_graph.numdpstates"></a>`numDpStates` | `int` | Number of DP reachability states explored before compression. |

### <a name="type-vbp_bin"></a>`vbp_bin`

```sml
type vbp_bin = {
  itemIndices : int vector,
  itemCopies : int vector
}
```

One packed bin in a vector bin packing solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_bin.itemindices"></a>`itemIndices` | `int vector` | Sorted distinct 0-based item type indices in this bin. |
| <a name="fld-vbp_bin.itemcopies"></a>`itemCopies` | `int vector` | Positive copy counts aligned with `itemIndices`. |

### <a name="type-vbp_options"></a>`vbp_options`

```sml
type vbp_options = {
  backend : vbp_backend,
  limits : CombOptLimits.t
}
```

Configuration options for [`solveVbp`](#val-solvevbp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_options.backend"></a>`backend` | `vbp_backend` | Exact solver backend for the Arc-Flow IP/MIP. |
| <a name="fld-vbp_options.limits"></a>`limits` | `CombOptLimits.t` | Pre-allocation, `maxArcFlowStates`, and solver limits. |

### <a name="type-vbp_solution"></a>`vbp_solution`

```sml
type vbp_solution = {
  status : status,
  bins : vbp_bin vector,
  objectiveValue : real,
  numBinsUsed : int,
  missingOptionalCopies : int vector,
  arcFlowNodes : int,
  arcFlowArcs : int,
  dpStatesExplored : int,
  solverInfo : string
}
```

Vector bin packing solution aligned with VectorBinPackingSolution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-vbp_solution.bins"></a>`bins` | `vbp_bin vector` | Decomposed explicit bin assignments. |
| <a name="fld-vbp_solution.objectivevalue"></a>`objectiveValue` | `real` | Total bin cost plus skipped-optional penalties. |
| <a name="fld-vbp_solution.numbinsused"></a>`numBinsUsed` | `int` | Number of packed bins. |
| <a name="fld-vbp_solution.missingoptionalcopies"></a>`missingOptionalCopies` | `int vector` | Number of skipped optional copies per item type. |
| <a name="fld-vbp_solution.arcflownodes"></a>`arcFlowNodes` | `int` | Node count of the compressed Arc-Flow DAG. |
| <a name="fld-vbp_solution.arcflowarcs"></a>`arcFlowArcs` | `int` | Arc count of the compressed Arc-Flow DAG. |
| <a name="fld-vbp_solution.dpstatesexplored"></a>`dpStatesExplored` | `int` | Total DP states explored during DAG construction. |
| <a name="fld-vbp_solution.solverinfo"></a>`solverInfo` | `string` | Diagnostic backend summary string. |

### <a name="type-vbp_check_report"></a>`vbp_check_report`

```sml
type vbp_check_report = {
  feasible : bool,
  objectiveValue : real,
  numBinsUsed : int,
  violations : string list
}
```

Independent verification report for a vector bin packing solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vbp_check_report.feasible"></a>`feasible` | `bool` | `true` iff all capacities, copy counts, and bin limits hold. |
| <a name="fld-vbp_check_report.objectivevalue"></a>`objectiveValue` | `real` | Exact recomputed objective value. |
| <a name="fld-vbp_check_report.numbinsused"></a>`numBinsUsed` | `int` | Number of bins in the solution. |
| <a name="fld-vbp_check_report.violations"></a>`violations` | `string list` | Human-readable diagnostic messages if infeasible. |

## 2D Orthogonal Bin Packing

### <a name="type-rect_shape"></a>`rect_shape`

```sml
type rect_shape = {
  width : IntInf.int,
  height : IntInf.int
}
```

Fixed-orientation 2D rectangle shape.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect_shape.width"></a>`width` | `IntInf.int` | Positive rectangle width. |
| <a name="fld-rect_shape.height"></a>`height` | `IntInf.int` | Positive rectangle height. |

### <a name="type-rect_item"></a>`rect_item`

```sml
type rect_item = {
  shapes : rect_shape vector,
  value : IntInf.int,
  demand : int
}
```

2D item type with one or more allowed orientations (e.g., 90-degree rotation).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rect_item.shapes"></a>`shapes` | `rect_shape vector` | Allowed axis-aligned `(width, height)` shapes. |
| <a name="fld-rect_item.value"></a>`value` | `IntInf.int` | Item value or weight metadata (`1` by default). |
| <a name="fld-rect_item.demand"></a>`demand` | `int` | Required number of identical copies (`>= 1`). |

### <a name="type-pack2d_problem"></a>`pack2d_problem`

```sml
type pack2d_problem = {
  name : string,
  binWidth : IntInf.int,
  binHeight : IntInf.int,
  items : rect_item vector,
  maxBins : int option
}
```

2D orthogonal bin packing problem specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack2d_problem.name"></a>`name` | `string` | Problem name. |
| <a name="fld-pack2d_problem.binwidth"></a>`binWidth` | `IntInf.int` | Strictly positive enclosing bin width. |
| <a name="fld-pack2d_problem.binheight"></a>`binHeight` | `IntInf.int` | Strictly positive enclosing bin height. |
| <a name="fld-pack2d_problem.items"></a>`items` | `rect_item vector` | 2D rectangle item types to pack. |
| <a name="fld-pack2d_problem.maxbins"></a>`maxBins` | `int option` | Optional upper limit on bins allowed. |

### <a name="type-pack2d_placement"></a>`pack2d_placement`

```sml
type pack2d_placement = {
  itemIndex : int,
  copyIndex : int,
  binIndex : int,
  shapeIndex : int,
  x : IntInf.int,
  y : IntInf.int,
  width : IntInf.int,
  height : IntInf.int
}
```

Explicit placed rectangle inside a 2D bin.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack2d_placement.itemindex"></a>`itemIndex` | `int` | 0-based item type index. |
| <a name="fld-pack2d_placement.copyindex"></a>`copyIndex` | `int` | 0-based copy index within the item type. |
| <a name="fld-pack2d_placement.binindex"></a>`binIndex` | `int` | 0-based bin index. |
| <a name="fld-pack2d_placement.shapeindex"></a>`shapeIndex` | `int` | 0-based chosen orientation index in `#shapes item`. |
| <a name="fld-pack2d_placement.x"></a>`x` | `IntInf.int` | Left coordinate (`0 <= x` and `x + width <= binWidth`). |
| <a name="fld-pack2d_placement.y"></a>`y` | `IntInf.int` | Bottom coordinate (`0 <= y` and `y + height <= binHeight`). |
| <a name="fld-pack2d_placement.width"></a>`width` | `IntInf.int` | Placed rectangle width. |
| <a name="fld-pack2d_placement.height"></a>`height` | `IntInf.int` | Placed rectangle height. |

### <a name="type-pack2d_options"></a>`pack2d_options`

```sml
type pack2d_options = {
  limits : CombOptLimits.t
}
```

Configuration options for [`solve2d`](#val-solve2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack2d_options.limits"></a>`limits` | `CombOptLimits.t` | Pre-allocation and CP-SAT search ceilings. |

### <a name="type-pack2d_solution"></a>`pack2d_solution`

```sml
type pack2d_solution = {
  status : status,
  numBinsUsed : int,
  placements : pack2d_placement vector,
  solverInfo : string
}
```

Solution record returned by [`solve2d`](#val-solve2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack2d_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-pack2d_solution.numbinsused"></a>`numBinsUsed` | `int` | Number of non-empty bins used. |
| <a name="fld-pack2d_solution.placements"></a>`placements` | `pack2d_placement vector` | Explicit non-overlapping placements. |
| <a name="fld-pack2d_solution.solverinfo"></a>`solverInfo` | `string` | Diagnostic solver summary. |

### <a name="type-pack2d_check_report"></a>`pack2d_check_report`

```sml
type pack2d_check_report = {
  feasible : bool,
  numBinsUsed : int,
  violations : string list
}
```

Independent verification report for a 2D orthogonal bin packing solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack2d_check_report.feasible"></a>`feasible` | `bool` | `true` iff every copy fits, uses a valid shape, and never overlaps. |
| <a name="fld-pack2d_check_report.numbinsused"></a>`numBinsUsed` | `int` | Recomputed count of distinct used bins. |
| <a name="fld-pack2d_check_report.violations"></a>`violations` | `string list` | Human-readable violation descriptions if infeasible. |

### <a name="val-defaultvbpoptions"></a>`defaultVbpOptions`

```sml
val defaultVbpOptions : vbp_options
```

Default VBP options ([`VbpAuto`](#con-vbpauto), [`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-defaultpack2doptions"></a>`defaultPack2dOptions`

```sml
val defaultPack2dOptions : pack2d_options
```

Default 2D bin packing options ([`CombOptLimits.default`](../sig/COMBOPT_LIMITS.md#val-default)).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase status name of `st`.

### <a name="val-validatevbpproblem"></a>`validateVbpProblem`

```sml
val validateVbpProblem : CombOptLimits.t -> vbp_problem -> unit
```

`validateVbpProblem lim prob` validates dimensions, non-negativity, and `lim` caps on `prob`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` or `LimitExceeded`.

### <a name="val-buildarcflowgraph"></a>`buildArcFlowGraph`

```sml
val buildArcFlowGraph : CombOptLimits.t -> vbp_problem -> arc_flow_graph
```

`buildArcFlowGraph lim prob` builds the compressed Brandao-Pedroso Arc-Flow DAG for `prob`.

Enforces `#maxArcFlowStates lim` before pre-allocating every DP reachability state.

**Equivalents** Google OR-Tools `BuildArcFlowGraph`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` or `LimitExceeded`.

### <a name="val-solvevbp"></a>`solveVbp`

```sml
val solveVbp : vbp_options -> vbp_problem -> vbp_solution
```

`solveVbp opts prob` solves multi-dimensional vector bin packing `prob` via Arc-Flow IP/MIP.

**Equivalents** Google OR-Tools `SolveVectorBinPackingWithArcFlow`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded `maxArcFlowStates` / item limits.

### <a name="val-checkvbpsolution"></a>`checkVbpSolution`

```sml
val checkVbpSolution : vbp_problem * vbp_bin vector -> vbp_check_report
```

`checkVbpSolution (prob, bins)` independently verifies capacities, copy counts, and exact objective.

### <a name="val-validatepack2dproblem"></a>`validatePack2dProblem`

```sml
val validatePack2dProblem : CombOptLimits.t -> pack2d_problem -> unit
```

`validatePack2dProblem lim prob` validates dimensions, positive shapes, and `lim` caps on `prob`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) with `InvalidModel` or `LimitExceeded`.

### <a name="val-solve2d"></a>`solve2d`

```sml
val solve2d : pack2d_options -> pack2d_problem -> pack2d_solution
```

`solve2d opts prob` packs 2D rectangles `prob` into minimum bins via CP-SAT `NoOverlap2D`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) on invalid models or exceeded limits.

### <a name="val-check2dsolution"></a>`check2dSolution`

```sml
val check2dSolution : pack2d_problem * pack2d_placement vector -> pack2d_check_report
```

`check2dSolution (prob, placements)` independently verifies bounds, orientations, demands, and non-overlap.

## See also

[`COMBOPT_ERROR`](../sig/COMBOPT_ERROR.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md), `OPT_MILP`, `CP_SOLVER`

---

<sub>Generated by runedoc from lib/math/combopt/bin\_pack\_sig.sml; do not edit.</sub>
