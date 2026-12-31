# Mathematical Optimization and Operations Research

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 mathematical optimization and operations research library
(`lib/math/opt`), providing immutable problem modelling, pure string/byte
standard problem codecs, automatic differentiation and derivative checking,
conic/convex programming, nonlinear programming, robust nonlinear least
squares, derivative-free and global optimization, mixed-integer linear and
nonlinear programming, and combinatorial operations research targeting NAG
Mark 31.1 Chapters `E04`, `E05`, and `H`.

## Modules

- **Errors & Resource Limits:** `OptError` (`OPT_ERROR`) and `OptLimits`
  (`OPT_LIMITS`) enforce pre-allocation dimension, nonzero, SDP dimension,
  iteration, evaluation, branch-and-bound node, and byte limits.
- **Immutable Modelling (`E04` NOMS):** `OptModel` (`OPT_MODEL`) provides an
  immutable builder supporting linear, quadratic, second-order cone,
  semidefinite, bilinear matrix inequality, integer/binary, and nonlinear
  objectives and constraints with automatic problem classification and
  universal solver dispatch (`solve`, `solveWithStart`, `solveConic`).
- **Pure Codecs (`E04` `e04sa`/`sb`):** `OptCodec` (`OPT_CODEC`) provides
  zero-I/O parsers and serializers for fixed and free-format MPS, Maros-Meszaros
  QPS, SDPA sparse SDP format, and compact binary `OptModel` snapshots.
- **Automatic Differentiation & Verification (`E04` `e04ya`):** `OptAutograd`
  (`OPT_AUTOGRAD`) bridges `Autograd` and `Dual` for exact gradients,
  Curtis-Powell-Reid graph-colored sparse Jacobians, Hessian-vector products,
  sparse Hessians, and central-FD / complex-step derivative checking.
- **Conic & Convex Solvers (`E04`):** `OptLp` (`OPT_LP`), `OptQp` (`OPT_QP`),
  `OptSocp` (`OPT_SOCP`), and `OptSdp` (`OPT_SDP`) provide LP presolve, dual
  revised simplex, Mehrotra IPM, sensitivity ranging, active-set/IPM/ADMM QP,
  NNLS/BVLS/LSEI, homogeneous self-dual Nesterov-Todd SOCP/QCQP, symmetric-cone
  SDP IPM, and PENNON generalized augmented Lagrangian BMI-SDP solvers.
- **Nonlinear Programming & Least Squares (`E04`):** `OptNlp` (`OPT_NLP`)
  provides IPOPT-class filter-line-search primal-dual IPM over `SparseLdlt`
  with exact Sylvester inertia regularization, SNOPT-class active-set SQP with
  elastic-mode QPs, PHR augmented Lagrangian, Trust-Region Newton-CG/SR1, and
  FOAS L-BFGS-B. `OptNls` (`OPT_NLS`) provides bound-constrained TRF/Dogbox
  (`bxnl`) and general constrained robust data fitting (`dataFit`).
- **Derivative-Free & Global Optimization (`E04`, `E05`):** `OptDfo` (`OPT_DFO`)
  implements Powell `NEWUOA`, `BOBYQA`, `COBYLA`, Cartis-Fiala-Marten-Roberts
  `DFO-LS`, and Nelder-Mead. `OptGlobal` (`OPT_GLOBAL`) implements deterministic
  Huyer-Neumaier `MCS`, Particle Swarm Optimization, QMC multi-start SQP,
  Differential Evolution (`DE/best/1/bin`, `DE/rand/1/bin`, `JADE`), Dual
  Annealing, and standalone Matern-5/2 GP Bayesian Optimization.
- **Operations Research (`H`):** `OptMilp` (`OPT_MILP`) implements sparse
  branch-and-cut MILP with GMI, MIR, and knapsack cover cuts; `OptMinlp`
  (`OPT_MINLP`) implements Duran-Grossmann Outer Approximation and Nonlinear
  Branch-and-Bound; `OptOr` (`OPT_OR`) implements Transportation, Assignment,
  exact and heuristic TSP, best-k-subset B&B, and 0-1 / bounded Knapsack.
- **Formatting & REPL Integration:** `OptPretty` (`OPT_PRETTY`) and `OptRepl`
  (`OPT_REPL`) provide structured `Pretty.doc` tables and automatic
  `Compiler.addPrettyPrinter` hooks for `OptModel.t`.
