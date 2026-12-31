# Pillar 6 Roadmap: Combinatorial Operations Research -- Multidim Knapsack, Set Cover, Bin Packing, Scheduling & QAP (`lib/math/combopt`, `lib/math/combopt/io` & `lib/compat/ortools/combopt`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P6`). Completes Rune's
high-level combinatorial operations research library **`lib/math/combopt`**
(begun in `P4` with `OptDispatch`) and creates its I/O + Protobuf sub-library
**`lib/math/combopt/io`**, delivering full Google OR-Tools v10.0 parity for
**`ortools/algorithms`** (Multi-Dimensional Exact Integer Knapsack),
**`ortools/set_cover`** (Weighted & Capacitated Set Cover incl.
Caprara-Fischetti-Toth Lagrangian dual heuristic), **`ortools/packing`**
(Brandao-Pedroso Arc-Flow Vector Bin Packing & 2D Orthogonal Bin Packing),
**`ortools/scheduling`** (Job-Shop / Flexible JSSP, RCPSP, Course Scheduling),
and **`ortools/util/qap_reader`** (QAPLIB Quadratic Assignment), paired with
vendor-isolated **`lib/compat/ortools/combopt`**.

Depends on: **Pillar 1** (`OptLp`), **Pillar 3** (`CpSolver` scheduling & 2D
packing), and **Pillar 4** (`CombOptError`, `CombOptLimits`, `OptDispatch`).

---

## OR-Tools v10.0 Module Coverage Ledger (`5` Domain Areas)

| OR-Tools Module | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/combopt` + `combopt/io`) | `lib/compat/ortools/combopt` | Primary Oracles |
|---|---|---|---|---|
| `ortools/algorithms/knapsack_solver` | Exact `IntInf` 1D & Multi-Dimensional 0-1 Knapsack with all **6** native algorithms: Brute Force (`<= 30`), 64-Item specialized B&B, Dynamic Programming, Divide-and-Conquer linear-space DP, Multi-D Branch-and-Bound (LP/surrogate bounds), and CP-SAT/MILP backend + trivial capacity reduction | `Knapsack` (in `lib/math/combopt`, unifying with `OptOr.knapsack01`/`Bounded`) | `OrToolsKnapsack` | Python `ortools.algorithms.python.knapsack_solver`, `SciPy` HiGHS, `CpSolver` |
| `ortools/set_cover` (`set_cover_model`, `set_cover_heuristics`, `set_cover_cft`, `set_cover_mip`, `set_cover_submodel`, `capacity_model`, `set_cover_reader`, `set_cover.proto`, `capacity.proto`) | Weighted & Capacitated Set Cover: Trivial, Random, Greedy, Lazy Element Degree, Element-Degree-Scaled Greedy, Steepest Search, Guided Local Search, Guided Tabu Search, **Caprara-Fischetti-Toth (CFT)** Lagrangian dual & pricing heuristic, Submodel/Core decomposition, exact MILP/CP-SAT; **Beasley OR-Library** & **Rail** parsers + `SetCoverProto` codec | `SetCover` + `CombOptCodec` + `CombOptProto`/`CombOptIo` | `OrToolsSetCover` | Python `ortools.set_cover`, `OptMilp`/`CpSolver`, Beasley OR-Library golden optima |
| `ortools/packing` (`arc_flow_builder`, `arc_flow_solver`, `binpacking_2d_parser`, `vector_bin_packing_parser`, `vector_bin_packing.proto`, `multiple_dimensions_bin_packing.proto`) | **Brandao-Pedroso Arc-Flow** graph construction (with step-compression & symmetry breaking) and exact MILP/CP-SAT solver for 1D & Multi-Dimensional Vector Bin Packing (item copies, optional copies w/ missing penalties, max copies per bin, bin cost); **2D Orthogonal Bin Packing** over CP-SAT `NoOverlap2D`; VBP & 2D-BP text & Protobuf codecs | `BinPack` + `CombOptCodec` + `CombOptProto`/`CombOptIo` | `OrToolsPacking` | Python `ortools` CP-SAT/MIP reference models, feasibility & objective self-verifiers |
| `ortools/scheduling` (`jobshop_scheduling`, `rcpsp` incl. `psplib`/`patterson`/`progen_max`, `course_scheduling`) | **Job-Shop & Flexible Job-Shop Scheduling (JSSP/FJSSP)** over CP-SAT `NoOverlap`/optional intervals; **RCPSP** (single- & multi-mode, renewable & non-renewable resources, precedence lags) over CP-SAT `Cumulative`; **Course Scheduling** (rooms, teachers, students, time slots); Taillard/JSSP, **PSPLIB**, **Patterson**, **ProGenMax** parsers & Protobuf codecs | `Schedule` + `CombOptCodec` + `CombOptProto`/`CombOptIo` | `OrToolsScheduling` | Python `ortools.scheduling.python.rcpsp` + CP-SAT, Taillard & PSPLIB golden bounds |
| `ortools/util/qap_reader` | **QAPLIB** Quadratic Assignment Problem parser & exact CP-SAT / MILP (Kaufman-Broeckx / Adams-Johnson linearization) + 2-opt/Tabu heuristic solver | `Qap` + `CombOptCodec` | `OrToolsQap` | QAPLIB published exact optima (`nug12`, `chr12a`, `had12`, `esc16a`), self-verifier |

---

## Acyclic `library.build` Blueprint

```text
lib/math/combopt/library.build (completed, ZERO lib/io, ZERO lib/compress, ZERO compat/*):
  requires collections random rational fd graph graph/exact math/opt math/cpsat pretty pretty/repl end
  exports (signature COMBOPT_ERROR, structure CombOptError,
           signature COMBOPT_LIMITS, structure CombOptLimits,
           signature OPT_DISPATCH, structure OptDispatch,
           signature KNAPSACK, structure Knapsack,
           signature SET_COVER, structure SetCover,
           signature BIN_PACK, structure BinPack,
           signature SCHEDULE, structure Schedule,
           signature QAP, structure Qap,
           signature COMBOPT_CODEC, structure CombOptCodec,
           signature COMBOPT_PRETTY, structure CombOptPretty,
           signature COMBOPT_REPL, structure CombOptRepl)

lib/math/combopt/io/library.build (NEW, I/O & Protobuf boundary):
  requires collections io compress protobuf math/combopt end
  exports (signature COMBOPT_PROTO, structure CombOptProto,
           signature COMBOPT_IO, structure CombOptIo)

lib/compat/ortools/combopt/library.build (NEW, strictly vendor-isolated):
  requires collections random math/opt math/cpsat math/combopt math/combopt/io end
  exports (signature ORTOOLS_KNAPSACK, structure OrToolsKnapsack,
           signature ORTOOLS_SET_COVER, structure OrToolsSetCover,
           signature ORTOOLS_PACKING, structure OrToolsPacking,
           signature ORTOOLS_SCHEDULING, structure OrToolsScheduling,
           signature ORTOOLS_QAP, structure OrToolsQap)
```

---

## Algorithmic Specifications by Subsystem

### 1. Multi-Dimensional Exact Integer Knapsack (`Knapsack`)
- Arbitrary-precision `IntInf.int` profits, $d$-dimensional non-negative
  weights, and capacities, plus trivial capacity/item reduction (dropping
  unbounded-capacity constraints and items exceeding any capacity).
- **All 6 OR-Tools Native Solvers:**
  1. `BruteForce` (exact subset enumeration for $n \le 30$, 1D),
  2. `BranchAndBound64` (fast specialized 1D B&B with Dantzig fractional LP
     upper bound & profit/weight density sorting),
  3. `DynamicProgramming` (exact 1D $O(n C)$ table DP with item reconstruction),
  4. `DivideAndConquer` (exact 1D linear-space $O(C + n)$ Hirschberg-style DP
     supporting much larger capacities cleanly under 16 MiB heaps!),
  5. `MultiDimBranchAndBound` (exact $d$-dimensional B&B with best-single-
     constraint & surrogate/LP relaxation upper bounds),
  6. `CpSat` / `Milp` (dispatches directly to `CpSolver` / `OptMilp` for large
     multi-dimensional instances).
- Deduplication note: `OptOr.knapsack01` continues working for real-valued NAG
  `H` problems while `Knapsack` provides the exact arbitrary-precision
  multi-dimensional engine.

### 2. Weighted & Capacitated Set Cover (`SetCover`, `ortools/set_cover`)
- **Immutable `SetCover.model`:** Sparse subset-to-element CSR/CSC incidence
  model supporting both unit-cost (`isUnicost`) and positive real/exact weighted
  subsets, plus optional **Capacitated Set Cover** (`capacity.proto`: per-
  subset demand capacity bounds).
- **Complete OR-Tools Heuristic & Exact Suite:**
  - Constructive: `Trivial`, `Random` (explicit `Random.gen`), `Greedy`
    (cost-per-newly-covered-element), `LazyElementDegree` (lazy priority queue),
    `ElementDegreeScaledGreedy` (weighting elements by inverse frequency).
  - Local Search & Metaheuristics: `SteepestSearch`, `GuidedLocalSearch`,
    `GuidedTabuSearch`, and redundant-subset removal (`pruneRedundant`).
  - **Caprara-Fischetti-Toth (`Cft`, `set_cover_cft`):** Lagrangian dual
    subgradient ascent computing strong proven lower bounds $L(\lambda)$,
    Lagrangian reduced-cost column pricing & fixing (core/submodel extraction),
    and primal greedy reconstruction — OR-Tools' flagship industrial set-cover
    algorithm!
  - **Exact:** `ExactMilp` (`OptMilp`) and `ExactCpSat` (`CpSolver`) +
    submodel core solving (`solveSubmodel`).
- **Codecs:** Pure string parsers in `CombOptCodec` for **Beasley OR-Library**
  (`scp41`, `scp51`, ...) and Italian Railway (**Rail**) formats, plus
  `SetCoverProto` / `SetCoverSolutionResponse` in `CombOptProto`.

### 3. Vector & 2D Orthogonal Bin Packing (`BinPack`, `ortools/packing`)
- **Brandao-Pedroso Arc-Flow Vector Bin Packing (`arc_flow_builder`, `arc_flow_solver`):**
  - Given $d$-dimensional bin capacities $C \in \mathbb{Z}_{\ge 0}^d$ and item
    types (resource usage vector, required copies, optional copies w/ missing
    penalty, max copies per bin, per-bin cost), constructs the compressed
    directed acyclic **Arc-Flow graph** (using DP reachability states, step
    compression / lifting, and symmetry-breaking item ordering so the graph
    stays compact!).
  - Formulates the flow-conservation MIP/CP-SAT model over the Arc-Flow DAG
    (dispatched via `OptDispatch` to `OptMilp` or `CpSolver`) and decomposes
    the optimal integer flow into explicit packed bin assignments!
- **2D Orthogonal Bin Packing (`MultipleDimensionsBinPacking`):**
  - Packs 2D rectangles (with optional 90-degree rotation and item demand) into
    minimum bins via CP-SAT `NoOverlap2D` + optional intervals + symmetry
    breaking.
- **Codecs:** Pure string parsers for VBP & 2D-BP benchmark formats +
  `VectorBinPackingProblem` / `VectorBinPackingSolution` /
  `MultipleDimensionsBinPackingProblem` Protobuf codecs in `CombOptProto`.

### 4. Scheduling (`Schedule`) & Quadratic Assignment (`Qap`)
- **Job-Shop & Flexible Job-Shop Scheduling (`Schedule.solveJobShop`):**
  - Models jobs, ordered tasks, alternative machines (optional intervals for
    FJSSP), setup/transition times, due-date earliness/tardiness penalties,
    and makespan objective directly in `CpModel` (`NoOverlap` + precedences).
  - Parses Taillard / OR-Library JSSP and Brandimarte FJSSP benchmark formats
    + `JsspInputProblem` Protobuf codec.
- **RCPSP (`Schedule.solveRcpsp`):**
  - Single-mode and multi-mode Resource-Constrained Project Scheduling with
    renewable and non-renewable resources, generalized precedence lags
    (start-to-start, finish-to-start), and makespan/cost objectives directly in
    `CpModel` (`Cumulative` + `Linear` + optional mode literals).
  - Parses **PSPLIB** (`.sm`, `.mm`), **Patterson**, and **ProGenMax**
    benchmark formats + `RcpspProblem` Protobuf codec.
- **Course Scheduling (`Schedule.solveCourse`):**
  - Assigns courses/sections to teachers, rooms (with capacity & conflict
    disjunctions), student enrollments, and time slots over `CpModel`, plus
    `CourseSchedulingModel` Protobuf codec.
- **Quadratic Assignment (`Qap`):**
  - Parses **QAPLIB** (`.dat`) instances (`CombOptCodec.parseQap`) and solves
    via exact CP-SAT/MILP (Kaufman-Broeckx / RLT-1 linearization for small $n$)
    plus deterministic Robust Tabu Search / 2-opt heuristic for larger $n$.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p6 --oracle-check`):**
  - **Tier 1 (Python `ortools`):** Cross-check `Knapsack` (all 6 solvers vs
    `ortools.algorithms.python.knapsack_solver`), `SetCover` (Greedy/GLS/CFT/
    exact vs `ortools.set_cover`), `BinPack` Arc-Flow & 2D-BP, and `Schedule`
    JSSP/RCPSP/Course Scheduling against Python `ortools` CP-SAT & RCPSP!
  - **Tier 2 (`SciPy` HiGHS & `Z3`):** Independent exact IP optima on
    knapsack, set cover, arc-flow bin packing, and small QAP.
  - **Tier 3 (Independent Feasibility & Bound Verifiers):** Verify every packed
    bin respects all $d$ capacities and item copy counts; every set cover covers
    100% of elements (and satisfies `cost >= cftLowerBound`); every JSSP/RCPSP
    schedule satisfies every precedence and every resource profile at every time
    point; every QAP permutation recomputes its exact quadratic cost.
  - **Tier 4 (Committed Golden Suites):** Beasley `scp41`/`scpe1`, Taillard
    `ft06`/`ft10`/`la01`, PSPLIB `j30` subsets, Falkenauer / VBP benchmarks,
    and QAPLIB `nug12`/`had12`/`chr12a`.
- **16 MiB Fixed-Heap Bombs:** Huge-capacity knapsack DP guarded by
  `CombOptLimits.strict` (routing cleanly to `DivideAndConquer` or
  `LimitExceeded`), infeasible uncovered-element Set Cover, explosive multi-D
  Arc-Flow state spaces capped pre-allocation by `maxArcFlowStates`, and
  cyclic RCPSP precedence graphs rejected cleanly without OOM.

---

## Milestone DAG (`P6.M0`-`P6.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P6.M0** | Draft and verify verbatim `*_sig.sml` headers for `Knapsack`, `SetCover`, `BinPack`, `Schedule`, `Qap`, `CombOptCodec`, `lib/math/combopt/io`, and `lib/compat/ortools/combopt` with `rune --typecheck-only` & `runedoc --lint` | `P4.M6` |
| **P6.M1** | Implement `Knapsack` (all 6 OR-Tools exact 1D/multi-D `IntInf` algorithms + capacity reduction) and `Qap` (QAPLIB parser + exact CP-SAT/MILP & Robust Tabu Search) | `P6.M0` |
| **P6.M2** | Implement `SetCover` (weighted & capacitated, all greedy/steepest/GLS/Tabu heuristics, Caprara-Fischetti-Toth Lagrangian dual + core pricing, exact MILP/CP-SAT, Beasley & Rail parsers) | `P6.M0` |
| **P6.M3** | Implement `BinPack` (Brandao-Pedroso Arc-Flow DAG builder + compression + exact MILP/CP-SAT solver; 2D orthogonal bin packing over CP-SAT `NoOverlap2D`; VBP & 2D-BP parsers) | `P6.M0` |
| **P6.M4** | Implement `Schedule` (JSSP/FJSSP, single/multi-mode RCPSP w/ PSPLIB/Patterson/ProGenMax parsers, Course Scheduling over CP-SAT) | `P6.M0` |
| **P6.M5** | Implement `CombOptPretty`, `CombOptRepl`, `CombOptProto` & `CombOptIo` (`lib/math/combopt/io` over `ProtoWire`), and `lib/compat/ortools/combopt` | `P6.M1`-`P6.M4` |
| **P6.M6** | Add Pillar 6 Knapsack/SetCover/BinPack/JSSP/RCPSP/QAP suites to `ortoolsconf --only p6`, QuickCheck `props.sml`, and 16 MiB bomb proofs | `P6.M5` |
| **P6.M7** | Pillar 6 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), and `ortoolsconf --only p6 --oracle-check` | `P6.M6` |
