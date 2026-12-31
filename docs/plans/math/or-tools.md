# Roadmap: Combinatorial Optimization, CP-SAT, First-Order LP/QP, Vehicle Routing, Packing, Scheduling & Google OR-Tools v10.0 Compatibility

The completed PARI/GP 2.19.1 port ([pari.md](pari.md), `M0`-`M34`, done
2026-12-21), Magma V2.30 port ([magma.md](magma.md), `P0`-`P9`, done
2026-12-30), and NAG Library Mark 31.1 port ([nag.md](nag.md), `P0`-`P10`,
done 2026-12-30) established Rune's pure-SML '97 Layer 1 computational
mathematics and numerical analysis ecosystem, including `lib/math/opt` (plus
`lib/math/opt/io`), `lib/fd`, `lib/logic`, `lib/graph` (plus `lib/graph/exact`),
`lib/simplex`, `lib/math/comb`, `lib/sparse`, `lib/tensor`, `lib/collections`,
`lib/random`, and `lib/protobuf`.

As the **fourth major mathematical library port** under Rune's three-layer
mathematical architecture ([math.md](math.md)) -- and the dedicated
**combinatorial optimization, constraint programming, large-scale first-order
LP/QP, and vehicle routing** port -- this master umbrella roadmap and its
**seven domain pillar sub-roadmaps** (`docs/plans/math/or-tools/*.md`) port
**all mathematical and operations-research functionality of Google OR-Tools
v10.0** (checked out at `/home/ruud/or-tools`, commit `bd5db5fd03`,
`v10.0-rc.1-272-gbd5db5fd03`, accounting mechanically for all **31**
subdirectories under `ortools/`: **16** active mathematical/OR directories in
full scope, **1** deprecated legacy CP directory mapped cleanly onto extended
`lib/fd`, and **14** external C++ solver wrappers, host-language bindings,
gRPC services, and C++ runtime/build directories explicitly excluded) into a
strictly acyclic, 100% pure-SML '97, zero-`_prim`, zero-C-FFI, Rune-only
ecosystem. Rather than duplicating `lib/math/opt`, `lib/fd`, `lib/logic`,
`lib/graph`, or `lib/math/comb/AlgNetwork`, this roadmap **extracts a pure
zero-BDD `lib/logic/sat` core**, **extends `lib/fd`, `lib/graph` (+ `exact`),
`lib/collections`, and `lib/math/opt` (+ `opt/io`) in-place**, adds exactly
**three** genuinely new pure-SML Layer 1 libraries above them
(**`lib/math/cpsat`**, **`lib/math/routing`**, and **`lib/math/combopt`**,
each paired with a thin `*/io` sub-library for bounded file/`.gz` I/O and
official OR-Tools binary Protobuf codecs over `lib/protobuf`), and delivers a
vertically sliced per-vendor-isolated **`lib/compat/ortools/*`** completeness
facade alongside 4-tier hybrid multi-oracle verification
(**`bin/rune-external ortoolsconf`**):

- **Pillar 0 -- Foundations, Pure `lib/logic/sat` Extraction, Exact `IntInf` Flows & Cross-Library Refactoring (this document, `P0.M0`-`P0.M7`):**
  Extracts pure zero-`bdd`/zero-`dot`/zero-`pretty` **`lib/logic/sat`**
  (`SatError`, `SatCore` with incremental assumptions/inprocessing/RUP/DRAT/LRAT,
  `SatPb` exact `IntInf` pseudo-Boolean + OPB, `SatMax` core-guided OLL/Fu-Malik
  MaxSAT + WCNF, `SatProof` RUP/DRAT/LRAT checkers), refactoring `lib/logic/Sat`
  to delegate with zero duplication; extends **`lib/fd`** (`FdDomain` with
  OR-Tools `Domain` flat-interval/inverse-mul/simplification ops, new
  `AffineRelation`, and classical CP constraints `diffn`/`pack`/`inverse`/
  `tableNegated`/`reservoir`/`count`/`deviation` in `FdSolver` covering legacy
  `ortools/constraint_solver`); extends **`lib/graph`** and **`lib/graph/exact`**
  with exact `IntInf.int` Goldberg-Tarjan cost-scaling push-relabel MaxFlow /
  MinCostFlow (`GraphFlowInt`, refactoring `lib/math/comb/AlgNetwork` onto it
  with zero duplicate Dinic!), exact Goldberg-Kennedy cost-scaling assignment &
  general min-cost perfect matching (`GraphMatchInt`), Christofides, Held-Karp
  1-tree lower bound, open Hamiltonian path, exact minimum vertex cover,
  bounded/bidirectional/multi-source Dijkstra, DAG constrained shortest path &
  connectivity, and Eulerian paths; adds Tier-A portable `FenwickTree`,
  `SegmentTree`, and `SparseTable` to `lib/collections`, and exact `IntInf`
  `PiecewiseLinear` to `lib/math/opt`; and scaffolds `lib/compat/ortools/base`,
  `scripts/setup-ortools-oracle.sh`, and `tests/runner/ortoolsconf.sml`.
- **Pillar 1 -- Glop Primal Simplex & Sifting, PDLP First-Order LP/QP & LP/SOL/Proto Codecs ([or-tools/glop-pdlp.md](or-tools/glop-pdlp.md), `ortools/{glop,lp_data,pdlp}`):**
  Extends `lib/math/opt` and `lib/math/opt/io` in-place + `lib/compat/ortools/lp`:
  adds Primal Revised Simplex (steepest-edge/Devex, Harris ratio test), Glop
  Sifting for wide LPs ($n \gg m$), LP Block Decomposition (`lp_decomposer`),
  full Glop preprocessor pipeline, and warm-start basis reuse in `OptLp`;
  implements **`OptPdlp`** (matrix-free first-order Primal-Dual Hybrid Gradient /
  PDHG for large-scale LP & diagonal convex QP with Ruiz + Pock-Chambolle
  scaling, adaptive step sizes, Malitsky-Pock line search, Halpern/adaptive
  restarts, primal weight updates, trust-region/ray infeasibility certificates,
  and $L_2$/$L_\infty$/componentwise norms); adds CPLEX `.lp` & `.sol` pure
  codecs in `OptCodec` plus `MPModelProto`, `GlopParameters`, and `Pdlp`
  Protobuf wire codecs in `lib/math/opt/io`.
- **Pillar 2 -- CP-SAT Core: Lazy Clause Generation, Integer Trails, Presolve, LP Cuts & Symmetries ([or-tools/cpsat-core.md](or-tools/cpsat-core.md), `ortools/sat` Part 1):**
  Creates **`lib/math/cpsat`** (core engine) + **`lib/math/cpsat/io`**
  (`CpModelProto` / `CpSolverResponse` Protobuf wire codecs & bounded `.pb`/`.gz`
  I/O) + `lib/compat/ortools/sat` (core): pure immutable `CpModel.t` over
  arbitrary-precision `IntInf.int` and `FdDomain.t` with half-reification
  (`enforcementLiterals`), `CpObjective` + `FloatObjective`, `DecisionStrategy`,
  `SolutionHint`, and `Assumptions`; full Lazy-Clause-Generation (LCG) hybrid
  CDCL+CP engine over `lib/logic/sat` (integer trail with lazy `[x >= v]` /
  `[x <= v]` / `[x = v]` bound literals and exact 1-UIP explanations, exact
  integer linear propagation, `int_prod`/`int_div`/`int_mod`/`lin_max`,
  `bool_xor`/`at_most_one`/`exactly_one`, probing/shaving, `cp_model_presolve`
  + `solution_crush` postsolve, LP relaxation over `OptLp` with GMI/MIR/CG/
  zero-half/flow-path cuts, symmetry detection via `GraphIso.canonicalNauty` +
  orbitopes, and independent `CpModelChecker`).
- **Pillar 3 -- CP-SAT Globals, Scheduling, Routes, Deterministic Portfolio, BOP & FlatZinc 2.0 ([or-tools/cpsat-globals.md](or-tools/cpsat-globals.md), `ortools/{sat,bop,flatzinc}`):**
  Completes `lib/math/cpsat` + `lib/compat/ortools/sat` +
  `lib/compat/ortools/flatzinc`: full CP-SAT global propagators with clause
  explanations (`AllDifferent`, `Element`, `Table` positive & negated,
  `Automaton`, `Inverse`, `Circuit`, `Routes` VRP constraint with dimension
  cuts, `Reservoir`, optional & mandatory `Interval`, `NoOverlap` 1D
  disjunctive, `NoOverlap2D` 2D orthogonal rectangle packing with energetic &
  mandatory-overlap propagators + `diffn` cuts, and `Cumulative` with timetable,
  edge-finding, energetic reasoning, and scheduling cuts); single-threaded
  **deterministic interleaved portfolio** (pure SAT, LP-cut, Core-Guided
  MaxSAT/OLL/MaxHS, objective-LB tree search, LNS/RINS/scheduling-LNS,
  Feasibility Pump, Violation-LS, assumption UNSAT cores, solution pool &
  callbacks); **BOP** 0-1 portfolio optimizer (`Bop`); and complete **FlatZinc
  2.0** lexer, parser, AST, `mznlib` predicate flattener (`ortools_*`, `fzn_*`,
  half-reified `*_imp`), and independent FlatZinc solution checker (`FlatZinc`).
- **Pillar 4 -- Unified MathOpt & Incremental Multi-Backend Optimization ([or-tools/mathopt.md](or-tools/mathopt.md), `ortools/{math_opt,linear_solver,model_builder}`):**
  Extends `lib/math/opt` (`OptModel`, `OptMilp`) and `lib/math/opt/io`
  (`ModelProto`, `ModelUpdateProto`, `SolveResultProto` Protobuf codecs)
  in-place, adds **`OptDispatch`** in `lib/math/combopt`, and delivers
  `lib/compat/ortools/mathopt` (`OrToolsMathOpt` + legacy `OrToolsLinearSolver`):
  upgrades the single Layer 1 `OptModel.t` with **indicator constraints**,
  **SOS1/SOS2 constraints**, **multi-objective / lexicographic priorities**,
  **incremental model updates/diffs & warm-start basis/primal reuse**, **IIS
  (Infeasible Subsystem)** extraction, and **solver callbacks** (lazy
  constraints, user cuts, incumbents, messages), with `OptDispatch` routing
  every `OptModel.t` seamlessly across all pure-SML backends (`Glop`, `Pdlp`,
  `OptLp.Ipm`, `OptMilp`, `CpSat`, `Bop`, `GraphFlowInt` min-cost-flow LP,
  `OptQp`, `OptSocp`, `OptSdp`, `OptNlp`, `OptMinlp`) with zero duplication.
- **Pillar 5 -- Vehicle Routing & Local Search Metaheuristics ([or-tools/routing.md](or-tools/routing.md), `ortools/routing`):**
  Creates **`lib/math/routing`** + **`lib/math/routing/io`** (bounded
  TSPLIB/CVRPLIB/Solomon/Li-Lim/CARP/PDTSP/TSPTW file readers &
  `RoutingSearchParameters` Protobuf codec) + `lib/compat/ortools/routing`:
  immutable `RoutingModel.t` & `RoutingIndexManager` supporting multi-depot,
  heterogeneous fleets, arbitrary arc/transit/fixed/span/global-span costs,
  cumulative dimensions (capacity, time windows, soft lower/upper bounds,
  slack/waiting), pickup & delivery pairs (same-vehicle, precedence, LIFO/FIFO),
  disjunctions with drop penalties & cardinality, driver breaks, vehicle
  resource groups, exact LP/Fourier route scheduling (`lp_scheduling` &
  `fourier_solver`), all **16 First-Solution Strategies**, all **25+ Local
  Search Neighborhood Operators**, **Greedy Descent / Guided Local Search (GLS) /
  Simulated Annealing / Tabu Search / Iterated Local Search (ILS)**, and the
  CP-SAT routing subsolver (`routing/sat`).
- **Pillar 6 -- Combinatorial Operations Research: Multidim Knapsack, Set Cover, Bin Packing & Scheduling ([or-tools/combopt.md](or-tools/combopt.md), `ortools/{algorithms,set_cover,packing,scheduling,util/qap}`):**
  Completes **`lib/math/combopt`** + **`lib/math/combopt/io`** (bounded
  Beasley/Rail, VBP/2D-BP, Taillard/PSPLIB/Patterson/ProGenMax, QAPLIB file
  readers & `SetCoverProto`/`VectorBinPackingProblem`/`Rcpsp`/`JobShop`
  Protobuf codecs) + `lib/compat/ortools/combopt`: exact multi-dimensional
  integer **`Knapsack`** (all 6 native OR-Tools algorithms unified with
  `OptOr`), weighted & capacitated **`SetCover`** (Greedy, Lazy Element Degree,
  Steepest, GLS, Guided Tabu, **Caprara-Fischetti-Toth (CFT)** Lagrangian dual
  heuristic, submodel core, exact MILP/CP-SAT), **`BinPack`** (**Brandao-Pedroso
  Arc-Flow** vector bin packing + 2D orthogonal bin packing via CP-SAT
  `NoOverlap2D`), **`Schedule`** (JSSP/FJSSP, single- & multi-mode RCPSP,
  Course Scheduling), and **QAPLIB** Quadratic Assignment.
- **Pillar 7 -- Unified `lib/compat/ortools`, 4-Tier `ortoolsconf`, 16 MiB Bombs, Benchmarks & Examples ([or-tools/compat-oracle.md](or-tools/compat-oracle.md)):**
  Unifies all seven pillar compat slices (`base`, `lp`, `sat`, `flatzinc`,
  `mathopt`, `routing`, `combopt`) under top-level **`lib/compat/ortools`**
  (`structure OrTools`), completes the 4-tier hybrid **`bin/rune-external
  ortoolsconf`** harness with mechanical 31-directory completeness checking,
  proves 16 MiB fixed-heap bomb safety across every new and extended OR library
  (`math/@ortools-bomb-bound`), and delivers deterministic `-O2 --count`
  benchmarks, six standalone `RuneOnly` examples under `examples/math/`, and
  complete `runedoc` / `docs/plans/math/math.md` / CI integration.

Written on 2026-12-30 in the `ortools_math_roadmap` worktree. All twelve
architectural decisions (`D1`-`D12`) were reviewed and approved by the owner
during a three-round `/grill-me` design interview. All **16** verbatim Pillar 0
`*_sig.sml` headers at the end of this document were verified before writing
with `/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings,
`0` non-ASCII bytes, `0` `_prim`) and checked against `docs/doc-comments.md`
rules (first paragraphs `<= 160` chars, usage heads on every function `val`,
`Area:`, `Equivalents:`, and `Raises:`; full `bin/runedoc --lint` executes at
`P0.M1` / `make check-docs`).

What it rests on:

- **Google OR-Tools v10.0 source checkout (`/home/ruud/or-tools`, commit `bd5db5fd03`, `v10.0-rc.1-272-gbd5db5fd03`, `OR_TOOLS_MAJOR=10`, `OR_TOOLS_MINOR=0`, `RC_VERSION=2`):**
  Direct audit of all **31** subdirectories under `ortools/`, all **67**
  `.proto` schemas (`cp_model.proto`, `math_opt/model.proto`,
  `pdlp/solvers.proto`, `routing/enums.proto`, `routing/parameters.proto`,
  `routing/ils.proto`, `set_cover/set_cover.proto`, `packing/vector_bin_packing.proto`,
  `scheduling/{jobshop_scheduling,rcpsp,course_scheduling}.proto`, etc.),
  `ortools/flatzinc/predicates.md`, and the Python/C++ API surfaces.
- **The Rune codebase:** Direct inspection of [math.md](math.md),
  [pari.md](pari.md), [magma.md](magma.md), [nag.md](nag.md),
  [nag/opt-or.md](nag/opt-or.md), `lib/math/opt/*`, `lib/math/opt/io/*`,
  `lib/fd/*`, `lib/logic/*`, `lib/graph/*`, `lib/graph/exact/*`,
  `lib/math/comb/alg_network_sig.sml`, `lib/simplex/*`, `lib/collections/*`,
  `lib/protobuf/*`, `tests/runner/docchecks.sml`, and `docs/doc-comments.md`.
- **Workstation multi-oracle inventory:** Live installed **Python 3.12.3**
  (`NumPy 1.26.4`, `SciPy 1.11.4` w/ HiGHS, `NetworkX 2.8.8`, `SymPy 1.12`,
  `venv` & `pip3` ready for dedicated `ortools` venv), **Z3** (`/usr/bin/z3`),
  **CaDiCaL** (`/home/ruud/.local/bin/cadical`), plus Rune's own exact
  `lib/simplex/RationalSimplex` and mathematical self-verifiers.

---

## Critical Review of Draft & Comparative System Survey

The draft (`docs/plans/math/or-tools.md`) explicitly asked us to read
critically and object wherever improvements are warranted. Positioning Rune's
SML '97 combinatorial optimization architecture across six reference OR
ecosystems highlights both what makes Google OR-Tools v10.0 extraordinary and
the exact pitfalls to avoid in Rune:

| System | Type & API Model | State, Arithmetic & Parallelism | Strengths to Adopt | Pitfalls to Avoid in Rune |
|---|---|---|---|---|
| **Google OR-Tools v10.0** | C++/Python builders (`CpModelBuilder`, `MathOpt::Model`, `RoutingModel`, `MPSolver`) + 67 Protobuf schemas | Mutable builders; `int64_t` with `kint64max/4` overflow preconditions; multi-threaded portfolios (`num_search_workers`) | Unmatched CP-SAT LCG+LP+LNS architecture, PDLP matrix-free PDHG, Glop primal/dual+sifting, MathOpt unified incremental model, industrial VRP/ILS routing, CFT Set Cover, Brandao-Pedroso Arc-Flow, FlatZinc 2.0 | Never expose mutable handles or `int64` overflow traps in Layer 1; never depend on C++ third-party solver wrappers or OS threads; never duplicate `OptModel`/`FdSolver`/`GraphFlow` |
| **SCIP / HiGHS / Gurobi** | Monolithic C/C++ MIP/LP/MINLP engines with callback hooks | IEEE-754 `double` + simplex/barrier/B&C | Strong presolve, cutting planes, IIS, callbacks, and SciPy/HiGHS as Tier-2 independent oracle | Avoid monolithic coupling between LP, MIP, and CP layers; keep acyclic modular libraries |
| **Gecode / Chuffed / MiniZinc** | Classical CP (`Gecode`), LCG CP (`Chuffed`), declarative modeling (`MiniZinc`/`FlatZinc`) | Trail-reversible C++ stores; FlatZinc 2.0 standard interchange | Exact FlatZinc 2.0 interoperability (`ortools/flatzinc`), crisp global propagator semantics | Avoid separate incompatible CP and LCG domain types; unify on `FdDomain.t` |
| **Z3 / CaDiCaL / RoundingSat / RC2** | Industrial SMT, CDCL SAT (DRAT/LRAT), PB, and core-guided MaxSAT | Pure C++ incremental solvers with checkable proof traces | Independent Tier-2 oracles (`Z3`, `CaDiCaL`), linear-time LRAT verification, clean OLL MaxSAT | Never leave SAT entangled with `bdd`/`dot`/`pretty`; extract pure `lib/logic/sat` |
| **JuMP / MathOptInterface (Julia)** | Decoupled algebraic model + incremental diff + multi-backend solver dispatch | Typed variable/constraint indices, explicit status enums | Single unified algebraic model (`OptModel.t`) dispatching across all solver backends cleanly | Avoid dynamic runtime dispatch surprises; use static SML '97 datatypes and backend hooks |
| **Rune `lib/math/opt` (NAG P7)** | Immutable `OptModel.t` + direct typed LP/QP/SOCP/SDP/NLP/MILP/OR solvers | Zero-`ref` immutable handles, `OptError`/`OptLimits`, zero `lib/io` core | Already solves LP/QP/SOCP/SDP/NLP/NLLS/DFO/Global/MILP/MINLP/OR cleanly in pure SML | Must extend `OptModel.t` in-place for MathOpt rather than spawning a rival second model builder |

### Six Critical Objections to the Draft (and Adopted Resolutions)

1. **Objection 1 (Massive existing overlap + a hidden acyclic dependency cycle between `lib/math/opt` and CP-SAT):**
   Codebase inspection revealed that `lib/math/opt` ALREADY depends on `lib/fd`,
   `lib/simplex`, `lib/graph`, `lib/graph/exact`, `lib/tensor`, `lib/sparse`,
   and `lib/autograd`. Meanwhile, OR-Tools' CP-SAT requires **both** CDCL SAT
   (`lib/logic/Sat`, which currently drags in `bdd`/`dot`/`pretty`/`source`)
   AND LP relaxations (`OptLp` in `lib/math/opt`) AND graph symmetries/flows
   (`lib/graph`), while Routing, Set Cover, Arc-Flow/2D Packing, Scheduling,
   FlatZinc, and MathOpt ALL depend on CP-SAT! Putting CP-SAT inside `lib/fd`
   or `lib/math/opt` would immediately create dependency cycles or bloat.
   - **Resolution (`D3`):** Extract a pure zero-`bdd`/zero-`dot` **`lib/logic/sat`**
     core (matching Magma's `lib/logic/rewrite` and `lib/sparse/exact`
     extractions), refactor `lib/math/comb/AlgNetwork` onto exact `IntInf`
     `GraphFlowInt` in `lib/graph`, extend `lib/fd`, `lib/graph`, and
     `lib/math/opt` in-place, and layer exactly **three** clean acyclic new
     libraries above `lib/math/opt`: **`lib/math/cpsat`** (CP-SAT + BOP +
     FlatZinc), **`lib/math/routing`** (VRP/LS/ILS), and **`lib/math/combopt`**
     (Set Cover, Arc-Flow/2D Packing, Scheduling, QAPLIB, and `OptDispatch`).
2. **Objection 2 (Porting MathOpt as a separate model class would create two competing optimization model builders in Layer 1):**
   Rune's `lib/math/opt/OptModel` (from NAG `E04` NOMS) already models linear,
   quadratic, SOC, SDP, BMI-SDP, integer/binary, and nonlinear problems. Adding
   a separate `MathOptModel` alongside `OptModel` would split the ecosystem.
   - **Resolution (`D7`):** Extend `lib/math/opt/OptModel` directly in-place
     with MathOpt's missing algebraic features (indicator constraints,
     SOS1/SOS2, multi-objective priorities, incremental model updates/warm-start,
     IIS, solver callbacks) and expose a clean backend-hook interface so
     `lib/math/combopt/OptDispatch` routes ALL pure-SML backends (`Glop`,
     `Pdlp`, `Ipm`, `Milp`, `CpSat`, `Bop`, `MinCostFlow`, `Qp`, `Socp`, `Sdp`,
     `Nlp`, `Minlp`) over the **exact same `OptModel.t`**.
3. **Objection 3 (Deprecated `ortools/constraint_solver`, external C++ solvers, and gRPC services cannot/should not be ported literally):**
   Google has deprecated `ortools/constraint_solver` for general CP in favor of
   CP-SAT (retaining it mainly to back `ortools/routing`), and
   `ortools/{third_party_solvers,gurobi,service}` wrap proprietary/external C++
   binaries (Gurobi, CPLEX, SCIP, HiGHS, CBC, CLP, GLPK, Xpress, OSQP) and gRPC.
   - **Resolution (`D2`):** Map legacy `ortools/constraint_solver` CP onto
     Rune's existing `lib/fd/FdSolver` (adding the missing classical propagators
     `diffn`/`pack`/`inverse`/`reservoir`/`count`/`deviation` in Pillar 0 — zero
     duplicate second CP engine!), route all MathOpt/MPSolver calls exclusively
     to Rune's pure-SML solvers, and explicitly account for and exclude C++
     external wrappers, host-language bindings, gRPC `service`, and `base`/`port`.
4. **Objection 4 (`lib/protobuf` requires `lib/io`, and `lib/collections` is in the 17-library Tier-A MLton/Poly/ML compiler closure):**
   Inspecting `lib/protobuf/library.build` revealed `requires binary io end`, so
   putting OR-Tools binary Protobuf codecs inside core `lib/math/*` libraries
   would violate Layer 1's strict zero-`lib/io` invariant! Likewise, adding
   Rune-only helpers to `lib/collections` would break `make check-hosts
   HOSTS='mlton polyml'`.
   - **Resolution (`D6`, `D10`):** Keep core `lib/math/{opt,cpsat,routing,combopt}`
     100% free of `lib/io` and `lib/compress` (pure string text codecs stay in
     core), and place bounded file/`.gz` I/O AND official OR-Tools binary
     Protobuf wire codecs in thin `*/io` sub-libraries (`opt/io`, `cpsat/io`,
     `routing/io`, `combopt/io`). Put only strictly Tier-A portable general
     structures (`FenwickTree`, `SegmentTree`, `SparseTable`) in
     `lib/collections`, keeping OR-specific `AffineRelation` and
     `PiecewiseLinear` in Rune-only `lib/fd` and `lib/math/opt`.
5. **Objection 5 (Mutable C++ APIs, OS-thread portfolios, `int64_t` overflow limits, and hyphenated `lib/compat/or-tools` path):**
   OR-Tools C++ relies on mutable builders, `kint64max / 4` overflow guards,
   and multi-threaded portfolios (`num_search_workers`), while Rune's Layer 1
   enforces zero-`ref` immutability, arbitrary-precision `IntInf.int`, and a
   single-threaded VM; also Rune compat libraries use clean single identifiers
   (`pari`, `magma`, `nag`).
   - **Resolution (`D5`, `D8`):** Keep all new Layer 1 public types 100%
     zero-`ref` immutable over arbitrary-precision `IntInf.int` (enforcing
     `int64` range checks strictly at the `lib/compat/ortools` and Protobuf
     wire boundaries), replace OS-thread portfolios with 100% deterministic
     round-robin interleaved subsolver quanta parameterized by explicit
     `Random.gen` + work/step limits, and name the vendor-isolated facade
     `lib/compat/ortools/*` (no hyphen) unified under `lib/compat/ortools`
     (`structure OrTools`) with immutable handle-passing.
6. **Objection 6 (Draft checkout path typo & CI reproducibility for the Python `ortools` oracle):**
   The OR-Tools source tree is checked out at `/home/ruud/or-tools` (not
   `/home/ruud/rune/or-tools`), and relying solely on a pip-installed venv
   without an offline mode would break CI runs without network access.
   - **Resolution (`D4`, `D11`):** Build a 4-tier hybrid `bin/rune-external
     ortoolsconf` discovering Python via `ORTOOLS_PYTHON` ->
     `~/.local/share/rune-oracles/ortools-venv/bin/python` (provisioned via
     `scripts/setup-ortools-oracle.sh` at `P0.M6`) -> `python3` on `PATH`;
     cross-verify against Tier 1 (Python `ortools`), Tier 2 (installed
     independent solvers `Z3`, `CaDiCaL`, `SciPy/HiGHS`, `NetworkX`, `SymPy`,
     plus soft-detected `minizinc`/`glpsol`/`cbc`), Tier 3 (mathematical
     self-verifiers), and Tier 4 (committed offline golden benchmark suites),
     with `--no-oracle` running Tiers 3+4 cleanly offline in CI.

---

## Architectural Decisions (`D1`-`D12`)

```mermaid
flowchart BT
  col["lib/collections (Tier-A + FenwickTree, SegmentTree, SparseTable)"]
  rnd["lib/random (SplitMix64, RandomEngine, Qmc)"]
  rat["lib/rational (Tier-A exact Q)"]
  pb["lib/protobuf (ProtoWire over lib/io)"]

  lsat["lib/logic/sat (NEW PURE CORE: SatError, SatCore CDCL/DRAT/LRAT, SatPb, SatMax, SatProof)"]
  log["lib/logic (Sat delegates to lib/logic/sat)"]
  fd["lib/fd (FdDomain ext + AffineRelation + FdSolver ext covering legacy CP)"]
  grp["lib/graph (+ GraphFlowInt exact IntInf, GraphMatchInt, GraphPath ext)"]
  gex["lib/graph/exact (+ Christofides, 1-Tree, HamPath, exactMinVertexCover)"]
  comb["lib/math/comb (AlgNetwork refactored onto GraphFlowInt)"]
  smp["lib/simplex (exact/float incremental simplex)"]
  ten["lib/tensor & lib/sparse & lib/autograd"]

  opt["lib/math/opt (+ PiecewiseLinear, Glop primal/sifting/decomp, OptPdlp, OptModel MathOpt ext, .lp/.sol)"]
  optio["lib/math/opt/io (+ MPModelProto, ModelProto/Update/Result, Glop/PDLP Protobuf & .lp/.sol I/O)"]

  cpsat["lib/math/cpsat (NEW: CpModel, LCG+LP+LNS+CoreGuided CP-SAT, BOP, FlatZinc 2.0)"]
  cpsatio["lib/math/cpsat/io (NEW: CpModelProto/CpSolverResponse Protobuf & .fzn/.pb/.gz I/O)"]

  rtg["lib/math/routing (NEW: RoutingModel, Dimensions, LP/Fourier sched, 16 First-Sol, 25+ LS, GLS/SA/Tabu/ILS, SAT subsolver, TSPLIB/CVRPLIB/Solomon/Li-Lim)"]
  rtgio["lib/math/routing/io (NEW: RoutingSearchParameters Protobuf & routing benchmark file/.gz I/O)"]

  copt["lib/math/combopt (NEW: OptDispatch unified multi-backend, Multidim Knapsack, SetCover+CFT, Arc-Flow/2D BinPack, JSSP/RCPSP/Course Schedule, QAPLIB)"]
  coptio["lib/math/combopt/io (NEW: SetCoverProto/VBP/RCPSP/JSSP Protobuf & Beasley/PSPLIB/QAP file/.gz I/O)"]

  cort["lib/compat/ortools/* + lib/compat/ortools (VENDOR ISOLATED: base, lp, sat, flatzinc, mathopt, routing, combopt -> OrTools)"]

  col --> lsat
  lsat --> log
  col --> fd
  col --> grp
  rnd --> grp
  grp --> gex
  fd --> gex
  smp --> gex
  grp --> comb
  gex --> comb
  ten --> opt
  smp --> opt
  grp --> opt
  gex --> opt
  fd --> opt
  opt --> optio
  pb --> optio

  col --> cpsat
  rnd --> cpsat
  lsat --> cpsat
  fd --> cpsat
  grp --> cpsat
  opt --> cpsat
  cpsat --> cpsatio
  pb --> cpsatio

  col --> rtg
  rnd --> rtg
  fd --> rtg
  grp --> rtg
  gex --> rtg
  opt --> rtg
  cpsat --> rtg
  rtg --> rtgio
  pb --> rtgio

  col --> copt
  rnd --> copt
  fd --> copt
  grp --> copt
  gex --> copt
  opt --> copt
  cpsat --> copt
  copt --> coptio
  pb --> coptio

  lsat --> cort
  fd --> cort
  grp --> cort
  gex --> cort
  opt --> cort
  optio --> cort
  cpsat --> cort
  cpsatio --> cort
  rtg --> cort
  rtgio --> cort
  copt --> cort
  coptio --> cort
```

### `D1` -- Master Umbrella Roadmap + Seven Domain Pillar Sub-Roadmaps & Per-Pillar `M0` Gates
`docs/plans/math/or-tools.md` is the master architectural blueprint,
refactoring specification, complete 31-directory OR-Tools v10.0 ledger, and
Pillar 0 roadmap (embedding **16** compiler-verified verbatim `*_sig.sml`
headers upfront). Seven cohesive pillar sub-roadmaps under
`docs/plans/math/or-tools/*.md` (`P1`-`P7`) hold domain algorithmic
specifications, acyclic `library.build` blueprints, verification matrices,
16 MiB bomb bounds, and milestone DAGs. Every pillar `P1`-`P7` opens with a
mandatory `Pk.M0` gate that drafts and verifies all verbatim `*_sig.sml`
headers for that pillar with `rune --typecheck-only` and `runedoc --lint`
before implementation begins.

### `D2` -- Exact Google OR-Tools v10.0 Functional Scope (31-Directory Accounting)
Every single one of the **31** subdirectories under `/home/ruud/or-tools/ortools/`
is accounted for mechanically:
- **16 Active Mathematical / OR Directories (`InScopeMath`):** `algorithms`,
  `bop`, `flatzinc`, `glop`, `graph`, `linear_solver`, `lp_data`, `math_opt`,
  `model_builder`, `packing`, `pdlp`, `routing`, `sat`, `scheduling`,
  `set_cover`, and `util`.
- **1 Legacy CP Directory Mapped to Existing Library (`MappedExisting`):**
  `constraint_solver` (deprecated by Google for general CP in favor of CP-SAT)
  maps directly onto Rune's extended `lib/fd/FdSolver` (adding missing
  classical propagators `diffn`, `pack`, `inverse`, `tableNegated`,
  `reservoir`, `count`, `deviation`, `allDifferentExcept0` and local-search
  hooks in Pillar 0 without introducing a duplicate second classical CP engine).
- **14 External / Language-Binding / Plumbing Directories Excluded (`ExcludedPlatform`):**
  `third_party_solvers` and `gurobi` (external C++ solvers: Gurobi, CPLEX,
  SCIP, HiGHS, CBC, CLP, GLPK, Xpress, OSQP -- Rune is 100% pure SML with zero
  C FFI, so MathOpt/MPSolver dispatches exclusively to Rune's pure-SML solvers),
  `service` (gRPC/HTTP remote cloud solve RPC), host-language bindings (`cpp`,
  `dotnet`, `java`, `javatests`, `julia`, `python`), and C++ runtime/build/doc
  plumbing (`base`, `copts`, `doxygen`, `init`, `port`).

### `D3` -- Acyclic Layer 1 Library Taxonomy & Zero-Duplication Refactoring
- Extract pure zero-`bdd`/zero-`dot`/zero-`pretty` **`lib/logic/sat`**
  (`requires collections random end`) so `lib/logic/Sat` delegates to it and
  `lib/math/cpsat` consumes CDCL/PB/MaxSAT/LRAT cleanly with zero dependency
  bloat.
- Refactor **`lib/math/comb/AlgNetwork`** onto exact `IntInf.int`
  `GraphFlowInt` in `lib/graph`, eliminating duplicate Dinic code while keeping
  `AlgNetwork`'s 1-based Magma facade intact.
- Extend `lib/fd`, `lib/graph` (+ `lib/graph/exact`), `lib/collections`, and
  `lib/math/opt` (+ `lib/math/opt/io`) in-place.
- Add exactly **three** new I/O-free pure-SML Layer 1 libraries above
  `lib/math/opt`, `lib/fd`, `lib/logic/sat`, and `lib/graph`:
  **`lib/math/cpsat`**, **`lib/math/routing`**, and **`lib/math/combopt`**.

### `D4` -- 4-Tier Hybrid Multi-Oracle Verification (`bin/rune-external ortoolsconf`)
`tests/runner/ortoolsconf.sml` follows `ConfHarness` (`--oracle-check`,
`--no-oracle`, `--only <p0..p7|module|suite>`, `--filter SUBSTR`, `--list`,
`--max-failures N`, `-v`, zero hardcoded host paths) across four tiers:
1. **Tier 1 -- Google OR-Tools Python Oracle:** Python `ortools` installed in a
   dedicated virtual environment (verifying exact parity on CP-SAT, Glop, PDLP,
   BOP, MathOpt, Routing, Set Cover, Knapsack, Vector Bin Packing, Graph
   MaxFlow/MinCostFlow/Assignment via direct Protobuf wire interchange or
   structured JSON).
2. **Tier 2 -- Independent Installed Local Solvers:** **Z3** (`/usr/bin/z3`,
   SAT/PB/MaxSAT/QF_LIA/CP cross-check), **CaDiCaL** (`cadical`, SAT + DRAT/LRAT
   proof cross-check), **Python SciPy/HiGHS** (`linprog`/`milp`/`linear_sum_assignment`),
   **NetworkX** (flows/paths/matching/cliques/Eulerian), and **SymPy** (exact
   rational verification), plus soft-detection of optional local solvers
   (`minizinc`, `fzn-gecode`, `glpsol`, `cbc`, `scip`) if present.
3. **Tier 3 -- Independent Mathematical Self-Verifiers:** Built into Rune --
   `CpModelChecker`, FlatZinc `Checker`, `SatProof.{checkRup,checkDrat,checkLrat}`,
   LP/QP/PDLP KKT & Farkas/recession ray verifiers, MILP/IIS validity checks,
   exact flow conservation & reduced-cost complementary slackness, VRP
   capacity/time-window/pickup-delivery/break/disjunction route checkers,
   Set Cover / Arc-Flow / 2D-Packing / JSSP / RCPSP feasibility & objective
   recomputations.
4. **Tier 4 -- Committed Offline Golden Benchmark Suites (`tests/external/ortools/golden/`):**
   Netlib LP, MIPLIB-small, TSPLIB, CVRPLIB, Solomon VRPTW, Li-Lim PDPTW,
   Beasley OR-Library Set Cover, PSPLIB RCPSP, Taillard JSSP, QAPLIB, PB
   Competition OPB, SAT Competition CNF, and MiniZinc Challenge FlatZinc
   fixtures.

### `D5` -- Layer 1 Engineering Conventions: `<Lib>Error`/`<Lib>Limits`, Immutability, `IntInf` & Determinism
- Each new Layer 1 library defines canonical `<Lib>Error` (`CpSatError`,
  `RoutingError`, `CombOptError` with `exception Error of info`, `codeToString`,
  `format`, `fail`) and `<Lib>Limits` (`default`, `strict`, `unlimited`,
  `validate`, `IntInf.int` byte/memory/step caps), tagged `Area: Numerical
  computing and statistics` (`lib/logic/sat` and `lib/fd` use `Area: Logic and
  solvers`). Solver termination outcomes (`Optimal`, `Feasible`, `Infeasible`,
  `Unbounded`, `ModelInvalid`, `Unknown`/`LimitReached`) are explicit algebraic
  datatype values -- never exceptions.
- **100% zero-`ref` immutable public models & handles** across `lib/math/cpsat`,
  `lib/math/routing`, `lib/math/combopt`, `lib/math/opt`, and `lib/logic/sat`
  (internal mutable arrays/trails live strictly inside pure `solve` calls;
  existing `lib/fd/FdSolver` preserves its mutable `store` for `rprolog` and
  `lib/graph/exact` compatibility).
- **Arbitrary-precision `IntInf.int`** in Layer 1 (`CpModel`, `FdDomain`,
  `AffineRelation`, `PiecewiseLinear`, `GraphFlowInt`, `GraphMatchInt`,
  `SatPb`, `SatMax`, `Knapsack`, `BinPack`), eliminating OR-Tools' `kint64max/4`
  overflow failure modes in native Rune code; `int64` range checks execute
  solely at the `lib/compat/ortools` and Protobuf wire codec boundaries.
- **Single-threaded deterministic portfolio scheduling:** Because the Rune VM
  is single-threaded, OR-Tools' multi-threaded portfolios (`num_search_workers`
  in CP-SAT, `SchedulerType` in PDLP) are implemented as **100% deterministic
  round-robin interleaved subsolver quanta** governed by explicit `Random.gen`
  and deterministic work/conflict/pass budgets (plus optional wall-clock caps).

### `D6` -- Codecs, Official Protobuf Wire Formats & Strict `lib/io` Isolation
- Core Layer 1 libraries (`lib/logic/sat`, `lib/math/{opt,cpsat,routing,combopt}`)
  remain **100% free of `lib/io` and `lib/compress`**. All text benchmark
  parsers and serializers are pure string functions inside core (`OptCodec`
  CPLEX `.lp`/`.sol`, `SatCore`/`SatPb`/`SatMax`/`SatProof` DIMACS/OPB/WCNF/
  DRAT/LRAT, `FlatZinc` `.fzn`, `RoutingCodec` TSPLIB/CVRPLIB/Solomon/Li-Lim/
  CARP/PDTSP/TSPTW, `CombOptCodec` Beasley/Rail/VBP/2D-BP/Taillard/PSPLIB/
  Patterson/ProGenMax/QAPLIB).
- Because `lib/protobuf` (`ProtoWire`) depends on `lib/io`, all bounded
  file/`.gz` I/O AND all official OR-Tools binary Protobuf wire codecs live in
  thin `*/io` sub-libraries:
  - `lib/math/opt/io`: extends `OptIo` with `.lp`/`.sol` files + `MPModelProto`,
    `ModelProto`, `ModelUpdateProto`, `SolveResultProto`, `GlopParameters`,
    `Pdlp` Protobuf wire codecs.
  - `lib/math/cpsat/io`: `CpModelProto`, `CpSolverResponse`, `SatParameters`,
    `BooleanProblem` Protobuf wire codecs + bounded `.pb`/`.fzn`/`.opb`/`.gz` I/O.
  - `lib/math/routing/io`: `RoutingSearchParameters` Protobuf codec + bounded
    TSPLIB/CVRPLIB/Solomon/Li-Lim file/`.gz` I/O.
  - `lib/math/combopt/io`: `SetCoverProto`, `VectorBinPackingProblem`,
    `MultipleDimensionsBinPackingProblem`, `JobShopScheduling`, `Rcpsp`,
    `CourseScheduling`, `FlowModel` Protobuf codecs + bounded benchmark file I/O.

### `D7` -- Single Unified `OptModel.t` + Acyclic `OptDispatch`
Extend `lib/math/opt/OptModel` directly in-place with MathOpt's algebraic
extensions (indicator constraints, SOS1/SOS2, auxiliary multi-objectives with
priorities, incremental model updates/diffs & warm-start hints/basis, IIS
computation, solver callbacks) and a clean pluggable backend hook. Then
`lib/math/combopt/OptDispatch` (sitting strictly above both `lib/math/opt` and
`lib/math/cpsat`) routes ANY `OptModel.t` across ALL pure-SML solver backends
(`Glop`, `Pdlp`, `OptLp.Ipm`, `OptMilp`, `CpSat`, `Bop`, `GraphFlowInt`
min-cost-flow LP, `OptQp`, `OptSocp`, `OptSdp`, `OptNlp`, `OptMinlp`) over the
exact same `OptModel.t` type -- zero duplicate model builder, zero cycles.

### `D8` -- Per-Vendor Isolated `lib/compat/ortools/*` Facade
Name the compat tree `lib/compat/ortools/*` (no hyphen, consistent with `pari`,
`magma`, `nag`), vertically sliced across all pillars (`base`, `lp`, `sat`,
`flatzinc`, `mathopt`, `routing`, `combopt`) and unified in `P7` under
`lib/compat/ortools` (`structure OrTools`). Every slice:
- exposes shallow zero-logic immutable handle-passing adapters closely matching
  OR-Tools' Python/C++ naming (`CpModel`, `CpSolver`, `MathOpt`, `MPSolver`,
  `Glop`, `Pdlp`, `Bop`, `RoutingModel`, `RoutingIndexManager`, `ConstraintSolver`,
  `SimpleMaxFlow`, `SimpleMinCostFlow`, `SimpleLinearSumAssignment`,
  `KnapsackSolver`, `SetCoverModel`, `VectorBinPacking`, `FlatZinc`);
- validates OR-Tools' `int64` domain/overflow boundaries at the compat layer;
- passes Rune's existing per-vendor `docs-compat-isolation` CI rule (no non-
  compat library may depend on `compat/ortools*`, and `compat/ortools*` may
  never import `compat/{pari,magma,nag}*`); and
- flattens generated docs cleanly to two levels (`docs/lib/compat/ortools-<slice>`).

### `D9` -- Eight Cohesive Pillars (`P0`-`P7`)
Partition the campaign into Pillar 0 (this document) plus seven domain pillar
sub-roadmaps under `docs/plans/math/or-tools/`: `glop-pdlp.md` (`P1`),
`cpsat-core.md` (`P2`), `cpsat-globals.md` (`P3`), `mathopt.md` (`P4`),
`routing.md` (`P5`), `combopt.md` (`P6`), and `compat-oracle.md` (`P7`).

### `D10` -- Tier-A Portability Guard on `lib/collections`
Because `lib/collections` is in the 17-library mandatory MLton/Poly/ML compiler
closure (`AGENTS.md`), add ONLY broadly reusable, strictly Standard-Basis
Tier-A structures (`FenwickTree`, `SegmentTree`, `SparseTable`) to
`lib/collections` (verified by `make check-hosts HOSTS='mlton polyml'`). Keep
OR-specific arbitrary-precision utilities (`AffineRelation`, `PiecewiseLinear`)
in Rune-only `lib/fd` and `lib/math/opt`.

### `D11` -- Zero-Hardcoded-Path Python `ortools` Venv Discovery & CI-Safe Offline Mode
`bin/rune-external ortoolsconf` discovers Python in strict priority order:
1. `ORTOOLS_PYTHON` environment variable;
2. `${XDG_DATA_HOME:-$HOME/.local/share}/rune-oracles/ortools-venv/bin/python`
   (provisioned by `scripts/setup-ortools-oracle.sh`, added at `P0.M6`);
3. `python3` on `PATH` (if `import ortools` succeeds).

`--oracle-check` enforces all available tiers (failing if Tier 1 or Tier 2 is
missing on an oracle-enabled workstation), while `--no-oracle` runs Tiers 3+4
100% offline with zero network/pip dependency so CI stays deterministic.

### `D12` -- Upfront Verified Pillar 0 Signatures & Active-Worktree Deliverables
All 16 verbatim Pillar 0 `*_sig.sml` headers below are live-verified with
`/home/ruud/.local/bin/rune --typecheck-only` and doc-comment linted before
roadmap sign-off; all roadmap files live in the active `ortools_math_roadmap`
worktree under `docs/plans/math/or-tools.md` and `docs/plans/math/or-tools/*.md`.

---

## Master Pillar DAG (`P0`-`P7`) & Sub-Roadmap Index

| Pillar | Sub-Roadmap | OR-Tools v10.0 Directories | Target Libraries | Depends on | State |
|---|---|---|---|---|---|
| **P0** | [or-tools.md](or-tools.md) (this doc, `P0.M0`-`P0.M7`) | `graph`, `util`, `constraint_solver` (CP), `sat` (pure SAT/PB/MaxSAT/proofs) | `lib/logic/sat`, `lib/logic`, `lib/fd`, `lib/graph`, `lib/graph/exact`, `lib/math/comb`, `lib/collections`, `lib/math/opt` (`PiecewiseLinear`), `lib/compat/ortools/base` | `nag.md` `P10` | **done** |
| **P1** | [or-tools/glop-pdlp.md](or-tools/glop-pdlp.md) | `glop`, `lp_data`, `pdlp` | `lib/math/opt` (`OptLp`, `OptPdlp`, `OptCodec`), `lib/math/opt/io`, `lib/compat/ortools/lp` | `P0` | **done** |
| **P2** | [or-tools/cpsat-core.md](or-tools/cpsat-core.md) | `sat` (Part 1: LCG, trails, linear, presolve, LP cuts, symmetries, proto) | `lib/math/cpsat` (core), `lib/math/cpsat/io`, `lib/compat/ortools/sat` (core) | `P0`, `P1` (`OptLp` warm-start) | **done** |
| **P3** | [or-tools/cpsat-globals.md](or-tools/cpsat-globals.md) | `sat` (Part 2: globals, scheduling, routes, portfolio), `bop`, `flatzinc` | `lib/math/cpsat` (globals/portfolio/`Bop`/`FlatZinc`), `lib/compat/ortools/{sat,flatzinc}` | `P2` | **done** |
| **P4** | [or-tools/mathopt.md](or-tools/mathopt.md) | `math_opt`, `linear_solver`, `model_builder` | `lib/math/opt` (`OptModel`/`OptMilp` ext), `lib/math/opt/io`, `lib/math/combopt` (`OptDispatch`), `lib/compat/ortools/mathopt` | `P1`, `P3` | **done** |
| **P5** | [or-tools/routing.md](or-tools/routing.md) | `routing` (+ `constraint_solver` LS/VRP runtime) | `lib/math/routing`, `lib/math/routing/io`, `lib/compat/ortools/routing` | `P0`, `P1` (`OptLp` scheduling), `P3` (SAT subsolver) | **done** |
| **P6** | [or-tools/combopt.md](or-tools/combopt.md) | `algorithms` (Knapsack), `set_cover`, `packing`, `scheduling`, `util` (QAP) | `lib/math/combopt`, `lib/math/combopt/io`, `lib/math/opt` (`OptOr` unify), `lib/compat/ortools/combopt` | `P1`, `P3`, `P4` | **done** |
| **P7** | [or-tools/compat-oracle.md](or-tools/compat-oracle.md) | All 17 active/mapped directories unified | `lib/compat/ortools`, `tests/runner/ortoolsconf.sml`, golden fixtures, 16 MiB bombs, benches, examples, docs | `P1`-`P6` | **done** |

### Parallelism Across Pillars

- Immediately after **`P0`** lands, **`P1` (`glop-pdlp`)** starts and **`P2` (`cpsat-core`)** can begin its `P2.M0`-`P2.M3` LCG/trail/presolve track immediately in parallel, syncing only on `P1`'s warm-start simplex hook for `P2.M4` LP cuts.
- Once **`P1`** completes, **`P4`'s `OptModel` extensions** (`indicator`/`SOS`/`multi-obj`/`IIS`/`callbacks` in `lib/math/opt`) and **`P5`'s core VRP/LS/ILS engine** (`lib/math/routing` minus its `P5.M5` SAT subsolver) run fully in parallel with **`P2` -> `P3`**!
- Once **`P3`** closes, **`P4`'s `OptDispatch`**, **`P5`'s SAT routing subsolver**, and **`P6` (`combopt`: Set Cover, Arc-Flow/2D Packing, JSSP/RCPSP/Course Scheduling)** execute in parallel.
- **`P7`** integrates unified `lib/compat/ortools`, full 4-tier `ortoolsconf`, 16 MiB bombs, benchmarks, examples, and full docs once `P1`-`P6` close.

---

## Complete 31-Directory Google OR-Tools v10.0 Completeness Ledger

Every single one of the **31** subdirectories under `/home/ruud/or-tools/ortools/`
(`v10.0-rc.1-272-gbd5db5fd03`) is accounted for mechanically below:

| Directory (`ortools/`) | v10.0 Functional Scope | Status | Existing Rune Baseline | Gaps Closed by Roadmap | Target Layer 1 Library | `lib/compat/ortools` | Pillar | Primary Oracles |
|---|---|---|---|---|---|---|---|---|
| `algorithms` | Multi-D 0-1 Knapsack (6 solvers), Hungarian, graph symmetries, `BinaryIndexedTree`, dynamic partition/perm, radix sort | `InScopeMath` | `OptOr.knapsack01`/`Bounded`, `GraphMatch.hungarian`, `GraphIso.canonicalNauty`, `collections` sort | Multi-D exact `IntInf` Knapsack (all 6 solvers), `FenwickTree` (BIT) | `lib/collections`, `lib/math/opt`, `lib/math/combopt` | `OrToolsCombOpt` | `P0`, `P6` | Python `ortools`, `SciPy` HiGHS, DP/B&B |
| `base` | C++ logging, status, flags, strings, RecordIO | `ExcludedPlatform` | Rune Basis, `<Lib>Error` | C++ runtime plumbing N/A | -- | -- | -- | -- |
| `bop` | Portfolio 0-1 MIP optimizer (`BooleanProblem`, SAT+LP+LS+LNS+Complete) | `InScopeMath` | None | Full pure-SML `Bop` portfolio over `SatCore`/`OptLp`/`CpSat` | `lib/math/cpsat` (`Bop`) | `OrToolsSat` (`Bop`) | `P3` | Python `ortools`, `SciPy` HiGHS, `Z3` |
| `constraint_solver` | Legacy pre-CP-SAT CP engine (`IntVar`, `IntervalVar`, `Pack`, `Diffn`, `Deviation`, `LocalSearch`) | `MappedExisting` | `lib/fd/FdSolver` (trail-reversible CP) | Extend `FdSolver` (`diffn`, `pack`, `inverse`, `tableNegated`, `reservoir`, `count`, `deviation`, LS hooks); VRP LS in `lib/math/routing` | `lib/fd`, `lib/math/routing` | `OrToolsCp` (`base`) | `P0`, `P5` | Python `ortools`, `Z3`, self-checker |
| `copts` | Bazel C++ compiler flags | `ExcludedPlatform` | `Makefile` / `rune.build` | Build system plumbing N/A | -- | -- | -- | -- |
| `cpp` | C++ convenience umbrella | `ExcludedPlatform` | SML module system | Host-language binding N/A | -- | -- | -- | -- |
| `dotnet` | C#/.NET SWIG bindings | `ExcludedPlatform` | -- | Host-language binding N/A | -- | -- | -- | -- |
| `doxygen` | Doxygen C++ doc config | `ExcludedPlatform` | `runedoc` | Doc generator plumbing N/A | -- | -- | -- | -- |
| `flatzinc` | FlatZinc 2.0 lexer/parser, `mznlib` predicates (`ortools_*`, `fzn_*`, `*_imp`), CP-SAT flattener, checker | `InScopeMath` | None | Complete FlatZinc 2.0 parser, AST, CP-SAT flattener, independent checker | `lib/math/cpsat` (`FlatZinc`) | `OrToolsFlatZinc` | `P3` | Python `ortools`, `FlatZinc` checker, MiniZinc Challenge fixtures |
| `glop` | Primal & Dual Revised Simplex, Markowitz LU, Forrest-Tomlin updates, steepest-edge/Devex, sifting, full presolve | `InScopeMath` | `OptLp` (dual simplex + IPM + basic presolve) | Primal revised simplex, sifting, full Glop preprocessor suite, warm-start basis | `lib/math/opt` (`OptLp`) | `OrToolsLp` (`Glop`) | `P1` | Python `ortools` Glop, `SciPy` HiGHS, KKT/Farkas |
| `graph` | Exact integer MaxFlow (push-relabel), MinCostFlow (cost-scaling), LinearSumAssignment, Christofides, 1-Tree, HamPath, Cliques, Dijkstra variants, DAG CSP/reachability, Eulerian, MinCostPerfectMatching, MinVertexCover | `InScopeMath` | `lib/graph` (`real` flows, matching, paths, cliques, MST, SCC, LCA), `lib/graph/exact` (TSP/clique/color), `AlgNetwork` (Dinic `IntInf`) | `GraphFlowInt` (cost-scaling MCF + push-relabel MF, unifying `AlgNetwork`), `GraphMatchInt`, Christofides, 1-Tree, HamPath, DAG CSP/conn, bounded/bidir/multi Dijkstra, Eulerian, MinVertexCover | `lib/graph`, `lib/graph/exact`, `lib/math/comb` | `OrToolsGraph` (`base`) | `P0` | Python `ortools` graph, `NetworkX`, flow/dual certs |
| `gurobi` | Proprietary Gurobi C API dynamic loader | `ExcludedPlatform` | -- | External C solver wrapper N/A (zero C FFI) | -- | -- | -- | -- |
| `init` | C++ library init & version query | `ExcludedPlatform` | -- | C++ runtime init N/A | -- | -- | -- | -- |
| `java` | Java JNI/SWIG bindings | `ExcludedPlatform` | -- | Host-language binding N/A | -- | -- | -- | -- |
| `javatests` | Java binding tests | `ExcludedPlatform` | -- | Host-language tests N/A | -- | -- | -- | -- |
| `julia` | Julia bindings | `ExcludedPlatform` | -- | Host-language binding N/A | -- | -- | -- | -- |
| `linear_solver` | Legacy `MPSolver`, `MPModelProto`, LP/MPS exporter, validator, `iis.proto` | `InScopeMath` | `OptModel`, `OptCodec` (MPS/QPS) | `.lp`/`.sol` codecs, `MPModelProto` codec, IIS, legacy `MPSolver` facade over `OptModel`/`OptDispatch` | `lib/math/opt`, `lib/math/opt/io`, `lib/math/combopt` | `OrToolsMathOpt` (`MPSolver`) | `P1`, `P4` | Python `ortools` `pywraplp`, `SciPy` HiGHS |
| `lp_data` | Sparse LP data, MPS/`.lp`/`.sol` parsers, Ruiz/equilibration scaling, `lp_decomposer` | `InScopeMath` | `OptCodec` (MPS), `OptLp` (Ruiz) | CPLEX `.lp` & `.sol` parser/writer, `lp_decomposer` connected-component splitting | `lib/math/opt`, `lib/math/opt/io` | `OrToolsLp` | `P1` | Python `ortools`, Netlib LP fixtures |
| `math_opt` | Next-gen unified optimization API (`ModelProto`, `ModelUpdateProto`, `SolveResultProto`, indicators, SOS1/2, multi-obj, quadratic, SOC, IIS, callbacks, incremental updates) | `InScopeMath` | `OptModel` (LP/QP/QCQP/SOCP/SDP/NLP/MILP/MINLP) | Indicator constraints, SOS1/2, multi-obj priorities, incremental updates/warm-start, IIS, callbacks, `OptDispatch` across all pure-SML backends, Protobuf codecs | `lib/math/opt`, `lib/math/opt/io`, `lib/math/combopt` | `OrToolsMathOpt` | `P4` | Python `ortools.math_opt`, `SciPy` HiGHS, KKT/IIS checks |
| `model_builder` | Thin helper layer over `MPModelProto` | `InScopeMath` | `OptModel` | Thin facade in `OrToolsMathOpt` over `OptModel` + `MPModelProto` | `lib/math/opt`, `lib/math/combopt` | `OrToolsMathOpt` | `P4` | Python `ortools` `model_builder` |
| `packing` | Vector Bin Packing (Brandao-Pedroso Arc-Flow builder & solver), 2D Bin Packing + parsers (`vector_bin_packing.proto`, `multiple_dimensions_bin_packing.proto`) | `InScopeMath` | None | Brandao-Pedroso Arc-Flow builder & solver + 2D orthogonal packing over CP-SAT + parsers & Protobuf codecs | `lib/math/combopt`, `lib/math/combopt/io` | `OrToolsCombOpt` (`BinPack`) | `P6` | Python `ortools`, `OptMilp`/`CpSat` exact check |
| `pdlp` | First-order matrix-free Primal-Dual Hybrid Gradient (PDHG) for LP & diagonal convex QP, scaling, restarts, trust-region, infeasibility rays | `InScopeMath` | None | Full pure-SML `OptPdlp` (PDHG, Ruiz+Pock-Chambolle, adaptive/Malitsky-Pock step, Halpern restarts, rays, Protobuf) | `lib/math/opt` (`OptPdlp`), `lib/math/opt/io` | `OrToolsLp` (`Pdlp`) | `P1` | Python `ortools` PDLP, `OptLp`, `SciPy` HiGHS, KKT |
| `port` | C++ platform portability macros & proto utils | `ExcludedPlatform` | Rune Basis / `lib/protobuf` | C++ platform plumbing N/A | -- | -- | -- | -- |
| `python` | Python wheel & notebook packaging | `ExcludedPlatform` | -- | Host-language packaging N/A | -- | -- | -- | -- |
| `routing` | Industrial VRP/VRPTW/PDPTW/CVRP/TSP (`RoutingModel`, `RoutingIndexManager`, dimensions, breaks, disjunctions, LP/Fourier sched, 16 first-sol, 25+ LS ops, GLS/SA/Tabu/ILS, SAT subsolver, 9 benchmark parsers) | `InScopeMath` | `OptOr.tsp` (basic TSP only) | Complete `lib/math/routing` + `routing/io` + all 16 first-sol + 25+ LS + GLS/SA/Tabu/ILS + SAT subsolver + 9 parsers | `lib/math/routing`, `lib/math/routing/io` | `OrToolsRouting` | `P5` | Python `ortools` routing, `GraphExact`, TSPLIB/CVRPLIB/Solomon/Li-Lim |
| `sat` | CP-SAT (LCG hybrid CP+CDCL+LP+LNS+Core-Guided MaxSAT+PB+symmetries+presolve+cuts+all globals+scheduling+routes+assumptions+DRAT/LRAT+`CpModelProto`) | `InScopeMath` | `lib/logic/Sat` (CDCL+RUP), `lib/fd` (classical CP) | Pure `lib/logic/sat` (CDCL/PB/MaxSAT/DRAT/LRAT) + full `lib/math/cpsat` + `cpsat/io` | `lib/logic/sat`, `lib/math/cpsat`, `lib/math/cpsat/io` | `OrToolsSat` | `P0`, `P2`, `P3` | Python `ortools` CP-SAT, `Z3`, `CaDiCaL`, `CpModelChecker` |
| `scheduling` | Job-Shop / Flexible JSSP, RCPSP (PSPLIB/Patterson/ProGenMax), Course Scheduling + protos | `InScopeMath` | None | Complete JSSP/FJSSP, RCPSP, Course Scheduling solvers over CP-SAT + parsers & Protobuf codecs | `lib/math/combopt`, `lib/math/combopt/io` | `OrToolsCombOpt` (`Schedule`) | `P6` | Python `ortools`, PSPLIB/Taillard golden optima |
| `service` | gRPC/HTTP remote MathOpt solve RPC service (`v1`) | `ExcludedPlatform` | -- | Remote RPC network service N/A (local `ModelProto` covered in `P4`) | -- | -- | -- | -- |
| `set_cover` | Weighted & Capacitated Set Cover (Greedy, Lazy, Steepest, GLS, Guided Tabu, CFT Lagrangian, Submodel, MIP/CP-SAT, Beasley/Rail parsers, `set_cover.proto`) | `InScopeMath` | None | Complete `SetCover` suite incl. Caprara-Fischetti-Toth + capacitated + parsers & Protobuf codecs | `lib/math/combopt`, `lib/math/combopt/io` | `OrToolsCombOpt` (`SetCover`) | `P6` | Python `ortools` `set_cover`, `OptMilp`, Beasley OR-Library |
| `third_party_solvers` | C++ glue for HiGHS, SCIP, CBC, CLP, GLPK, Xpress, CPLEX, Mosek, OSQP | `ExcludedPlatform` | -- | External C++ solver wrappers N/A (zero C FFI) | -- | -- | -- | -- |
| `util` | `Domain`/`SortedDisjointIntervalList`, `PiecewiseLinearFunction`, `AffineRelation`, `RangeMinimumQuery`, `MonoidOperationTree`, `RationalApproximation`, `QapReader` | `InScopeMath` | `FdDomain`, `lib/rational` | Extend `FdDomain`; add `AffineRelation`, `PiecewiseLinear`, `SegmentTree`, `SparseTable`, `QapReader` | `lib/fd`, `lib/math/opt`, `lib/collections`, `lib/math/combopt` | `OrToolsUtil` (`base`) | `P0`, `P6` | Python `ortools`, `SymPy`, QuickCheck |

**Accounting Totals:** `16 InScopeMath` + `1 MappedExisting` + `14 ExcludedPlatform` = **`31` of `31` directories (`100%` of Google OR-Tools v10.0 accounted for, zero omissions).**

---

## Pillar 0 Detailed Specification & Milestone DAG (`P0.M0`-`P0.M7`)

Pillar 0 establishes every cross-cutting foundation, pure SAT extraction,
exact integer flow/assignment core, classical CP extension, Tier-A collection
utility, and 4-tier oracle harness scaffold so Pillars `P1`-`P7` execute
cleanly with zero cycles and zero code duplication.

| Milestone | What | Depends on | State |
|---|---|---|---|
| **P0.M0** | **Upfront Verified Signature Gate (Complete in this document):** All **16** verbatim Pillar 0 `*_sig.sml` headers verified with `/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings, `0` non-ASCII, `0` `_prim`, `docs/doc-comments.md` compliant) | -- | **done** |
| **P0.M1** | **Extract Pure Zero-BDD `lib/logic/sat` (`SatError`, `SatCore`, `SatPb`, `SatMax`, `SatProof`):** Create `lib/logic/sat/library.build` (`requires collections random end`), lifting CDCL/2WL/1-UIP/VSIDS/Luby/RUP out of `lib/logic/sat.sml` and upgrading it with Glucose LBD restarts, incremental assumptions + UNSAT cores, inprocessing (probing, vivification, subsumption, BVE), exact `IntInf` PB + OPB (`SatPb`), Core-Guided OLL/Fu-Malik MaxSAT + WCNF (`SatMax`), and independent RUP/DRAT/LRAT checkers (`SatProof`); refactor `lib/logic/Sat` to delegate to `lib/logic/sat` with zero duplicated CDCL code; verify against `CaDiCaL` and `Z3` | `P0.M0` | **done** |
| **P0.M2** | **Extend `lib/fd` (`FdDomain`, `AffineRelation`, and Classical CP `FdSolver`):** Add `fromFlatIntervals`, `toFlatIntervals`, `simplifyUsingDomain`, `relaxMaxIntervals`, `inverseMul`, and `continuousMul` to `FdDomain`; implement immutable weighted union-find `AffineRelation`; extend `FdSolver` with classical CP constraints (`diffn`, `pack`, `inverse`, `tableNegated`, `reservoir`, `count`, `deviation`, `allDifferentExcept0`) and local-search neighbor hooks so legacy `ortools/constraint_solver` CP delegates cleanly without a duplicate CP engine | `P0.M0` | **done** |
| **P0.M3** | **Exact `IntInf` Flows/Matching & OR-Tools Graph Gaps in `lib/graph` & `lib/graph/exact`:** Implement `GraphFlowInt` (Goldberg-Tarjan highest-label push-relabel MaxFlow, Dinic MaxFlow, exact `minStCut`, Goldberg-Tarjan cost-scaling push-relabel `minCostFlow`) and `GraphMatchInt` (Goldberg-Kennedy cost-scaling `linearSumAssignment`, exact general `minCostPerfectMatching`); refactor `lib/math/comb/AlgNetwork` onto `GraphFlowInt` (eliminating duplicate Dinic while preserving 1-based Magma semantics); add `exactHamiltonianPath`, `christofides`, `oneTreeLowerBound`, and `exactMinVertexCover` to `lib/graph/exact/GraphExact`, plus `boundedDijkstra`, `bidirDijkstra`, `multiDijkstra`, `dagConstrainedShortestPath`, `dagConnectivity`, and `eulerianPath`/`eulerianTour` to `lib/graph/GraphPath` | `P0.M0` | **done** |
| **P0.M4** | **Tier-A Portable Utilities in `lib/collections` & `PiecewiseLinear` in `lib/math/opt`:** Implement strictly Standard-Basis Tier-A portable `FenwickTree`, `SegmentTree`, and `SparseTable` in `lib/collections` (verified on MLton & Poly/ML); implement immutable exact `IntInf.int` `PiecewiseLinear` in `lib/math/opt` (`requires` unchanged, zero `lib/io`) | `P0.M0` | **done** |
| **P0.M5** | **Scaffold `lib/compat/ortools/base` (`OrToolsGraph`, `OrToolsUtil`, `OrToolsCp`):** Create strictly vendor-isolated `lib/compat/ortools/base/library.build` (`requires collections fd graph graph/exact math/opt end`) wrapping `GraphFlowInt`/`GraphMatchInt`/`GraphExact`, `FdDomain`/`AffineRelation`/`PiecewiseLinear`/`SparseTable`, and `FdSolver` under canonical OR-Tools immutable handle-passing names with `int64` boundary validation | `P0.M1`-`P0.M4` | **done** |
| **P0.M6** | **Scaffold 4-Tier `tests/runner/ortoolsconf.sml` & `scripts/setup-ortools-oracle.sh`:** Add helper script creating `${XDG_DATA_HOME:-$HOME/.local/share}/rune-oracles/ortools-venv` (`python3 -m venv` + `pip install ortools`); wire `ortoolsconf` (`ORTOOLS_PYTHON` -> default venv -> `PATH`, plus Tier 2 `Z3`/`CaDiCaL`/`SciPy`/`NetworkX`/`SymPy`, Tier 3 self-verifiers, Tier 4 offline golden fixtures, `--oracle-check` and `--no-oracle`) into `tests/runner/external-main.sml`, `Makefile`, and `tests/runner/components.tsv`; verify Pillar 0 suites across all four tiers | `P0.M5` | **done** |
| **P0.M7** | **Pillar 0 Verification Gate:** Run `make plans`, `make docs`, `make check-docs` (verifying `docs-compat-isolation` isolates `lib/compat/ortools/*` from `compat/{pari,magma,nag}*`), `make check-docs-generated`, `bin/rune-test run --level milestone --changed` (strictly `-j 4` under `systemd-run` memory scope), `bin/rune-external ortoolsconf --only p0 --oracle-check`, `magmaconf --only p8` (verifying `AlgNetwork` refactor), and `make check-hosts HOSTS='mlton polyml'` (serializing MLton `-j 1 JOBS=1` + `flock`) for Tier-A `lib/collections` | `P0.M6` | **done** |

### Key Pillar 0 Implementation Notes

- **Zero-Bloat `lib/logic/sat` Extraction:** `lib/logic/sat/library.build`
  declares `requires collections random end` -- strictly zero `bdd`, zero
  `dot`, zero `pretty`, zero `source`, zero `unicode`, zero `io`. `lib/logic`
  adds `logic/sat` to its `requires` and delegates `Sat.solveCdcl`,
  `Sat.parseDimacs`, `Sat.toDimacs`, `Sat.verifyModel`, and `Sat.verifyRupProof`
  directly to `SatCore` / `SatProof`, preserving 100% of `lib/logic`'s existing
  API (`Tseitin`, `Bdd`, `Dpll`, `Fol`, `Modal`, `Theories`).
- **Zero-Duplication `AlgNetwork` Consolidation:** `lib/math/comb/alg_network.sml`
  maps 1-based Magma vertices `1..n` to 0-based `0..n-1` and delegates
  `maxFlow`, `minCut`, and `isFeasibleFlow` directly to `GraphFlowInt`, deleting
  its private Dinic implementation.
- **Tier-A Portability Guard on `lib/collections` (`D10`):** `fenwick_tree.{sml,sig}`,
  `segment_tree.{sml,sig}`, and `sparse_table.{sml,sig}` use strictly Standard
  ML '97 Basis types (`'a vector`, `'a array`, `int`, `order`) with zero
  Rune-only Basis extensions, zero `IntInf`, and deterministic iteration so
  MLton and Poly/ML produce byte-identical compiler bytecode.
- **Per-Vendor Compat Isolation Automatic:** `tests/runner/docchecks.sml`
  (`compatIsolation`) parses the vendor segment of `lib/compat/<vendor>/*`
  automatically; `lib/compat/ortools/*` is mechanically isolated from
  `compat/{pari,magma,nag}*` and from all non-compat `lib/` libraries from day
  one.
- **31-Bit Safe `IntInf` Everywhere in Layer 1:** All exact capacities, costs,
  domains, affine coefficients, PB weights, and piecewise-linear slopes use
  `IntInf.int` so Rune's 31-bit/63-bit/64-bit VMs never silently overflow;
  OR-Tools' signed 64-bit bounds `[-2^63, 2^63 - 1]` are enforced solely in
  `lib/compat/ortools/*` and Protobuf wire codecs.

---

## Verbatim Compiler-Verified Pillar 0 Signatures (16 Files)

All **16** signatures below were verified verbatim with
`/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings, `0`
non-ASCII bytes, `0` `_prim`, all first paragraphs `<= 160` characters, usage
heads on every function `val`, canonical `Area:`, `Equivalents:`, and `Raises:`
tags).

### Group A: Extracted Pure `lib/logic/sat` Core (5 Files)

#### `lib/logic/sat/sat_error_sig.sml`

```sml
(* Structured error codes and uniform exception for `lib/logic/sat`.

   Covers validation, solver configuration, proof verification, DIMACS/OPB/WCNF
   codecs, and resource-limit failures across propositional SAT, PB, and MaxSAT.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/sat_status.h`;
   `OptError`; `GraphError`. *)
signature SAT_ERROR =
sig
  (* Diagnostic error classification for SAT, PB, MaxSAT, and proof codecs. *)
  datatype error_code =
      InvalidLiteral   (* Zero literal or out-of-range variable identifier. *)
    | InvalidFormula   (* Malformed clause, PB constraint, or objective specification. *)
    | InvalidConfig    (* Invalid restart, decay, polarity, or solver option value. *)
    | InvalidProof     (* Malformed or unverifiable RUP, DRAT, or LRAT proof step. *)
    | CodecError       (* Malformed DIMACS CNF, WCNF, OPB, DRAT, or LRAT text. *)
    | LimitExceeded    (* Configured `SatCore.limits` resource ceiling was exceeded. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on SAT validation, codec, proof, or limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical ASCII constructor name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
```

#### `lib/logic/sat/sat_core_sig.sml`

```sml
(* Pure zero-BDD CDCL propositional SAT solver core extracted from `lib/logic`.

   Provides 2-watched literals, 1-UIP conflict learning, VSIDS/EVSIDS, Luby and
   Glucose LBD restarts, incremental assumption solving, UNSAT core extraction,
   inprocessing (probing, vivification, subsumption, BVE), RUP/DRAT/LRAT proof
   logging, and bounded DIMACS CNF codecs.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/sat_solver.h`,
   `sat_inprocessing.h`, `vivification.h`, `sat_sweeping.h`, `sat_cnf_reader.h`;
   MiniSat / CaDiCaL / Glucose.

   See also: `SAT_ERROR`, `SAT_PB`, `SAT_MAX`, `SAT_PROOF` *)
signature SAT_CORE =
sig
  (* Signed 1-based literal (`+k` for variable `k >= 1`, `~k` for negation of `k`). *)
  type lit = int

  (* Disjunctive clause of signed literals. *)
  type clause = lit vector

  (* Compact propositional CNF formula with `numVars` variables and `clauses`. *)
  type cnf = {numVars : int, clauses : clause vector}

  (* Satisfying Boolean assignment mapping variable index `1..numVars` to `bool`. *)
  type model = (int * bool) list

  (* Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof. *)
  type rup_proof = {lemmas : clause list}

  (* Single clause-addition or clause-deletion step in a DRAT proof. *)
  datatype drat_step =
      DratAdd of clause     (* Derive and append redundant clause by RUP/RAT. *)
    | DratDelete of clause  (* Remove redundant or subsumed clause from proof state. *)

  (* Single indexed addition or deletion step in an LRAT proof with hint IDs. *)
  datatype lrat_step =
      LratAdd of {id : int, clause : clause, hints : int list}
    | LratDelete of {id : int, deleteIds : int list}

  (* Refutation proof emitted when CDCL proves unsatisfiability. *)
  datatype proof =
      NoProof
    | ProofRup of rup_proof
    | ProofDrat of drat_step list
    | ProofLrat of lrat_step list

  (* Proof logging format requested from the CDCL solver. *)
  datatype proof_mode =
      LogNone  (* Disable proof recording for maximum solving throughput. *)
    | LogRup   (* Record RUP learned-clause lemmas. *)
    | LogDrat  (* Record DRAT addition and deletion steps. *)
    | LogLrat  (* Record indexed LRAT steps with unit-propagation resolution hints. *)

  (* Restart schedule policy for CDCL conflict search. *)
  datatype restart_policy =
      Luby of int                    (* Luby sequence scaled by base conflict unit. *)
    | GlucoseLbd of {window : int, ratio : real} (* Moving-average LBD restart trigger. *)
    | FixedInterval of int           (* Fixed conflict interval between restarts. *)

  (* Pre-allocation and search resource bounds guarding against adversarial inputs. *)
  type limits = {
    maxVars : int,          (* Maximum allowed propositional variables. *)
    maxClauses : int,       (* Maximum allowed input plus learned clauses. *)
    maxTotalLits : int,     (* Maximum total literal occurrences across input clauses. *)
    maxConflicts : int,     (* Maximum CDCL conflicts before returning `Unknown`. *)
    maxDecisions : int,     (* Maximum branching decisions before returning `Unknown`. *)
    maxBytes : IntInf.int   (* Maximum DIMACS or proof text byte length. *)
  }

  (* Configuration options for CDCL solving and inprocessing. *)
  type options = {
    restarts : restart_policy, (* Conflict restart policy. *)
    inprocessing : bool,       (* Enable probing, vivification, subsumption, and BVE. *)
    phaseSaving : bool,        (* Reuse last assigned polarity per variable on branch. *)
    proofMode : proof_mode,    (* Refutation proof recording format. *)
    limits : limits            (* Pre-allocation and search step limits. *)
  }

  (* CDCL verdict carrying a verifiable model, UNSAT proof/core, or resource reason. *)
  datatype result =
      Sat of {model : model, conflicts : int, decisions : int, propagations : int}
    | Unsat of {proof : proof, core : lit list, conflicts : int, decisions : int}
    | Unknown of {reason : string, conflicts : int, decisions : int}

  (* Immutable incremental CDCL solver snapshot supporting clause and assumption solving. *)
  type t

  (* Default SAT limits suitable for general optimization workloads. *)
  val defaultLimits : limits

  (* Tight SAT limits proven safe inside a 16 MiB fixed-heap VM. *)
  val strictLimits : limits

  (* Default CDCL options (`GlucoseLbd`, inprocessing and phase saving enabled, `LogNone`). *)
  val defaultOptions : options

  (* `validateLimits lim` checks that every numeric cap in `lim` is strictly positive.

     Raises: `SatError.Error` with `SatError.LimitExceeded` if any cap is `<= 0`. *)
  val validateLimits : limits -> unit

  (* `validateCnf lim cnf` verifies variable bounds and clause/literal caps of `cnf`.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`). *)
  val validateCnf : limits -> cnf -> unit

  (* `fromCnf opts cnf` validates `cnf` and constructs an immutable solver state.

     Raises: `SatError.Error` on invalid literals, options, or limits. *)
  val fromCnf : options -> cnf -> t

  (* `addClause (cl, st)` returns a new solver state extending `st` with clause `cl`.

     Raises: `SatError.Error` (`InvalidLiteral` or `LimitExceeded`). *)
  val addClause : clause * t -> t

  (* `solveWithAssumptions (assumptions, st)` solves `st` under unit assumption literals.

     When unsatisfiable, `#core` contains a subset of `assumptions` sufficient to derive conflict.

     Equivalents: OR-Tools `SatSolver::SolveWithAssumptions`; MiniSat `solve(assumps)`.

     Raises: `SatError.Error` (`InvalidLiteral`) if any assumption is out of range. *)
  val solveWithAssumptions : lit list * t -> result

  (* `solve opts cnf` solves `cnf` directly via CDCL under options `opts`.

     Equivalents: OR-Tools `SatSolver::Solve`; CaDiCaL `solve`.

     Raises: `SatError.Error` on invalid CNF, options, or limits. *)
  val solve : options -> cnf -> result

  (* `simplify opts cnf` runs bounded SAT preprocessing (UP, subsumption, probing, vivification, BVE).

     Raises: `SatError.Error` on invalid CNF, options, or limits. *)
  val simplify : options -> cnf -> cnf

  (* `verifyModel (cnf, m)` returns `true` iff `m` satisfies every clause of `cnf`. *)
  val verifyModel : cnf * model -> bool

  (* `parseDimacs lim text` parses DIMACS CNF text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseDimacs : limits -> string -> cnf

  (* `formatDimacs cnf` formats `cnf` in canonical DIMACS CNF text format. *)
  val formatDimacs : cnf -> string
end
```

#### `lib/logic/sat/sat_pb_sig.sml`

```sml
(* Exact arbitrary-precision (`IntInf.int`) Pseudo-Boolean (PB) constraints.

   Provides canonical PB normalization, cardinality helpers, linear-to-CNF
   encodings, PB decision/optimization solving, and OPB format codecs over
   `SatCore`.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/pb_constraint.h`,
   `ortools/sat/opb_reader.h`; RoundingSat; Open-WBO.

   See also: `SAT_ERROR`, `SAT_CORE`, `SAT_MAX` *)
signature SAT_PB =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Comparison operator for a pseudo-Boolean constraint. *)
  datatype rel =
      Ge  (* Greater-than-or-equal (`sum c_i * l_i >= rhs`). *)
    | Le  (* Less-than-or-equal (`sum c_i * l_i <= rhs`). *)
    | Eq  (* Equality (`sum c_i * l_i = rhs`). *)

  (* Pseudo-Boolean linear constraint over Boolean literals with exact `IntInf.int` coefficients. *)
  type pb_constraint = {
    terms : (IntInf.int * lit) list, (* Weighted Boolean literal terms `(coeff, lit)`. *)
    rel : rel,                       (* Constraint relation (`Ge`, `Le`, or `Eq`). *)
    rhs : IntInf.int                 (* Exact right-hand-side threshold. *)
  }

  (* Canonical normalized PB constraint `sum c_i * l_i >= rhs` with `c_i > 0` sorted ascending. *)
  type norm_pb = {
    terms : (IntInf.int * lit) vector, (* Positive-coefficient unique-literal terms. *)
    rhs : IntInf.int                   (* Normalized lower bound (after GCD saturation). *)
  }

  (* Complete pseudo-Boolean optimization or decision instance (OPB model). *)
  type pb_problem = {
    numVars : int,                         (* Total Boolean variables `1..numVars`. *)
    objective : (IntInf.int * lit) list,   (* Optional linear objective to minimize (empty for decision). *)
    constraints : pb_constraint list       (* List of PB constraints. *)
  }

  (* Outcome of solving a pseudo-Boolean decision or optimization instance. *)
  datatype pb_result =
      PbOptimal of {model : SatCore.model, objVal : IntInf.int, conflicts : int}
    | PbFeasible of {model : SatCore.model, objVal : IntInf.int, bestBound : IntInf.int, conflicts : int}
    | PbUnsat of {conflicts : int}
    | PbUnknown of {reason : string, conflicts : int}

  (* `normalize pb` converts `pb` into one (for `Ge`/`Le`) or two (for `Eq`) canonical `norm_pb` forms.

     Eliminates negative coefficients via literal complementation, merges duplicate
     literals, divides by term GCD, and saturates coefficients exceeding `rhs`.

     Raises: `SatError.Error` (`InvalidLiteral`) if any literal is zero. *)
  val normalize : pb_constraint -> norm_pb list

  (* `atMostOne lits` constructs the PB constraint `sum l_i <= 1`. *)
  val atMostOne : lit list -> pb_constraint

  (* `exactlyOne lits` constructs the PB constraint `sum l_i = 1`. *)
  val exactlyOne : lit list -> pb_constraint

  (* `atLeastK (k, lits)` constructs the cardinality constraint `sum l_i >= k`. *)
  val atLeastK : IntInf.int * lit list -> pb_constraint

  (* `atMostK (k, lits)` constructs the cardinality constraint `sum l_i <= k`. *)
  val atMostK : IntInf.int * lit list -> pb_constraint

  (* `encodeToCnf lim prob` translates PB constraints of `prob` into an equisatisfiable `SatCore.cnf`.

     Uses pairwise/commander encoding for `atMostOne`, sequential counters for small
     cardinalities, and binary-adder/BDD-threshold networks for weighted PB terms.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, or `LimitExceeded`). *)
  val encodeToCnf : SatCore.limits -> pb_problem -> SatCore.cnf

  (* `solve opts prob` solves PB decision or optimization problem `prob` with exact `IntInf.int` objective.

     Equivalents: OR-Tools `ortools/sat/pb_constraint.h` + `opb_reader`.

     Raises: `SatError.Error` on invalid problem, options, or limits. *)
  val solve : SatCore.options -> pb_problem -> pb_result

  (* `verifyPb (prob, m)` returns `true` iff Boolean assignment `m` satisfies every PB constraint in `prob`. *)
  val verifyPb : pb_problem * SatCore.model -> bool

  (* `parseOpb lim text` parses a standard PB Competition `.opb` text string bounded by `lim`.

     Equivalents: OR-Tools `OpbReader`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseOpb : SatCore.limits -> string -> pb_problem

  (* `formatOpb prob` formats `prob` in canonical `.opb` text syntax. *)
  val formatOpb : pb_problem -> string
end
```

#### `lib/logic/sat/sat_max_sig.sml`

```sml
(* Core-guided Weighted Partial MaxSAT solver with exact `IntInf.int` weights.

   Implements OLL, Fu-Malik, and model-guided linear descent over `SatCore`
   with weight stratification, core minimization, and bounded WCNF codecs.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/optimization.h`,
   `ortools/sat/max_hs.h`; RC2 / Open-WBO / MaxHS.

   See also: `SAT_ERROR`, `SAT_CORE`, `SAT_PB` *)
signature SAT_MAX =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Propositional clause shared with `SatCore.clause`. *)
  type clause = SatCore.clause

  (* Core-guided MaxSAT algorithm selector. *)
  datatype method =
      Oll        (* OLL core-guided relaxation with cardinality totalizers (default). *)
    | FuMalik    (* Classic Fu-Malik / MSU1 core-guided weight stratification. *)
    | LinearDown (* Model-guided linear upper-bound descent via PB objective bounds. *)

  (* Weighted soft clause whose falsification incurs exact positive penalty `weight`. *)
  type soft_clause = {
    weight : IntInf.int, (* Strictly positive violation penalty (`> 0`). *)
    clause : clause      (* Soft disjunction to satisfy if possible. *)
  }

  (* Weighted Partial MaxSAT instance combining mandatory hard clauses and weighted soft clauses. *)
  type wcnf = {
    numVars : int,               (* Total Boolean variables `1..numVars`. *)
    hard : clause vector,        (* Mandatory hard clauses that must all be satisfied. *)
    soft : soft_clause vector    (* Weighted soft clauses minimizing total falsified weight. *)
  }

  (* Configuration options for MaxSAT optimization. *)
  type options = {
    method : method,          (* Core-guided or linear optimization strategy. *)
    stratify : bool,          (* Stratify soft clauses by descending weight order. *)
    minimizeCores : bool,     (* Shrink extracted UNSAT cores before relaxing. *)
    satOptions : SatCore.options (* Underlying CDCL solver options and limits. *)
  }

  (* Weighted Partial MaxSAT termination result. *)
  datatype result =
      Optimal of {
        model : SatCore.model, (* Optimal Boolean assignment satisfying all hard clauses. *)
        cost : IntInf.int,     (* Exact minimum sum of falsified soft-clause weights. *)
        coresFound : int,      (* Number of UNSAT cores extracted during search. *)
        satCalls : int         (* Number of incremental CDCL solver invocations. *)
      }
    | Feasible of {
        model : SatCore.model, (* Best incumbent assignment found before limit. *)
        cost : IntInf.int,     (* Upper bound (incumbent falsified soft weight). *)
        lowerBound : IntInf.int, (* Proven dual lower bound from disjoint/stratified cores. *)
        coresFound : int,      (* Number of UNSAT cores extracted. *)
        satCalls : int         (* Number of incremental CDCL invocations. *)
      }
    | Unsat of {
        satCalls : int         (* Hard clauses alone are unsatisfiable. *)
      }
    | Unknown of {
        reason : string,       (* Resource limit reached before finding any feasible model. *)
        lowerBound : IntInf.int,
        coresFound : int,
        satCalls : int
      }

  (* Default MaxSAT options (`Oll`, stratification and core minimization enabled). *)
  val defaultOptions : options

  (* `solve opts inst` solves Weighted Partial MaxSAT instance `inst` under `opts`.

     Equivalents: OR-Tools `MinimizeCoreWithPropagation` / `MaxHs`; RC2.

     Raises: `SatError.Error` (`InvalidLiteral`, `InvalidFormula`, `InvalidConfig`, or `LimitExceeded`). *)
  val solve : options -> wcnf -> result

  (* `evaluateCost (inst, m)` returns `SOME cost` if `m` satisfies all hard clauses of `inst`, else `NONE`. *)
  val evaluateCost : wcnf * SatCore.model -> IntInf.int option

  (* `parseWcnf lim text` parses legacy or post-2022 DIMACS WCNF text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError`, `InvalidLiteral`, or `LimitExceeded`). *)
  val parseWcnf : SatCore.limits -> string -> wcnf

  (* `formatWcnf inst` formats `inst` in canonical post-2022 WCNF text syntax. *)
  val formatWcnf : wcnf -> string
end
```

#### `lib/logic/sat/sat_proof_sig.sml`

```sml
(* Independent propositional refutation proof checkers and codecs.

   Verifies RUP, DRAT (Deletion Resolution Asymmetric Tautology), and linear-time
   LRAT refutation proofs emitted by `SatCore` and CP-SAT.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/drat_checker.h`,
   `ortools/sat/lrat_checker.h`; `drat-trim`; `cake_lpr`.

   See also: `SAT_ERROR`, `SAT_CORE` *)
signature SAT_PROOF =
sig
  (* Signed 1-based Boolean literal shared with `SatCore.lit`. *)
  type lit = SatCore.lit

  (* Disjunctive clause shared with `SatCore.clause`. *)
  type clause = SatCore.clause

  (* Propositional CNF formula shared with `SatCore.cnf`. *)
  type cnf = SatCore.cnf

  (* Structured verification outcome returned by proof checkers. *)
  datatype check_result =
      Valid of {stepsChecked : int}              (* Proof validly derives the empty clause. *)
    | Invalid of {stepIndex : int, reason : string} (* First failing proof step with diagnostic. *)

  (* `checkRup (cnf, pf)` independently verifies every RUP lemma in `pf` down to the empty clause.

     Equivalents: `Sat.verifyRupProof`. *)
  val checkRup : cnf * SatCore.rup_proof -> check_result

  (* `checkDrat (cnf, steps)` independently verifies a DRAT addition/deletion proof against `cnf`.

     Checks both RUP and asymmetric tautology (RAT) resolution conditions on every
     added clause and requires derivation of the empty clause.

     Equivalents: OR-Tools `DratChecker::Check`. *)
  val checkDrat : cnf * SatCore.drat_step list -> check_result

  (* `checkLrat (cnf, steps)` verifies an indexed LRAT proof against `cnf` using explicit hints.

     Equivalents: OR-Tools `LratChecker::Check`. *)
  val checkLrat : cnf * SatCore.lrat_step list -> check_result

  (* `parseDrat lim text` parses ASCII DRAT proof text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError` or `LimitExceeded`). *)
  val parseDrat : SatCore.limits -> string -> SatCore.drat_step list

  (* `formatDrat steps` formats DRAT proof steps into canonical ASCII DRAT text. *)
  val formatDrat : SatCore.drat_step list -> string

  (* `parseLrat lim text` parses ASCII LRAT proof text bounded by `lim`.

     Raises: `SatError.Error` (`CodecError` or `LimitExceeded`). *)
  val parseLrat : SatCore.limits -> string -> SatCore.lrat_step list

  (* `formatLrat steps` formats LRAT proof steps into canonical ASCII LRAT text. *)
  val formatLrat : SatCore.lrat_step list -> string
end
```

### Group B: Extended `lib/fd` & Exact `IntInf` / Gap Extensions in `lib/graph` & `lib/graph/exact` (5 Files)

#### `lib/fd/fd_domain_sig.sml`

```sml
(* Finite-domain integer sets as sorted disjoint closed `IntInf.int` intervals.

   Extended with OR-Tools `Domain` flat-interval codecs, domain simplification,
   bounded-interval relaxation, and inverse/continuous linear scaling.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`
   (`Domain`, `SortedDisjointIntervalList`); Gecode `IntSet`. *)
signature FD_DOMAIN =
sig
  (* ---- Types ---- *)

  (* An endpoint of a closed integer interval. *)
  datatype bound =
      NegInf                    (* negative infinity, below every integer *)
    | Finite of IntInf.int      (* a finite arbitrary-precision integer *)
    | PosInf                    (* positive infinity, above every integer *)

  (* A canonical set of arbitrary-precision integers. *)
  type t

  (* ---- Bounds ---- *)

  (* `compareBound (a, b)` compares `a` and `b` with `NegInf < Finite x < PosInf`. *)
  val compareBound : bound * bound -> order

  (* `minBound (a, b)` is the smaller of `a` and `b` under `compareBound`. *)
  val minBound : bound * bound -> bound

  (* `maxBound (a, b)` is the larger of `a` and `b` under `compareBound`. *)
  val maxBound : bound * bound -> bound

  (* ---- Constructors ---- *)

  (* The empty domain, containing no integers. *)
  val empty : t

  (* The universal domain, containing every integer from `NegInf` to `PosInf`. *)
  val universal : t

  (* `singleton x` is the domain containing only the integer `x`. *)
  val singleton : IntInf.int -> t

  (* `interval (lo, hi)` is the closed interval of integers between `lo` and `hi`. *)
  val interval : bound * bound -> t

  (* `fromList xs` is the domain containing exactly the integers in `xs`. *)
  val fromList : IntInf.int list -> t

  (* `fromIntervals is` is the union of all closed intervals in `is`, normalized. *)
  val fromIntervals : (bound * bound) list -> t

  (* `fromFlatIntervals xs` builds a finite domain from flattened `[lo0, hi0, ...]` pairs.

     Equivalents: OR-Tools `Domain::FromFlatIntervals`.

     Raises: `Domain` if `length xs` is odd. *)
  val fromFlatIntervals : IntInf.int list -> t

  (* ---- Queries ---- *)

  (* `isEmpty d` is `true` if `d` contains no integers. *)
  val isEmpty : t -> bool

  (* `isSingleton d` is `SOME x` if `d` contains only `x`, and `NONE` otherwise. *)
  val isSingleton : t -> IntInf.int option

  (* `isBounded d` is `true` if `d` is finite (including `empty`). *)
  val isBounded : t -> bool

  (* `size d` is `SOME n` when `d` contains `n` integers, or `NONE` if unbounded. *)
  val size : t -> IntInf.int option

  (* `min d` is the least lower bound (infimum) of `d`, or `PosInf` when empty. *)
  val min : t -> bound

  (* `max d` is the greatest upper bound (supremum) of `d`, or `NegInf` when empty. *)
  val max : t -> bound

  (* `member (d, x)` is `true` if the integer `x` belongs to `d`. *)
  val member : t * IntInf.int -> bool

  (* `equal (a, b)` is `true` if `a` and `b` contain the exact same integers. *)
  val equal : t * t -> bool

  (* `subset (a, b)` is `true` if every integer in `a` also belongs to `b`. *)
  val subset : t * t -> bool

  (* `disjoint (a, b)` is `true` if `a` and `b` share no integers. *)
  val disjoint : t * t -> bool

  (* `intervals d` is the canonical sorted disjoint non-adjacent interval list of `d`. *)
  val intervals : t -> (bound * bound) list

  (* `toFlatIntervals d` returns `SOME [lo0, hi0, ...]` when `d` is bounded, else `NONE`.

     Equivalents: OR-Tools `Domain::FlattenedIntervals`. *)
  val toFlatIntervals : t -> IntInf.int list option

  (* `toList d` is `SOME xs` with all integers of `d` in ascending order, or `NONE` if unbounded. *)
  val toList : t -> IntInf.int list option

  (* `toString d` formats `d` in readable interval-union notation. *)
  val toString : t -> string

  (* ---- Set operations ---- *)

  (* `union (a, b)` is the set union of `a` and `b`. *)
  val union : t * t -> t

  (* `inter (a, b)` is the set intersection of `a` and `b`. *)
  val inter : t * t -> t

  (* `diff (a, b)` is the set difference of integers in `a` and not in `b`. *)
  val diff : t * t -> t

  (* `complement d` is the set of all integers not belonging to `d`. *)
  val complement : t -> t

  (* `addElement (d, x)` is `union (d, singleton x)`. *)
  val addElement : t * IntInf.int -> t

  (* `delElement (d, x)` is `diff (d, singleton x)`. *)
  val delElement : t * IntInf.int -> t

  (* `removeBelow (d, lo)` keeps only integers `x` in `d` with `x >= lo`. *)
  val removeBelow : t * IntInf.int -> t

  (* `removeAbove (d, hi)` keeps only integers `x` in `d` with `x <= hi`. *)
  val removeAbove : t * IntInf.int -> t

  (* `simplifyUsingDomain (d, refDom)` returns the simplest superset matching `d` on `refDom`.

     Equivalents: OR-Tools `Domain::SimplifyUsingDomain`. *)
  val simplifyUsingDomain : t * t -> t

  (* `relaxMaxIntervals (maxK, d)` merges smallest gaps so `d` uses at most `maxK` intervals.

     Raises: `Domain` if `maxK < 1`. *)
  val relaxMaxIntervals : int * t -> t

  (* ---- Interval arithmetic ---- *)

  (* `neg d` is the exact set of negated integers `~x` for `x` in `d`. *)
  val neg : t -> t

  (* `shift (d, k)` is the exact set of integers `x + k` for `x` in `d`. *)
  val shift : t * IntInf.int -> t

  (* `scale (c, d)` is a sound enclosure of `{c * x | x in d}`. *)
  val scale : IntInf.int * t -> t

  (* `inverseMul (d, c)` is the exact set `{x in Z | c * x in d}` (`c <> 0`).

     Equivalents: OR-Tools `Domain::InverseMultiplicationBy`.

     Raises: `Domain` if `c = 0`. *)
  val inverseMul : t * IntInf.int -> t

  (* `continuousMul (d, c)` is the per-interval hull of `{c * x | x in d}`.

     Equivalents: OR-Tools `Domain::ContinuousMultiplicationBy`. *)
  val continuousMul : t * IntInf.int -> t

  (* `add (a, b)` is a sound enclosure of `{x + y | x in a, y in b}`. *)
  val add : t * t -> t

  (* `sub (a, b)` is a sound enclosure of `{x - y | x in a, y in b}`. *)
  val sub : t * t -> t

  (* `mul (a, b)` is a sound enclosure of `{x * y | x in a, y in b}`. *)
  val mul : t * t -> t

  (* `divFloor (a, b)` is a sound enclosure of `{IntInf.div (x, y) | x in a, y in b, y <> 0}`. *)
  val divFloor : t * t -> t

  (* `modFloor (a, b)` is a sound enclosure of `{IntInf.mod (x, y) | x in a, y in b, y <> 0}`. *)
  val modFloor : t * t -> t

  (* `quotTrunc (a, b)` is a sound enclosure of `{IntInf.quot (x, y) | x in a, y in b, y <> 0}`. *)
  val quotTrunc : t * t -> t

  (* `remTrunc (a, b)` is a sound enclosure of `{IntInf.rem (x, y) | x in a, y in b, y <> 0}`. *)
  val remTrunc : t * t -> t

  (* `abs d` is the exact set of absolute values `IntInf.abs x` for `x` in `d`. *)
  val abs : t -> t
end
```

#### `lib/fd/affine_relation_sig.sml`

```sml
(* Immutable weighted union-find for exact `IntInf.int` affine equivalences.

   Maintains cycle-free canonical variable relations `x = coeff * y + offset`
   for CP and CP-SAT presolve substitution.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/util/affine_relation.h`
   (`AffineRelation`).

   See also: `FD_DOMAIN`, `FD_SOLVER` *)
signature AFFINE_RELATION =
sig
  (* Immutable set of exact affine equivalences over 0-based variable indices. *)
  type t

  (* Canonical representation of `x = coeff * representative + offset` (`coeff <> 0`). *)
  type relation = {
    representative : int, (* Canonical root variable index (`>= 0`). *)
    coeff : IntInf.int,   (* Exact non-zero multiplicative scale factor. *)
    offset : IntInf.int   (* Exact additive offset. *)
  }

  (* Outcome of attempting to assert `x = coeff * y + offset`. *)
  datatype try_result =
      Added of t        (* New equivalence recorded consistently. *)
    | AlreadyImplied    (* Equivalence was already implied by existing relations. *)
    | Conflicting       (* Equivalence contradicts or cannot merge with existing relations. *)

  (* Empty affine relation store with zero equivalences. *)
  val empty : t

  (* `numRelations rel` returns the number of non-trivial variable equivalences stored in `rel`. *)
  val numRelations : t -> int

  (* `tryAdd (x, y, coeff, offset) rel` asserts `x = coeff * y + offset` (`coeff <> 0`).

     Prefers keeping smaller or designated canonical representatives and rejects
     non-divisible fractional merges cleanly without mutating `rel`.

     Raises: `Domain` if `x < 0`, `y < 0`, or `coeff = 0`. *)
  val tryAdd : int * int * IntInf.int * IntInf.int -> t -> try_result

  (* `get (x, rel)` returns the canonical `relation` expressing `x` in terms of its root representative.

     Variables never added map to `{representative = x, coeff = 1, offset = 0}`.

     Raises: `Domain` if `x < 0`. *)
  val get : int * t -> relation

  (* `classSize (x, rel)` returns the number of variables sharing `x`'s equivalence class.

     Raises: `Domain` if `x < 0`. *)
  val classSize : int * t -> int

  (* `ignoreFromClassSize (x, rel)` excludes variable `x` from representative selection heuristics.

     Raises: `Domain` if `x < 0`. *)
  val ignoreFromClassSize : int * t -> t

  (* `allRelations rel` lists every non-root `(var, relation)` mapping in ascending `var` order. *)
  val allRelations : t -> (int * relation) list
end
```

#### `lib/graph/graph_flow_int_sig.sml`

```sml
(* Exact arbitrary-precision (`IntInf.int`) 0-based directed network flows.

   Implements Goldberg-Tarjan highest-label push-relabel and Dinic max-flow,
   exact minimum s-t cuts, and cost-scaling push-relabel min-cost flow without
   binary64 rounding loss.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/max_flow.h`
   (`SimpleMaxFlow`), `ortools/graph/min_cost_flow.h` (`SimpleMinCostFlow`,
   `GenericMinCostFlow`); Magma V2.30 `Network` (`AlgNetwork`).

   See also: `GRAPH_CSR`, `GRAPH_FLOW`, `GRAPH_ERROR`, `GRAPH_LIMITS` *)
signature GRAPH_FLOW_INT =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Directed network arc with exact non-negative `IntInf.int` capacity. *)
  type flow_arc = {
    src : node_id,         (* 0-based source vertex. *)
    dst : node_id,         (* 0-based destination vertex. *)
    capacity : IntInf.int  (* Exact non-negative arc capacity. *)
  }

  (* Directed min-cost flow arc with exact capacity and signed unit cost. *)
  type mcf_arc = {
    src : node_id,         (* 0-based source vertex. *)
    dst : node_id,         (* 0-based destination vertex. *)
    capacity : IntInf.int, (* Exact non-negative arc capacity. *)
    unitCost : IntInf.int  (* Exact signed cost per unit of flow. *)
  }

  (* Exact maximum s-t flow result and primal arc flows. *)
  type max_flow_result = {
    source : node_id,              (* Flow source vertex. *)
    sink : node_id,                (* Flow sink vertex. *)
    maxFlow : IntInf.int,          (* Exact total flow value leaving `source`. *)
    arcFlows : IntInf.int vector   (* Exact primal flow on each arc (`0..m-1`). *)
  }

  (* Exact minimum s-t cut partition and crossing arcs. *)
  type st_cut_result = {
    source : node_id,           (* Source vertex in `sourceSide`. *)
    sink : node_id,             (* Sink vertex in `sinkSide`. *)
    cutCapacity : IntInf.int,   (* Exact total capacity crossing the cut (`= maxFlow`). *)
    sourceSide : node_id list,  (* Sorted vertices on the source side. *)
    sinkSide : node_id list,    (* Sorted vertices on the sink side. *)
    cutArcs : edge_id list      (* Ascending arc identifiers crossing from `sourceSide` to `sinkSide`. *)
  }

  (* Termination status of exact integer minimum-cost flow. *)
  datatype mcf_status =
      Optimal      (* Optimal feasible integer flow and reduced-cost potentials found. *)
    | Infeasible   (* Supplies and capacities admit no feasible flow. *)
    | Unbalanced   (* Total node supply does not sum to zero (when balance is required). *)
    | BadCostRange (* Negative-cost cycle or infeasible cost configuration detected. *)

  (* Exact primal flow and integer dual potentials satisfying complementary slackness. *)
  type mcf_result = {
    status : mcf_status,           (* Solver termination status. *)
    totalCost : IntInf.int,        (* Exact minimum total cost `sum (unitCost_e * arcFlows_e)`. *)
    arcFlows : IntInf.int vector,  (* Exact primal flow on each arc `0..m-1`. *)
    potentials : IntInf.int vector (* Integer dual node potentials `pi` certifying optimality. *)
  }

  (* `maxFlowPushRelabel lim spec` computes exact maximum s-t flow via push-relabel.

     Equivalents: OR-Tools `SimpleMaxFlow::Solve` / `GenericMaxFlow`.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val maxFlowPushRelabel : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> max_flow_result

  (* `maxFlowDinic lim spec` computes exact maximum s-t flow via Dinic's algorithm.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val maxFlowDinic : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> max_flow_result

  (* `minStCut lim spec` computes an exact minimum-capacity s-t cut separating `source` and `sink`.

     Equivalents: OR-Tools `SimpleMaxFlow::GetSourceSideMinCut` / `GetSinkSideMinCut`.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val minStCut : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> st_cut_result

  (* `minCostFlow lim spec` solves exact integer min-cost flow via cost-scaling push-relabel.

     Requires `sum supply = 0` when `allowMaxFlow = false`, or routes maximum
     possible flow at minimum cost when `allowMaxFlow = true`.

     Equivalents: OR-Tools `SimpleMinCostFlow::Solve` / `SolveMaxFlowWithMinCost`.

     Raises: `GraphError.GraphError` on invalid indices, mismatched vector lengths, negative capacities, or exceeded `lim`. *)
  val minCostFlow : GraphLimits.limits -> {
    nodeCount : int,
    arcs : mcf_arc vector,
    supply : IntInf.int vector,
    allowMaxFlow : bool
  } -> mcf_result

  (* `isFeasibleFlow spec` verifies exact capacity bounds and flow conservation at all non-terminal nodes.

     Raises: `GraphError.GraphError` on invalid indices or length mismatches. *)
  val isFeasibleFlow : {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id,
    arcFlows : IntInf.int vector
  } -> bool
end
```

#### `lib/graph/graph_match_int_sig.sml`

```sml
(* Exact arbitrary-precision (`IntInf.int`) assignment and perfect matching.

   Implements Goldberg-Kennedy cost-scaling push-relabel linear sum assignment
   and general-graph minimum-cost perfect matching.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/assignment.h`
   (`SimpleLinearSumAssignment`), `ortools/graph/linear_assignment.h`,
   `ortools/graph/perfect_matching.h` (`MinCostPerfectMatching`).

   See also: `GRAPH_CSR`, `GRAPH_MATCH`, `GRAPH_ERROR`, `GRAPH_LIMITS` *)
signature GRAPH_MATCH_INT =
sig
  (* Sparse directed bipartite assignment arc `(leftNode, rightNode, cost)`. *)
  type assign_arc = {
    left : int,        (* 0-based left-side node identifier. *)
    right : int,       (* 0-based right-side node identifier. *)
    cost : IntInf.int  (* Exact signed integer assignment cost. *)
  }

  (* Termination status of exact linear sum assignment. *)
  datatype assign_status =
      Optimal    (* Minimum-cost perfect bipartite assignment found. *)
    | Infeasible (* No perfect matching covers all nodes. *)

  (* Exact bipartite linear sum assignment result with dual price potentials. *)
  type assign_result = {
    status : assign_status,        (* `Optimal` or `Infeasible`. *)
    totalCost : IntInf.int,        (* Exact minimum total cost of matched arcs. *)
    rightOfLeft : int option vector, (* Matched right node per left node (`0..n-1`). *)
    matchedArcs : int list,        (* Matched arc indices sorted by left node. *)
    leftDuals : IntInf.int vector, (* Exact dual prices on left nodes. *)
    rightDuals : IntInf.int vector (* Exact dual prices on right nodes. *)
  }

  (* Undirected weighted edge for general minimum-cost perfect matching. *)
  type pm_edge = {
    u : int,           (* 0-based endpoint vertex. *)
    v : int,           (* 0-based distinct endpoint vertex. *)
    cost : IntInf.int  (* Exact signed integer edge cost. *)
  }

  (* General minimum-cost perfect matching result. *)
  type pm_result = {
    status : assign_status,        (* `Optimal` or `Infeasible` (including odd vertex count). *)
    totalCost : IntInf.int,        (* Exact minimum total cost of the perfect matching. *)
    mate : int option vector,      (* Partner vertex per node (`0..n-1`). *)
    matchedEdges : int list        (* Ascending matched edge indices. *)
  }

  (* `linearSumAssignment lim spec` solves sparse exact bipartite assignment via cost-scaling.

     Equivalents: OR-Tools `SimpleLinearSumAssignment::Solve` / `LinearSumAssignment`.

     Raises: `GraphError.GraphError` on invalid node counts, out-of-range endpoints, or exceeded `lim`. *)
  val linearSumAssignment : GraphLimits.limits -> {
    nodeCount : int,
    arcs : assign_arc vector
  } -> assign_result

  (* `minCostPerfectMatching lim spec` finds an exact minimum-cost perfect matching on a general graph.

     Equivalents: OR-Tools `MinCostPerfectMatching::Solve` (Blossom V-class exact solver).

     Raises: `GraphError.GraphError` on negative node count, self-loops, out-of-range endpoints, or exceeded `lim`. *)
  val minCostPerfectMatching : GraphLimits.limits -> {
    nodeCount : int,
    edges : pm_edge vector
  } -> pm_result
end
```

#### `lib/graph/exact/graph_exact_sig.sml`

```sml
(* Budget-guarded exact and metric-approximation combinatorial graph solvers.

   Covers maximum clique, chromatic coloring, exact and Christofides TSP,
   Held-Karp 1-tree lower bound, open Hamiltonian path, exact minimum vertex
   cover, and minimum feedback arc set.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/cliques.h`,
   `christofides.h`, `one_tree_lower_bound.h`, `hamiltonian_path.h`,
   `minimum_vertex_cover.h`; `NetworkX`. *)
signature GRAPH_EXACT =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Result of exact maximum clique (`maxClique`). *)
  type clique_result = {
    size : int,            (* Cardinality of the maximum clique found. *)
    nodes : node_id list   (* Sorted vertex identifiers forming the maximum clique. *)
  }

  (* Result of exact chromatic vertex coloring (`exactColoring`). *)
  type coloring_result = {
    numColors : int,       (* Exact chromatic number `chi(G)` for active vertices. *)
    colors : int vector    (* Optimal color index per vertex (`~1` if filtered out). *)
  }

  (* Result of exact minimum-cost Hamiltonian cycle (`exactTsp`). *)
  type tsp_result = {
    tour : node_id list,   (* Ordered Hamiltonian cycle of active vertices. *)
    edges : edge_id list,  (* Edge identifiers connecting consecutive tour vertices and closing the cycle. *)
    cost : real            (* Total weight of the tour. *)
  }

  (* Result of exact open Hamiltonian path (`exactHamiltonianPath`). *)
  type ham_path_result = {
    path : node_id list,   (* Ordered simple path visiting every active vertex once. *)
    edges : edge_id list,  (* Edge identifiers connecting consecutive vertices in `path`. *)
    cost : real            (* Total weight of `edges`. *)
  }

  (* Result of exact minimum vertex cover (`exactMinVertexCover`). *)
  type vertex_cover_result = {
    size : int,            (* Minimum cardinality of a vertex cover covering all active edges. *)
    nodes : node_id list   (* Sorted vertex identifiers in the minimum cover. *)
  }

  (* Result of Held-Karp Lagrangian 1-tree lower bound (`oneTreeLowerBound`). *)
  type one_tree_result = {
    lowerBound : real,         (* Proven lower bound on any symmetric TSP tour cost. *)
    potentials : real vector,  (* Subgradient node potentials `pi` achieving `lowerBound`. *)
    iterations : int           (* Subgradient ascent iterations executed. *)
  }

  (* Result of exact minimum feedback arc set (`exactMinFas`). *)
  type fas_result = {
    order : node_id list,         (* Topological ordering of active vertices after edge removal. *)
    removedEdges : edge_id list,  (* Sorted feedback edge identifiers whose removal makes `vw` acyclic. *)
    removedWeight : real          (* Total weight of `removedEdges`. *)
  }

  (* `maxClique lim vw` finds a maximum-cardinality clique via Tomita MCQ/MCS branch-and-bound.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val maxClique : GraphLimits.limits -> GraphCsr.view -> clique_result

  (* `exactColoring lim vw` computes an optimal vertex coloring via DSATUR B&B and `FdSolver`.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val exactColoring : GraphLimits.limits -> GraphCsr.view -> coloring_result

  (* `exactTsp lim vw` finds a minimum-weight Hamiltonian cycle via Held-Karp DP or subtour ILP.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on non-finite weights. *)
  val exactTsp : GraphLimits.limits -> GraphCsr.view -> tsp_result option

  (* `exactHamiltonianPath lim (vw, startOpt, endOpt)` finds an exact open Hamiltonian path.

     Equivalents: OR-Tools `HamiltonianPathSolver`.

     Raises: `GraphError.GraphError` on invalid endpoints, non-finite weights, or exceeded `#exactBudget lim`. *)
  val exactHamiltonianPath : GraphLimits.limits -> GraphCsr.view * node_id option * node_id option -> ham_path_result option

  (* `christofides lim {useMinMatching} (nodeCount, dist)` computes a metric TSP tour.

     Guarantees a 3/2 approximation on symmetric metric distances when `useMinMatching = true`.

     Equivalents: OR-Tools `ChristofidesPathSolver`.

     Raises: `GraphError.GraphError` on invalid dimensions, negative/non-finite distances, or exceeded `lim`. *)
  val christofides : GraphLimits.limits -> {useMinMatching : bool} -> int * (int * int -> real) -> {
    tour : node_id list,
    cost : real
  }

  (* `oneTreeLowerBound lim {maxIter} (nodeCount, dist)` computes the Held-Karp TSP lower bound.

     Equivalents: OR-Tools `ComputeOneTreeLowerBound`.

     Raises: `GraphError.GraphError` on invalid dimensions, non-finite distances, or exceeded `lim`. *)
  val oneTreeLowerBound : GraphLimits.limits -> {maxIter : int} -> int * (int * int -> real) -> one_tree_result

  (* `exactMinVertexCover lim vw` finds a minimum-cardinality vertex cover via kernelization and B&B.

     Equivalents: OR-Tools `MinimumVertexCover`.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val exactMinVertexCover : GraphLimits.limits -> GraphCsr.view -> vertex_cover_result

  (* `exactMinFas lim vw` computes a minimum-weight feedback arc set via cycle-cut ILP.

     Raises: `GraphError.GraphError` if `vw` has undirected edges, negative/non-finite weights, or exceeds `#exactBudget lim`. *)
  val exactMinFas : GraphLimits.limits -> GraphCsr.view -> fas_result
end
```

### Group C: Tier-A Portable `lib/collections` Utilities & `lib/math/opt` `PiecewiseLinear` (4 Files)

#### `lib/collections/fenwick_tree_sig.sml`

```sml
(* Tier-A portable 0-based Fenwick Tree (Binary Indexed Tree) supporting
   O(log n) point updates and prefix-sum queries over arbitrary commutative
   groups.

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/algorithms/binary_indexed_tree.h`
   (`BinaryIndexedTree`).

   See also: `SEGMENT_TREE`, `SPARSE_TABLE` *)
signature FENWICK_TREE =
sig
  (* Mutable 0-based Binary Indexed Tree storing elements of type `'a`. *)
  type 'a t

  (* `create {size, zero, add}` allocates a zero-initialized Fenwick tree of length `size`.

     Raises: `Size` if `size < 0`. *)
  val create : {size : int, zero : 'a, add : 'a * 'a -> 'a} -> 'a t

  (* `fromVector {zero, add} v` constructs a Fenwick tree initialized from `v` in O(n) time. *)
  val fromVector : {zero : 'a, add : 'a * 'a -> 'a} -> 'a vector -> 'a t

  (* `length tree` returns the number of elements in `tree`. *)
  val length : 'a t -> int

  (* `addAt (tree, idx, delta)` adds `delta` to index `idx` in O(log n) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val addAt : 'a t * int * 'a -> unit

  (* `prefixSum (tree, idx)` returns the sum of entries `0 .. idx` inclusive (or `zero` if `idx < 0`).

     Raises: `Subscript` if `idx >= length tree`. *)
  val prefixSum : 'a t * int -> 'a

  (* `rangeSum sub (tree, lo, hi)` returns the sum of entries `lo .. hi` inclusive using group subtraction `sub`.

     Returns `zero` when `lo > hi`.

     Raises: `Subscript` if `lo < 0` or `hi >= length tree` when `lo <= hi`. *)
  val rangeSum : ('a * 'a -> 'a) -> 'a t * int * int -> 'a
end
```

#### `lib/collections/segment_tree_sig.sml`

```sml
(* Tier-A portable generic associative-monoid Segment Tree supporting O(log n)
   point updates and arbitrary `[lo, hi]` range fold queries.

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/util/monoid_operation_tree.h`
   (`MonoidOperationTree`).

   See also: `FENWICK_TREE`, `SPARSE_TABLE` *)
signature SEGMENT_TREE =
sig
  (* Mutable 0-based segment tree maintaining monoid products over `'a`. *)
  type 'a t

  (* `create {size, identity, combine}` allocates a segment tree of length `size` filled with `identity`.

     Raises: `Size` if `size < 0`. *)
  val create : {size : int, identity : 'a, combine : 'a * 'a -> 'a} -> 'a t

  (* `fromVector {identity, combine} v` builds a segment tree from `v` in O(n) time. *)
  val fromVector : {identity : 'a, combine : 'a * 'a -> 'a} -> 'a vector -> 'a t

  (* `length tree` returns the number of leaf elements in `tree`. *)
  val length : 'a t -> int

  (* `sub (tree, idx)` returns the leaf value at index `idx` in O(1) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val sub : 'a t * int -> 'a

  (* `update (tree, idx, value)` sets index `idx` to `value` and recomputes ancestors in O(log n) time.

     Raises: `Subscript` if `idx < 0` or `idx >= length tree`. *)
  val update : 'a t * int * 'a -> unit

  (* `query (tree, lo, hi)` folds `combine` over `[lo, hi]` inclusive in O(log n) time (`identity` if `lo > hi`).

     Raises: `Subscript` if `lo < 0` or `hi >= length tree` when `lo <= hi`. *)
  val query : 'a t * int * int -> 'a

  (* `result tree` returns the root monoid fold over all elements in O(1) time. *)
  val result : 'a t -> 'a
end
```

#### `lib/collections/sparse_table_sig.sml`

```sml
(* Tier-A portable immutable Sparse Table for O(1) idempotent range queries.

   Preprocesses a static vector in O(n log n) time to answer minimum, maximum,
   GCD, or any associative idempotent range query in O(1).

   Area: Data structures, binary, and I/O

   Equivalents: Google OR-Tools v10.0 `ortools/util/range_minimum_query.h`
   (`RangeMinimumQuery`, `RangeMinimumIndexQuery`).

   See also: `SEGMENT_TREE`, `FENWICK_TREE` *)
signature SPARSE_TABLE =
sig
  (* Immutable sparse table for O(1) idempotent range queries over `'a`. *)
  type 'a t

  (* `build combine v` preprocesses vector `v` using associative idempotent `combine` in O(n log n). *)
  val build : ('a * 'a -> 'a) -> 'a vector -> 'a t

  (* `length tbl` returns the number of elements covered by `tbl`. *)
  val length : 'a t -> int

  (* `query (tbl, lo, hi)` evaluates `combine` over `[lo, hi]` inclusive in O(1) time.

     Raises: `Subscript` if `lo < 0`, `hi >= length tbl`, or `lo > hi`. *)
  val query : 'a t * int * int -> 'a

  (* `buildArgMin cmp v` builds a sparse table returning the leftmost index minimizing `v` under `cmp`. *)
  val buildArgMin : ('a * 'a -> order) -> 'a vector -> int t

  (* `buildArgMax cmp v` builds a sparse table returning the leftmost index maximizing `v` under `cmp`. *)
  val buildArgMax : ('a * 'a -> order) -> 'a vector -> int t
end
```

#### `lib/math/opt/piecewise_linear_sig.sml`

```sml
(* Immutable exact arbitrary-precision (`IntInf.int`) piecewise-linear functions.

   Represents disjoint closed affine integer segments with point/range
   evaluation, affine shifts/scaling, pointwise addition/subtraction, convexity
   checks, and automatic collinear segment merging.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/util/piecewise_linear_function.h`
   (`PiecewiseLinearFunction`, `PiecewiseSegment`).

   See also: `OPT_ERROR`, `OPT_MODEL`, `FD_DOMAIN` *)
signature PIECEWISE_LINEAR =
sig
  (* Single closed affine segment on `[startX, endX]` with value `startY + slope * (x - startX)`. *)
  type segment = {
    startX : IntInf.int, (* Inclusive left x-endpoint (`startX <= endX`). *)
    endX : IntInf.int,   (* Inclusive right x-endpoint. *)
    startY : IntInf.int, (* Exact function value at `startX`. *)
    slope : IntInf.int   (* Exact integer slope over `[startX, endX]`. *)
  }

  (* Immutable canonical piecewise-linear function with sorted merged segments. *)
  type t

  (* Empty piecewise-linear function defined nowhere. *)
  val empty : t

  (* `fromSegments segs` validates, sorts, and merges contiguous collinear segments into `t`.

     Raises: `OptError.Error` (`InvalidModel`) if any segment has `startX > endX` or overlapping segments disagree. *)
  val fromSegments : segment list -> t

  (* `fromPoints pts` builds a continuous piecewise-linear function from sorted `(x, y)` knots.

     Raises: `OptError.Error` (`InvalidModel`) if `x` values are not strictly increasing or any slope is non-integral. *)
  val fromPoints : (IntInf.int * IntInf.int) list -> t

  (* `segments f` returns the canonical sorted merged list of segments of `f`. *)
  val segments : t -> segment list

  (* `inDomain (f, x)` returns `true` iff `x` belongs to the domain of `f`. *)
  val inDomain : t * IntInf.int -> bool

  (* `eval (f, x)` evaluates `f(x)`, returning `SOME y` if `x` is in domain and `NONE` otherwise. *)
  val eval : t * IntInf.int -> IntInf.int option

  (* `rangeBounds (f, lo, hi)` returns `SOME {minY, maxY}` over `dom(f) intersect [lo, hi]`. *)
  val rangeBounds : t * IntInf.int * IntInf.int -> {minY : IntInf.int, maxY : IntInf.int} option

  (* `isConvex f` returns `true` iff `f` is contiguous with non-decreasing slopes. *)
  val isConvex : t -> bool

  (* `isNonDecreasing f` returns `true` iff `f(x1) <= f(x2)` for all `x1 <= x2` in domain. *)
  val isNonDecreasing : t -> bool

  (* `addConstantX (dx, f)` shifts the domain horizontally: `g(x) = f(x - dx)`. *)
  val addConstantX : IntInf.int * t -> t

  (* `addConstantY (dy, f)` shifts the range vertically: `g(x) = f(x) + dy`. *)
  val addConstantY : IntInf.int * t -> t

  (* `scaleY (c, f)` scales all segment values and slopes by exact integer `c`. *)
  val scaleY : IntInf.int * t -> t

  (* `add (f, g)` returns the pointwise sum `f + g` over the intersection of their domains. *)
  val add : t * t -> t

  (* `sub (f, g)` returns the pointwise difference `f - g` over the intersection of their domains. *)
  val sub : t * t -> t
end
```

### Group D: `lib/compat/ortools/base` Pillar 0 Compatibility Scaffold (2 Files)

#### `lib/compat/ortools/base/ortools_graph_sig.sml`

```sml
(* Shallow vendor-isolated Google OR-Tools v10.0 graph compatibility facade.

   Wraps `SimpleMaxFlow`, `SimpleMinCostFlow`, and `SimpleLinearSumAssignment`
   as pure immutable handle adapters delegating strictly to `lib/graph`.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/*`
   (`ortools.graph.python.{max_flow,min_cost_flow,linear_sum_assignment}`).

   See also: `GRAPH_FLOW_INT`, `GRAPH_MATCH_INT`, `GRAPH_EXACT` *)
signature ORTOOLS_GRAPH =
sig
  (* Immutable builder handle mirroring OR-Tools `SimpleMaxFlow`. *)
  type max_flow_model

  (* Immutable builder handle mirroring OR-Tools `SimpleMinCostFlow`. *)
  type min_cost_flow_model

  (* Immutable builder handle mirroring OR-Tools `SimpleLinearSumAssignment`. *)
  type assignment_model

  (* OR-Tools `SimpleMaxFlow::Status` classification. *)
  datatype max_flow_status =
      MaxFlowOptimal
    | MaxFlowPossibleOverflow
    | MaxFlowBadInput
    | MaxFlowBadResult

  (* OR-Tools `SimpleMinCostFlow::Status` classification. *)
  datatype mcf_status =
      McfNotSolved
    | McfOptimal
    | McfFeasible
    | McfInfeasible
    | McfUnbalanced
    | McfBadResult
    | McfBadCostRange

  (* OR-Tools `SimpleLinearSumAssignment::Status` classification. *)
  datatype assign_status =
      AssignOptimal
    | AssignInfeasible
    | AssignPossibleOverflow

  (* ---- SimpleMaxFlow ---- *)

  (* `emptyMaxFlow ()` creates an empty immutable `SimpleMaxFlow` model. *)
  val emptyMaxFlow : unit -> max_flow_model

  (* `addArcWithCapacity (tail, head, capacity) m` appends a directed arc and returns `(arcId, m')`. *)
  val addArcWithCapacity : int * int * IntInf.int -> max_flow_model -> int * max_flow_model

  (* `solveMaxFlow (source, sink) m` solves `m` via `GraphFlowInt.maxFlowPushRelabel`. *)
  val solveMaxFlow : int * int -> max_flow_model -> {
    status : max_flow_status,
    optimalFlow : IntInf.int,
    flows : IntInf.int vector,
    sourceSideMinCut : int list,
    sinkSideMinCut : int list
  }

  (* ---- SimpleMinCostFlow ---- *)

  (* `emptyMinCostFlow ()` creates an empty immutable `SimpleMinCostFlow` model. *)
  val emptyMinCostFlow : unit -> min_cost_flow_model

  (* `addArcWithCapacityAndUnitCost (tail, head, cap, cost) m` appends a costed arc to `m`. *)
  val addArcWithCapacityAndUnitCost : int * int * IntInf.int * IntInf.int -> min_cost_flow_model -> int * min_cost_flow_model

  (* `setNodeSupply (node, supply) m` sets net supply of `node` in `m`, returning a new model. *)
  val setNodeSupply : int * IntInf.int -> min_cost_flow_model -> min_cost_flow_model

  (* `solveMinCostFlow m` solves exact balanced min-cost flow via `GraphFlowInt.minCostFlow`. *)
  val solveMinCostFlow : min_cost_flow_model -> {
    status : mcf_status,
    optimalCost : IntInf.int,
    maximumFlow : IntInf.int,
    flows : IntInf.int vector
  }

  (* `solveMaxFlowWithMinCost m` routes maximum flow at minimum cost via `GraphFlowInt.minCostFlow`. *)
  val solveMaxFlowWithMinCost : min_cost_flow_model -> {
    status : mcf_status,
    optimalCost : IntInf.int,
    maximumFlow : IntInf.int,
    flows : IntInf.int vector
  }

  (* ---- SimpleLinearSumAssignment ---- *)

  (* `emptyLinearSumAssignment ()` creates an empty immutable `SimpleLinearSumAssignment` model. *)
  val emptyLinearSumAssignment : unit -> assignment_model

  (* `addAssignmentArc (left, right, cost) m` appends a bipartite assignment arc to `m`. *)
  val addAssignmentArc : int * int * IntInf.int -> assignment_model -> int * assignment_model

  (* `solveLinearSumAssignment m` solves exact assignment via `GraphMatchInt.linearSumAssignment`. *)
  val solveLinearSumAssignment : assignment_model -> {
    status : assign_status,
    optimalCost : IntInf.int,
    rightMate : int option vector
  }
end
```

#### `lib/compat/ortools/base/ortools_util_sig.sml`

```sml
(* Shallow vendor-isolated Google OR-Tools v10.0 utility compatibility facade.

   Wraps `Domain`, `PiecewiseLinearFunction`, and `AffineRelation` as pure
   immutable adapters delegating strictly to `lib/fd`, `lib/math/opt`, and
   `lib/collections`.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`,
   `ortools/util/piecewise_linear_function.h`, `ortools/util/affine_relation.h`,
   `ortools/util/range_minimum_query.h`.

   See also: `FD_DOMAIN`, `AFFINE_RELATION`, `PIECEWISE_LINEAR`, `SPARSE_TABLE` *)
signature ORTOOLS_UTIL =
sig
  (* Alias for `FdDomain.t` matching OR-Tools `Domain`. *)
  type domain = FdDomain.t

  (* Alias for `PiecewiseLinear.t` matching OR-Tools `PiecewiseLinearFunction`. *)
  type pwl = PiecewiseLinear.t

  (* Alias for `AffineRelation.t` matching OR-Tools `AffineRelation`. *)
  type affine_relation = AffineRelation.t

  (* `domainFromValues xs` builds a `domain` from an arbitrary list of integer values. *)
  val domainFromValues : IntInf.int list -> domain

  (* `domainFromFlatIntervals xs` builds a `domain` from flattened `[lo0, hi0, ...]` pairs. *)
  val domainFromFlatIntervals : IntInf.int list -> domain

  (* `domainFlattenedIntervals d` returns flattened `[lo0, hi0, ...]` pairs for bounded `d`. *)
  val domainFlattenedIntervals : domain -> IntInf.int list option

  (* `domainUnion (a, b)` computes `FdDomain.union (a, b)`. *)
  val domainUnion : domain * domain -> domain

  (* `domainIntersection (a, b)` computes `FdDomain.inter (a, b)`. *)
  val domainIntersection : domain * domain -> domain

  (* `domainComplement d` computes `FdDomain.complement d`. *)
  val domainComplement : domain -> domain

  (* `domainInverseMul (d, c)` computes `FdDomain.inverseMul (d, c)`. *)
  val domainInverseMul : domain * IntInf.int -> domain

  (* `pwlFromPoints pts` constructs a `PiecewiseLinearFunction` from `(x, y)` knots. *)
  val pwlFromPoints : (IntInf.int * IntInf.int) list -> pwl

  (* `pwlValue (f, x)` evaluates `PiecewiseLinear.eval (f, x)`. *)
  val pwlValue : pwl * IntInf.int -> IntInf.int option

  (* `pwlAdd (f, g)` sums two piecewise-linear functions over their shared domain. *)
  val pwlAdd : pwl * pwl -> pwl

  (* `affineEmpty` is `AffineRelation.empty`. *)
  val affineEmpty : affine_relation

  (* `affineTryAdd (x, y, coeff, offset) r` delegates to `AffineRelation.tryAdd`. *)
  val affineTryAdd : int * int * IntInf.int * IntInf.int -> affine_relation -> AffineRelation.try_result

  (* `affineGet (x, r)` delegates to `AffineRelation.get`. *)
  val affineGet : int * affine_relation -> AffineRelation.relation
end
```

---

## Outcome (Completed 2026-12-31)

All eight pillars (`P0`-`P7`) of the Google OR-Tools v10.0 mathematical and
operations-research roadmap are implemented, documented, and verified in pure
Standard ML '97 (zero `_prim`, zero C FFI, strict `lib/io` isolation in core
libraries, strict per-vendor isolation across `lib/compat/ortools/*`):

- **Layer 1 Foundations & In-Place Extensions (`P0`, `P1`, `P4`):**
  - Extracted pure zero-`bdd`/zero-`io` `lib/logic/sat` (`SatError`, `SatCore`,
    `SatPb`, `SatMax`, `SatProof`) and refactored `lib/logic/Sat` onto it.
  - Extended `lib/fd` (`FdDomain`, `AffineRelation`, 9 classical CP propagators),
    `lib/graph` & `lib/graph/exact` (`GraphFlowInt`, `GraphMatchInt`,
    `GraphPath`, `GraphExact`, refactoring `lib/math/comb/AlgNetwork` onto
    `GraphFlowInt`), Tier-A `lib/collections` (`FenwickTree`, `SegmentTree`,
    `SparseTable`), and `lib/math/opt` + `lib/math/opt/io` (`PiecewiseLinear`,
    Glop `PrimalSimplex`/`Sifting`/`solveWarmStart`/`decompose`, matrix-free
    `OptPdlp`, `.lp`/`.sol` codecs, `OptModel`/`OptMilp` indicators/SOS1/SOS2/
    multi-objectives/`applyEdits`/`warmHint`/callbacks/`solveWithBackend`,
    `OptIis`, and bounded `ProtoWire` `MPModelProto`/`ModelProto`/
    `ModelUpdateProto`/`SolveResultProto`/`IIS` codecs in `OptProto`).
- **New Pure-SML Layer 1 Libraries & I/O Boundaries (`P2`, `P3`, `P4`, `P5`, `P6`):**
  - `lib/math/cpsat` + `lib/math/cpsat/io`: immutable `CpModel`, independent
    `CpModelChecker`, `CpPresolve` (`GraphIso.canonicalNauty` symmetries &
    orbitopes + exact `postsolve`), warm-started LP cutting planes, explaining
    global/routing/scheduling/2D propagators (Hall/Regin `AllDifferent`,
    Compact-Table, `Automaton`, `Inverse`, `Circuit`, `Routes` w/ `GraphFlowInt`
    cuts, Vilim Theta-Lambda Tree `NoOverlap`, `Cumulative`, `NoOverlap2D`,
    `Reservoir`), single-threaded deterministic interleaved portfolio
    (Core-Guided OLL, LB-tree, LNS/RINS, Feasibility Pump, Violation-LS, UNSAT
    assumption cores), `Bop` 0-1 optimizer, complete `FlatZinc` 2.0 lexer/
    parser/flattener/checker, and `CpSatProto`/`CpSatIo`.
  - `lib/math/routing` + `lib/math/routing/io`: TSP/CVRP/VRPTW/PDPTW (LIFO/
    FIFO, disjunctions, driver breaks, soft & PWL cumul costs, 15 first-solution
    strategies, 15+ local-search neighborhoods, GLS/Tabu/SA/ILS), exact CP-SAT
    `RoutingSat` subsolver, independent `RoutingChecker`, TSPLIB/CVRPLIB/
    Solomon/Li-Lim/TSPTW/PDTSP/CARP codecs, and `RoutingProto`/`RoutingIo`.
  - `lib/math/combopt` + `lib/math/combopt/io`: unified 13-backend acyclic
    `OptDispatch` + immutable incremental warm-start sessions + network-flow LP
    detection, exact `IntInf` `Knapsack` (6 algorithms), weighted & capacitated
    `SetCover` (incl. Caprara-Fischetti-Toth Lagrangian dual & core pricing),
    Brandao-Pedroso Arc-Flow & 2D `BinPack`, JSSP/FJSSP/RCPSP/Course `Schedule`,
    `Qap`, benchmark codecs, and `CombOptProto`/`CombOptIo`.
- **Unified Vendor-Isolated Compatibility Facade & Verification (`P7`):**
  - Seven vertically sliced facades (`lib/compat/ortools/{base,lp,sat,flatzinc,
    mathopt,routing,combopt}`) unified under `lib/compat/ortools` (`OrTools`,
    mechanical 31-directory ledger `16 InScopeMath + 1 MappedExisting + 14
    ExcludedPlatform = 31`, 18 sub-structures).
  - 4-tier hybrid `bin/rune-external ortoolsconf` (`scripts/setup-ortools-oracle.sh`
    + 8 committed golden TSV suites under `tests/external/ortools/golden/`):
    **484/484 pass** live (`--oracle-check` across Tier 1 Python `ortools
    9.15.6755`, Tier 2 `Z3 4.8.12`/`CaDiCaL 2.1.2`/`SciPy 1.11.4`/`NetworkX
    2.8.8`/`SymPy 1.12`, Tier 3 built-in self-verifiers, Tier 4 offline golden
    fixtures) and **297/297 pass** offline (`--no-oracle`).
  - Zero regressions: `nagconf --only p7 --oracle-check` (**25/25 pass**),
    `magmaconf --only p8 --oracle-check` (**2/2 pass**).
  - 16 MiB fixed-heap bomb proof (`lib/math/@ortools-bomb-bound`: **6/6 pass**),
    deterministic `-O2 --count` benchmark suite (`lib/math/ortools-bench`:
    **8/8 pass** in 16 MiB fixed heap), REPL verification
    (`tests/repl/library_ortools.in`: exact match), six standalone `RuneOnly`
    examples under `examples/math/` (`cpsat_jobshop_rcpsp`, `pdlp_large_lp`,
    `vrptw_delivery_fleet`, `arcflow_bin_packing`, `set_cover_crew`,
    `flatzinc_minizinc_cli`), `make docs` + `make check-docs` +
    `make check-docs-generated` + `bin/rune-test components` (**0 problems**),
    and `bin/rune-test` milestone gate (**122/122 + 7/7 pass**, 0 failures;
    MLton/Poly/ML host matrix deferred to CI per user instruction).

