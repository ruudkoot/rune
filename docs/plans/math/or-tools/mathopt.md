# Pillar 4 Roadmap: Unified MathOpt & Incremental Multi-Backend Optimization (`lib/math/opt`, `lib/math/opt/io`, `lib/math/combopt` & `lib/compat/ortools/mathopt`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P4`). Upgrades Rune's single
Layer 1 optimization model **`lib/math/opt/OptModel`** in-place to full Google
OR-Tools v10.0 **MathOpt** (**`ortools/math_opt`**) and legacy **`MPSolver`**
(**`ortools/linear_solver`**, **`ortools/model_builder`**) parity -- adding
indicator constraints, SOS1/SOS2 constraints, multi-objective lexicographic
priorities, incremental model edits & warm-start reuse, Infeasible Subsystem
(IIS) computation, solver callbacks, and official `ModelProto` /
`ModelUpdateProto` / `SolveResultProto` wire codecs -- and introduces
**`OptDispatch`** in **`lib/math/combopt`** (sitting cleanly above both
`lib/math/opt` and `lib/math/cpsat`) to dispatch every `OptModel.t` across ALL
pure-SML backends (`Glop`, `Pdlp`, `OptLp.Ipm`, `OptMilp`, `CpSat`, `Bop`,
`GraphFlowInt`, `OptQp`, `OptSocp`, `OptSdp`, `OptNlp`, `OptMinlp`) with zero
duplicate model builders, paired with **`lib/compat/ortools/mathopt`**.

Depends on: **Pillar 1** (`OptLp` warm-start, `OptPdlp`, `OptProto`) and
**Pillar 3** (`CpSolver`, `Bop`).

---

## OR-Tools v10.0 Module Coverage Ledger (`3` Directories)

| OR-Tools Module | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/opt`, `opt/io`, `combopt`) | `lib/compat/ortools/mathopt` | Primary Oracles |
|---|---|---|---|---|
| `ortools/math_opt` (`model.proto`, `model_update.proto`, `result.proto`, `solution.proto`, `parameters.proto`, `callback.proto`, `infeasible_subsystem.proto`, `constraints/{indicator,quadratic,second_order_cone,sos}`, `validators`, `core`) | Unified algebraic model (`Variables`, `Objective` + prioritized `AuxiliaryObjectives`, `Linear`, `Quadratic`, `SecondOrderCone`, `Sos1`, `Sos2`, `Indicator`), incremental `ModelUpdate` diffs & warm-start hints/basis, `ComputeInfeasibleSubsystem` (IIS), MIP/LP solver callbacks (lazy constraints, user cuts, incumbents, messages), primal/dual solutions & infeasibility rays | `OptModel` (extended in-place), `OptMilp` (indicators/SOS/callbacks), `OptIis` (in `lib/math/opt`), `OptProto` (`ModelProto`/`Update`/`Result` in `opt/io`), `OptDispatch` (in `lib/math/combopt`) | `OrToolsMathOpt` | Python `ortools.math_opt` (GLOP/PDLP/CP_SAT/HIGHS), `SciPy` HiGHS, KKT & IIS verifiers |
| `ortools/math_opt/solvers` (`glop_solver`, `pdlp_solver`, `cp_sat_solver`, `min_cost_flow_solver`) | Backend routing to Glop, PDLP, CP-SAT, Min-Cost-Flow LP detector/solver (plus Rune's native IPM/MILP/QP/SOCP/SDP/NLP/BOP) | `OptDispatch` (`lib/math/combopt`) + `OptModel.solveWithBackend` hook | `OrToolsMathOpt` | Cross-backend agreement (`Glop == Pdlp == Ipm == MinCostFlow`; `Milp == CpSat == Bop`) |
| `ortools/linear_solver` & `ortools/model_builder` (`linear_solver.h`, `linear_solver.proto`, `iis.proto`, `model_exporter`, `model_validator`, `solve_mp_model`) | Legacy `MPSolver` API, `MPModelProto` / `MPSolutionResponse`, `.lp`/`.mps` export, model validator, IIS | `OptModel`, `OptCodec`, `OptProto`, `OptDispatch` | `OrToolsLinearSolver`, `OrToolsModelBuilder` | Python `ortools.linear_solver.pywraplp`, `SciPy` HiGHS |

---

## Acyclic `library.build` Blueprint

```text
lib/math/opt/library.build (extended in-place, ZERO lib/io, ZERO compat/*):
  (* OptModel extended with addIndicatorCon, addSos1Con, addSos2Con,
     addAuxObjective, deleteVar/deleteCon/updateBounds/diff/applyUpdate,
     setSolutionHint/setBasisHint, solveWithCallbacks, solveWithBackend;
     OptMilp extended with indicator/SOS1/SOS2 branching & big-M/cut handling + callbacks;
     new OptIis module for LP/MILP irreducible infeasible subsystem extraction *)

lib/math/opt/io/library.build (extended in-place):
  (* OptProto adds MathOpt ModelProto, ModelUpdateProto, SolveResultProto,
     SolutionProto, InfeasibleSubsystemProto wire codecs over ProtoWire *)

lib/math/combopt/library.build (NEW, ZERO lib/io, ZERO compat/*; completed in P6):
  requires collections random rational fd graph graph/exact math/opt math/cpsat pretty pretty/repl end
  exports (signature COMBOPT_ERROR, structure CombOptError,
           signature COMBOPT_LIMITS, structure CombOptLimits,
           signature OPT_DISPATCH, structure OptDispatch,
           (* Pillar 6 adds: KNAPSACK, SET_COVER, BIN_PACK, SCHEDULE, QAP, COMBOPT_CODEC *))

lib/compat/ortools/mathopt/library.build (NEW, strictly vendor-isolated):
  requires collections math/opt math/opt/io math/cpsat math/combopt end
  exports (signature ORTOOLS_MATHOPT, structure OrToolsMathOpt,
           signature ORTOOLS_LINEAR_SOLVER, structure OrToolsLinearSolver)
```

---

## SML '97 Design Principles & Conventions

1. **Single Unified `OptModel.t` (`D7`):** Every NAG `E04` NOMS model and
   every OR-Tools `MathOpt` / `MPSolver` model is the **exact same immutable
   `OptModel.t`**. Existing NAG callers (`lib/compat/nag/opt`, `nagconf`) keep
   100% source compatibility (additive API extensions only).
2. **Acyclic Backend Hook:** `OptModel` defines a pure backend adapter record
   `type backend = {name : string, solve : OptModel.t * solve_args -> OptModel.solution}`
   so `OptModel` stays strictly below `lib/math/cpsat`, while `OptDispatch`
   (in `lib/math/combopt`, sitting above both `lib/math/opt` and
   `lib/math/cpsat`) supplies ready-made backends for `Glop`, `Pdlp`, `Ipm`,
   `Milp`, `CpSat`, `Bop`, `MinCostFlow`, `Qp`, `Socp`, `Sdp`, `Nlp`, `Minlp`,
   and `Auto`!
3. **Immutable Incremental Solver Sessions:** Rather than mutating an in-place
   C++ `IncrementalSolver`, `OptDispatch.session` is an immutable handle
   pairing the current `OptModel.t` with its cached warm-start snapshot
   (optimal basis status, primal/dual vectors, primal incumbent);
   `OptDispatch.updateAndSolve (diff, sess)` returns `(solution, sess')` with
   warm-start reuse and zero exposed `ref`s!
4. **Pure Functional Callbacks:** Solver callbacks (`onMipSolution`,
   `onMipNode`, `onMessage`) are pure SML functions returning algebraic
   actions (`Continue`, `AddLazyConstraint of lin_con list`,
   `AddUserCut of lin_con list`, `AddHint of RealVector.vector`, `Terminate`),
   eliminating re-entrant C++ callback mutation hazards cleanly.

---

## Algorithmic Specifications by Subsystem

### 1. Algebraic Model Extensions (`OptModel`, `OptMilp`)
- **Indicator Constraints (`addIndicatorCon`):**
  `z = (if activateOnZero then 0 else 1) => lower <= a^T x <= upper`.
  - In `OptMilp`: enforced via tightest implied big-M bounds (computed from
    variable bounds) OR direct indicator branching when variables are
    unbounded, plus local-cut strengthening.
  - In `CpSat` backend (`OptDispatch`): translated directly to CP-SAT's native
    `enforcementLiterals` (half-reification with zero big-M numerical issues!).
- **SOS1 & SOS2 Constraints (`addSos1Con`, `addSos2Con`):**
  - `SOS1`: at most one expression in ordered weighted list is nonzero.
  - `SOS2`: at most two adjacent expressions in weight order are nonzero
    (directly modeling non-convex piecewise-linear functions!).
  - Handled natively in `OptMilp` via SOS branching (splitting the weighted
    index set cleanly around the fractional weighted average) and in `CpSat` via
    binary indicator / adjacency clauses.
- **Multi-Objective / Lexicographic Priorities (`addAuxObjective`):**
  - Primary objective plus auxiliary objectives with distinct non-negative
    integer priorities (lower priority number = higher importance), solved
    lexicographically by optimizing each priority level in order and adding
    a degradation-tolerance constraint before advancing to the next priority.
- **Incremental Model Diffs (`OptModel.update` / `ModelUpdate`):**
  - Tracks stable monotonic 0-based variable and constraint IDs across
    additions, deletions, bound changes, coefficient edits, and objective
    updates, emitting minimal `ModelUpdate` deltas that preserve warm-start
    basis status (`OptLp.solveWarmStart`) and primal MIP hints.

### 2. Infeasible Subsystems (`OptIis`)
- **LP IIS:** Uses Farkas infeasibility ray support from `OptLp` to identify a
  small infeasible subset immediately, followed by **deletion filtering** (or
  Chinneck's elastic filtering) to shrink to a provably **irreducible**
  infeasible subsystem (every proper subset is feasible!).
- **MILP / Integer IIS:** Uses CP-SAT assumption-based UNSAT core extraction
  (`sufficient_assumptions_for_infeasibility` via `OptDispatch`) or MILP
  deletion filtering over `OptMilp` to return a certified `isMinimal` IIS
  naming exact variable bounds and constraint IDs (`infeasible_subsystem.proto`).

### 3. Multi-Backend `OptDispatch` & Automatic Min-Cost-Flow Detection (`lib/math/combopt`)
- **Supported Pure-SML Backends:**
  - `BackendAuto`: classifies `OptModel.t` and routes LP (dual/primal simplex
    or `MinCostFlow` when network structure detected; PDLP for very large sparse
    LPs), pure integer/combinatorial/indicator models to `CpSat`, pure 0-1 LP to
    `Bop`/`CpSat`, continuous/mixed MILP to `OptMilp` (or `CpSat` when integer-
    scaled), QP to `OptQp`, SOCP/QCQP to `OptSocp`, SDP/BMI to `OptSdp`,
    NLP to `OptNlp`, MINLP to `OptMinlp`.
  - Explicit backend selectors: `BackendGlop`, `BackendPdlp`, `BackendIpm`,
    `BackendMilp`, `BackendCpSat`, `BackendBop`, `BackendMinCostFlow`,
    `BackendQp`, `BackendSocp`, `BackendSdp`, `BackendNlp`, `BackendMinlp`.
- **Automatic Network Flow LP Solver (`min_cost_flow_solver`):**
  Detects pure network incidence matrices (at most one `+1` and one `-1` per
  column) and dispatches directly to exact `GraphFlowInt.minCostFlow` for
  orders-of-magnitude speedup on transshipment/assignment LPs!
- **Callbacks in `OptMilp` & `CpSat`:** Supports lazy-constraint separation
  (e.g., TSP subtour elimination callbacks!), user cutting planes, incumbent
  logging, and early termination.

### 4. MathOpt Protobuf Codecs (`OptProto` in `lib/math/opt/io`)
- Exact bounded `ProtoWire` codecs for `operations_research.math_opt`:
  `ModelProto`, `ModelUpdateProto`, `SolveParametersProto`, `ModelSolveParametersProto`,
  `SolveResultProto`, `SolutionProto`, `PrimalSolutionProto`, `DualSolutionProto`,
  `PrimalRayProto`, `DualRayProto`, `BasisProto`, and
  `ComputeInfeasibleSubsystemResultProto`, enabling direct binary differential
  testing against Python `ortools.math_opt`!

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p4 --oracle-check`):**
  - **Tier 1 (Python `ortools.math_opt` & `pywraplp`):** Cross-solve LP, QP,
    SOCP, MILP, indicator, SOS1/SOS2, lexicographic multi-objective, incremental
    edit sequences, lazy-constraint TSP callbacks, and IIS models via
    `ModelProto` / `MPModelProto` binary exchange against OR-Tools `GLOP`,
    `PDLP`, `CP_SAT`, and `HIGHS`!
  - **Tier 2 (`SciPy` HiGHS & `Z3`):** Independent verification of MILP,
    indicator, SOS, and multi-objective optima.
  - **Tier 3 (Cross-Backend & IIS Self-Verifiers):** Assert identical optimal
    objectives across `{Glop, Pdlp, Ipm, MinCostFlow}` on network LPs and across
    `{OptMilp, CpSat, Bop}` on 0-1 MIPs; verify every returned IIS is
    infeasible AND every single-element deletion is feasible!
- **16 MiB Fixed-Heap Bombs:** Oversized `ModelProto`/`ModelUpdateProto`
  payloads, contradictory indicator/SOS models, huge IIS deletion budgets
  capped by `OptLimits.strict`, and malformed variable/constraint IDs in
  `ModelUpdate` -- all fail cleanly with `OptError.Error` or status without OOM.

---

## Milestone DAG (`P4.M0`-`P4.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P4.M0** | Draft and verify verbatim `*_sig.sml` headers for extended `OptModel`, `OptIis`, `OptDispatch` (`lib/math/combopt`), MathOpt `OptProto`, and `lib/compat/ortools/mathopt` with `rune --typecheck-only` & `runedoc --lint` | `P1.M6`, `P3.M7` |
| **P4.M1** | Extend `OptModel` & `OptMilp` with indicator constraints, SOS1/SOS2, prioritized multi-objectives, incremental `ModelUpdate` diffs & warm-start hints/basis, and lazy/cut/incumbent callbacks | `P4.M0` |
| **P4.M2** | Implement `OptIis` (Farkas + deletion filter LP IIS, MILP/CP-SAT minimal IIS) and MathOpt `ModelProto`/`ModelUpdateProto`/`SolveResultProto`/`IIS` Protobuf codecs in `OptProto` (`lib/math/opt/io`) | `P4.M1` |
| **P4.M3** | Create `lib/math/combopt` (`CombOptError`, `CombOptLimits`, `OptDispatch`) uniting all pure-SML backends (`Glop`, `Pdlp`, `Ipm`, `Milp`, `CpSat`, `Bop`, `MinCostFlow`, `Qp`, `Socp`, `Sdp`, `Nlp`, `Minlp`) over `OptModel.t` | `P4.M2` |
| **P4.M4** | Implement `lib/compat/ortools/mathopt` (`OrToolsMathOpt`, `OrToolsLinearSolver`) covering MathOpt, legacy `MPSolver`, and `model_builder` | `P4.M3` |
| **P4.M5** | Add Pillar 4 MathOpt/incremental/IIS/callback/cross-backend suites to `ortoolsconf --only p4`, QuickCheck `props.sml`, and 16 MiB bomb proofs | `P4.M4` |
| **P4.M6** | Pillar 4 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), `nagconf --only p7`, and `ortoolsconf --only p4 --oracle-check` | `P4.M5` |
