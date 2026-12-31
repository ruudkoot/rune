# Constraint Programming SAT Solver

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 Lazy-Clause-Generation CP-SAT solver with globals,
scheduling, deterministic portfolio, BOP 0-1 optimization, and FlatZinc 2.0.

## Modules

- **Errors & Resource Limits:** `CpSatError` (`CPSAT_ERROR`) and `CpSatLimits`
  (`CPSAT_LIMITS`) enforce pre-allocation variable, constraint, literal, domain
  interval, conflict, branch, LP solve, presolve pass, and byte limits.
- **Immutable Modeling & Checking:** `CpModel` (`CP_MODEL`) provides a
  zero-`ref` immutable CP model over arbitrary-precision `IntInf.int` and
  FdDomain.t covering the full CpModelProto constraint vocabulary,
  half-reification, exact integer and floating-point objectives, decision
  strategies, solution hints, and assumptions. `CpModelChecker`
  (`CP_MODEL_CHECKER`) independently validates models and verifies solutions
  against unpresolved models.
- **Presolve & Symmetry Breaking:** `CpPresolve` (`CP_PRESOLVE`) performs fixed
  variable substitution, domain tightening, exact AffineRelation collapsing,
  2-SAT implication SCC collapsing, variable domination elimination, root
  probing and bound shaving, GraphIso.canonicalNauty automorphism and
  orbitope lex-leader symmetry breaking, and exact `CpPresolve.postsolve`
  reconstruction.
- **Explaining Global, Routing, Scheduling & 2D Propagators:** `CpSolver`
  (`CP_SOLVER`) runs an integer trail with lazy bound and domain-equality
  literals, relaxed clausal explanations, 1-UIP conflict learning with LBD,
  EVSIDS, restarts, and phase saving across explaining propagators for
  AllDifferent (Hall intervals and Regin bipartite matching/SCC), Element,
  Compact-Table (positive and negated), layered Automaton (DFA/NFA), Inverse,
  Circuit and Routes (subtour elimination, SCC/depot reachability, and
  GraphFlowInt min-cut subtour/capacity cuts), optional Interval, NoOverlap
  (Vilim Theta-Lambda Tree overload, detectable precedences, not-first/not-last,
  and edge-finding), Cumulative (time-tabling, timetable edge-finding, and
  energetic reasoning), NoOverlap2D (mandatory overlap, try-edge slices, zero-size
  corner cases, and 2D energetic checks), and Reservoir.
- **LP Cuts & Deterministic Portfolio:** Warm-started LP relaxations over
  OptLp.solveWarmStart provide exact integer-verified dual bounds, reduced-cost
  fixing, MIR/CG/Zero-Half/cover/GMI cuts, routing subtour and rounded capacity
  cuts, and disjunctive/cumulative/diffn energetic cuts. `CpSolver.solvePortfolio`
  (and `PortfolioSearch`) runs a deterministic single-threaded round-robin
  portfolio across Default LCG+LP, Core-Guided MaxSAT/OLL, Objective-LB tree
  search, Large Neighborhood Search (random, constraint-graph, RINS, RENS, and
  scheduling time-window), Feasibility Pump, and Violation Local Search with
  shared solution pools, callbacks, and verified UNSAT assumption cores.
- **BOP 0-1 Optimizer & FlatZinc 2.0:** `Bop` (`BOP`) solves pure 0-1 linear
  integer programs with a deterministic portfolio of LP rounding, Guided Local
  Search, SAT/PB, LNS, and complete search. `FlatZinc` (`FLATZINC`) provides a
  complete FlatZinc 2.0 lexer, parser, OR-Tools mznlib predicate flattener,
  independent AST solution checker, and MiniZinc output formatter.
- **Formatting & REPL Integration:** `CpSatPretty` (`CPSAT_PRETTY`) and
  `CpSatRepl` (`CPSAT_REPL`) provide Pretty.doc summaries and automatic
  `Compiler.addPrettyPrinter` hooks for `CpModel.t`.
