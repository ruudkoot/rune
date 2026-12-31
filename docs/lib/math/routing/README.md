# Vehicle Routing and Local Search

Pure Standard ML '97 vehicle routing and local search library (`lib/math/routing`) delivering Google OR-Tools v10.0 parity for TSP, CVRP, VRPTW, and PDPTW.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`RoutingError`](str/RoutingError.md) ([`ROUTING_ERROR`](sig/ROUTING_ERROR.md)) and [`RoutingLimits`](str/RoutingLimits.md) ([`ROUTING_LIMITS`](sig/ROUTING_LIMITS.md)) enforce node, vehicle, dimension, disjunction, local-search step, ILS iteration, and byte caps.
- \*\*Multi-Depot Index Management:\*\* [`RoutingIndex`](str/RoutingIndex.md) ([`ROUTING_INDEX`](sig/ROUTING_INDEX.md)) maps user node identifiers to internal route variable indices across single- and multi-depot fleets.
- \*\*Immutable Model &amp; Verification:\*\* [`RoutingModel`](str/RoutingModel.md) ([`ROUTING_MODEL`](sig/ROUTING_MODEL.md)) provides a zero-`ref` exact `IntInf.int` builder for per-vehicle arc costs, vehicle fixed costs, cumulative dimensions (capacity, time windows, slack, soft bounds, piecewise-linear costs, span and global-span costs, driver breaks), pickup-and-delivery pairs (no-order, LIFO, FIFO), disjunctions with drop penalties, and allowed-vehicle masks. [`RoutingChecker`](str/RoutingChecker.md) ([`ROUTING_CHECKER`](sig/ROUTING_CHECKER.md)) independently verifies route feasibility, schedules, and exact total cost.
- \*\*Solver Engine ([`RoutingSolver`](str/RoutingSolver.md) / [`ROUTING_SOLVER`](sig/ROUTING_SOLVER.md)):\*\* Implements exact route-level scheduling (Fourier-Motzkin interval propagation, convex piecewise-linear DP, driver breaks, and `OptModel` LP global-span scheduling), all 16 OR-Tools first-solution strategies (bridging `GraphExact.christofides`), 26 local search neighborhood operators (bridging `GraphExact.exactHamiltonianPath` for `TspOpt`), and 5 deterministic metaheuristics (Greedy Descent, Guided Local Search, Simulated Annealing, Tabu Search, and Iterated Local Search ruin-and-recreate).
- \*\*Exact CP-SAT Subsolver ([`RoutingSat`](str/RoutingSat.md) / [`ROUTING_SAT`](sig/ROUTING_SAT.md)):\*\* Translates [`RoutingModel.t`](sig/ROUTING_MODEL.md#type-t) instances into exact `CpModel.t` models over `CpModel.Routes` (supporting per-vehicle arc costs, vehicle fixed costs, disjunction drop penalties and cardinalities, allowed vehicles, pickup-and-delivery pairing/precedence/LIFO/FIFO, cumulative dimensions with soft linear and convex piecewise-linear costs, span/global-span costs, and driver breaks via `CpModel.NoOverlap`), providing `toCpModel`, `solveExact`, `optimizeSubproblem`, `improveWithSat`, and `satCallback` for [`RoutingSolver.solveWithSat`](sig/ROUTING_SOLVER.md#val-solvewithsat).
- \*\*Pure Benchmark Codecs:\*\* [`RoutingCodec`](str/RoutingCodec.md) ([`ROUTING_CODEC`](sig/ROUTING_CODEC.md)) provides zero-I/O parsers for TSPLIB (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`), CVRPLIB, Solomon VRPTW, Li-Lim PDPTW, TSPTW, PDTSP, and CARP plus canonical solution formatting and parsing.
- \*\*Formatting &amp; REPL Integration:\*\* [`RoutingPretty`](str/RoutingPretty.md) ([`ROUTING_PRETTY`](sig/ROUTING_PRETTY.md)) and [`RoutingRepl`](str/RoutingRepl.md) ([`ROUTING_REPL`](sig/ROUTING_REPL.md)) provide structured `Pretty.doc` tables and automatic `Compiler.addPrettyPrinter` hooks for [`RoutingModel.t`](sig/ROUTING_MODEL.md#type-t).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`ROUTING_CHECKER`](sig/ROUTING_CHECKER.md) | Independent verifier for vehicle routing solutions against [`RoutingModel.t`](sig/ROUTING_MODEL.md#type-t). |
| [`ROUTING_CODEC`](sig/ROUTING_CODEC.md) | Pure zero-I/O string parsers and formatters for standard vehicle routing benchmark formats and canonical route solutions. |
| [`ROUTING_ERROR`](sig/ROUTING_ERROR.md) | Structured diagnostic error codes and uniform exception for routing modules. |
| [`ROUTING_INDEX`](sig/ROUTING_INDEX.md) | Multi-depot mapping between user routing nodes and internal variable indices. |
| [`ROUTING_LIMITS`](sig/ROUTING_LIMITS.md) | Pre-allocation and solver resource limits for vehicle routing workloads. |
| [`ROUTING_MODEL`](sig/ROUTING_MODEL.md) | Immutable exact-`IntInf.int` vehicle routing model builder and inspector. |
| [`ROUTING_PRETTY`](sig/ROUTING_PRETTY.md) | Pretty-printing and structured summary tables for routing models, solutions, and independent checker reports via `lib/pretty`. |
| [`ROUTING_REPL`](sig/ROUTING_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for immutable [`RoutingModel.t`](sig/ROUTING_MODEL.md#type-t) handles. |
| [`ROUTING_SAT`](sig/ROUTING_SAT.md) | Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver. |
| [`ROUTING_SOLVER`](sig/ROUTING_SOLVER.md) | Unified vehicle routing solver with 16 first-solution strategies, 26 local search neighborhood operators, and 5 deterministic metaheuristics. |

---

<sub>Generated by runedoc; do not edit.</sub>
