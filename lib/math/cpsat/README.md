# Constraint Programming SAT Solver

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 Lazy-Clause-Generation (LCG) hybrid CP-SAT solver library
with immutable exact integer models, presolve, symmetry breaking, and LP cuts.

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
- **LCG Hybrid CP-SAT Solver & LP Cuts:** `CpSolver` (`CP_SOLVER`) runs an
  integer trail with lazy bound literals, exact relaxed clausal explanations,
  1-UIP conflict learning with LBD, EVSIDS, restarts, phase saving, solution
  hinting, DecisionStrategy branching, LP relaxation via OptModel, exact
  integer-verified dual bounds and reduced-cost fixing, MIR/CG/Zero-Half/cover
  cutting planes, callbacks, solution enumeration, and UNSAT cores.
- **Formatting & REPL Integration:** `CpSatPretty` (`CPSAT_PRETTY`) and
  `CpSatRepl` (`CPSAT_REPL`) provide Pretty.doc summaries and automatic
  `Compiler.addPrettyPrinter` hooks for `CpModel.t`.
