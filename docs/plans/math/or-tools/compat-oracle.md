# Pillar 7 Roadmap: Unified `lib/compat/ortools`, 4-Tier `ortoolsconf`, 16 MiB Bombs, Benchmarks & Examples

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P7`). Unifies all seven
vertically sliced compatibility facades (`lib/compat/ortools/{base,lp,sat,
flatzinc,mathopt,routing,combopt}`) under top-level **`lib/compat/ortools`**
(`structure OrTools`), completes the 4-tier hybrid multi-oracle verification
harness **`bin/rune-external ortoolsconf`** with mechanical 31-directory
OR-Tools v10.0 completeness verification, proves 16 MiB fixed-heap bomb safety
across every new and extended library (`math/@ortools-bomb-bound`), and
delivers deterministic `-O2 --count` benchmarks, six standalone `RuneOnly`
examples under `examples/math/`, and complete `runedoc` / `docs/plans/math/math.md`
/ CI sign-off.

Depends on: **Pillars 1-6** (note: `tests/runner/ortoolsconf.sml`,
`scripts/setup-ortools-oracle.sh`, and `lib/compat/ortools/base` are scaffolded
at `P0.M5`-`P0.M6` so Pillars `P1`-`P6` plug in their vertical slices
incrementally, while Pillar 7 performs final cross-pillar integration and
campaign sign-off).

---

## Per-Vendor Isolated `lib/compat/ortools/*` Architecture (`D8`)

```text
lib/compat/ortools/
  base/       -> OrToolsGraph, OrToolsUtil, OrToolsCp
  lp/         -> OrToolsGlop, OrToolsPdlp
  sat/        -> OrToolsCpModel, OrToolsCpSolver, OrToolsCpProto, OrToolsBop
  flatzinc/   -> OrToolsFlatZinc
  mathopt/    -> OrToolsMathOpt, OrToolsLinearSolver
  routing/    -> OrToolsRouting
  combopt/    -> OrToolsKnapsack, OrToolsSetCover, OrToolsPacking, OrToolsScheduling, OrToolsQap
  library.build -> OrTools (unified 31-directory v10.0 completeness facade & re-exports)
```

### Standing Compatibility Invariants
1. **Strict Per-Vendor Isolation (`docs-compat-isolation`):** Zero libraries
   under `lib/` outside `lib/compat/ortools*` may depend on `compat/ortools*`,
   and `lib/compat/ortools*` may NEVER depend on `compat/pari*`,
   `compat/magma*`, or `compat/nag*`.
2. **Two-Level Flattened `runedoc` Paths:** Every sub-library renders cleanly
   under `docs/lib/compat/ortools-<slice>` (e.g., `docs/lib/compat/ortools-sat`,
   `docs/lib/compat/ortools-routing`), keeping `--basis-docs ../../basis`
   uniform.
3. **Zero Algorithmic Logic Inside `lib/compat/ortools/*`:** Every routine is
   a shallow pure-immutable handle adapter unpacking OR-Tools-named options and
   enforcing OR-Tools' `int64` range/overflow preconditions, delegating 100% of
   computation to Layer 1 (`lib/logic/sat`, `lib/fd`, `lib/graph`,
   `lib/graph/exact`, `lib/collections`, `lib/math/{opt,cpsat,routing,combopt}`
   and their `*/io` sub-libraries).
4. **Pure Immutable Handle Passing:** Every builder (`CpModel`, `MathOpt`,
   `MPSolver`, `RoutingModel`, `SimpleMaxFlow`, `SimpleMinCostFlow`,
   `SimpleLinearSumAssignment`, `KnapsackSolver`, `SetCoverModel`) returns an
   updated immutable handle -- zero mutable `ref` state leaked across APIs.

---

## Four-Tier Hybrid Multi-Oracle Harness (`bin/rune-external ortoolsconf`)

`tests/runner/ortoolsconf.sml` follows `ConfHarness` (`--oracle-check` strict,
`--no-oracle` 100% offline CI-safe mode, `--only <p0..p7|module|suite>`,
`--filter SUBSTR`, `--list`, `--max-failures N`, `-v`, zero hardcoded host
paths):

| Tier | Oracle / Fixture Source | Discovery & Provisioning | Subsystems Verified |
|---|---|---|---|
| **Tier 1** | **Google OR-Tools Python Package** (`ortools` v10/latest in dedicated venv) | `ORTOOLS_PYTHON` -> `${XDG_DATA_HOME:-$HOME/.local/share}/rune-oracles/ortools-venv/bin/python` (created via `scripts/setup-ortools-oracle.sh`) -> `python3` on `PATH` | Direct binary `.pb` & JSON cross-solve parity for CP-SAT, Glop, PDLP, BOP, MathOpt, `pywraplp`, Routing, Set Cover, Knapsack, Vector Bin Packing, RCPSP, `SimpleMaxFlow`, `SimpleMinCostFlow`, `SimpleLinearSumAssignment` |
| **Tier 2** | **Independent Installed Local Solvers** (`Z3`, `CaDiCaL`, `SciPy/HiGHS`, `NetworkX`, `SymPy`, plus soft-detected `minizinc`/`fzn-gecode`/`glpsol`/`cbc`) | `Z3_BIN`/`z3`, `CADICAL_BIN`/`cadical`, `PYTHON_BIN`/`python3` on `PATH` | Independent cross-checks on SAT/PB/MaxSAT/DRAT/LRAT (`CaDiCaL`, `Z3`), LP/MILP/Assignment (`SciPy` HiGHS), flows/paths/matching/cliques (`NetworkX`), exact rational arithmetic (`SymPy`), and FlatZinc (soft-detected `minizinc`) |
| **Tier 3** | **Independent Mathematical Self-Verifiers** | Built into Rune (always active, incl. `--no-oracle`) | `SatProof.{checkRup,checkDrat,checkLrat}`, `CpModelChecker`, `FlatZinc.checkSolution`, LP/PDLP KKT & Farkas/recession ray verifiers, IIS irreducibility verifier, exact flow conservation & complementary slackness, `RoutingChecker` (time windows/capacities/P&D/breaks/disjunctions), Set Cover/Arc-Flow/2D-BP/JSSP/RCPSP/QAP exact feasibility & objective verifiers |
| **Tier 4** | **Committed Offline Golden Benchmark Suites** (`tests/external/ortools/golden/`) | 100% offline in repo (always active, incl. `--no-oracle`) | Netlib LP, MIPLIB-small, TSPLIB, CVRPLIB, Solomon VRPTW, Li-Lim PDPTW, Beasley OR-Library Set Cover, PSPLIB RCPSP, Taillard JSSP, QAPLIB, SAT/PB Competition `.cnf`/`.opb`, and MiniZinc Challenge `.fzn` fixtures |

---

## 16 MiB Fixed-Heap Bomb Suite, Benchmarks & Standalone Examples

### 1. 16 MiB Fixed-Heap Bomb Proof (`tests/runner/ortools-bomb-bound.sml` -> `math/@ortools-bomb-bound`)
Runs under `--heap-size 16777216 --heap-limit 16777216` exercising adversarial
inputs across every new and extended library:
- `lib/logic/sat`: huge DIMACS/OPB/WCNF byte bombs, pigeonhole $PHP_{15}^{16}$
  conflict cap, malformed DRAT/LRAT step indices.
- `lib/graph` & `lib/graph/exact`: oversized flow/assignment node/arc counts
  and negative-cost cycle min-cost flow inputs guarded by `GraphLimits.strict`.
- `lib/math/opt` & `lib/math/opt/io`: Klee-Minty simplex cap, huge PDLP
  KKT-pass cap, oversized `.lp`/`.sol`/`ModelProto`/`MPModelProto` byte bombs,
  contradictory IIS deletion cap.
- `lib/math/cpsat` & `lib/math/cpsat/io`: huge `CpModelProto` variable/clause/
  table bombs, deeply nested FlatZinc `.fzn` expressions, hard unsatisfiable
  scheduling instances capped by `CpSatLimits.strict.maxConflicts`.
- `lib/math/routing` & `lib/math/routing/io`: infeasible tight VRPTW/PDPTW
  precedence cycles, oversized TSPLIB/CVRPLIB inputs, bounded GLS/ILS step caps.
- `lib/math/combopt` & `lib/math/combopt/io`: large-capacity knapsack routing
  cleanly to `DivideAndConquer` or `CombOptLimits.strict`, explosive multi-D
  Arc-Flow state spaces, cyclic RCPSP precedence graphs, oversized Beasley/
  PSPLIB/QAPLIB inputs.

Every bomb must terminate cleanly with a structured status or `<Lib>Error.Error`
with zero VM OOM aborts.

### 2. Deterministic `-O2 --count` Benchmarks (`tests/lib/math/ortools_bench.sml`)
Tracks instruction and allocation counts across representative OR-Tools
workloads in all seven pillars: CDCL+LRAT & OLL MaxSAT, Goldberg-Tarjan exact
`IntInf` cost-scaling MinCostFlow & LinearSumAssignment, Glop primal/sifting &
PDLP matrix-free PDHG on Netlib LP, CP-SAT on Job-Shop (`ft06`/`la01`) & 2D
packing & FlatZinc, MathOpt incremental edit + lazy-cut TSP callback + IIS,
VRPTW Solomon + PDPTW Li-Lim with GLS/ILS, and CFT Set Cover (`scp41`) +
Brandao-Pedroso Arc-Flow Vector Bin Packing.

### 3. Six Standalone `RuneOnly` Examples (`examples/math/`)
Registered in `tests/runner/exampleprojects.sml`, each supporting default run,
`--help`, and optional `--out DIR` report/solution export:
1. `examples/math/cpsat_jobshop_rcpsp/` -- Taillard Job-Shop & PSPLIB RCPSP
   solved with `lib/math/cpsat` (`NoOverlap`/`Cumulative` + deterministic LNS
   portfolio) + `CpModelChecker` verification.
2. `examples/math/pdlp_large_lp/` -- Large sparse network/resource LP solved
   with matrix-free `OptPdlp` vs `OptLp.Sifting` vs `GraphFlowInt.minCostFlow`
   via `OptDispatch` with KKT/duality diagnostics.
3. `examples/math/vrptw_delivery_fleet/` -- Multi-vehicle Pickup-and-Delivery
   with Time Windows & driver breaks solved via `lib/math/routing` (Savings/
   Insertion + GLS & ILS) + `RoutingChecker` report.
4. `examples/math/arcflow_bin_packing/` -- Multi-dimensional cloud-VM /
   cutting-stock Vector Bin Packing solved via `lib/math/combopt` Brandao-
   Pedroso Arc-Flow + 2D rectangle packing over CP-SAT `NoOverlap2D`.
5. `examples/math/set_cover_crew/` -- Weighted & capacitated crew/facility
   Set Cover solved with Caprara-Fischetti-Toth Lagrangian dual + exact
   `OptMilp`/`CpSat` gap proof.
6. `examples/math/flatzinc_minizinc_cli/` -- Pure-SML FlatZinc 2.0 `.fzn`
   solver CLI over `lib/math/cpsat/FlatZinc` with independent AST solution
   verification and MiniZinc-format output.

---

## Milestone DAG (`P7.M0`-`P7.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P7.M0** | Draft and verify verbatim `lib/compat/ortools/ortools_sig.sml` with `rune --typecheck-only` & `runedoc --lint` (note: `tests/runner/ortoolsconf.sml` and `scripts/setup-ortools-oracle.sh` are already scaffolded at `P0.M6`) | `P1`-`P6` |
| **P7.M1** | Implement unified `lib/compat/ortools` (`structure OrTools`) re-exporting all 7 pillar compat slices (`base`, `lp`, `sat`, `flatzinc`, `mathopt`, `routing`, `combopt`) with mechanical 31-directory v10.0 inventory metadata | `P7.M0` |
| **P7.M2** | Complete `bin/rune-external ortoolsconf` unifying all 4 oracle tiers + mechanical 31-directory OR-Tools v10.0 completeness ledger check (passing both `--oracle-check` and offline `--no-oracle`) | `P7.M1` |
| **P7.M3** | Complete 16 MiB fixed-heap `math/@ortools-bomb-bound` across all new and extended libraries + `tests/lib/math/ortools_bench.sml` deterministic `-O2 --count` benchmarks | `P7.M1` |
| **P7.M4** | Six standalone `RuneOnly` examples under `examples/math/` registered in `tests/runner/exampleprojects.sml` | `P7.M1` |
| **P7.M5** | Full `runedoc` pages (`docs/lib/logic/sat`, `docs/lib/math/{cpsat,routing,combopt}*`, `docs/lib/compat/ortools*`, refreshed `docs/lib/README.md`), `Makefile`/`components.tsv`/`docs/plans/math/math.md`/`AGENTS.md` wiring, and REPL `:load` verification | `P7.M2`-`P7.M4` |
| **P7.M6** | Final campaign sign-off (all heavy commands wrapped in `systemd-run` + `choom`): `make plans`, `make docs`, `make check-docs`, `make check-docs-generated`, `bin/rune-test --tier test-lib`, `test-repl`, `test-doc`, `pariconf --oracle-check`, `magmaconf --oracle-check`, `nagconf --oracle-check`, `ortoolsconf --oracle-check`, `ortoolsconf --no-oracle`, `math/@ortools-bomb-bound`, `cross/@examples`, `make check-hosts HOSTS='mlton polyml'` (MLton strictly `-j 1 JOBS=1` + `flock`), and `## Outcome` | `P7.M5` |
