(* Unified Google OR-Tools v10.0 compatibility facade (`OrTools`) re-exporting
   all 18 slice sub-structures and the 31-directory v10.0 ledger.

   Re-exports every structure across all seven domain slices under
   `lib/compat/ortools/*` together with the mechanical 31-directory OR-Tools
   v10.0 completeness ledger and zero algorithmic logic.

   Implements: ORTOOLS *)
structure OrTools : ORTOOLS =
struct
  (* ---- OR-Tools v10.0 31-directory completeness ledger ---- *)

  val version = "v10.0"

  datatype dir_status =
      InScopeMath
    | MappedExisting
    | ExcludedPlatform

  type dir_info = {
    dir : string,
    title : string,
    status : dir_status,
    pillar : string,
    slice : string,
    moduleName : string,
    nativeLibs : string list,
    note : string
  }

  val directories : dir_info list = [
    {dir = "algorithms",
     title = "Combinatorial Algorithms and Knapsack",
     status = InScopeMath,
     pillar = "P0, P6",
     slice = "compat/ortools/combopt",
     moduleName = "OrToolsKnapsack",
     nativeLibs = ["collections", "math/opt", "math/combopt"],
     note = "Multi-dimensional exact IntInf knapsack (6 solvers), Hungarian assignment, graph symmetries, and FenwickTree (BIT)"},
    {dir = "base",
     title = "C++ Base Runtime Utilities",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "C++ logging, status, flags, strings, and RecordIO plumbing excluded; Rune uses Basis and structured error modules"},
    {dir = "bop",
     title = "Boolean Optimization Portfolio (BOP)",
     status = InScopeMath,
     pillar = "P3",
     slice = "compat/ortools/sat",
     moduleName = "OrToolsBop",
     nativeLibs = ["math/cpsat", "math/cpsat/io"],
     note = "0-1 linear Boolean portfolio optimizer combining SAT, LP, local search, LNS, and complete search"},
    {dir = "constraint_solver",
     title = "Legacy Classical Constraint Programming",
     status = MappedExisting,
     pillar = "P0, P5",
     slice = "compat/ortools/base, compat/ortools/routing",
     moduleName = "OrToolsCp, OrToolsRouting",
     nativeLibs = ["fd", "math/routing"],
     note = "Deprecated general CP engine mapped to extended lib/fd (FdSolver) with VRP local search in lib/math/routing"},
    {dir = "copts",
     title = "Bazel C++ Compiler Options",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Bazel C++ compiler flag plumbing excluded; Rune uses Makefile and library build files"},
    {dir = "cpp",
     title = "C++ Convenience Umbrella",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "C++ host-language umbrella headers excluded; Rune exposes SML module signatures"},
    {dir = "dotnet",
     title = "C#/.NET SWIG Bindings",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Foreign C#/.NET host-language SWIG bindings excluded in pure-SML Rune"},
    {dir = "doxygen",
     title = "Doxygen Documentation Configuration",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Doxygen C++ documentation build configuration excluded; Rune uses runedoc"},
    {dir = "flatzinc",
     title = "FlatZinc 2.0 Parser and CP-SAT Flattener",
     status = InScopeMath,
     pillar = "P3",
     slice = "compat/ortools/flatzinc",
     moduleName = "OrToolsFlatZinc",
     nativeLibs = ["math/cpsat", "math/cpsat/io"],
     note = "FlatZinc 2.0 lexer, parser, mznlib predicate flattener, CP-SAT solver, and independent AST checker"},
    {dir = "glop",
     title = "Glop Primal and Dual Revised Simplex LP Solver",
     status = InScopeMath,
     pillar = "P1",
     slice = "compat/ortools/lp",
     moduleName = "OrToolsGlop",
     nativeLibs = ["math/opt", "math/opt/io"],
     note = "Primal and dual revised simplex, steepest-edge/Devex pricing, sifting, presolve, and warm-start basis reuse"},
    {dir = "graph",
     title = "Exact Integer Flows, Matching, and Graph Algorithms",
     status = InScopeMath,
     pillar = "P0",
     slice = "compat/ortools/base",
     moduleName = "OrToolsGraph",
     nativeLibs = ["graph", "graph/exact", "math/comb"],
     note = "Exact IntInf push-relabel max-flow, cost-scaling min-cost flow, assignment, Christofides, 1-tree, HamPath, and Dijkstra"},
    {dir = "gurobi",
     title = "Gurobi Proprietary C API Loader",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "External proprietary C solver dynamic loader excluded; Rune is 100% pure SML with zero C FFI"},
    {dir = "init",
     title = "C++ Library Initialization",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "C++ runtime initialization and version query plumbing excluded in Rune"},
    {dir = "java",
     title = "Java JNI/SWIG Bindings",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Foreign Java JNI/SWIG host-language bindings excluded in pure-SML Rune"},
    {dir = "javatests",
     title = "Java Binding Test Suite",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Foreign Java host-language binding tests excluded in pure-SML Rune"},
    {dir = "julia",
     title = "Julia Language Bindings",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Foreign Julia host-language bindings excluded in pure-SML Rune"},
    {dir = "linear_solver",
     title = "Legacy MPSolver Linear and Mixed-Integer Wrapper",
     status = InScopeMath,
     pillar = "P1, P4",
     slice = "compat/ortools/mathopt",
     moduleName = "OrToolsLinearSolver",
     nativeLibs = ["math/opt", "math/opt/io", "math/combopt"],
     note = "Immutable MPSolver facade over OptModel and OptDispatch with LP/MPS/MPModelProto codecs and IIS"},
    {dir = "lp_data",
     title = "LP Data Structures, Codecs, Scaling, and Decomposition",
     status = InScopeMath,
     pillar = "P1",
     slice = "compat/ortools/lp",
     moduleName = "OrToolsGlop",
     nativeLibs = ["math/opt", "math/opt/io"],
     note = "Sparse LP representation, CPLEX .lp/.sol and MPS codecs, Ruiz equilibration scaling, and block decomposition"},
    {dir = "math_opt",
     title = "MathOpt Unified Incremental Optimization API",
     status = InScopeMath,
     pillar = "P4",
     slice = "compat/ortools/mathopt",
     moduleName = "OrToolsMathOpt",
     nativeLibs = ["math/opt", "math/opt/io", "math/combopt"],
     note = "Unified model builder with indicators, SOS1/2, multi-objective, incremental sessions, callbacks, IIS, and Protobuf codecs"},
    {dir = "model_builder",
     title = "MPModelProto Model Builder Helper",
     status = InScopeMath,
     pillar = "P4",
     slice = "compat/ortools/mathopt",
     moduleName = "OrToolsLinearSolver",
     nativeLibs = ["math/opt", "math/combopt"],
     note = "Thin immutable model-building facade unified with OrToolsLinearSolver over OptModel and MPModelProto"},
    {dir = "packing",
     title = "Vector and 2D Orthogonal Bin Packing",
     status = InScopeMath,
     pillar = "P6",
     slice = "compat/ortools/combopt",
     moduleName = "OrToolsPacking",
     nativeLibs = ["math/combopt", "math/combopt/io"],
     note = "Brandao-Pedroso Arc-Flow vector bin packing, 2D orthogonal packing over CP-SAT NoOverlap2D, parsers, and Protobuf codecs"},
    {dir = "pdlp",
     title = "PDLP Matrix-Free First-Order LP and QP Solver",
     status = InScopeMath,
     pillar = "P1",
     slice = "compat/ortools/lp",
     moduleName = "OrToolsPdlp",
     nativeLibs = ["math/opt", "math/opt/io"],
     note = "Primal-Dual Hybrid Gradient for LP and diagonal convex QP with Ruiz/Pock-Chambolle scaling, restarts, and rays"},
    {dir = "port",
     title = "C++ Platform Portability Layer",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "C++ platform portability macros and protobuf utilities excluded; Rune uses Basis and lib/protobuf"},
    {dir = "python",
     title = "Python Packaging and Wheel Distribution",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Python wheel and notebook packaging excluded in pure-SML Rune"},
    {dir = "routing",
     title = "Vehicle Routing and Local Search Metaheuristics",
     status = InScopeMath,
     pillar = "P5",
     slice = "compat/ortools/routing",
     moduleName = "OrToolsRouting",
     nativeLibs = ["math/routing", "math/routing/io"],
     note = "Multi-depot VRP/VRPTW/PDPTW/CVRP/TSP with dimensions, breaks, LP scheduling, 16 first-sol, 26 LS ops, GLS/SA/Tabu/ILS, and SAT subsolver"},
    {dir = "sat",
     title = "CP-SAT Lazy Clause Generation Hybrid Solver",
     status = InScopeMath,
     pillar = "P0, P2, P3",
     slice = "compat/ortools/sat",
     moduleName = "OrToolsCpModel, OrToolsCpSolver, OrToolsCpProto",
     nativeLibs = ["logic/sat", "math/cpsat", "math/cpsat/io"],
     note = "Pure CDCL/PB/MaxSAT/LRAT core plus LCG integer trails, presolve, LP cuts, symmetries, globals, scheduling, portfolio, and Protobuf"},
    {dir = "scheduling",
     title = "Job-Shop, RCPSP, and Course Scheduling",
     status = InScopeMath,
     pillar = "P6",
     slice = "compat/ortools/combopt",
     moduleName = "OrToolsScheduling",
     nativeLibs = ["math/combopt", "math/combopt/io"],
     note = "JSSP/FJSSP, PSPLIB/Patterson/ProGenMax RCPSP, and course scheduling solvers over CP-SAT with parsers and Protobuf codecs"},
    {dir = "service",
     title = "Remote MathOpt gRPC Solve Service",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Remote gRPC/HTTP cloud solve RPC service excluded; local ModelProto serialization is provided in math/opt/io"},
    {dir = "set_cover",
     title = "Weighted and Capacitated Set Cover",
     status = InScopeMath,
     pillar = "P6",
     slice = "compat/ortools/combopt",
     moduleName = "OrToolsSetCover",
     nativeLibs = ["math/combopt", "math/combopt/io"],
     note = "Greedy, lazy, steepest, GLS, guided tabu, Caprara-Fischetti-Toth Lagrangian dual, MIP/CP-SAT, parsers, and Protobuf codecs"},
    {dir = "third_party_solvers",
     title = "Third-Party External C/C++ Solver Wrappers",
     status = ExcludedPlatform,
     pillar = "",
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "External C/C++ solver bindings (HiGHS, SCIP, CBC, CLP, GLPK, CPLEX, Xpress, Mosek, OSQP) excluded; Rune dispatches pure-SML solvers"},
    {dir = "util",
     title = "Domains, Affine Relations, Piecewise-Linear, RMQ, and QAP",
     status = InScopeMath,
     pillar = "P0, P6",
     slice = "compat/ortools/base, compat/ortools/combopt",
     moduleName = "OrToolsUtil, OrToolsQap",
     nativeLibs = ["fd", "math/opt", "collections", "math/combopt"],
     note = "FdDomain interval ops, AffineRelation, PiecewiseLinear, SegmentTree/SparseTable RMQ, and QAPLIB reader/solvers"}
  ]

  local
    fun lowerAscii (s : string) : string =
      String.map Char.toLower s
  in
    fun directoryInfo (name : string) : dir_info option =
      let
        val key = lowerAscii name
      in
        List.find (fn info => #dir info = key) directories
      end
  end

  val inScopeDirectories =
    List.filter (fn info => #status info = InScopeMath) directories

  val mappedExistingDirectories =
    List.filter (fn info => #status info = MappedExisting) directories

  val excludedPlatformDirectories =
    List.filter (fn info => #status info = ExcludedPlatform) directories

  (* ---- Unified slice sub-structures (all 7 slices, 18 modules) ---- *)

  structure Graph = OrToolsGraph
  structure Util = OrToolsUtil
  structure Cp = OrToolsCp
  structure Glop = OrToolsGlop
  structure Pdlp = OrToolsPdlp
  structure CpModel = OrToolsCpModel
  structure CpSolver = OrToolsCpSolver
  structure CpProto = OrToolsCpProto
  structure Bop = OrToolsBop
  structure FlatZinc = OrToolsFlatZinc
  structure MathOpt = OrToolsMathOpt
  structure LinearSolver = OrToolsLinearSolver
  structure Routing = OrToolsRouting
  structure Knapsack = OrToolsKnapsack
  structure SetCover = OrToolsSetCover
  structure Packing = OrToolsPacking
  structure Scheduling = OrToolsScheduling
  structure Qap = OrToolsQap
end
