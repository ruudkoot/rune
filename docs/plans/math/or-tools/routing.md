# Pillar 5 Roadmap: Vehicle Routing & Local Search Metaheuristics (`lib/math/routing`, `lib/math/routing/io` & `lib/compat/ortools/routing`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P5`). Creates Rune's pure-SML
industrial Vehicle Routing library **`lib/math/routing`** and its I/O +
Protobuf sub-library **`lib/math/routing/io`**, delivering full Google OR-Tools
v10.0 **`ortools/routing`** parity: multi-depot and heterogeneous-fleet
TSP/CVRP/VRPTW/PDPTW, cumulative dimensions (capacity, time windows, slack,
soft bounds, span/global-span costs), pickup-and-delivery pairs (LIFO/FIFO,
same-vehicle, precedence), optional-visit disjunctions with drop penalties,
driver breaks & vehicle resource groups, exact LP/Fourier route scheduling,
all **16 First-Solution Strategies**, all **25+ Local Search Neighborhood
Operators**, **Greedy Descent / Guided Local Search (GLS) / Simulated Annealing
(SA) / Tabu Search / Iterated Local Search (ILS)**, the CP-SAT routing
subsolver, and all standard routing benchmark codecs (**TSPLIB**, **CVRPLIB**,
**Solomon**, **Li-Lim**, **CARP**, **PDTSP**, **TSPTW**), paired with
vendor-isolated **`lib/compat/ortools/routing`**.

Depends on: **Pillar 0** (`lib/graph`, `lib/graph/exact` Christofides/1-Tree,
`lib/fd`), **Pillar 1** (`OptLp` for `lp_scheduling`), and **Pillar 3**
(`CpSolver` for `routing/sat` subsolver).

---

## OR-Tools v10.0 Module Coverage Ledger (`ortools/routing`)

| OR-Tools Module (`ortools/routing/`) | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/routing` + `routing/io`) | `lib/compat/ortools/routing` | Primary Oracles |
|---|---|---|---|---|
| `index_manager`, `routing`, `constraints`, `breaks`, `path_state`, `types` | `RoutingIndexManager` (node <-> internal index mapping, multi-depot start/end arrays), immutable `RoutingModel.t`, arc/transit evaluators, vehicle fixed/span/global-span costs, cumulative dimensions (capacity, time windows, slack, soft lower/upper bounds, piecewise-linear costs), pickup & delivery pairs (same-vehicle, precedence, LIFO/FIFO), disjunctions (penalties & max cardinality), driver breaks & intervals, vehicle resource groups, vehicle compatibility masks | `RoutingError`, `RoutingLimits`, `RoutingIndex`, `RoutingModel`, `RoutingChecker` | `OrToolsRoutingIndex`, `OrToolsRoutingModel` | Python `ortools.constraint_solver` / `routing`, `RoutingChecker` |
| `lp_scheduling`, `fourier_solver`, `filters`, `filter_committables` | Exact minimum-span / time-window route scheduling via **Fourier-Motzkin / shortest-path Bellman-Ford / piecewise-linear DP** (`fourier_solver`) and **LP scheduling** (`lp_scheduling` over `OptLp`); incremental $O(1)$/amortized feasibility & cost delta filters | `RoutingSched`, `RoutingFilter` | `OrToolsRoutingModel` | Python `ortools` routing (VRPTW/breaks/soft bounds), `OptLp` exact route check |
| `search`, `decision_builders`, `enums.proto`, `heuristic_parameters.proto` | All **16 First-Solution Strategies**: `PathCheapestArc`, `PathMostConstrainedArc`, `EvaluatorStrategy`, `Savings`, `ParallelSavings`, `Sweep`, `Christofides` (bridging `GraphExact.christofides`), `AllUnperformed`, `BestInsertion`, `ParallelCheapestInsertion`, `SequentialCheapestInsertion`, `LocalCheapestInsertion`, `LocalCheapestCostInsertion`, `GlobalCheapestArc`, `LocalCheapestArc`, `FirstUnboundMinValue`, `Automatic` | `RoutingFirstSol` | `OrToolsRoutingSearch` | Python `ortools` routing first-solution strategies, `RoutingChecker` |
| `neighborhoods`, `insertion_lns`, `ils`, `ils.proto`, `parameters.proto`, `sat` | All **25+ Local Search Neighborhood Operators** (inter-route, intra-route, pickup-delivery, inactive/disjunction, LNS); metaheuristics: **Greedy Descent**, **Guided Local Search (GLS)**, **Simulated Annealing**, **Tabu Search**, **Iterated Local Search (ILS)** (`ils.proto` ruin-and-recreate); CP-SAT routing subsolver (`routing/sat`) | `RoutingLocalSearch`, `RoutingIls`, `RoutingSat`, `RoutingSolver` | `OrToolsRoutingSearch`, `OrToolsRoutingParams` | Python `ortools` routing (GLS/SA/Tabu/ILS), `GraphExact.exactTsp`, TSPLIB/CVRPLIB/Solomon/Li-Lim best-known bounds |
| `parsers/*` (`tsplib`, `tsptw`, `solomon`, `lilim`, `cvrptw_lib`, `pdtsp`, `carp`, `nearp`, `dow`, `solution_serializer`) | Pure string codecs for TSPLIB, TSPTW, Solomon VRPTW, Li-Lim PDPTW, CVRPLIB, PDTSP, CARP, NEARP, Downeau, and solution serialization; `RoutingSearchParameters` Protobuf codec | `RoutingCodec` (pure strings in `lib/math/routing`) + `RoutingIo` & `RoutingProto` (`lib/math/routing/io`) | `OrToolsRoutingParsers` | Round-trip parser tests, published TSPLIB/CVRPLIB/Solomon/Li-Lim fixtures |

---

## Acyclic `library.build` Blueprint

```text
lib/math/routing/library.build (NEW, ZERO lib/io, ZERO lib/compress, ZERO compat/*):
  requires collections random fd graph graph/exact math/opt math/cpsat pretty pretty/repl end
  exports (signature ROUTING_ERROR, structure RoutingError,
           signature ROUTING_LIMITS, structure RoutingLimits,
           signature ROUTING_INDEX, structure RoutingIndex,
           signature ROUTING_MODEL, structure RoutingModel,
           signature ROUTING_CHECKER, structure RoutingChecker,
           signature ROUTING_SOLVER, structure RoutingSolver,
           signature ROUTING_CODEC, structure RoutingCodec,
           signature ROUTING_PRETTY, structure RoutingPretty,
           signature ROUTING_REPL, structure RoutingRepl)

lib/math/routing/io/library.build (NEW, I/O & Protobuf boundary):
  requires collections io compress protobuf math/routing end
  exports (signature ROUTING_PROTO, structure RoutingProto,
           signature ROUTING_IO, structure RoutingIo)

lib/compat/ortools/routing/library.build (NEW, strictly vendor-isolated):
  requires collections random math/routing math/routing/io end
  exports (signature ORTOOLS_ROUTING, structure OrToolsRouting)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D5`):**
   - `RoutingError.Error` (`InvalidConfig`, `InvalidModel`, `InvalidNode`,
     `InvalidVehicle`, `InvalidDimension`, `InvalidRoute`, `CodecError`,
     `LimitExceeded`), `Area: Numerical computing and statistics`.
   - `RoutingLimits.t` (`maxNodes`, `maxVehicles`, `maxDimensions`,
     `maxDisjunctions`, `maxLsSteps`, `maxSolutions`, `maxIlsIters`,
     `maxBytes : IntInf.int`) with `default`, `strict`, `unlimited`, `validate`.
   - Termination outcomes (`Optimal`, `Success`, `PartialLocalOptNotReached`,
     `Fail`, `FailLimit`, `Invalid`, `Infeasible`) mirror `RoutingSearchStatus`
     as an algebraic datatype -- never exceptions.
2. **100% Immutable `RoutingModel.t` + Fast Internal Path State:**
   - Public model construction (`RoutingModel.empty |> setArcCostEvaluator |>
     addDimension |> addPickupAndDelivery |> addDisjunction |> setBreaks |>
     setVehicleFixedCost`) is 100% immutable with zero `ref`s, using exact
     `IntInf.int` costs, capacities, times, and penalties.
   - Inside `RoutingSolver.solve`, an internal flat-array doubly-linked
     `PathState` (`next`, `prev`, `vehicleOf`, prefix/suffix cumulative
     envelopes, incremental delta caches) achieves $O(1)$ move feasibility
     evaluation and rollback without mutating any public value!
3. **100% Deterministic Local Search & Metaheuristics (`D5`):**
   - Simulated Annealing, Tabu Search, ILS ruin-and-recreate, and LNS
     operators take an explicit `Random.gen` seed and deterministic
     step/solution/LNS-iteration limits, guaranteeing byte-identical routes on
     repeated runs.
4. **Independent `RoutingChecker`:** Every returned `solution` can be verified
   independently from scratch against the original immutable `RoutingModel.t`
   (visiting/disjunction rules, vehicle compatibility, exact cumulative
   dimension bounds/slack/soft penalties, pickup-delivery ordering/LIFO/FIFO,
   break windows, and exact total objective recomputation).

---

## Algorithmic Specifications by Subsystem

### 1. Cumulative Dimensions, Breaks & Route Scheduling (`RoutingSched`, `RoutingFilter`)
- **Cumulative Dimension Envelopes:** Tracks per-node `(cumulMin, cumulMax,
  slackMax)`, vehicle capacity, start/end cumul ranges, soft lower/upper bound
  linear penalties (`PiecewiseLinear`!), span upper bounds, span cost
  coefficients, and global span cost coefficients (`max_v end_v - min_v start_v`).
- **Exact Route Scheduling (`RoutingSched`):**
  - **Fast Route-Level Piecewise-Linear / Bellman-Ford / Fourier Solver (`fourier_solver`):**
    Computes exact minimum-cost feasible arrival/departure schedules along a
    single route in $O(k)$-$O(k \log k)$ time under time windows, waiting slack,
    soft bounds, and driver break intervals!
  - **LP Route Scheduler (`lp_scheduling`):** Formulates multi-vehicle coupled
    global-span and depot-resource-group scheduling subproblems as sparse LPs
    solved via `OptLp` (warm-started).
- **Incremental Feasibility & Cost Filters (`RoutingFilter`):**
  Evaluates candidate neighborhood moves in amortized $O(1)$ using precomputed
  subpath forward/backward resource concatenations (Vidal-style segment
  summaries for capacity & time-window feasibility!) before committing a move.

### 2. All 16 First-Solution Strategies (`RoutingFirstSol`)
- **Path Addition:** `PathCheapestArc`, `PathMostConstrainedArc`,
  `EvaluatorStrategy`, Clarke-Wright `Savings` & `ParallelSavings`, Wren-
  Holliday polar `Sweep`, and `Christofides` (bridging `GraphExact.christofides`
  + splitting into capacity-feasible vehicle routes).
- **Path Insertion:** `AllUnperformed`, `BestInsertion` (global model cost),
  `ParallelCheapestInsertion`, `SequentialCheapestInsertion`,
  `LocalCheapestInsertion` (farthest-first), `LocalCheapestCostInsertion`.
- **Variable-Based & Auto:** `GlobalCheapestArc`, `LocalCheapestArc`,
  `FirstUnboundMinValue`, and `Automatic` (model-structure heuristic selector).

### 3. All 25+ Local Search Operators & Metaheuristics (`RoutingLocalSearch`, `RoutingIls`, `RoutingSat`)
- **Inter-Route Operators:** `Relocate`, `RelocatePair` (pickup & delivery),
  `LightRelocatePair`, `RelocateNeighbors`, `RelocateSubtrip`, `Exchange`,
  `ExchangePair`, `ExchangeSubtrip`, `Cross` (2-opt* between two routes),
  `RelocateExpensiveChain`.
- **Intra-Route Operators:** `TwoOpt`, `OrOpt` (subchains of length 1, 2, 3),
  `LinKernighan` (variable-depth 2-opt/3-opt gain chains), `TspOpt` (exact
  Held-Karp DP on sliding subchains via `GraphExact.exactHamiltonianPath`!).
- **Inactive/Disjunction Operators:** `MakeActive`, `RelocateAndMakeActive`,
  `MakeInactive`, `MakeChainInactive`, `SwapActive`, `SwapActiveChain`,
  `ExtendedSwapActive`.
- **Large Neighborhood Search Operators:** `PathLns`, `FullPathLns`,
  `InactiveLns`, `InsertionLns` (`insertion_lns`), and `GlobalCheapestInsertionLns`.
- **Metaheuristics:**
  - **Greedy Descent** (first-improving / best-improving until local optimum).
  - **Guided Local Search (`GLS`)**: penalizes high-utility arcs (`cost / (1 + pen)`)
    on local minima to escape basins (OR-Tools' default industrial VRP engine).
  - **Simulated Annealing (`SA`)** and **Tabu Search** (arc-attribute & node-
    variable tabu tenures with aspiration criteria).
  - **Iterated Local Search (`ILS`, `ortools/routing/ils.proto`)**: ruin-and-
    recreate perturbation (SISRs string removal, random/related/worst removal +
    blink/regret insertion), local-search intensification, and simulated-
    annealing / threshold acceptance criteria.
- **CP-SAT Routing Subsolver (`RoutingSat`):**
  Translates small/medium routing models (or fixed-fleet subproblems) directly
  into CP-SAT's `Routes` + `Linear` + `Cumulative`/`NoOverlap` constraints to
  prove global optimality on exact benchmarks!

### 4. Benchmark Parsers & Protobuf Codecs (`RoutingCodec`, `RoutingIo`, `RoutingProto`)
- Pure string parsers in `RoutingCodec`: **TSPLIB** (all `EDGE_WEIGHT_TYPE`s:
  `EUC_2D`, `CEIL_2D`, `GEO`, `ATT`, `EXPLICIT` full/upper/lower matrices),
  **CVRPLIB** (capacitated VRP), **Solomon** (VRPTW), **Li-Lim** (PDPTW),
  **TSPTW**, **PDTSP**, **CARP** (Capacitated Arc Routing), and canonical
  solution serializer (`Route #k: ... / Cost ...`).
- `RoutingProto` in `lib/math/routing/io`: bounded `ProtoWire` encoder/decoder
  for `RoutingSearchParameters` & `IteratedLocalSearchParameters`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p5 --oracle-check`):**
  - **Tier 1 (Python `ortools` Routing):** Differential comparison on TSP,
    CVRP, multi-depot VRP, VRPTW, PDPTW, disjunction drop-penalties, driver
    breaks, vehicle fixed/span costs, and soft time-window penalties — verifying
    feasibility, exact cost calculation agreement, and solution quality within
    tight gap tolerances against Python `ortools` (and exact equality via
    `RoutingSat` / `GraphExact.exactTsp` on small/medium instances!).
  - **Tier 2 (`GraphExact.exactTsp` & `OptMilp`):** Exact optimality proofs on
    small TSP/CVRP/VRPTW instances (`n <= 15`).
  - **Tier 3 (`RoutingChecker`):** Independent verification of 100% of routes
    across all 16 first-solution strategies, all 25+ local-search operators,
    and all 5 metaheuristics.
  - **Tier 4 (Committed Golden Fixtures):** TSPLIB (`berlin52`, `eil51`,
    `burma14`, `gr17`, `fri26`), CVRPLIB (`A-n32-k5`, `E-n22-k4`), Solomon
    (`C101`, `R101` subsets), and Li-Lim (`lc101` subsets).
- **16 MiB Fixed-Heap Bombs:** Infeasible tight time windows, impossible
  pickup-delivery precedence cycles, oversized TSPLIB/CVRPLIB matrices capped
  by `RoutingLimits.strict`, and high-step GLS/ILS runs capped cleanly by
  `maxLsSteps`/`maxIlsIters` -- zero VM OOM aborts.

---

## Milestone DAG (`P5.M0`-`P5.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P5.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/math/routing`, `lib/math/routing/io`, and `lib/compat/ortools/routing` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P1.M6` |
| **P5.M1** | Implement `RoutingError`, `RoutingLimits`, `RoutingIndex`, immutable `RoutingModel`, independent `RoutingChecker`, and pure benchmark parsers in `RoutingCodec` (TSPLIB, CVRPLIB, Solomon, Li-Lim, TSPTW, PDTSP, CARP) | `P5.M0` |
| **P5.M2** | Implement `RoutingSched` (exact piecewise-linear / Bellman-Ford / Fourier route scheduling + `OptLp` multi-vehicle global-span/resource-group scheduling) and `RoutingFilter` (fast subpath concatenation filters) | `P5.M1` |
| **P5.M3** | Implement all 16 First-Solution Strategies (`RoutingFirstSol`, bridging `GraphExact.christofides`) | `P5.M2` |
| **P5.M4** | Implement all 25+ Local Search Neighborhood Operators (`RoutingLocalSearch`, bridging `GraphExact.exactHamiltonianPath` for `TspOpt`) and metaheuristics (Greedy Descent, GLS, SA, Tabu, and `RoutingIls` ruin-and-recreate) | `P5.M3` |
| **P5.M5** | Implement `RoutingSat` (CP-SAT exact routing subsolver over `CpModel.Routes`), `RoutingPretty`/`RoutingRepl`, `RoutingProto`/`RoutingIo` (`lib/math/routing/io`), and `lib/compat/ortools/routing` | `P3.M7`, `P5.M4` |
| **P5.M6** | Add Pillar 5 VRP/VRPTW/PDPTW/TSPLIB/CVRPLIB/Solomon/Li-Lim suites to `ortoolsconf --only p5`, QuickCheck `props.sml`, and 16 MiB bomb proofs | `P5.M5` |
| **P5.M7** | Pillar 5 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), and `ortoolsconf --only p5 --oracle-check` | `P5.M6` |
