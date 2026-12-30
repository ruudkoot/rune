# Mathematical Optimization and Operations Research

Pure Standard ML '97 mathematical optimization and operations research library
(`lib/math/opt`), providing immutable problem modelling, pure string/byte
standard problem codecs, automatic differentiation and derivative checking,
conic/convex programming, nonlinear programming, robust nonlinear least
squares, derivative-free and global optimization, mixed-integer linear and
nonlinear programming, and combinatorial operations research targeting NAG
Mark 31.1 Chapters `E04`, `E05`, and `H`.

\#\# Modules

- \*\*Errors &amp; Resource Limits:\*\* [`OptError`](str/OptError.md) ([`OPT_ERROR`](sig/OPT_ERROR.md)) and [`OptLimits`](str/OptLimits.md)
  ([`OPT_LIMITS`](sig/OPT_LIMITS.md)) enforce pre-allocation dimension, nonzero, SDP dimension,
  iteration, evaluation, branch-and-bound node, and byte limits.
- \*\*Immutable Modelling (`E04` NOMS):\*\* [`OptModel`](str/OptModel.md) ([`OPT_MODEL`](sig/OPT_MODEL.md)) provides an
  immutable builder supporting linear, quadratic, second-order cone,
  semidefinite, bilinear matrix inequality, integer/binary, and nonlinear
  objectives and constraints with automatic problem classification and
  universal solver dispatch (`solve`, `solveWithStart`, `solveConic`).
- \*\*Pure Codecs (`E04` `e04sa`/`sb`):\*\* [`OptCodec`](str/OptCodec.md) ([`OPT_CODEC`](sig/OPT_CODEC.md)) provides
  zero-I/O parsers and serializers for fixed and free-format MPS, Maros-Meszaros
  QPS, SDPA sparse SDP format, and compact binary [`OptModel`](str/OptModel.md) snapshots.
- \*\*Automatic Differentiation &amp; Verification (`E04` `e04ya`):\*\* [`OptAutograd`](str/OptAutograd.md)
  ([`OPT_AUTOGRAD`](sig/OPT_AUTOGRAD.md)) bridges `Autograd` and `Dual` for exact gradients,
  Curtis-Powell-Reid graph-colored sparse Jacobians, Hessian-vector products,
  sparse Hessians, and central-FD / complex-step derivative checking.
- \*\*Conic &amp; Convex Solvers (`E04`):\*\* [`OptLp`](str/OptLp.md) ([`OPT_LP`](sig/OPT_LP.md)), [`OptQp`](str/OptQp.md) ([`OPT_QP`](sig/OPT_QP.md)),
  [`OptSocp`](str/OptSocp.md) ([`OPT_SOCP`](sig/OPT_SOCP.md)), and [`OptSdp`](str/OptSdp.md) ([`OPT_SDP`](sig/OPT_SDP.md)) provide LP presolve, dual
  revised simplex, Mehrotra IPM, sensitivity ranging, active-set/IPM/ADMM QP,
  NNLS/BVLS/LSEI, homogeneous self-dual Nesterov-Todd SOCP/QCQP, symmetric-cone
  SDP IPM, and PENNON generalized augmented Lagrangian BMI-SDP solvers.
- \*\*Nonlinear Programming &amp; Least Squares (`E04`):\*\* [`OptNlp`](str/OptNlp.md) ([`OPT_NLP`](sig/OPT_NLP.md))
  provides IPOPT-class filter-line-search primal-dual IPM over `SparseLdlt`
  with exact Sylvester inertia regularization, SNOPT-class active-set SQP with
  elastic-mode QPs, PHR augmented Lagrangian, Trust-Region Newton-CG/SR1, and
  FOAS L-BFGS-B. [`OptNls`](str/OptNls.md) ([`OPT_NLS`](sig/OPT_NLS.md)) provides bound-constrained TRF/Dogbox
  (`bxnl`) and general constrained robust data fitting (`dataFit`).
- \*\*Derivative-Free &amp; Global Optimization (`E04`, `E05`):\*\* [`OptDfo`](str/OptDfo.md) ([`OPT_DFO`](sig/OPT_DFO.md))
  implements Powell `NEWUOA`, `BOBYQA`, `COBYLA`, Cartis-Fiala-Marten-Roberts
  `DFO-LS`, and Nelder-Mead. [`OptGlobal`](str/OptGlobal.md) ([`OPT_GLOBAL`](sig/OPT_GLOBAL.md)) implements deterministic
  Huyer-Neumaier `MCS`, Particle Swarm Optimization, QMC multi-start SQP,
  Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`), Dual
  Annealing, and standalone Matern-5/2 GP Bayesian Optimization.
- \*\*Operations Research (`H`):\*\* [`OptMilp`](str/OptMilp.md) ([`OPT_MILP`](sig/OPT_MILP.md)) implements sparse
  branch-and-cut MILP with GMI, MIR, and knapsack cover cuts; [`OptMinlp`](str/OptMinlp.md)
  ([`OPT_MINLP`](sig/OPT_MINLP.md)) implements Duran-Grossmann Outer Approximation and Nonlinear
  Branch-and-Bound; [`OptOr`](str/OptOr.md) ([`OPT_OR`](sig/OPT_OR.md)) implements Transportation, Assignment,
  exact and heuristic TSP, best-k-subset B&amp;B, and 0-1 / bounded Knapsack.
- \*\*Formatting &amp; REPL Integration:\*\* [`OptPretty`](str/OptPretty.md) ([`OPT_PRETTY`](sig/OPT_PRETTY.md)) and [`OptRepl`](str/OptRepl.md)
  ([`OPT_REPL`](sig/OPT_REPL.md)) provide structured `Pretty.doc` tables and automatic
  `Compiler.addPrettyPrinter` hooks for [`OptModel.t`](sig/OPT_MODEL.md#type-t).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Numerical computing and statistics

| Signature |  |
| --- | --- |
| [`OPT_AUTOGRAD`](sig/OPT_AUTOGRAD.md) | Automatic differentiation hooks bridging `Autograd` and `Dual` to optimization models, Curtis-Powell-Reid graph-colored sparse Jacobians and Hessians, and NAG `e04ya` derivative checking via central finite differences and complex-step differentiation. |
| [`OPT_CODEC`](sig/OPT_CODEC.md) | Pure string and byte codecs (zero `lib/io` dependency) for mathematical optimization standards: fixed and free-format MPS (LP/MILP), Maros-Meszaros QPS (`QUADOBJ`), SDPA sparse SDP (`.dat-s`), and deterministic compact binary [`OptModel.t`](sig/OPT_MODEL.md#type-t) snapshots with resource-limit bomb guards. |
| [`OPT_DFO`](sig/OPT_DFO.md) | Derivative-free optimization (DFO) solvers requiring zero derivatives: \- Powell `newuoa` (unconstrained quadratic-interpolation trust region), \- Powell `bobyqa` (`e04jd`/`e04je`, bound-constrained quadratic-interpolation   trust region with TRSBOX active-set trust-region subproblem), \- Powell `cobyla` (linear-interpolation trust region for nonlinearly   constrained derivative-free optimization), \- Cartis-Fiala-Marten-Roberts `dfoLs` (`e04ff`/`e04fg`, derivative-free   Gauss-Newton trust region for bound-constrained nonlinear least squares), \- Nelder-Mead simplex search (`nelderMead`, `e04cb`). |
| [`OPT_ERROR`](sig/OPT_ERROR.md) | Structured diagnostic error codes and uniform exception shared across `lib/math/opt`, `lib/math/opt/io`, and `lib/compat/nag/opt`. |
| [`OPT_GLOBAL`](sig/OPT_GLOBAL.md) | Global optimization solvers covering NAG Chapter `E05` and modern stochastic and Bayesian global optimization methods: \- Deterministic Multi-Level Coordinate Search (`mcs`, `e05jb`, Huyer-Neumaier)   with golden-ratio box splitting and local polish, \- Particle Swarm Optimization (`pso`, `e05sa`/`e05sb`) with explicit   `Random` generator state, Clerc-Kennedy constriction factor, adaptive   inertia, and optional local polish, \- Multi-Start Constrained Local Optimization (`multiStart`, `e05uc`) combining   `Qmc` Sobol/Latin Hypercube designs, basin clustering, and [`OptNlp.sqp`](sig/OPT_NLP.md#val-sqp)/`ipm`, \- Differential Evolution (`diffEvol`: `DE/best/1/bin`, `DE/rand/1/bin`, and   adaptive `JADE`), \- Dual Annealing (`dualAnnealing`: Tsallis generalized simulated annealing   with local polish), \- Standalone Gaussian Process Bayesian Optimization (`bayesOpt`: Matern-5/2   GP surrogate with Expected Improvement or Upper Confidence Bound over `Qmc`). |
| [`OPT_LIMITS`](sig/OPT_LIMITS.md) | Pre-allocation and solver resource bounds shared across `lib/math/opt` and `lib/math/opt/io` to guard against oversized models, codec bombs, and runaway solver iterations. |
| [`OPT_LP`](sig/OPT_LP.md) | Sparse and dense linear programming (LP) solver featuring presolve and exact primal/dual postsolve, Ruiz equilibration, dual revised simplex with steepest-edge pricing, Harris two-pass bound-flipping ratio test, and Forrest-Tomlin eta updates over `SparseLu`, Mehrotra predictor-corrector primal-dual sparse IPM over `SparseLdlt` with Gondzio centrality correctors and optional crossover, plus exact objective and RHS sensitivity ranging. |
| [`OPT_MILP`](sig/OPT_MILP.md) | Sparse Branch-and-Cut Mixed-Integer Linear Programming (MILP) solver over [`OptLp`](str/OptLp.md) featuring domain-propagation presolve, Gomory Mixed-Integer (GMI), Mixed-Integer Rounding (MIR), and knapsack cover cutting planes, pseudocost and strong branching, best-bound + diving node selection, primal rounding and feasibility-pump heuristics, and strict `maxBbNodes` limits in [`OptLimits.t`](sig/OPT_LIMITS.md#type-t). |
| [`OPT_MINLP`](sig/OPT_MINLP.md) | Mixed-Integer Nonlinear Programming (MINLP) solvers combining Duran-Grossmann Outer Approximation (`OuterApprox`, alternating [`OptMilp`](str/OptMilp.md) master problems and [`OptNlp`](str/OptNlp.md) continuous subproblems) with Nonlinear Branch-and-Bound (`BranchAndBound`, for general and non-convex MINLPs). |
| [`OPT_MODEL`](sig/OPT_MODEL.md) | Immutable composable optimization modelling suite ([`OptModel.t`](sig/OPT_MODEL.md#type-t)) backing NAG `E04` NOMS (`e04ra`\-`e04zz`). Supports linear, quadratic, second-order cone, semidefinite, bilinear matrix inequality, integer/binary, and nonlinear objectives and constraints with zero mutable handle state, automatic problem classification, and conic solver dispatch. |
| [`OPT_NLP`](sig/OPT_NLP.md) | Smooth nonlinear programming (NLP) solvers supporting general equality, inequality, linear, and box constraints: \- IPOPT-class filter-line-search primal-dual interior-point method (`Ipm`)   over `SparseLdlt` with exact Sylvester inertia regularization,   second-order corrections, and feasibility restoration, \- SNOPT-class active-set sequential quadratic programming (`Sqp`) with   Powell-damped BFGS or exact Lagrangian Hessian, elastic-mode QP   subproblems over [`OptQp`](str/OptQp.md), and L1 merit line search, \- Powell-Hestenes-Rockafellar augmented Lagrangian (`Alm`), \- Trust-Region Newton-CG (Steihaug-Toint) and SR1 (`TrustRegion`), and \- First-order active-set box-constrained L-BFGS-B (`Foas`, `e04kf`). |
| [`OPT_NLS`](sig/OPT_NLS.md) | Bound-constrained nonlinear least squares (`bxnl`, `e04gg`: Trust-Region Reflective Coleman-Li and Dogbox with dense, sparse, or graph-colored Jacobians) and general constrained robust data fitting (`dataFit`, `e04gn`) supporting `L2`, `L1`, `LInf`, `Huber`, `SoftL1`, `Cauchy`, `Arctan`, and `ElasticNet` losses with box, linear, and nonlinear constraints. |
| [`OPT_OR`](sig/OPT_OR.md) | Combinatorial operations research solvers covering NAG Chapter `H` routines: \- `transportation` (`h03ab`) bridging `GraphFlow` network simplex, \- `assignment` bridging `GraphMatch` Hungarian and Jonker-Volgenant solvers, \- `tsp` (`h03bb`) bridging `GraphExact` exact TSP (small/medium) plus   2-opt / 3-opt / Lin-Kernighan iterated local search (larger instances), \- `bestSubset` (`h05aa`/`h05ab`) exact branch-and-bound best-k-subset   selection over monotone user objectives, \- `knapsack01` and `knapsackBounded` (exact dynamic programming and   Horowitz-Sahni branch-and-bound). |
| [`OPT_PRETTY`](sig/OPT_PRETTY.md) | Pretty-printing and structured summary tables for optimization models ([`OptModel.t`](sig/OPT_MODEL.md#type-t)), unified solutions, LP/NLP/MILP diagnostics, and KKT residuals via `lib/pretty`. |
| [`OPT_QP`](sig/OPT_QP.md) | Convex and indefinite quadratic programming (QP) solvers and constrained linear least-squares solvers: null-space active-set QP over `Lapack`, sparse Mehrotra primal-dual QP IPM over `SparseLdlt`, OSQP-style ADMM for large-scale sparse convex QPs, Lawson-Hanson NNLS, Stark-Parker BVLS, and equality/inequality constrained LSEI. |
| [`OPT_REPL`](sig/OPT_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for immutable [`OptModel.t`](sig/OPT_MODEL.md#type-t) handles. |
| [`OPT_SDP`](sig/OPT_SDP.md) | Semidefinite programming (SDP) and bilinear matrix inequality (BMI-SDP) solvers: primal-dual symmetric-cone Mehrotra predictor-corrector IPM with HKM and Nesterov-Todd directions over `Lapack`, dual-form LMI solver, and PENNON-style generalized augmented Lagrangian solver (Stingl-Kocvara) for linear and bilinear matrix inequalities. |
| [`OPT_SOCP`](sig/OPT_SOCP.md) | Sparse second-order cone programming (SOCP) and convex quadratically constrained quadratic programming (QCQP) solver using a homogeneous self-dual embedding (HSDE) primal-dual interior-point method with Nesterov-Todd scaling over `SparseLdlt`. |

---

<sub>Generated by runedoc; do not edit.</sub>
