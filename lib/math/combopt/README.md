# Combinatorial Operations Research

<!-- Area: Numerical computing and statistics -->

Combinatorial operations research library (`lib/math/combopt`) with Google OR-Tools v10.0 parity for knapsack, set cover, bin packing, scheduling, and QAP.

## Modules

- **Errors & Resource Limits:** `CombOptError` (`COMBOPT_ERROR`) and `CombOptLimits` (`COMBOPT_LIMITS`) guard item counts, DP tables, Arc-Flow states, set-cover dimensions, scheduling horizons, QAP orders, iterations, and input byte sizes.
- **Multi-Backend Optimization Dispatcher (`OptDispatch` / `OPT_DISPATCH`):** Unites all pure-SML optimization backends (`Glop`, `Pdlp`, `Ipm`, `Milp`, `CpSat`, `Bop`, `MinCostFlow`, `Qp`, `Socp`, `Sdp`, `Nlp`, `Minlp`) over `OptModel.t`, featuring automatic network-flow incidence LP detection, CP-SAT native indicator and SOS encodings, IIS extraction, `OptModel.backend` adapters, and immutable incremental warm-start sessions.
- **Multi-Dimensional Knapsack (`Knapsack` / `KNAPSACK`):** Exact `IntInf.int` 0-1 single- and multi-dimensional knapsack with trivial capacity reduction and all six OR-Tools algorithms (Brute Force, 64-Item Branch-and-Bound, Dynamic Programming, Hirschberg Linear-Space Divide-and-Conquer, Multi-Dimensional Branch-and-Bound, and CP-SAT / MILP backends).
- **Weighted & Capacitated Set Cover (`SetCover` / `SET_COVER`):** Immutable CSR/CSC weighted and capacitated set cover supporting Trivial, Random, Greedy, Lazy Element Degree, Element-Degree-Scaled Greedy, Steepest Search, Guided Local Search, Guided Tabu Search, Caprara-Fischetti-Toth (CFT) Lagrangian dual and pricing heuristic, submodel solving, and exact MILP / CP-SAT.
- **Vector & 2D Orthogonal Bin Packing (`BinPack` / `BIN_PACK`):** Brandao-Pedroso Arc-Flow DAG builder (forward reachability, backward/forward step compression, symmetry breaking) and exact MILP/CP-SAT solver for multi-dimensional vector bin packing (required copies, optional copies with penalties, max copies per bin, bin cost), plus 2D orthogonal rectangle packing over CP-SAT `NoOverlap2D`.
- **Scheduling (`Schedule` / `SCHEDULE`):** Job-Shop and Flexible Job-Shop Scheduling (JSSP/FJSSP with optional intervals, transition matrices, and earliness/tardiness), single- and multi-mode RCPSP (renewable/non-renewable resources, generalized precedence lags, cycle rejection), and Course Scheduling over `CpSolver`.
- **Quadratic Assignment (`Qap` / `QAP`):** Exact CP-SAT / MILP Kaufman-Broeckx linearizations, deterministic 2-opt, and Taillard Robust Tabu Search with exact verification.
- **Pure Benchmark Codecs (`CombOptCodec` / `COMBOPT_CODEC`):** Zero-I/O parsers and formatters for Beasley OR-Library, Rail, VBP, 2D-BP, Taillard/JSSP, Brandimarte FJSSP, PSPLIB, Patterson, ProGenMax, and QAPLIB.
- **Formatting & REPL Integration (`CombOptPretty`, `CombOptRepl`):** Structured `Pretty.doc` tables and automatic `Compiler.addPrettyPrinter` hooks.
