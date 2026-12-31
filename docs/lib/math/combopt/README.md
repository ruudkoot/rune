# Combinatorial Operations Research

Combinatorial operations research library (`lib/math/combopt`) with Google OR-Tools v10.0 parity for knapsack, set cover, bin packing, scheduling, and QAP.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`CombOptError`](str/CombOptError.md) ([`COMBOPT_ERROR`](sig/COMBOPT_ERROR.md)) and [`CombOptLimits`](str/CombOptLimits.md) ([`COMBOPT_LIMITS`](sig/COMBOPT_LIMITS.md)) guard item counts, DP tables, Arc-Flow states, set-cover dimensions, scheduling horizons, QAP orders, iterations, and input byte sizes.
- \*\*Multi-Backend Optimization Dispatcher ([`OptDispatch`](str/OptDispatch.md) / [`OPT_DISPATCH`](sig/OPT_DISPATCH.md)):\*\* Unites all pure-SML optimization backends (`Glop`, `Pdlp`, `Ipm`, `Milp`, `CpSat`, `Bop`, `MinCostFlow`, `Qp`, `Socp`, `Sdp`, `Nlp`, `Minlp`) over `OptModel.t`, featuring automatic network-flow incidence LP detection, CP-SAT native indicator and SOS encodings, IIS extraction, `OptModel.backend` adapters, and immutable incremental warm-start sessions.
- \*\*Multi-Dimensional Knapsack ([`Knapsack`](str/Knapsack.md) / [`KNAPSACK`](sig/KNAPSACK.md)):\*\* Exact `IntInf.int` 0-1 single- and multi-dimensional knapsack with trivial capacity reduction and all six OR-Tools algorithms (Brute Force, 64-Item Branch-and-Bound, Dynamic Programming, Hirschberg Linear-Space Divide-and-Conquer, Multi-Dimensional Branch-and-Bound, and CP-SAT / MILP backends).
- \*\*Weighted &amp; Capacitated Set Cover ([`SetCover`](str/SetCover.md) / [`SET_COVER`](sig/SET_COVER.md)):\*\* Immutable CSR/CSC weighted and capacitated set cover supporting Trivial, Random, Greedy, Lazy Element Degree, Element-Degree-Scaled Greedy, Steepest Search, Guided Local Search, Guided Tabu Search, Caprara-Fischetti-Toth (CFT) Lagrangian dual and pricing heuristic, submodel solving, and exact MILP / CP-SAT.
- \*\*Vector &amp; 2D Orthogonal Bin Packing ([`BinPack`](str/BinPack.md) / [`BIN_PACK`](sig/BIN_PACK.md)):\*\* Brandao-Pedroso Arc-Flow DAG builder (forward reachability, backward/forward step compression, symmetry breaking) and exact MILP/CP-SAT solver for multi-dimensional vector bin packing (required copies, optional copies with penalties, max copies per bin, bin cost), plus 2D orthogonal rectangle packing over CP-SAT `NoOverlap2D`.
- \*\*Scheduling ([`Schedule`](str/Schedule.md) / [`SCHEDULE`](sig/SCHEDULE.md)):\*\* Job-Shop and Flexible Job-Shop Scheduling (JSSP/FJSSP with optional intervals, transition matrices, and earliness/tardiness), single- and multi-mode RCPSP (renewable/non-renewable resources, generalized precedence lags, cycle rejection), and Course Scheduling over `CpSolver`.
- \*\*Quadratic Assignment ([`Qap`](str/Qap.md) / [`QAP`](sig/QAP.md)):\*\* Exact CP-SAT / MILP Kaufman-Broeckx linearizations, deterministic 2-opt, and Taillard Robust Tabu Search with exact verification.
- \*\*Pure Benchmark Codecs ([`CombOptCodec`](str/CombOptCodec.md) / [`COMBOPT_CODEC`](sig/COMBOPT_CODEC.md)):\*\* Zero-I/O parsers and formatters for Beasley OR-Library, Rail, VBP, 2D-BP, Taillard/JSSP, Brandimarte FJSSP, PSPLIB, Patterson, ProGenMax, and QAPLIB.
- \*\*Formatting &amp; REPL Integration ([`CombOptPretty`](str/CombOptPretty.md), [`CombOptRepl`](str/CombOptRepl.md)):\*\* Structured `Pretty.doc` tables and automatic `Compiler.addPrettyPrinter` hooks.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`BIN_PACK`](sig/BIN_PACK.md) | Brandao-Pedroso Arc-Flow Vector Bin Packing and 2D Orthogonal Bin Packing. |
| [`COMBOPT_CODEC`](sig/COMBOPT_CODEC.md) | Pure string benchmark parsers and formatters for combinatorial OR formats. |
| [`COMBOPT_ERROR`](sig/COMBOPT_ERROR.md) | Structured diagnostic error codes and uniform exception for combinatorial OR. |
| [`COMBOPT_LIMITS`](sig/COMBOPT_LIMITS.md) | Pre-allocation and solver resource bounds for combinatorial OR workloads. |
| [`COMBOPT_PRETTY`](sig/COMBOPT_PRETTY.md) | Pretty-printing and structured summary tables for combinatorial OR models and solutions. |
| [`COMBOPT_REPL`](sig/COMBOPT_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`SetCover.model`](sig/SET_COVER.md#type-model). |
| [`KNAPSACK`](sig/KNAPSACK.md) | Exact single- and multi-dimensional 0-1 integer knapsack solver over `IntInf.int`. |
| [`OPT_DISPATCH`](sig/OPT_DISPATCH.md) | Multi-backend optimization dispatcher ([`OptDispatch`](str/OptDispatch.md)) uniting all pure-SML solvers over `OptModel.t` with automatic routing, IIS, and warm sessions. |
| [`QAP`](sig/QAP.md) | Quadratic Assignment Problem (QAP) exact linearizations and Robust Tabu Search. |
| [`SCHEDULE`](sig/SCHEDULE.md) | Job-Shop, Flexible Job-Shop, RCPSP, and Course Scheduling over `CpSolver`. |
| [`SET_COVER`](sig/SET_COVER.md) | Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers. |

---

<sub>Generated by runedoc; do not edit.</sub>
