# Pillar 3 Roadmap: CP-SAT Globals, Scheduling, Routes, Deterministic Portfolio, BOP & FlatZinc 2.0 (`lib/math/cpsat` & `lib/compat/ortools/{sat,flatzinc}`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P3`). Completes
**`lib/math/cpsat`** with every global, scheduling, and routing constraint of
Google OR-Tools v10.0 **`ortools/sat`** (`AllDifferent`, `Element`, `Table`,
`Automaton`, `Inverse`, `Circuit`, `Routes`, `Reservoir`, optional `Interval`,
`NoOverlap`, `NoOverlap2D`/`diffn`, `Cumulative`), the single-threaded
**deterministic interleaved portfolio** (Core-Guided MaxSAT/OLL/MaxHS,
objective-LB tree search, LNS/RINS/scheduling-LNS, Feasibility Pump,
Violation-LS, assumption UNSAT cores, solution pool & callbacks), the **`Bop`**
0-1 portfolio optimizer (**`ortools/bop`**), and the complete **FlatZinc 2.0**
lexer, parser, CP-SAT flattener, and solution checker (**`ortools/flatzinc`**),
paired with complete **`lib/compat/ortools/sat`** and **`lib/compat/ortools/flatzinc`**.

Depends on: **Pillar 2** (`P2.M7`).

---

## OR-Tools v10.0 Module Coverage Ledger (`ortools/sat` Part 2, `bop`, `flatzinc`)

| OR-Tools Module | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/cpsat` + `cpsat/io`) | `lib/compat/ortools/*` | Primary Oracles |
|---|---|---|---|---|
| `sat` Globals (`all_different`, `cp_constraints`, `table`, `circuit`, `routing_cuts`) | `AllDifferent` (Hall intervals + Regin matching w/ explanations), `Element` (2D/var expressions), `Table` (positive & negated compact-table/STR), `Automaton` (layered DFA/NFA), `Inverse`, `Circuit` (subtour elimination + SCC), `Routes` (multi-vehicle VRP constraint + dimension subtour/capacity cuts) | `CpGlobals`, `CpRoutes` | `OrToolsCpModel`, `OrToolsCpSolver` | Python `ortools` CP-SAT, `Z3`, `CpModelChecker` |
| `sat` Scheduling & 2D Packing (`intervals`, `disjunctive`, `cumulative`, `cumulative_energy`, `timetable`, `timetable_edgefinding`, `scheduling_cuts`, `diffn`, `diffn_cuts`, `2d_*`, `reservoir`) | Mandatory & optional `Interval` variables, `NoOverlap` (1D disjunctive: overload, detectable precedences, not-first/not-last, edge-finding, energetic cuts), `NoOverlap2D` (2D orthogonal packing: mandatory-overlap, try-edge, 2D energetic, `diffn` cuts), `Cumulative` (timetable, timetable-edge-finding, energetic reasoning, scheduling cuts), `Reservoir` (event-time level envelope) | `CpScheduling`, `CpDiffn` | `OrToolsCpModel`, `OrToolsCpSolver` | Python `ortools` CP-SAT, `CpModelChecker`, PSPLIB/JSSP/2D-pack fixtures |
| `sat` Portfolio & Optimization (`cp_model_lns`, `rins`, `feasibility_pump`, `violation_ls`, `optimization`, `max_hs`, `lb_tree_search`, `subsolver`, `synchronization`, `assumptions`) | Single-threaded **deterministic interleaved portfolio** across SAT, LP-cut, Core-Guided OLL/MaxHS, LB-tree, LNS (random, constraint-graph, RINS, RENS, scheduling-LNS), Feasibility Pump, Violation Local Search; `sufficient_assumptions_for_infeasibility` UNSAT core; solution pool & callbacks | `CpPortfolio`, `CpLns`, `CpSolver` | `OrToolsCpSolver` | Python `ortools` CP-SAT, `Z3`, `SciPy` HiGHS |
| `ortools/bop` (`boolean_problem.proto`, `bop_solver`, `bop_portfolio`, `bop_lns`, `bop_ls`, `bop_fs`, `complete_optimizer`) | Pure 0-1 linear integer optimization portfolio combining SAT, LP relaxation (`OptLp`), Guided Local Search, LNS, and Complete B&B (`BooleanProblem`) | `Bop` (in `lib/math/cpsat`) + `CpSatProto` (`BooleanProblem`) | `OrToolsBop` (`sat`) | Python `ortools` BOP (`pywraplp` `BOP`), `SciPy` HiGHS, `Z3` |
| `ortools/flatzinc` (`lexer`, `parser`, `model`, `cp_model_fz_solver`, `checker`, `mznlib` / `predicates.md`) | Complete FlatZinc 2.0 lexer/parser/AST, all OR-Tools `mznlib` predicates (`ortools_*`, `fzn_*`, half-reified `*_imp`, set/bool/int/array constraints, search annotations), flattening to `CpModel.t`, independent `FlatZinc.checkSolution` | `FlatZinc` (pure string in `lib/math/cpsat`) + `CpSatIo.readFlatZinc` | `OrToolsFlatZinc` (`flatzinc`) | Python `ortools` CP-SAT, `FlatZinc.checkSolution`, MiniZinc Challenge `.fzn` fixtures (plus soft-detected `minizinc`/`fzn-gecode`) |

---

## Acyclic `library.build` Blueprint

```text
lib/math/cpsat/library.build (completed, ZERO lib/io, ZERO lib/compress, ZERO compat/*):
  requires collections random rational logic/sat fd graph math/opt pretty pretty/repl end
  exports (signature CPSAT_ERROR, structure CpSatError,
           signature CPSAT_LIMITS, structure CpSatLimits,
           signature CP_MODEL, structure CpModel,
           signature CP_MODEL_CHECKER, structure CpModelChecker,
           signature CP_PRESOLVE, structure CpPresolve,
           signature CP_SOLVER, structure CpSolver,
           signature BOP, structure Bop,
           signature FLATZINC, structure FlatZinc,
           signature CPSAT_PRETTY, structure CpSatPretty,
           signature CPSAT_REPL, structure CpSatRepl)

lib/compat/ortools/sat/library.build (extended with OrToolsBop):
  requires collections random fd math/cpsat math/cpsat/io end
  exports (signature ORTOOLS_CP_MODEL, structure OrToolsCpModel,
           signature ORTOOLS_CP_SOLVER, structure OrToolsCpSolver,
           signature ORTOOLS_CP_PROTO, structure OrToolsCpProto,
           signature ORTOOLS_BOP, structure OrToolsBop)

lib/compat/ortools/flatzinc/library.build (NEW, strictly vendor-isolated):
  requires collections math/cpsat math/cpsat/io end
  exports (signature ORTOOLS_FLATZINC, structure OrToolsFlatZinc)
```

---

## Algorithmic Specifications by Subsystem

### 1. Explaining Global & Routing Propagators (`CpGlobals`, `CpRoutes`)
- **`AllDifferent`:** Fast bounds-consistency Hall-interval propagator + Regin
  bipartite matching/SCC domain propagator (reusing `GraphFlowInt`/`GraphMatchInt`
  patterns) with minimal Hall-set clausal explanations.
- **`Element`:** General `linear_target = exprs[linear_index]` supporting
  arbitrary affine expressions in `exprs`, bidirectional domain/bounds
  propagation, and exact explanations.
- **`Table` (Positive & Negated):** Compact-Table (CT) bitset propagator for
  allowed tuples and negated-table forbidden-tuple propagator with half-
  reification enforcement and explanations.
- **`Automaton`:** Layered forward/backward transition-graph propagator
  supporting DFA/NFA transitions over affine expressions (`CpModel`'s
  `AutomatonConstraintProto`).
- **`Inverse`:** Channeling `f_direct[i] = j <=> f_inverse[j] = i` with
  bidirectional literal linking and `AllDifferent` implication.
- **`Circuit` & `Routes`:**
  - Single-circuit and multi-route (depot `0`) subtour elimination,
    in-degree/out-degree `ExactlyOne` encoding, strongly-connected-component
    pruning, and **LP routing cuts** (minimum s-t cut subtour separation over
    `GraphFlowInt` + rounded capacity cuts for attached `NodeExpressions`
    dimensions!).

### 2. Explaining Scheduling & 2D Orthogonal Packing Propagators (`CpScheduling`, `CpDiffn`)
- **Optional & Mandatory `Interval`:** First-class interval handle
  `(start, size, end, presenceLit)` enforcing `presence => start + size = end`
  and `size >= 0`; absent intervals drop cleanly from all scheduling constraints.
- **`NoOverlap` (1D Disjunctive):**
  - Precedence graph + Vilim theta-tree O(n log n) **Overload Check**,
    **Detectable Precedences**, **Not-First / Not-Last**, and **Edge-Finding**
    with exact clausal explanations (handling zero-duration intervals per
    `cp_model.proto` semantics!), plus disjunctive LP energetic cuts.
- **`Cumulative`:**
  - Compulsory-part **Time-Tabling** (sweep-line profile), **Timetable
    Edge-Finding**, **Energetic Reasoning** (left-shift / right-shift energy
    over time windows), and cumulative LP cuts (`scheduling_cuts`).
- **`NoOverlap2D` (`diffn`):**
  - Mandatory-overlap pair propagator, 2D orthogonal energetic check
    (`2d_orthogonal_packing`), try-edge disjunctive propagation, zero-size
    point/line-box corner cases matching `cp_model.proto`, and `diffn` LP cuts.
- **`Reservoir`:**
  - Maintains min/max cumulative level profiles across uncertain/optional event
    times (`sum(change_i * active_i | time_i <= t) in [min_level, max_level]`),
    tightening both event times and presence literals with explanations.

### 3. Single-Threaded Deterministic Interleaved Portfolio (`CpPortfolio`, `CpLns`)
- Replaces OR-Tools' multi-threaded worker pool with a **100% deterministic
  round-robin scheduler** executing bounded work quanta (`deterministicWork`)
  across cooperating subsolvers sharing a unified immutable/synchronized state
  (best incumbent, global dual lower bound, learned unit clauses, solution pool):
  1. **Default LCG + LP-Cut Subsolver** (conflict-driven branching + LP cuts).
  2. **Core-Guided MaxSAT / OLL Subsolver** (assumes objective literals at
     their lower bounds, extracts UNSAT cores via `SatCore`, introduces exact
     totalizer/linear relaxations to ratchet the proven dual lower bound up —
     exact counterpart to OR-Tools' `MinimizeCoreWithPropagation` + `MaxHS`!).
  3. **Objective-LB Tree Search** (`lb_tree_search`: best-bound diving using LP
     relaxations and pseudocosts).
  4. **Large Neighborhood Search (`CpLns`)**: Random variable fixation,
     Constraint-Graph neighborhood, **RINS** (Relaxation Induced Neighborhood
     Search), **RENS**, and **Scheduling LNS** (time-window / machine /
     random-interval relaxations), driven strictly by explicit `Random.gen`.
  5. **Feasibility Pump & Violation Local Search (`feasibility_pump`,
     `violation_ls`)**: Quickly finds primal incumbents on hard MIP/CP models.
- **Assumptions & UNSAT Core (`sufficient_assumptions_for_infeasibility`):**
  Propagates assumption literals through LCG and returns a verified minimal
  conflicting assumption subset whenever the model is infeasible.
- **Solution Enumeration & Callbacks:** Supports `enumerateAllSolutions` (with
  exact `Optimal` vs `Feasible` status semantics matching `cp_model.proto`),
  solution pools (`additionalSolutions`), and pure functional observer callbacks
  returning `Continue | Stop`.

### 4. BOP 0-1 Optimizer (`Bop`) & FlatZinc 2.0 (`FlatZinc`)
- **`Bop` (`ortools/bop`):** Clean pure-SML 0-1 linear optimizer over
  `BooleanProblem` running a deterministic interleaved portfolio of `SatCore`
  + `SatPb`, `OptLp` LP relaxation + rounding, Guided Local Search, LNS, and
  complete search (sharing `CpSatError`/`CpSatLimits`).
- **`FlatZinc` (`ortools/flatzinc`):**
  - Complete FlatZinc 2.0 lexer and recursive-descent parser (parameters,
    `var bool`/`var int`/`var set of int`/`var float` declarations, arrays,
    constraints, `solve satisfy | minimize | maximize`, annotations `:: output_var`,
    `:: output_array`, `:: int_search`, `:: bool_search`, `:: symmetry_breaking`,
    `:: redundant`, `:: warm_start_array`) guarded by `CpSatLimits.t`.
  - Flattens every built-in FlatZinc 2.0 predicate and every custom OR-Tools
    `mznlib` predicate documented in `/home/ruud/or-tools/ortools/flatzinc/predicates.md`
    (`ortools_all_different`, `ortools_circuit`, `ortools_subcircuit`,
    `ortools_cumulative_opt`, `ortools_disjunctive_strict_opt`,
    `ortools_global_cardinality*`, `ortools_inverse`, `ortools_lex_*`,
    `ortools_network_flow*`, `ortools_nvalue`, `ortools_precede_chain_int`,
    `ortools_regular`, `ortools_table_*`, `ortools_bin_packing*`,
    `ortools_arg_max_*`, `fzn_diffn*`, half-reified `int_*_imp`, and
    `var set of int` Boolean-vector encodings) directly into `CpModel.t`.
  - Ships an independent `FlatZinc.checkSolution` verifying solutions directly
    against the parsed FlatZinc AST (mirroring `ortools/flatzinc/checker.cc`)
    plus standard MiniZinc solution output formatting (`----------` /
    `==========` / `=====UNSATISFIABLE=====`).

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p3 --oracle-check`):**
  - **Tier 1 (Python `ortools` CP-SAT & BOP):** Cross-verify every single
    global constraint (`AllDifferent`, `Element`, `Table` pos/neg, `Automaton`,
    `Inverse`, `Circuit`, `Routes`, `Reservoir`, optional `Interval`,
    `NoOverlap`, `NoOverlap2D`, `Cumulative`), assumption UNSAT cores,
    solution enumeration counts, and `Bop` 0-1 MIP instances via direct
    `CpModelProto`/`BooleanProblem` binary wire interchange!
  - **Tier 2 (`Z3`, `SciPy` HiGHS, soft-detected `minizinc`/`fzn-gecode`):**
    Independent cross-check on job-shop scheduling, 2D bin packing, circuit/TSP,
    0-1 BOP optima, and FlatZinc `.fzn` benchmarks.
  - **Tier 3 (`CpModelChecker` & `FlatZinc.checkSolution`):** Every returned
    solution (and every enumerated solution in pools) is independently verified
    against the original model/AST; every UNSAT assumption core is verified
    unsatisfiable on its own!
  - **Tier 4 (Committed Golden Suites):** Classic Job-Shop (`ft06`, `la01`),
    2D rectangle packing, Latin squares / Sudoku / N-Queens / Golomb rulers,
    nurse scheduling, and MiniZinc Challenge `.fzn` golden fixtures.
- **16 MiB Fixed-Heap Bombs:** Oversized `Table` tuple lists, huge `Automaton`
  state counts, deeply nested `.fzn` expressions, hard unsatisfiable scheduling
  instances capped by `CpSatLimits.strict.maxConflicts`, and zero-size 2D
  point/line-box corner cases -- all terminate cleanly without VM OOM.

---

## Milestone DAG (`P3.M0`-`P3.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P3.M0** | Draft and verify verbatim `*_sig.sml` headers for `CpGlobals`/`CpScheduling`/`CpPortfolio`/`Bop`/`FlatZinc`, `OrToolsBop`, and `lib/compat/ortools/flatzinc` with `rune --typecheck-only` & `runedoc --lint` | `P2.M7` |
| **P3.M1** | Implement `AllDifferent`, `Element`, `Table` (pos/neg Compact-Table), `Automaton`, `Inverse`, `Circuit`, and `Routes` (w/ `GraphFlowInt` subtour & dimension cuts) in `lib/math/cpsat` | `P3.M0` |
| **P3.M2** | Implement optional `Interval`, `NoOverlap` (theta-tree overload/DP/NFNL/edge-finding), `Cumulative` (timetable/edge-finding/energetic/cuts), `NoOverlap2D` (`diffn`/energetic/cuts), and `Reservoir` | `P3.M1` |
| **P3.M3** | Implement deterministic interleaved portfolio (`CpPortfolio`: Core-Guided OLL/MaxHS, LB-tree, `CpLns`/RINS/scheduling-LNS, Feasibility Pump, Violation-LS, UNSAT assumption cores, solution pool & callbacks) | `P3.M2` |
| **P3.M4** | Implement `Bop` 0-1 portfolio optimizer + `BooleanProblem` codec in `CpSatProto` + `OrToolsBop` | `P3.M3` |
| **P3.M5** | Implement complete `FlatZinc` 2.0 lexer, parser, AST, `mznlib` predicate flattener, independent `checkSolution`, `CpSatIo.readFlatZinc`, and `lib/compat/ortools/flatzinc` | `P3.M3` |
| **P3.M6** | Add Pillar 3 global/scheduling/portfolio/BOP/FlatZinc suites to `ortoolsconf --only p3`, QuickCheck `props.sml`, and 16 MiB bomb proofs | `P3.M4`, `P3.M5` |
| **P3.M7** | Pillar 3 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), and `ortoolsconf --only p3 --oracle-check` | `P3.M6` |
