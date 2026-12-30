# Pillar 7 Roadmap: Local & Global Optimization and Operations Research (`lib/math/opt`, `lib/math/opt/io` & `lib/compat/nag/opt`)

Sub-roadmap of [../nag.md](../nag.md) (`P7`). Creates Rune's pure-SML
optimization and operations research stack (**`lib/math/opt`** plus
I/O-isolated **`lib/math/opt/io`**) delivering full NAG Mark 31.1 parity for
Chapters **`E04`** (*Minimizing or Maximizing a Function*, including the full
handle-based NAG Optimization Modelling Suite `e04ra`-`e04zz`), **`E05`**
(*Global Optimization*), and **`H`** (*Operations Research*), paired with
**`lib/compat/nag/opt`**.

Depends on: **Pillar 0** (`RandomEngine`, `Qmc`, `TensorOptimize`), **Pillar 2**
(`Lapack` dense Cholesky/LDLT/QR/SVD/rank-1 updates), and **Pillar 3**
(`lib/sparse` `SparseLu`, `SparseLdlt` with Sylvester inertia, `SparseChol`,
`SparseKrylov`).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`3` Chapters)

| Ch | NAG Mark 31.1 Scope | Layer 1 Modules (`lib/math/opt` + `opt/io`) | `lib/compat/nag/opt` | Primary Oracles |
|---|---|---|---|---|
| `E04` (NOMS) | Handle-based Optimization Modelling Suite (`e04ra` init, `e04r*` builders for linear/quad/SOC/SDP/nonlinear objectives & constraints, variable bounds, options, `e04sa`/`sb` MPS/SDPA/binary codecs) | `OptModel`, `OptCodec` (pure strings/bytes in `lib/math/opt`) + `OptIo` (files in `lib/math/opt/io`) | `NagE04` | Round-trip codec tests, schema invariants |
| `E04` (LP/QP/Conic) | Sparse/dense LP (`e04mt`, `e04mf`), QP/QCQP/SOCP (`e04pt`, `e04nf`, `e04nk`, `e04nc`, `e04nq`), SDP & BMI-SDP (`e04sv`), NNLS/BVLS/LSEI | `OptLp`, `OptQp`, `OptSocp`, `OptSdp` | `NagE04` | `SciPy.optimize.linprog` (HiGHS), Netlib LP, Maros-M\'esz\'aros QP, strong duality & KKT |
| `E04` (NLP/NLLS) | Sparse NLP IPM (`e04st` IPOPT-class), sparse/dense active-set SQP (`e04sr`, `e04wd`, `e04uc`, `e04uf`), bound-constrained FOAS (`e04kf`), Trust-Region Newton-CG/SR1, Augmented Lagrangian, bound-constrained NLLS (`e04gg` BXNL), robust general data fitting ($L_1/L_\infty$/Huber/Cauchy/elastic-net, `e04gn`), derivative checker (`e04ya`) & `Autograd` hooks | `OptNlp`, `OptNls`, `OptAutograd` | `NagE04` | `SciPy.optimize` (`SLSQP`, `trust-constr`, `least_squares`), Hock-Schittkowski, Mor\'e-Garbow-Hillstrom, KKT |
| `E04` (DFO) | Derivative-free box-constrained (`e04jd`/`e04je` BOBYQA/NEWUOA), derivative-free constrained (`COBYLA`), derivative-free NLLS (`e04ff`/`e04fg` DFO-LS), Nelder-Mead (`e04cb`) | `OptDfo` | `NagE04` | `SciPy.optimize` (`COBYLA`, `Nelder-Mead`, `Powell`), MGH/Wild benchmarks |
| `E05` | Multi-Level Coordinate Search (`e05jb` MCS), Particle Swarm Optimization (`e05sa`/`sb` PSO), Multi-start SQP (`e05uc`), Differential Evolution, Dual Annealing, standalone Bayesian Opt | `OptGlobal` | `NagE05` | `SciPy.optimize` (`differential_evolution`, `dual_annealing`), Rastrigin/Rosenbrock/Ackley/Schwefel/Himmelblau |
| `H` | Sparse Branch-and-Cut MILP (`h02bk`), Outer-Approximation / B&B MINLP (`h02da`), Transportation (`h03ab`), TSP (`h03bb`), Best-Subset selection (`h05aa`/`ab`), Knapsack | `OptMilp`, `OptMinlp`, `OptOr` (bridging `lib/graph`, `lib/simplex`, `lib/fd`) | `NagH` | `SciPy.optimize.milp` (HiGHS), `NetworkX`, `GraphExact`, branch-and-bound optimality gap |

---

## Acyclic `library.build` Blueprint

```text
lib/math/opt/library.build:
  requires collections random rational math/algebra math/float tensor sparse autograd simplex graph fd pretty pretty/repl end
  exports (signature OPT_ERROR, structure OptError,
           signature OPT_LIMITS, structure OptLimits,
           signature OPT_MODEL, structure OptModel,
           signature OPT_CODEC, structure OptCodec,
           signature OPT_AUTOGRAD, structure OptAutograd,
           signature OPT_LP, structure OptLp,
           signature OPT_QP, structure OptQp,
           signature OPT_SOCP, structure OptSocp,
           signature OPT_SDP, structure OptSdp,
           signature OPT_NLP, structure OptNlp,
           signature OPT_NLS, structure OptNls,
           signature OPT_DFO, structure OptDfo,
           signature OPT_GLOBAL, structure OptGlobal,
           signature OPT_MILP, structure OptMilp,
           signature OPT_MINLP, structure OptMinlp,
           signature OPT_OR, structure OptOr,
           signature OPT_PRETTY, structure OptPretty,
           signature OPT_REPL, structure OptRepl)
  (* STRICTLY ZERO lib/io, ZERO lib/compress, ZERO compat/* *)

lib/math/opt/io/library.build:
  requires collections io compress math/opt end
  exports (signature OPT_IO, structure OptIo)
  (* Pure file & .gz I/O boundary for MPS, QPS, SDPA, and binary OptModel snapshots *)

lib/compat/nag/opt/library.build:
  requires collections random math/algebra math/float tensor sparse math/opt math/opt/io end
  exports (signature NAG_E04, structure NagE04,
           signature NAG_E05, structure NagE05,
           signature NAG_H, structure NagH)
```

---

## SML '97 Design Principles & Conventions

1. **Canonical `<Lib>Error` & `<Lib>Limits` (`D4`):** `OptError.Error`
   (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`,
   `NonConvexProblem`, `SingularKkt`, `UnsupportedProblemClass`,
   `CodecError`, `LimitExceeded`) and `OptLimits.t` (`maxVars`, `maxCons`,
   `maxNnz`, `maxSdpDim`, `maxIter`, `maxFuncEvals`, `maxBbNodes`,
   `maxBytes : IntInf.int`), tagged `Area: Numerical computing and statistics`.
   Solver termination outcomes (`Optimal`, `Infeasible`, `Unbounded`,
   `InfeasibleOrUnbounded`, `MaxIter`, `MaxEvals`, `MaxNodes`, `Stalled`,
   `Suboptimal`) are explicit algebraic datatype values in result records --
   never silently conflated with exceptions!
2. **Dual Layer 1 API (`D8`):**
   - **Immutable `OptModel.t` Builder:** Every builder call (`setLinObj`,
     `setQuadObj`, `addLinCon`, `addQuadCon`, `addSocCon`, `addSdpCon`,
     `setNonlinObj`, `setNonlinCon`, `setBounds`, `setVarKind`, `setOption`)
     returns a new immutable `OptModel.t` (zero `ref` mutation), with a smart
     dispatcher `OptModel.solve : OptModel.t -> OptModel.solution` routing to
     the matching specialized solver.
   - **Direct Per-Class Modules:** `OptLp.solve`, `OptQp.solve`, `OptSocp.solve`,
     `OptSdp.solve`, `OptNlp.solve`, `OptNls.solve`, `OptDfo.solve`,
     `OptGlobal.solve`, `OptMilp.solve`, `OptMinlp.solve`, `OptOr.*` take
     minimal typed problem records directly.
3. **First-Class `Autograd` Integration (`OptAutograd`):** Automatically derives
   exact gradients, sparse colored Jacobians (Curtis-Powell-Reid graph coloring),
   and Hessian-vector products / sparse Hessians from pure SML `Autograd`
   functions, plus provides NAG `e04ya`-style finite-difference vs analytic
   derivative verification (`checkGrad`, `checkJacobian`, `checkHessian`).
4. **Pure-SML Consolidation:** Refactor `lib/stats/Regression.fitQuantile`'s
   private Frisch-Newton LP IPM to reuse `OptLp` (or keep `stats/core`
   lightweight while `lib/stats` shares `OptLp`/`OptQp` where helpful without
   introducing dependency cycles).

---

## Algorithmic Specifications by Subsystem

### 1. Sparse Linear Programming (`OptLp`, `E04` `e04mt`/`mf`)
- **Presolve:** Empty row/column elimination, singleton row/column forcing,
  implied bound tightening, redundant row detection, duplicate column merging,
  and Ruiz scaling with exact postsolve primal/dual uncrushing.
- **Dual Revised Simplex:** Steepest-edge / Devex pricing, Harris two-pass
  ratio test, bound flipping, and **Forrest-Tomlin sparse LU basis updates**
  over `SparseLu` (with periodic refactorization).
- **Mehrotra Predictor-Corrector Primal-Dual IPM (`e04mt`):** Sparse normal
  equations ($A D A^T$) via `SparseChol` (with dense-column Woodbury handling)
  or augmented KKT via `SparseLdlt`, Gondzio multiple centrality correctors,
  and optional crossover to a basic optimal solution.
- **Full Duals & Sensitivity Ranging:** Optimal primal $x^*$, dual prices $y^*$,
  reduced costs $z^*$, basis status, and objective/RHS sensitivity intervals.

### 2. Quadratic, Conic & Semidefinite Programming (`OptQp`, `OptSocp`, `OptSdp`, `E04` `e04pt`/`nf`/`nk`/`sv`)
- **Convex & Indefinite QP (`OptQp`):** Active-set null-space QP (`e04nf`/`nk`)
  with Gill-Murray-Saunders Cholesky/QR factor updates; sparse Mehrotra IPM
  over `SparseLdlt`; **OSQP-style ADMM** for large-scale sparse QPs; and
  Lawson-Hanson **NNLS** / Stark-Parker **BVLS** / equality-constrained **LSEI**.
- **QCQP & SOCP (`OptSocp`, `e04pt`):** Homogeneous self-dual embedding with
  **Nesterov-Todd scaling** over second-order cones $\mathbb{Q}_k$, nonnegative
  orthants, and rotated quadratic cones (ECOS/Clarabel-class pure-SML IPM
  over `SparseLdlt`!), detecting primal/dual infeasibility certificates cleanly.
- **SDP & BMI-SDP (`OptSdp`, `e04sv`):** Primal-dual symmetric-cone IPM with
  HKM / Nesterov-Todd directions over `Lapack` (dense) and **PENNON-style
  generalized augmented Lagrangian** (Stingl-Ko\v{c}vara) for linear and
  bilinear matrix inequalities (BMI-SDP).

### 3. Nonlinear Programming & Nonlinear Least Squares (`OptNlp`, `OptNls`, `E04` `e04st`/`sr`/`kf`/`gg`/`gn`)
- **Sparse Filter-Line-Search Interior-Point NLP (`OptNlp.ipm`, `e04st` IPOPT-class):**
  Primal-dual log-barrier method solving symmetric indefinite KKT systems via
  `SparseLdlt` with **inertia-based primal-dual regularization** (checking
  exact `(n_+, n_-, n_0)` Sylvester inertia from `SparseLdlt.inertia`!),
  W\"achter-Biegler filter line search with second-order corrections,
  limited-memory BFGS / exact Hessian, and feasibility restoration phase.
- **Active-Set SQP (`OptNlp.sqp`, `e04sr`/`wd`/`uc` SNOPT-class):**
  Sequential quadratic programming with damped BFGS / exact Lagrangian Hessian,
  elastic-mode QP subproblems solved by `OptQp`, and $L_1$/augmented-Lagrangian
  merit line search.
- **Additional NLP Solvers:** Augmented Lagrangian (ALM), Trust-Region
  Newton-CG (Steihaug-Toint) & Trust-Region SR1, and First-Order Active-Set
  box-constrained solver (`FOAS`, `e04kf`).
- **Nonlinear Least Squares & Robust Data Fitting (`OptNls`, `e04gg`/`gn`):**
  Bound-constrained **Trust-Region Reflective (TRF / Coleman-Li)** and
  **Dogbox** (`BXNL`, `e04gg`) with dense/sparse Jacobian support; general
  constrained robust loss fitting (`e04gn`: $L_2$, $L_1$, $L_\infty$, Huber,
  soft-$L_1$, Cauchy, Arctan, smooth-$L_1$ + elastic-net regularization).

### 4. Derivative-Free & Global Optimization (`OptDfo`, `OptGlobal`, `E04` `e04jd`/`ff`, `E05`)
- **Model-Based DFO (`OptDfo`):** Powell **`NEWUOA`** (unconstrained quadratic
  interpolation trust region), **`BOBYQA`** (`e04jd`/`je`, bound-constrained),
  **`COBYLA`** (linear-model nonlinearly constrained trust region), and
  **`DFO-LS`** (`e04ff`/`fg`, Cartis-Fiala-Marten-Roberts derivative-free
  Gauss-Newton trust region for NLLS).
- **Global Optimization (`OptGlobal`, `E05`):**
  - **Multi-Level Coordinate Search (`MCS`, `e05jb`, Huyer-Neumaier):**
    Deterministic box-splitting with local quadratic/SQP polish.
  - **Particle Swarm Optimization (`PSO`, `e05sa`/`sb`):** Explicit `Random.gen`,
    constriction factor, adaptive inertia, optional local SQP/BOBYQA polish.
  - **Multi-Start Constrained Local Opt (`e05uc`):** QMC (`lib/random/Qmc`
    Sobol / LHS) initial design + clustered `OptNlp.sqp` / `ipm` runs.
  - **Differential Evolution (DE/best/1/bin & JADE)**, **Dual Annealing**
    (Tsallis generalized simulated annealing + local L-BFGS-B), and standalone
    **GP Bayesian Optimization** (EI/UCB over `Qmc`).

### 5. Operations Research (`OptMilp`, `OptMinlp`, `OptOr`, `H`)
- **Sparse Branch-and-Cut MILP (`OptMilp`, `h02bk`):**
  Presolve + root LP (`OptLp` dual simplex) + cutting planes (**Gomory mixed-
  integer cuts**, **MIR cuts**, **knapsack cover cuts**, **clique cuts**) +
  branch-and-bound with pseudocost / strong branching, best-bound + diving node
  selection, and primal heuristics (rounding, feasibility pump, RINS).
- **MINLP (`OptMinlp`, `h02da`):** Duran-Grossmann **Outer Approximation**
  (alternating `OptMilp` master and `OptNlp` NLP subproblems) plus nonlinear
  Branch-and-Bound for non-convex/general MINLPs.
- **Combinatorial OR (`OptOr`, `h03ab`/`h03bb`/`h05aa`):**
  Transportation & assignment problems directly bridging `lib/graph/GraphFlow`
  (Network Simplex) and `GraphMatch` (Hungarian / Jonker-Volgenant); exact &
  heuristic TSP bridging `lib/graph/exact/GraphExact.exactTsp` + Lin-Kernighan
  / 2-opt/3-opt; **Best-Subset Branch-and-Bound (`h05aa`/`ab`)**; and 0-1 /
  bounded Knapsack (DP + Horowitz-Sahni B&B).

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p7`):**
  - `OptLp` / `OptMilp`: `SciPy.optimize.{linprog, milp}` (HiGHS) + Netlib LP
    fixtures (`afiro`, `adlittle`, `blend`, `sc50a`, `sc50b`, `share2b`) +
    MIPLIB-small fixtures + primal/dual KKT & strong duality residual check
    $|c^T x - b^T y| / (1 + |c^T x|) < 10^{-8}$.
  - `OptQp` / `OptSocp` / `OptSdp`: Maros-M\'esz\'aros convex QP subset +
    analytic SOCP/SDP benchmarks (Fermat-Weber, max-cut Goemans-Williamson SDP,
    minimum-enclosing-ellipsoid, Lov\'asz $\vartheta$) verified by exact KKT +
    positive-semidefiniteness certificate $\lambda_{\min}(X), \lambda_{\min}(Z) \ge -10^{-8}$.
  - `OptNlp` / `OptNls` / `OptDfo`: `SciPy.optimize.{minimize, least_squares}`
    + **Hock-Schittkowski** (30+ benchmark problems) + **Mor\'e-Garbow-Hillstrom**
    (all 35 NLLS problems) + exact KKT complementarity & stationarity verifier.
  - `OptGlobal` / `OptOr`: `SciPy` DE/DA, `NetworkX`, `GraphExact`, and classic
    global test functions (Rastrigin, Ackley, Griewank, Rosenbrock, Himmelblau).
- **16 MiB Fixed-Heap Bombs:** Infeasible/unbounded LP/QP/SOCP/SDP/NLP, huge
  MIP node explosion capped by `OptLimits.strict.maxBbNodes`, oversized MPS
  files capped by `maxBytes`, and non-finite user callbacks -- all terminate
  cleanly with status or `OptError.Error` without OOM.

---

## Milestone DAG (`P7.M0`-`P7.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P7.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/math/opt`, `lib/math/opt/io`, and `lib/compat/nag/opt` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P2.M2`, `P3.M1` |
| **P7.M1** | Implement `OptError`, `OptLimits`, immutable `OptModel`, `OptCodec` (pure MPS/QPS/SDPA/binary), `OptIo` (`lib/math/opt/io`), and `OptAutograd` (AD + derivative checker `e04ya`) | `P7.M0` |
| **P7.M2** | Implement `OptLp` (presolve, dual revised simplex w/ Forrest-Tomlin LU, Mehrotra sparse IPM, duals & ranging) | `P7.M1` |
| **P7.M3** | Implement `OptQp` (active-set, IPM, ADMM, NNLS/BVLS/LSEI), `OptSocp` (homogeneous self-dual Nesterov-Todd IPM), and `OptSdp` (primal-dual IPM + PENNON BMI-SDP) | `P7.M2` |
| **P7.M4** | Implement `OptNlp` (IPOPT-class filter-line-search IPM over `SparseLdlt`, active-set SQP, ALM, Trust-Region Newton-CG/SR1, FOAS) and `OptNls` (BXNL TRF/dogbox, robust $L_1/L_\infty$/Huber/Cauchy/elastic-net) | `P7.M3` |
| **P7.M5** | Implement `OptDfo` (`NEWUOA`, `BOBYQA`, `COBYLA`, `DFO-LS`) and `OptGlobal` (`MCS`, `PSO`, Multi-start SQP, DE, Dual Annealing, standalone GP BO) | `P7.M4` |
| **P7.M6** | Implement `OptMilp` (sparse branch-and-cut w/ Gomory/MIR/cover cuts & heuristics), `OptMinlp` (outer approximation & nonlinear B&B), and `OptOr` (Transportation/TSP/Best-Subset/Knapsack bridging `lib/graph`/`simplex`/`fd`) | `P7.M2`, `P7.M4` |
| **P7.M7** | Implement `OptPretty`, `OptRepl`, and `lib/compat/nag/opt` (`NagE04` incl. NOMS handle lifecycle & `irevcm` adapters, `NagE05`, `NagH`) | `P7.M1`-`P7.M6` |
| **P7.M8** | Pillar 7 sign-off: `nagconf --only p7 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P7.M7` |
