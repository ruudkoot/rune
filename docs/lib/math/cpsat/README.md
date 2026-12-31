# Constraint Programming SAT Solver

Pure Standard ML '97 Lazy-Clause-Generation CP-SAT solver with globals,
scheduling, deterministic portfolio, BOP 0-1 optimization, and FlatZinc 2.0.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`CpSatError`](str/CpSatError.md) ([`CPSAT_ERROR`](sig/CPSAT_ERROR.md)) and [`CpSatLimits`](str/CpSatLimits.md)
  ([`CPSAT_LIMITS`](sig/CPSAT_LIMITS.md)) enforce pre-allocation variable, constraint, literal, domain
  interval, conflict, branch, LP solve, presolve pass, and byte limits.
- \*\*Immutable Modeling &amp; Checking:\*\* [`CpModel`](str/CpModel.md) ([`CP_MODEL`](sig/CP_MODEL.md)) provides a
  zero-`ref` immutable CP model over arbitrary-precision `IntInf.int` and
  FdDomain.t covering the full CpModelProto constraint vocabulary,
  half-reification, exact integer and floating-point objectives, decision
  strategies, solution hints, and assumptions. [`CpModelChecker`](str/CpModelChecker.md)
  ([`CP_MODEL_CHECKER`](sig/CP_MODEL_CHECKER.md)) independently validates models and verifies solutions
  against unpresolved models.
- \*\*Presolve &amp; Symmetry Breaking:\*\* [`CpPresolve`](str/CpPresolve.md) ([`CP_PRESOLVE`](sig/CP_PRESOLVE.md)) performs fixed
  variable substitution, domain tightening, exact AffineRelation collapsing,
  2-SAT implication SCC collapsing, variable domination elimination, root
  probing and bound shaving, GraphIso.canonicalNauty automorphism and
  orbitope lex-leader symmetry breaking, and exact [`CpPresolve.postsolve`](sig/CP_PRESOLVE.md#val-postsolve)
  reconstruction.
- \*\*Explaining Global, Routing, Scheduling &amp; 2D Propagators:\*\* [`CpSolver`](str/CpSolver.md)
  ([`CP_SOLVER`](sig/CP_SOLVER.md)) runs an integer trail with lazy bound and domain-equality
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
- \*\*LP Cuts &amp; Deterministic Portfolio:\*\* Warm-started LP relaxations over
  OptLp.solveWarmStart provide exact integer-verified dual bounds, reduced-cost
  fixing, MIR/CG/Zero-Half/cover/GMI cuts, routing subtour and rounded capacity
  cuts, and disjunctive/cumulative/diffn energetic cuts. [`CpSolver.solvePortfolio`](sig/CP_SOLVER.md#val-solveportfolio)
  (and `PortfolioSearch`) runs a deterministic single-threaded round-robin
  portfolio across Default LCG+LP, Core-Guided MaxSAT/OLL, Objective-LB tree
  search, Large Neighborhood Search (random, constraint-graph, RINS, RENS, and
  scheduling time-window), Feasibility Pump, and Violation Local Search with
  shared solution pools, callbacks, and verified UNSAT assumption cores.
- \*\*BOP 0-1 Optimizer &amp; FlatZinc 2.0:\*\* [`Bop`](str/Bop.md) ([`BOP`](sig/BOP.md)) solves pure 0-1 linear
  integer programs with a deterministic portfolio of LP rounding, Guided Local
  Search, SAT/PB, LNS, and complete search. [`FlatZinc`](str/FlatZinc.md) ([`FLATZINC`](sig/FLATZINC.md)) provides a
  complete FlatZinc 2.0 lexer, parser, OR-Tools mznlib predicate flattener,
  independent AST solution checker, and MiniZinc output formatter.
- \*\*Formatting &amp; REPL Integration:\*\* [`CpSatPretty`](str/CpSatPretty.md) ([`CPSAT_PRETTY`](sig/CPSAT_PRETTY.md)) and
  [`CpSatRepl`](str/CpSatRepl.md) ([`CPSAT_REPL`](sig/CPSAT_REPL.md)) provide Pretty.doc summaries and automatic
  `Compiler.addPrettyPrinter` hooks for [`CpModel.t`](sig/CP_MODEL.md#type-t).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`BOP`](sig/BOP.md) | Pure 0-1 linear integer optimization portfolio ([`Bop`](str/Bop.md)) over LinearBooleanProblem. |
| [`CPSAT_ERROR`](sig/CPSAT_ERROR.md) | Structured diagnostic error codes and uniform exception for `lib/math/cpsat`. |
| [`CPSAT_LIMITS`](sig/CPSAT_LIMITS.md) | Pre-allocation and search resource bounds for `lib/math/cpsat`. |
| [`CPSAT_PRETTY`](sig/CPSAT_PRETTY.md) | Pretty-printing and structured summary tables for CP-SAT models and responses. |
| [`CPSAT_REPL`](sig/CPSAT_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`CpModel.t`](sig/CP_MODEL.md#type-t). |
| [`CP_MODEL`](sig/CP_MODEL.md) | Immutable arbitrary-precision CP-SAT model builder ([`CpModel.t`](sig/CP_MODEL.md#type-t)). |
| [`CP_MODEL_CHECKER`](sig/CP_MODEL_CHECKER.md) | Independent validator and exact solution checker for [`CpModel.t`](sig/CP_MODEL.md#type-t). |
| [`CP_PRESOLVE`](sig/CP_PRESOLVE.md) | CP-SAT presolve, probing, nauty symmetry breaking, and exact postsolve. |
| [`CP_SOLVER`](sig/CP_SOLVER.md) | Lazy-Clause-Generation (LCG) hybrid CP-SAT solver over [`CpModel.t`](sig/CP_MODEL.md#type-t). |
| [`FLATZINC`](sig/FLATZINC.md) | Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker. |

---

<sub>Generated by runedoc; do not edit.</sub>
