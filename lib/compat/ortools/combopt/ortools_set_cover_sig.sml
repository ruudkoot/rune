(* Shallow vendor-isolated Google OR-Tools v10.0 `SetCover` facade.

   Provides pure immutable adapters mirroring OR-Tools `SetCoverModel`,
   `CapacityModel`, constructive/local-search heuristics, CFT, exact MIP/CP-SAT
   solvers, and Protobuf serialization, delegating 100% to `SetCover` and
   `CombOptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/set_cover` (`SetCoverModel`,
   `CapacityModel`, `SetCoverHeuristics`, `SetCoverCft`, `SetCoverMip`).

   See also: `SET_COVER`, `COMBOPT_CODEC`, `COMBOPT_PROTO` *)
signature ORTOOLS_SET_COVER =
sig
  (* Pure immutable set cover model handle aliasing `SetCover.model`. *)
  type model = SetCover.model

  (* Capacity constraint aliasing `SetCover.capacity_constraint`. *)
  type capacity_constraint = SetCover.capacity_constraint

  (* Solution record aliasing `SetCover.solution`. *)
  type solution = SetCover.solution

  (* Termination status replicated from `SetCover.status`. *)
  datatype status = datatype SetCover.status

  (* `createModel name` constructs a fresh empty `SetCoverModel` named `name`. *)
  val createModel : string -> model

  (* `addSubset {cost, elements} m` appends a weighted subset to `m`, returning `(subsetIdx, m')`.

     Raises: `CombOptError.Error` on invalid cost, negative elements, or exceeded limits. *)
  val addSubset : {cost : real, elements : int list} -> model -> int * model

  (* `addCapacityConstraint cap m` attaches capacity constraint `cap` to `m`.

     Raises: `CombOptError.Error` on invalid bounds or out-of-range subset/element indices. *)
  val addCapacityConstraint : capacity_constraint -> model -> model

  (* `parseOrlibScp text` parses Beasley OR-Library set cover text under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on malformed input or exceeded limits. *)
  val parseOrlibScp : string -> model

  (* `parseOrlibRail text` parses Italian Railway set cover text under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on malformed input or exceeded limits. *)
  val parseOrlibRail : string -> model

  (* `solveGreedy m` runs Chvatal greedy set cover with redundant-subset pruning. *)
  val solveGreedy : model -> solution

  (* `solveLazyElementDegree m` runs lazy priority-queue greedy set cover. *)
  val solveLazyElementDegree : model -> solution

  (* `solveElementDegreeScaledGreedy m` runs inverse-element-degree scaled greedy set cover. *)
  val solveElementDegreeScaledGreedy : model -> solution

  (* `solveSteepestSearch m` runs steepest-descent local search on `m`. *)
  val solveSteepestSearch : model -> solution

  (* `solveGuidedLocalSearch maxIters m` runs Guided Local Search for up to `maxIters` steps. *)
  val solveGuidedLocalSearch : int -> model -> solution

  (* `solveGuidedTabuSearch maxIters m` runs Guided Tabu Search for up to `maxIters` steps. *)
  val solveGuidedTabuSearch : int -> model -> solution

  (* `solveCft m` runs Caprara-Fischetti-Toth Lagrangian dual and core pricing heuristic. *)
  val solveCft : model -> solution

  (* `solveMip m` solves `m` to exact optimality via `OptMilp`. *)
  val solveMip : model -> solution

  (* `solveCpSat m` solves `m` to exact optimality via `CpSolver`. *)
  val solveCpSat : model -> solution

  (* `encodeModelProto m` encodes `m` as SetCoverProto binary wire bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeModelProto : model -> Word8Vector.vector

  (* `decodeModelProto bytes` decodes SetCoverProto binary bytes under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeModelProto : Word8Vector.vector -> model

  (* `encodeSolutionProto (problemName, sol)` encodes `sol` as SetCoverSolutionResponse bytes.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val encodeSolutionProto : string * solution -> Word8Vector.vector

  (* `decodeSolutionProto bytes` decodes SetCoverSolutionResponse bytes under `CombOptLimits.default`.

     Raises: `CombOptError.Error` on codec or limit failures. *)
  val decodeSolutionProto : Word8Vector.vector -> solution

  (* `checkSolution (m, sol)` independently verifies element coverage, capacities, and cost. *)
  val checkSolution : model * solution -> SetCover.check_report
end
