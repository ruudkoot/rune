# Pillar 1 Roadmap: Glop Primal Simplex & Sifting, PDLP First-Order LP/QP & LP/SOL/Proto Codecs (`lib/math/opt`, `lib/math/opt/io` & `lib/compat/ortools/lp`)

Sub-roadmap of [../or-tools.md](../or-tools.md) (`P1`). Extends Rune's
existing pure-SML optimization library **`lib/math/opt`** and its I/O boundary
**`lib/math/opt/io`** in-place to achieve full Google OR-Tools v10.0 parity
for **`ortools/glop`**, **`ortools/lp_data`**, and **`ortools/pdlp`** --
adding Primal Revised Simplex, Glop Sifting, LP Block Decomposition, the full
Glop preprocessor pipeline, matrix-free first-order **PDLP** (Primal-Dual
Hybrid Gradient for large-scale LP & diagonal convex QP), CPLEX `.lp`/`.sol`
codecs, and official `MPModelProto`/`Glop`/`PDLP` Protobuf wire codecs --
paired with vendor-isolated **`lib/compat/ortools/lp`**.

Depends on: **Pillar 0** (`P0.M7`, `PiecewiseLinear`, `ortoolsconf` scaffold).

---

## OR-Tools v10.0 Module Coverage Ledger (`3` Directories)

| OR-Tools Module | v10.0 Algorithmic Scope | Layer 1 Modules (`lib/math/opt` + `opt/io`) | `lib/compat/ortools/lp` | Primary Oracles |
|---|---|---|---|---|
| `ortools/glop` | Primal & Dual Revised Simplex (`revised_simplex`), Markowitz LU (`markowitz`, `lu_factorization`), Forrest-Tomlin / rank-1 updates (`basis_representation`, `rank_one_update`), steepest-edge & Devex pricing (`primal_edge_norms`, `dual_edge_norms`, `entering_variable`), **Sifting** (`sifting`), Glop preprocessor (`preprocessor`), initial basis crash (`initial_basis`), warm-start basis reuse | `OptLp` (extended in-place) | `OrToolsGlop` | Python `ortools` Glop (`pywraplp`/MathOpt `GLOP`), `SciPy.optimize.linprog` (HiGHS), KKT & Farkas/ray checks |
| `ortools/lp_data` | Sparse LP data structures, matrix equilibration (`matrix_scaler`: Ruiz + geometric mean), **LP Block Decomposer** (`lp_decomposer`), MPS reader/writer, **CPLEX `.lp` parser & writer** (`lp_parser`), **`.sol` solution reader/writer** (`sol_reader`), `proto_utils` | `OptLp`, `OptCodec` (pure strings in `lib/math/opt`) + `OptIo` (files + `MPModelProto` in `lib/math/opt/io`) | `OrToolsGlop`, `OrToolsLpData` | Netlib LP fixtures, `.lp`/`.mps`/`.sol` round-trip tests, Python `ortools` |
| `ortools/pdlp` | Matrix-free first-order **Primal-Dual Hybrid Gradient (PDHG)** (`primal_dual_hybrid_gradient`) for LP & diagonal convex QP (`quadratic_program`), Ruiz + Pock-Chambolle diagonal rescaling, adaptive step-size & Malitsky-Pock line search, adaptive / fixed Halpern restarts, primal weight updates, trust-region / exact primal & dual infeasibility rays, $L_2$/$L_\infty$/componentwise optimality norms, KKT-pass budgets | `OptPdlp` (new module in `lib/math/opt`) + `OptIo` (`QuadraticProgram` / `PrimalDualHybridGradientParams` / `SolveLog` Protobuf codecs) | `OrToolsPdlp` | Python `ortools` PDLP (`ortools.pdlp` / MathOpt `PDLP`), `OptLp`, `SciPy` HiGHS, primal/dual ray & KKT verifier |

---

## Acyclic `library.build` Blueprint

```text
lib/math/opt/library.build (extended in-place, ZERO lib/io, ZERO lib/compress, ZERO compat/*):
  requires collections random rational math/algebra math/float tensor sparse autograd simplex graph graph/exact fd pretty pretty/repl end
  exports (... existing OptError..OptRepl ...,
           signature PIECEWISE_LINEAR, structure PiecewiseLinear, (* added in P0 *)
           signature OPT_PDLP, structure OptPdlp)
  (* OptLp extended with PrimalSimplex, Sifting, warm-start basis, LP block decomposer,
     full Glop preprocessor; OptCodec extended with parseLp/formatLp/parseSol/formatSol *)

lib/math/opt/io/library.build (extended in-place):
  requires collections io compress protobuf math/opt end
  exports (signature OPT_IO, structure OptIo,
           signature OPT_PROTO, structure OptProto)
  (* OptIo adds readLp/writeLp/readSol/writeSol; OptProto encodes/decodes bounded
     MPModelProto, GlopParameters, PDLP QuadraticProgram/Params/SolveLog over ProtoWire *)

lib/compat/ortools/lp/library.build (NEW, strictly vendor-isolated):
  requires collections math/opt math/opt/io end
  exports (signature ORTOOLS_GLOP, structure OrToolsGlop,
           signature ORTOOLS_PDLP, structure OrToolsPdlp)
```

---

## SML '97 Design Principles & Conventions

1. **Zero Duplication with Existing `OptLp`:** `OptLp` already implements
   dual revised simplex, Mehrotra sparse IPM, Ruiz scaling, basic presolve,
   and sensitivity ranging. Pillar 1 extends `OptLp.method` with
   `PrimalSimplex` and `Sifting`, adds `OptLp.solveWarmStart`, exposes
   `OptLp.decompose` (connected-component block decomposition solving each
   block independently and stitching solutions/rays), and enriches the single
   shared presolve/postsolve pipeline rather than creating a second LP engine.
2. **Pure Matrix-Free First-Order `OptPdlp`:** `OptPdlp` operates directly on
   `SparseMat.f64` CSR/CSC SpMV (`A x` and `A^T y`) with unboxed local
   `RealArray.array` scratch inside pure `solve` calls -- never forming
   $A D A^T$ or factorizing any matrix -- so it scales cleanly to very large
   sparse LPs and diagonal convex QPs (`0.5 x^T diag(q) x + c^T x`).
3. **Deterministic KKT-Pass Budgets & Norms (`D5`):** Every `OptPdlp` run is
   100% deterministic (single-threaded sequential SpMV, zero thread-scheduling
   nondeterminism), supporting all three OR-Tools `OptimalityNorm` modes
   (`L2`, `LInf`, `LInfComponentwise`), `Simple` and `Detailed` tolerance
   records, and explicit `maxKktPasses` / `maxIter` caps alongside `OptLimits.t`.
4. **Strict `lib/io` Isolation (`D6`):** Pure string parsers/formatters
   (`OptCodec.{parseLp,formatLp,parseSol,formatSol}`) live in zero-`io`
   `lib/math/opt`; all file/`.gz` I/O and binary Protobuf wire codecs
   (`OptProto`) live strictly in `lib/math/opt/io` over `ProtoWire` with
   `OptLimits.t` pre-allocation byte/element caps.

---

## Algorithmic Specifications by Subsystem

### 1. Glop Simplex, Presolve, Sifting & Decomposition (`OptLp`)
- **Expanded Glop Preprocessor (`ortools/glop/preprocessor.h`):**
  - Empty row/column removal, fixed-variable substitution, singleton-row bound
    tightening, doubleton-row substitution, forcing/dominated-row detection,
    implied-free column substitution, duplicate row/column merging, dualizer
    heuristic (automatically dualizing when $m \gg n$), and exact primal/dual
    basis postsolve uncrushing.
- **Primal Revised Simplex (`OptLp.PrimalSimplex`):**
  - Phase-I feasibility via bound-violation piecewise-linear penalty (Glop's
    composite/elastic Phase-I avoiding artificial columns), steepest-edge &
    Devex primal pricing (`primal_edge_norms`), Harris two-pass ratio test
    with cost perturbation / shifting to defeat degeneracy cycling, bound
    flipping, Markowitz sparse LU factorization (`SparseLu`) with Forrest-Tomlin
    rank-1 eta updates and adaptive refactorization.
- **Glop Sifting (`OptLp.Sifting`):**
  - Column-generation working-set algorithm for very wide LPs ($n \gg m$):
    solves restricted subproblems on an active column subset via dual simplex,
    prices remaining columns in chunks, adds most-negative reduced-cost columns,
    and certifies exact optimality once full pricing passes.
- **Warm-Start Basis & Incremental Re-Optimization (`OptLp.solveWarmStart`):**
  - Accepts a prior `basis_status` pair `(colStatus, rowStatus)` from a parent
    solve (essential for `OptMilp`, CP-SAT LP cuts in `P2`, and MathOpt
    incremental updates in `P4`), crashing smoothly when basis rank is
    incomplete.
- **LP Block Decomposer (`OptLp.decompose`):**
  - Finds connected components of the bipartite variable-constraint graph via
    union-find, solves each independent LP block separately, and aggregates
    optimal solutions, duals, statuses, and Farkas/recession rays.

### 2. PDLP: Primal-Dual Hybrid Gradient (`OptPdlp`, `ortools/pdlp`)
- **Problem Class:** General two-sided bounded sparse LP and diagonal convex
  QP: $\min \frac{1}{2} x^T \mathrm{diag}(q) x + c^T x + c_0$ subject to
  $l_c \le A x \le u_c$, $l_v \le x \le u_v$ ($q \ge 0$).
- **Rescaling:** Alternating Ruiz $L_\infty$ equilibration (default 10 passes)
  followed by optional Pock-Chambolle $L_2$ diagonal scaling ($\alpha = 1.0$)
  with exact primal/dual unscaling and residual evaluation in original space.
- **Core PDHG Iteration (Chambolle-Pock):**
  - Primal step $x^{k+1} = \Pi_{[l_v, u_v]}\bigl((x^k - \tau (c - A^T y^k)) / (1 + \tau q)\bigr)$
    (diagonal QP proximal operator in $O(n)$!).
  - Extrapolated dual step $y^{k+1} = \Pi_{Y}\bigl(y^k + \sigma (b - A (2 x^{k+1} - x^k))\bigr)$
    with exact projection onto dual cone implied by two-sided bounds
    $[l_c, u_c]$ (supporting `AdaptiveLinesearch` step rule and `MalitskyPock`
    backtracking line search!).
  - Optional Halpern reflection step $z^{k+1} = (1 - \lambda) z^0 + \lambda \tilde{z}^{k+1}$.
- **Adaptive Restarts & Primal Weight Updates (Applegate et al. 2021):**
  - Tracks current and ergodic average iterates $(\bar{x}, \bar{y})$,
    evaluates normalized duality-gap / KKT-error restart criterion (sufficient
    decay, necessary decay, or artificial restart threshold), resets ergodic
    average, and updates primal weight $\omega = \| \Delta y \|_2 / \| \Delta x \|_2$
    with exponential smoothing.
- **Termination & Infeasibility Certificates:**
  - Exact evaluation of $L_2$, $L_\infty$, and componentwise $L_\infty$
    optimality criteria matching `ortools/pdlp/solvers.proto`.
  - Extracts certified Farkas primal-infeasibility dual rays ($y$: $h(y) > 0$,
    small ray residual) and dual-infeasibility primal recession rays ($d$:
    $c^T d < 0$, $q \odot d = 0$, $A d$ feasible).

### 3. CPLEX `.lp`/`.sol` & Official Protobuf Wire Codecs (`OptCodec`, `OptIo`, `OptProto`)
- **CPLEX `.lp` Text Codec (`OptCodec.{parseLp,formatLp}`):** Supports
  `Minimize`/`Maximize`, linear + quadratic `[ ... ] / 2` objectives,
  `Subject To`, `Bounds` (`free`, `<=`, `>=`, `=`), `Generals`, `Binaries`,
  `Semi-Continuous`, `SOS`, and `End` with `OptLimits.t` guards.
- **Solution `.sol` Codec (`OptCodec.{parseSol,formatSol}`):** Reads/writes
  standard MIPLIB/CPLEX `.sol` primal assignment files for warm-starting and
  golden verification.
- **Official Protobuf Wire Codecs (`OptProto` in `lib/math/opt/io`):**
  Bounded `ProtoWire` encoders/decoders for `MPModelProto`, `MPModelRequest`,
  `MPSolutionResponse`, `GlopParameters`, `QuadraticProgram` (PDLP), and
  `PrimalDualHybridGradientParams` -- enabling lossless binary exchange with
  Python `ortools` in `ortoolsconf`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`ortoolsconf --only p1 --oracle-check`):**
  - **Tier 1 (Python `ortools`):** Cross-check `OptLp` (`PrimalSimplex`,
    `DualSimplex`, `Sifting`) against OR-Tools `GLOP` and `OptPdlp` against
    OR-Tools `PDLP` on Netlib LP fixtures (`afiro`, `adlittle`, `blend`,
    `sc50a`, `sc50b`, `share2b`, `stocfor1`, `israel`, `kb2`), random dense/
    sparse LPs, diagonal convex QPs, wide sifting LPs ($m=20, n=500$),
    disconnected block-decomposable LPs, and primal/dual infeasible & unbounded
    instances (verifying matching objectives within $10^{-6}$ and identical
    statuses).
  - **Tier 2 (`SciPy.optimize.linprog` HiGHS & `SymPy`):** Independent LP
    cross-check on primal/dual optimal values and Farkas rays.
  - **Tier 3 (Self-Verifiers):** Exact primal/dual KKT stationarity,
    complementary slackness, strong duality gap, Farkas/recession ray validity,
    and `.lp`/`.mps`/`.sol`/`MPModelProto` lossless round-trip equality.
- **16 MiB Fixed-Heap Bombs:** Oversized `.lp`/`.pb` payloads rejected by
  `OptLimits.strict.maxBytes`, degenerate cycling Klee-Minty cubes capped cleanly
  by `maxIter`, ill-conditioned nearly singular LPs, and huge zero-nonzero
  dimension headers rejected pre-allocation without OOM.

---

## Milestone DAG (`P1.M0`-`P1.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P1.M0** | Draft and verify verbatim `*_sig.sml` headers for `OptLp` extensions, `OptPdlp`, `OptCodec` `.lp`/`.sol`, `OptProto`, and `lib/compat/ortools/lp` (`OrToolsGlop`, `OrToolsPdlp`) with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P1.M1** | Implement Glop preprocessor upgrades, `OptLp.PrimalSimplex` (elastic Phase-I, steepest-edge/Devex, Harris ratio, perturbation, Forrest-Tomlin), `OptLp.Sifting`, `OptLp.solveWarmStart`, and `OptLp.decompose` | `P1.M0` |
| **P1.M2** | Implement `OptPdlp` (matrix-free PDHG for LP & diagonal convex QP, Ruiz + Pock-Chambolle scaling, adaptive & Malitsky-Pock line search, Halpern/adaptive restarts, primal weight updates, $L_2$/$L_\infty$/componentwise criteria, primal/dual ray certificates) | `P1.M0` |
| **P1.M3** | Implement CPLEX `.lp` & `.sol` codecs in `OptCodec` + `OptIo` and `MPModelProto`/`Glop`/`PDLP` binary Protobuf wire codecs in `OptProto` (`lib/math/opt/io`) | `P1.M1`, `P1.M2` |
| **P1.M4** | Implement `lib/compat/ortools/lp` (`OrToolsGlop`, `OrToolsPdlp`) with immutable handle-passing and `int64`/status alignment | `P1.M3` |
| **P1.M5** | Add Pillar 1 Netlib/QP/infeasibility test suites to `ortoolsconf --only p1`, QuickCheck `props.sml`, and 16 MiB bomb tests | `P1.M4` |
| **P1.M6** | Pillar 1 sign-off: `make docs`, `make check-docs`, `bin/rune-test run --level milestone --changed` (under `systemd-run` `-j 4`), `nagconf --only p7`, and `ortoolsconf --only p1 --oracle-check` | `P1.M5` |
