(* Unified Google OR-Tools v10.0 compatibility facade (`ORTOOLS`) unifying all
   seven slices, all 18 slice modules, and the 31-directory ledger.

   Exposes the mechanical 31-directory OR-Tools v10.0 completeness ledger (`16`
   active mathematical/OR directories, `1` mapped legacy CP directory, and `14`
   excluded platform/wrapper/binding directories) together with every slice
   sub-structure under `OrTools` with zero algorithmic logic in the
   compatibility layer.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 (`ortools/algorithms`, `ortools/bop`,
   `ortools/constraint_solver`, `ortools/flatzinc`, `ortools/glop`,
   `ortools/graph`, `ortools/linear_solver`, `ortools/lp_data`,
   `ortools/math_opt`, `ortools/model_builder`, `ortools/packing`,
   `ortools/pdlp`, `ortools/routing`, `ortools/sat`, `ortools/scheduling`,
   `ortools/set_cover`, `ortools/util`).

   See also: `ORTOOLS_GRAPH`, `ORTOOLS_UTIL`, `ORTOOLS_CP`, `ORTOOLS_GLOP`,
   `ORTOOLS_PDLP`, `ORTOOLS_CP_MODEL`, `ORTOOLS_CP_SOLVER`, `ORTOOLS_CP_PROTO`,
   `ORTOOLS_BOP`, `ORTOOLS_FLATZINC`, `ORTOOLS_MATHOPT`,
   `ORTOOLS_LINEAR_SOLVER`, `ORTOOLS_ROUTING`, `ORTOOLS_KNAPSACK`,
   `ORTOOLS_SET_COVER`, `ORTOOLS_PACKING`, `ORTOOLS_SCHEDULING`, `ORTOOLS_QAP` *)
signature ORTOOLS =
sig
  (* ---- OR-Tools v10.0 31-directory completeness ledger ---- *)

  (* Google OR-Tools target release string (`"v10.0"`). *)
  val version : string

  (* Mechanical disposition of a Google OR-Tools v10.0 directory in Rune. *)
  datatype dir_status =
      InScopeMath      (* Active mathematical or OR directory implemented in Layer 1 and exposed via a slice. *)
    | MappedExisting   (* Deprecated legacy CP directory mapped onto existing Rune libraries (`constraint_solver`). *)
    | ExcludedPlatform (* Non-math platform, C++ solver wrapper, gRPC service, or host-language binding directory. *)

  (* Ledger record accounting for one canonical OR-Tools v10.0 subdirectory. *)
  type dir_info = {
    dir : string,             (* Canonical `ortools/` subdirectory name (for example `"sat"`, `"glop"`, `"routing"`). *)
    title : string,           (* Concise descriptive title of the OR-Tools v10.0 directory. *)
    status : dir_status,      (* Coverage status (`InScopeMath`, `MappedExisting`, or `ExcludedPlatform`). *)
    pillar : string,          (* Roadmap pillar identifier(s) (for example `"P0, P2, P3"`), or `""` when excluded. *)
    slice : string,           (* Owning `compat/ortools/*` library slice path(s), or `""` when excluded. *)
    moduleName : string,      (* Public facade structure name(s), or `""` when excluded. *)
    nativeLibs : string list, (* Backing Layer 1 Rune library names, or `[]` when excluded. *)
    note : string             (* Scope summary or exclusion rationale. *)
  }

  (* All 31 canonical OR-Tools v10.0 `ortools/` subdirectories in alphabetical order. *)
  val directories : dir_info list

  (* `directoryInfo name` looks up a canonical OR-Tools v10.0 directory case-insensitively.

     Returns `NONE` for unknown directory names. *)
  val directoryInfo : string -> dir_info option

  (* The 16 active mathematical and OR directories (`status = InScopeMath`). *)
  val inScopeDirectories : dir_info list

  (* The 1 legacy CP directory mapped onto existing Rune libraries (`constraint_solver`). *)
  val mappedExistingDirectories : dir_info list

  (* The 14 excluded platform, external C++ wrapper, gRPC service, and host-binding directories. *)
  val excludedPlatformDirectories : dir_info list

  (* ---- Unified slice sub-structures (all 7 slices, 18 modules) ---- *)

  (* Exact integer max-flow, min-cost flow, and linear sum assignment (`OrToolsGraph` in `compat/ortools/base`). *)
  structure Graph : ORTOOLS_GRAPH

  (* Integer domains, piecewise-linear functions, and affine relations (`OrToolsUtil` in `compat/ortools/base`). *)
  structure Util : ORTOOLS_UTIL

  (* Immutable legacy classical CP facade over `FdSolver` (`OrToolsCp` in `compat/ortools/base`). *)
  structure Cp : ORTOOLS_CP

  (* Glop primal/dual revised simplex, sifting, and decomposition (`OrToolsGlop` in `compat/ortools/lp`). *)
  structure Glop : ORTOOLS_GLOP

  (* PDLP matrix-free first-order LP and diagonal convex QP solver (`OrToolsPdlp` in `compat/ortools/lp`). *)
  structure Pdlp : ORTOOLS_PDLP

  (* Immutable CP-SAT `CpModelBuilder` facade (`OrToolsCpModel` in `compat/ortools/sat`). *)
  structure CpModel : ORTOOLS_CP_MODEL

  (* CP-SAT solver, callbacks, enumeration, and UNSAT cores (`OrToolsCpSolver` in `compat/ortools/sat`). *)
  structure CpSolver : ORTOOLS_CP_SOLVER

  (* CP-SAT binary CpModelProto and CpSolverResponse wire codecs (`OrToolsCpProto` in `compat/ortools/sat`). *)
  structure CpProto : ORTOOLS_CP_PROTO

  (* BOP 0-1 linear Boolean portfolio optimizer (`OrToolsBop` in `compat/ortools/sat`). *)
  structure Bop : ORTOOLS_BOP

  (* FlatZinc 2.0 parser, CP-SAT flattener, and AST checker (`OrToolsFlatZinc` in `compat/ortools/flatzinc`). *)
  structure FlatZinc : ORTOOLS_FLATZINC

  (* Unified MathOpt incremental multi-backend optimization facade (`OrToolsMathOpt` in `compat/ortools/mathopt`). *)
  structure MathOpt : ORTOOLS_MATHOPT

  (* Legacy `MPSolver` and `model_builder` facade (`OrToolsLinearSolver` in `compat/ortools/mathopt`). *)
  structure LinearSolver : ORTOOLS_LINEAR_SOLVER

  (* Multi-depot vehicle routing and local search metaheuristics (`OrToolsRouting` in `compat/ortools/routing`). *)
  structure Routing : ORTOOLS_ROUTING

  (* Multi-dimensional exact integer `KnapsackSolver` facade (`OrToolsKnapsack` in `compat/ortools/combopt`). *)
  structure Knapsack : ORTOOLS_KNAPSACK

  (* Weighted and capacitated set cover with CFT and exact solvers (`OrToolsSetCover` in `compat/ortools/combopt`). *)
  structure SetCover : ORTOOLS_SET_COVER

  (* Brandao-Pedroso Arc-Flow vector and 2D orthogonal bin packing (`OrToolsPacking` in `compat/ortools/combopt`). *)
  structure Packing : ORTOOLS_PACKING

  (* JSSP/FJSSP, RCPSP, and course scheduling facade (`OrToolsScheduling` in `compat/ortools/combopt`). *)
  structure Scheduling : ORTOOLS_SCHEDULING

  (* QAPLIB reader, exact CP-SAT/MILP, and Robust Tabu QAP facade (`OrToolsQap` in `compat/ortools/combopt`). *)
  structure Qap : ORTOOLS_QAP
end
