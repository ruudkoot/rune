(* Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing.

   Constructs compressed multi-dimensional Arc-Flow DAGs (forward reachability
   guarded by `maxArcFlowStates`, backward and forward step compression, and
   symmetry-breaking item ordering), solves exact flow-conservation MIP/CP-SAT
   models with required/optional copies, missing penalties, per-bin copy caps,
   and bin costs, decomposes integer flows into explicit bins, and solves 2D
   orthogonal rectangle bin packing via CP-SAT `NoOverlap2D`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/packing` (`ArcFlowBuilder`,
   `SolveVectorBinPackingWithArcFlow`, `MultipleDimensionsBinPackingProblem`).

   See also: `COMBOPT_ERROR`, `COMBOPT_LIMITS`, `OPT_MILP`, `CP_SOLVER` *)
signature BIN_PACK =
sig
  (* Termination status shared by vector and 2D bin packing solvers. *)
  datatype status =
      Unspecified (* Solver status unspecified. *)
    | Optimal     (* Proven optimal packing found. *)
    | Feasible    (* Feasible packing found without proven optimality. *)
    | Infeasible  (* No feasible packing exists within capacity and bin limits. *)
    | Invalid     (* Problem failed structural validation. *)

  (* ---- Vector Bin Packing (Brandao-Pedroso Arc-Flow) ---- *)

  (* Integer solver backend for the Arc-Flow flow-conservation formulation. *)
  datatype vbp_backend =
      VbpAuto  (* Automatically selects `VbpCpSat` or `VbpMilp`. *)
    | VbpMilp  (* Solves the Arc-Flow MIP via `OptMilp`. *)
    | VbpCpSat (* Solves the Arc-Flow IP via `CpSolver`. *)

  (* Single item type in a multi-dimensional vector bin packing problem. *)
  type vbp_item = {
    name : string,                     (* Optional display name. *)
    resourceUsage : IntInf.int vector, (* Non-negative resource consumption vector of length `d`. *)
    numCopies : int,                   (* Number of required copies (`>= 0`). *)
    numOptionalCopies : int,           (* Number of extra optional copies (`>= 0`). *)
    maxCopiesPerBin : int,             (* Max copies per bin (`0` means no extra limit). *)
    penaltyPerMissingCopy : real       (* Penalty paid per unplaced optional copy (`>= 0.0`). *)
  }

  (* Multi-dimensional Vector Bin Packing problem aligned with VectorBinPackingProblem. *)
  type vbp_problem = {
    name : string,                        (* Optional problem name. *)
    resourceCapacity : IntInf.int vector, (* Strictly positive bin capacities (`d >= 1`). *)
    resourceNames : string vector,        (* Empty or resource names of length `d`. *)
    items : vbp_item vector,              (* Item types to pack. *)
    maxBins : int,                        (* Maximum bins available (`0` means unlimited). *)
    costPerBin : real option              (* Per-bin objective cost (`NONE` treated as `1.0`). *)
  }

  (* Directed edge in a compressed Brandao-Pedroso Arc-Flow DAG. *)
  type arc_flow_arc = {
    source : int,          (* Source state node index (`0..numNodes-1`). *)
    destination : int,     (* Target state node index (`0..numNodes-1`). *)
    itemIndex : int option (* `SOME i` for packing item type `i`; `NONE` for loss/padding arc. *)
  }

  (* Compressed directed acyclic Arc-Flow graph (`0` = source, `numNodes-1` = sink). *)
  type arc_flow_graph = {
    nodes : IntInf.int vector vector, (* Compressed state load vectors. *)
    arcs : arc_flow_arc vector,       (* Unique sorted directed item and loss arcs. *)
    numDpStates : int                 (* Number of DP reachability states explored before compression. *)
  }

  (* One packed bin in a vector bin packing solution. *)
  type vbp_bin = {
    itemIndices : int vector, (* Sorted distinct 0-based item type indices in this bin. *)
    itemCopies : int vector   (* Positive copy counts aligned with `itemIndices`. *)
  }

  (* Configuration options for `solveVbp`. *)
  type vbp_options = {
    backend : vbp_backend,   (* Exact solver backend for the Arc-Flow IP/MIP. *)
    limits : CombOptLimits.t (* Pre-allocation, `maxArcFlowStates`, and solver limits. *)
  }

  (* Vector bin packing solution aligned with VectorBinPackingSolution. *)
  type vbp_solution = {
    status : status,                    (* Solver termination status. *)
    bins : vbp_bin vector,              (* Decomposed explicit bin assignments. *)
    objectiveValue : real,              (* Total bin cost plus skipped-optional penalties. *)
    numBinsUsed : int,                  (* Number of packed bins. *)
    missingOptionalCopies : int vector, (* Number of skipped optional copies per item type. *)
    arcFlowNodes : int,                 (* Node count of the compressed Arc-Flow DAG. *)
    arcFlowArcs : int,                  (* Arc count of the compressed Arc-Flow DAG. *)
    dpStatesExplored : int,             (* Total DP states explored during DAG construction. *)
    solverInfo : string                 (* Diagnostic backend summary string. *)
  }

  (* Independent verification report for a vector bin packing solution. *)
  type vbp_check_report = {
    feasible : bool,         (* `true` iff all capacities, copy counts, and bin limits hold. *)
    objectiveValue : real,   (* Exact recomputed objective value. *)
    numBinsUsed : int,       (* Number of bins in the solution. *)
    violations : string list (* Human-readable diagnostic messages if infeasible. *)
  }

  (* ---- 2D Orthogonal Bin Packing ---- *)

  (* Fixed-orientation 2D rectangle shape. *)
  type rect_shape = {
    width : IntInf.int,  (* Positive rectangle width. *)
    height : IntInf.int  (* Positive rectangle height. *)
  }

  (* 2D item type with one or more allowed orientations (e.g., 90-degree rotation). *)
  type rect_item = {
    shapes : rect_shape vector, (* Allowed axis-aligned `(width, height)` shapes. *)
    value : IntInf.int,         (* Item value or weight metadata (`1` by default). *)
    demand : int                (* Required number of identical copies (`>= 1`). *)
  }

  (* 2D orthogonal bin packing problem specification. *)
  type pack2d_problem = {
    name : string,            (* Problem name. *)
    binWidth : IntInf.int,    (* Strictly positive enclosing bin width. *)
    binHeight : IntInf.int,   (* Strictly positive enclosing bin height. *)
    items : rect_item vector, (* 2D rectangle item types to pack. *)
    maxBins : int option      (* Optional upper limit on bins allowed. *)
  }

  (* Explicit placed rectangle inside a 2D bin. *)
  type pack2d_placement = {
    itemIndex : int,   (* 0-based item type index. *)
    copyIndex : int,   (* 0-based copy index within the item type. *)
    binIndex : int,    (* 0-based bin index. *)
    shapeIndex : int,  (* 0-based chosen orientation index in `#shapes item`. *)
    x : IntInf.int,    (* Left coordinate (`0 <= x` and `x + width <= binWidth`). *)
    y : IntInf.int,    (* Bottom coordinate (`0 <= y` and `y + height <= binHeight`). *)
    width : IntInf.int,  (* Placed rectangle width. *)
    height : IntInf.int  (* Placed rectangle height. *)
  }

  (* Configuration options for `solve2d`. *)
  type pack2d_options = {
    limits : CombOptLimits.t (* Pre-allocation and CP-SAT search ceilings. *)
  }

  (* Solution record returned by `solve2d`. *)
  type pack2d_solution = {
    status : status,                      (* Solver termination status. *)
    numBinsUsed : int,                    (* Number of non-empty bins used. *)
    placements : pack2d_placement vector, (* Explicit non-overlapping placements. *)
    solverInfo : string                   (* Diagnostic solver summary. *)
  }

  (* Independent verification report for a 2D orthogonal bin packing solution. *)
  type pack2d_check_report = {
    feasible : bool,         (* `true` iff every copy fits, uses a valid shape, and never overlaps. *)
    numBinsUsed : int,       (* Recomputed count of distinct used bins. *)
    violations : string list (* Human-readable violation descriptions if infeasible. *)
  }

  (* Default VBP options (`VbpAuto`, `CombOptLimits.default`). *)
  val defaultVbpOptions : vbp_options

  (* Default 2D bin packing options (`CombOptLimits.default`). *)
  val defaultPack2dOptions : pack2d_options

  (* `statusToString st` returns the canonical uppercase status name of `st`. *)
  val statusToString : status -> string

  (* `validateVbpProblem lim prob` validates dimensions, non-negativity, and `lim` caps on `prob`.

     Raises: `CombOptError.Error` with `InvalidModel` or `LimitExceeded`. *)
  val validateVbpProblem : CombOptLimits.t -> vbp_problem -> unit

  (* `buildArcFlowGraph lim prob` builds the compressed Brandao-Pedroso Arc-Flow DAG for `prob`.

     Enforces `#maxArcFlowStates lim` before pre-allocating every DP reachability state.

     Equivalents: Google OR-Tools `BuildArcFlowGraph`.

     Raises: `CombOptError.Error` with `InvalidModel` or `LimitExceeded`. *)
  val buildArcFlowGraph : CombOptLimits.t -> vbp_problem -> arc_flow_graph

  (* `solveVbp opts prob` solves multi-dimensional vector bin packing `prob` via Arc-Flow IP/MIP.

     Equivalents: Google OR-Tools `SolveVectorBinPackingWithArcFlow`.

     Raises: `CombOptError.Error` on invalid models or exceeded `maxArcFlowStates` / item limits. *)
  val solveVbp : vbp_options -> vbp_problem -> vbp_solution

  (* `checkVbpSolution (prob, bins)` independently verifies capacities, copy counts, and exact objective. *)
  val checkVbpSolution : vbp_problem * vbp_bin vector -> vbp_check_report

  (* `validatePack2dProblem lim prob` validates dimensions, positive shapes, and `lim` caps on `prob`.

     Raises: `CombOptError.Error` with `InvalidModel` or `LimitExceeded`. *)
  val validatePack2dProblem : CombOptLimits.t -> pack2d_problem -> unit

  (* `solve2d opts prob` packs 2D rectangles `prob` into minimum bins via CP-SAT `NoOverlap2D`.

     Raises: `CombOptError.Error` on invalid models or exceeded limits. *)
  val solve2d : pack2d_options -> pack2d_problem -> pack2d_solution

  (* `check2dSolution (prob, placements)` independently verifies bounds, orientations, demands, and non-overlap. *)
  val check2dSolution : pack2d_problem * pack2d_placement vector -> pack2d_check_report
end
