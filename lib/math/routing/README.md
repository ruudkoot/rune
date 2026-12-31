# Vehicle Routing and Local Search

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 vehicle routing and local search library (`lib/math/routing`) delivering Google OR-Tools v10.0 parity for TSP, CVRP, VRPTW, and PDPTW.

## Modules

- **Errors & Resource Limits:** `RoutingError` (`ROUTING_ERROR`) and `RoutingLimits` (`ROUTING_LIMITS`) enforce node, vehicle, dimension, disjunction, local-search step, ILS iteration, and byte caps.
- **Multi-Depot Index Management:** `RoutingIndex` (`ROUTING_INDEX`) maps user node identifiers to internal route variable indices across single- and multi-depot fleets.
- **Immutable Model & Verification:** `RoutingModel` (`ROUTING_MODEL`) provides a zero-`ref` exact `IntInf.int` builder for per-vehicle arc costs, vehicle fixed costs, cumulative dimensions (capacity, time windows, slack, soft bounds, piecewise-linear costs, span and global-span costs, driver breaks), pickup-and-delivery pairs (no-order, LIFO, FIFO), disjunctions with drop penalties, and allowed-vehicle masks. `RoutingChecker` (`ROUTING_CHECKER`) independently verifies route feasibility, schedules, and exact total cost.
- **Solver Engine (`RoutingSolver` / `ROUTING_SOLVER`):** Implements exact route-level scheduling (Fourier-Motzkin interval propagation, convex piecewise-linear DP, driver breaks, and `OptModel` LP global-span scheduling), all 16 OR-Tools first-solution strategies (bridging `GraphExact.christofides`), 26 local search neighborhood operators (bridging `GraphExact.exactHamiltonianPath` for `TspOpt`), and 5 deterministic metaheuristics (Greedy Descent, Guided Local Search, Simulated Annealing, Tabu Search, and Iterated Local Search ruin-and-recreate).
- **Exact CP-SAT Subsolver (`RoutingSat` / `ROUTING_SAT`):** Translates `RoutingModel.t` instances into exact `CpModel.t` models over `CpModel.Routes` (supporting per-vehicle arc costs, vehicle fixed costs, disjunction drop penalties and cardinalities, allowed vehicles, pickup-and-delivery pairing/precedence/LIFO/FIFO, cumulative dimensions with soft linear and convex piecewise-linear costs, span/global-span costs, and driver breaks via `CpModel.NoOverlap`), providing `toCpModel`, `solveExact`, `optimizeSubproblem`, `improveWithSat`, and `satCallback` for `RoutingSolver.solveWithSat`.
- **Pure Benchmark Codecs:** `RoutingCodec` (`ROUTING_CODEC`) provides zero-I/O parsers for TSPLIB (`EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT`), CVRPLIB, Solomon VRPTW, Li-Lim PDPTW, TSPTW, PDTSP, and CARP plus canonical solution formatting and parsing.
- **Formatting & REPL Integration:** `RoutingPretty` (`ROUTING_PRETTY`) and `RoutingRepl` (`ROUTING_REPL`) provide structured `Pretty.doc` tables and automatic `Compiler.addPrettyPrinter` hooks for `RoutingModel.t`.
