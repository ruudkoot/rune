# Roadmap: Numerical Analysis, Linear Algebra, Optimization, Differential Equations, Statistics, Financial Mathematics & NAG Mark 31.1 Compatibility

The completed PARI/GP 2.19.1 port ([pari.md](pari.md), `M0`-`M34`, done
2026-12-21) and the completed Magma V2.30 port ([magma.md](magma.md),
`P0`-`P9`, done 2026-12-30) established Rune's exact algebraic, number-theoretic,
geometric, and discrete Layer 1 mathematical stack across 24 pure-SML '97
`lib/math/*` libraries, alongside Rune's existing numerical and scientific
libraries refactored in `docs/plans/lib/lib-refactor4.md`:
`lib/math/float`, `lib/math/realinf`, `lib/tensor` (`Blas`, `Lapack`, `Einsum`,
`TensorOptimize`), `lib/sparse` (`SparseDirect`, `SparsePrecond`,
`SparseKrylov`, `SparseEigen`, `SparseFunc`), `lib/fft` (`Fft`, `Dct`,
`Harmonic`, `Nufft`, `Spectral`, `Stft`, `Wavelet`), `lib/stats/core`,
`lib/stats`, `lib/ml`, `lib/finance`, `lib/geom2d`, `lib/mesh`, `lib/simplex`,
`lib/fd`, `lib/graph`, `lib/autograd`, `lib/random`, `lib/collections`, and
`lib/calendar`.

As the **third major mathematical library port** under Rune's three-layer
mathematical architecture ([math.md](math.md)) -- and the first comprehensive
**numerical, scientific, optimization, PDE/ODE, and statistical** port -- this
master umbrella roadmap and its **ten domain pillar sub-roadmaps**
(`docs/plans/math/nag/*.md`) port **all mathematical and statistical
functionality of the NAG Library Mark 31.1** (`https://support.nag.com/numeric/nl/nagdoc_latest/`,
accounting mechanically for all **51** Fortran/FL chapters and **50** C/CL
chapters covering **1,953** FL / **1,664** CL routines: **44** active
mathematical/statistical chapters in full scope, **2** utility chapters mapped
to existing Rune libraries, and **5** platform/license/OpenMP/Fortran-I/O
chapters explicitly excluded) into a strictly acyclic, 100% pure-SML '97,
zero-`_prim`, zero-C-FFI, Rune-only ecosystem. Rather than duplicating Rune's
mature numerical stacks, this roadmap **extends existing domain libraries
in-place**, extracts a shared pure **`lib/stats/multivar`** core uniting
`lib/stats` and `lib/ml`, adds only **four** genuinely new pure-SML numerical
libraries under `lib/math/*` (**`lib/math/interp`**, **`lib/math/diffeq`**,
**`lib/math/pde`**, and **`lib/math/opt`** plus I/O-isolated
**`lib/math/opt/io`**), and pairs every pillar with a vertically sliced
per-vendor-isolated **`lib/compat/nag/*`** completeness facade and 100%-offline
multi-oracle differential verification (**`bin/rune-external nagconf`**):

- **Pillar 0 -- Numerical Foundations, Unboxed `RealVector` Unification, Multi-Engine PRNG/QMC & Cross-Library Refactoring (this document, `P0.M0`-`P0.M7`):**
  Unifies hot-path `lib/math/float` APIs (`Optimize`, `Spline`, `Ode`) onto
  unboxed `RealVector.vector` (zero-copy bridgeable to `Tensor.f64`, updating
  ~24 `lib/`, 10 `tests/`, and 1 `examples/` files atomically); adds `FloatConst`
  (`X01`/`X02`), `DotAcc` (`X03` Ogita-Rump-Oishi `dot2`/`dotK` and Shewchuk
  `sumExact`/`dotExact`), and `Complex.{expm1,log1p,hypot}`; extends `lib/random`
  with pure immutable `RandomEngine` (`SplitMix64`, `MT19937-64`, `MRG32k3a`,
  `Wichmann-Hill`, `NagBasic`, `PCG64`, `Xoshiro256++`, skip-ahead & leapfrog)
  and `Qmc` (Sobol w/ Joe-Kuo direction numbers, Halton, Faure, Niederreiter,
  Owen/digital-shift scrambling, Latin Hypercube), migrating `lib/ml/MlHpo` off
  its private Sobol; adds Tier-A portable `Rank` (`M01`) in `lib/collections`;
  establishes `lib/stats/multivar` (deduplicating `lib/stats` and `lib/ml`) and
  standalone `lib/finance/OptionPricing` (`S30`); normalizes residual error-type
  drift (`MeshError.Error` alias, `Geom2dError.Error`, `TensorOptimize` unified
  on `TensorError.Error`); and scaffolds `tests/runner/nagconf.sml`.
- **Pillar 1 -- Special Functions, Polynomial & Transcendental Roots, Series/Laplace, Numerical Differentiation & Quadrature ([nag/special-roots-quad.md](nag/special-roots-quad.md), `S01`-`S22`, `C02`, `C05`, `C06` series/Laplace, `D04`, `D01`):**
  Brings zero-`tensor` `lib/math/float` (`Special`, `PolyRoots`, `RootFind`,
  `Series`, `NumDiff`, `Integrate`) to full IEEE-754 `real`/`Complex.t` parity
  with NAG `S01`-`S22` (real/complex Bessel $J,Y,I,K$, Hankel, Airy, Kelvin,
  Struve, Fresnel, $E_1/\mathrm{Ei}/\mathrm{Si}/\mathrm{Ci}$, Carlson &
  Legendre elliptic integrals, Jacobi $\mathrm{sn}/\mathrm{cn}/\mathrm{dn}$,
  ${}_1F_1/U/{}_2F_1$, Mathieu, Dawson/Faddeeva `wofz`, Lambert $W$, incomplete
  gamma/beta inverses, orthogonal polynomials & spherical harmonics), Jenkins-Traub
  / Laguerre / closed-form polynomial roots, 1D/nD nonlinear systems (Powell
  hybrid `hybrd`/`hybrj`, Broyden, damped Newton, Anderson, JFNK), Levin/Wynn
  series acceleration & Crump/Weeks/Talbot inverse Laplace, Neville/Richardson
  high-order derivatives, and full 1D QUADPACK (`QAWO`/`QAWF`/`QAWC`/`QAWS`/
  `QAGP`) + multi-D Genz-Malik cubature, Smolyak sparse grids, and QMC
  integration.
- **Pillar 2 -- Dense Linear Algebra, Matrix Functions & Randomized NLA ([nag/linalg-dense.md](nag/linalg-dense.md), `F01`-`F08`, `F10`, `F16`):**
  Closes every dense linear algebra gap in `lib/tensor` (`Blas`, `Lapack`, new
  `RandLinAlg`): banded/packed BLAS-2 & LAPACK (`pbtrf`/`sbev`/`stevr` MRRR/
  `pptrf`), `GSVD` (`ggsvd3`), `GQR`/`GRQ`, constrained/generalized least
  squares (`gglse`/`ggglm`), ordered Schur/QZ (`trsen`/`tgsen`), eigenvalue
  condition numbers (`trsna`), subset eigensolvers (`syevr`/`syevx`), left
  eigenvectors, equilibration & iterative refinement (`gesvx`), rank-1 Cholesky/
  QR updates, Toeplitz Levinson-Durbin (`F04`), matrix trig/hyperbolic/real-power/
  Schur-Parlett `funm`/Fr\'echet derivatives/CARE & DARE Riccati (`F01`), QEP/PEP
  (`F02`), and Mark 31.1 `F10` Randomized NLA (DCT random projections `f10da`,
  randomized SVD `f10ca`).
- **Pillar 3 -- Large-Scale Sparse Linear Systems, Sparse Eigenproblems, FFT & Wavelets ([nag/sparse-fft.md](nag/sparse-fft.md), `F11`, `F12`, `C06` FFT/FGT, `C09`):**
  Extends `lib/sparse` with **FEAST** contour-integration subspace eigensolver
  (`F12` `f12j*`), sparse quadratic/polynomial eigenproblems, additive Schwarz /
  domain-decomposition preconditioning (`f11d*`), and pure step-state reverse-
  communication drivers for `F11` Krylov & `F12` ARPACK/FEAST; extends `lib/fft`
  with 3D single/multi-level DWT (`C09` `c09fa`-`c09fd`), 2D wavelet packets,
  MODWT exact NAG parity, integer lifting wavelets, and the Fast Gauss Transform
  (`C06` `c06sa`).
- **Pillar 4 -- Multivariate Interpolation & Curve/Surface Fitting ([nag/interp-fit.md](nag/interp-fit.md), `E01`, `E02`):**
  New `lib/math/interp` (`InterpError`/`InterpLimits`, `Area: Numerical computing
  and statistics`, zero `lib/io`) plus 1D additions to `lib/math/float/Spline`:
  1D barycentric/Floater-Hormann rational/periodic cubic/exact spline integral/
  arbitrary-degree B-splines; 2D/nD gridded interpolation (bilinear, bicubic,
  tensor-product B-spline); 2D/3D/nD scattered data (modified Shepard
  `e01s*`/`t*`/`z*`, thin-plate/multiquadric/Gaussian RBF, Delaunay linear/
  Clough-Tocher/natural-neighbor over `lib/geom2d`/`lib/mesh`); FITPACK weighted
  least-squares & smoothing B-spline curves/surfaces with automatic knot
  placement and shape constraints (`e02ba*`-`dd*`); 1D/2D Chebyshev series
  (`e02ad*`-`ak*`); $L_1$/$L_\infty$ minimax Remez (`e02al*`/`ga*`/`gc*`); and
  `f64` Pad\'e / AAA rational approximation (`e02ra*`).
- **Pillar 5 -- Ordinary Differential Equations, DAEs, BVPs, Sturm-Liouville & Integral Equations ([nag/diffeq.md](nag/diffeq.md), `D02`, `D05`):**
  New `lib/math/diffeq` (`DiffEqError`/`DiffEqLimits`, zero `lib/io`): high-order
  explicit RK (`DOP853`/Verner), Adams-Bashforth-Moulton, stiff BDF (orders 1-5)
  and implicit Radau IIA with analytical/banded/sparse Jacobians, mass matrices
  $M(t,y)y'=f$, and continuous root/event detection; index-1/2/3 DAE solvers
  (DASSL/IDA & Radau); BVP solvers (Lobatto IIIA collocation, deferred-correction
  FD, single/multiple shooting); regular & singular Sturm-Liouville Pr\"ufer
  eigensolvers (`d02k*`); and `D05` linear nonsingular Fredholm 2nd-kind
  (El-Gendi/Nystr\"om), linear/nonlinear Volterra 1st/2nd-kind, and weakly-singular
  Abel fractional linear multistep solvers.
- **Pillar 6 -- Partial Differential Equations & 2D/3D FEM Quality Meshing ([nag/pde-mesh.md](nag/pde-mesh.md), `D03`, `D06`):**
  New `lib/math/pde` (`PdeError`/`PdeLimits`, zero `lib/io`) plus `D06`
  extensions to `lib/geom2d` and `lib/mesh`: 1D parabolic/DAE Method of Lines
  (FD, Chebyshev $C^0$ collocation, Keller box, adaptive moving mesh), 1D
  hyperbolic conservation laws (upwind, Roe, Osher, HLL, MUSCL/WENO), 2D MOL
  with adaptive local uniform grid refinement, 2D/3D elliptic FD (SIP, FFT fast
  Poisson, geometric/algebraic multigrid over `lib/sparse`), 2D FEM assembly &
  sparsity pattern builder (`d06cb`), Black-Scholes PDE bridge (`d03n*`), and
  `D06` 2D boundary discretization, Constrained Delaunay Triangulation with
  Ruppert/Chew quality refinement, Advancing-Front meshing, barycentric/Laplacian
  smoothing, and anisotropic metric adaptation.
- **Pillar 7 -- Local & Global Optimization and Operations Research ([nag/opt-or.md](nag/opt-or.md), `E04`, `E05`, `H`):**
  New `lib/math/opt` (`OptError`/`OptLimits`, zero `lib/io`) + `lib/math/opt/io`
  (MPS/QPS/SDPA & binary handle file I/O): dual API combining a composable
  immutable `OptModel` builder ADT (backing NAG `E04` NOMS `e04ra`-`e04zz`) with
  direct typed per-class drivers and `Autograd` differentiation/derivative-check
  bridges: Sparse LP (presolve, dual revised simplex w/ Forrest-Tomlin LU,
  Mehrotra IPM, dual sensitivity ranging), QP/QCQP/SOCP (Nesterov-Todd IPM,
  active-set QP, ADMM), SDP/BMI-SDP (primal-dual IPM & PENNON augmented
  Lagrangian), Sparse/Dense Constrained NLP (filter-line-search IPM over
  `SparseLdlt`, active-set SQP, augmented Lagrangian, trust-region Newton-CG/
  SR1, FOAS), NLLS & robust data fitting (BXNL TRF/dogbox, $L_1/L_\infty$/Huber/
  Cauchy/elastic-net), Derivative-Free Optimization (`BOBYQA`, `NEWUOA`,
  `COBYLA`, `DFO-LS`), Global Optimization (`E05`: MCS, PSO, Multi-start SQP,
  DE, Dual Annealing), and Operations Research (`H`: Sparse Branch-and-Cut MILP,
  Outer-Approximation/B&B MINLP, Transportation, TSP, and Best-Subset bridging
  `lib/graph`, `lib/simplex`, and `lib/fd`).
- **Pillar 8 -- Statistics, Probability, Multivariate Analysis, Smoothing, Survival, Time Series, Simulation & Formulas ([nag/stats-g.md](nag/stats-g.md), `G01`-`G13`, `G22`):**
  Extends `lib/stats/core`, `lib/stats/multivar`, and `lib/stats` (refactoring
  `lib/ml` onto `lib/stats/multivar` with zero duplicated kernels): `G01`
  bivariate/multivariate Normal & Student-$t$ CDF (Genz QMC), Studentized range/
  KS/AD distributions, Grubbs & exact Durbin-Watson; `G02`/`G03` Nearest
  Correlation Matrix (`g02a*` Qi-Sun Newton), partial/robust correlation,
  stepwise/best-subsets (Furnival-Wilson), PLS/PCR, CCA, MANOVA, Procrustes,
  Factor rotations (Varimax/Quartimax/Promax/Oblimin), Hotelling $T^2$/Box's M,
  Correspondence Analysis; `G04` DoE (Latin square, split-plot, BIBD, fractional
  factorial, CCD/Box-Behnken, D-optimal), contrasts, Cochran's $Q$; `G05`
  copulas, Brownian bridge, circulant-embedding 1D/2D Gaussian random fields &
  fBm, ARMA/VARMA/GARCH simulation; `G07`/`G08`/`G10`/`G11`/`G12` grouped/
  censored MLE, Peirce outliers, Mood/Siegel-Tukey, Reinsch cubic smoothing
  splines w/ GCV, running medians (4253H/3RSSH), isotonic regression (PAVA),
  log-linear/probit contingency tables, life tables; `G13` VARMA, square-root
  Kalman + EKF/UKF/Particle Filter, transfer functions, BEKK/CCC-GARCH,
  inhomogeneous EMA, PELT & binary-segmentation changepoints; `G22` handle-based
  Wilkinson formula builder bridging `StatsFormula`.
- **Pillar 9 -- Financial Option Pricing, Greeks & Implied Volatility ([nag/finance-s30.md](nag/finance-s30.md), `S30`):**
  Completes `lib/finance/OptionPricing` (standalone scalar + `Tensor.f64`
  vectorized kernels reused by `Pricing`): Black-Scholes-Merton, Heston w/ term
  structure & analytical Greeks + calibration, Merton Jump-Diffusion, Bates,
  analytical Reiner-Rubinstein Barrier (single/double, continuous/discrete) +
  Greeks, analytical Geometric & Arithmetic Asian (Turnbull-Wakeman/Levy/Curran),
  Lookback (floating/fixed), Binary/Digital/Gap/Chooser/Compound (Geske)/
  Forward-Start/Margrabe Exchange/Spread/Quanto, Bjerksund-Stensland (2002) &
  BAW American approximations, CRR/Leisen-Reimer trees, and Bachelier normal &
  J\"ackel vectorized implied volatility.
- **Pillar 10 -- Unified `lib/compat/nag`, `nagconf` Multi-Oracle Harness, 16 MiB Bombs, Benchmarks & Examples ([nag/compat-oracle.md](nag/compat-oracle.md)):**
  Unifies all chapter-scoped vertical-slice `lib/compat/nag/*` facades under
  top-level `lib/compat/nag` (`Nag`), delivers the complete 100%-offline
  `bin/rune-external nagconf` harness across all installed local oracles +
  mathematical self-verifiers + committed published benchmarks (NIST StRD, DLMF,
  Hock-Schittkowski, Mor\'e-Garbow-Hillstrom, Hairer-Wanner, Netlib LP/QP, Haug
  S30), proves 16 MiB fixed-heap bomb safety across all new and extended
  numerical libraries, and ships deterministic `-O2 --count` benchmarks, six
  standalone `RuneOnly` examples, and complete `runedoc`/`docs/plans/math/math.md`
  integration.

Written on 2026-12-30 in the `math_nag_roadmap` worktree. All twelve
architectural decisions (`D1`-`D12`) were reviewed and approved by the owner
during a three-round `/grill-me` design interview. All **14** verbatim Pillar 0
`*_sig.sml` headers at the end of this document were verified before writing
with `/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings,
`0` non-ASCII bytes, `0` `_prim`) and checked against `docs/doc-comments.md`
rules (first paragraphs `<= 160` chars, usage heads on every `val`, `Area:`,
`Equivalents:`, and `Raises:`; full `bin/runedoc --lint` executes at `P0.M1` /
`make check-docs`).

What it rests on:

- **NAG Library Manual Mark 31.1 (`https://support.nag.com/numeric/nl/nagdoc_latest/`, released July 2025):**
  Direct chapter-by-chapter audit of all **51** FL / **50** CL chapters
  (**1,953** FL / **1,664** CL routines), including Mark 31.1's `F10`
  (*Randomized Numerical Linear Algebra*), `G22` (*Linear Model Specification*),
  `E04` NOMS handle-based Optimization Modelling Suite (`e04ra`-`e04zz`, incl.
  `e04sb`), `S30` (*Options Schemes*), and FL-only `P01` (*Error Trapping*).
- **The Rune codebase:** Direct inspection of [math.md](math.md),
  [pari.md](pari.md), [magma.md](magma.md), `docs/plans/lib/lib-refactor1..4.md`,
  all existing numerical/scientific libraries (`lib/math/float`,
  `lib/math/realinf`, `lib/math/poly`, `lib/tensor`, `lib/sparse`, `lib/fft`,
  `lib/stats/core`, `lib/stats`, `lib/ml`, `lib/finance`, `lib/geom2d`,
  `lib/mesh`, `lib/simplex`, `lib/fd`, `lib/graph`, `lib/autograd`,
  `lib/random`, `lib/collections`, `lib/calendar`), `lib/compat/{pari,magma}`,
  `tests/runner/{docchecks,external-main,pariconf,magmaconf}.sml`, and
  `docs/doc-comments.md`.
- **Workstation offline multi-oracle inventory:** Live installed **Python
  3.12.3** (`NumPy 1.26.4`, `SciPy 1.11.4`, `mpmath 1.2.1`, `SymPy 1.12`,
  `scikit-learn 1.4.1`, `PyWavelets 1.1.1`, `NetworkX 2.8.8`, `igraph 0.11.4`),
  **R 4.3.3** (`stats`, `MASS`, `Matrix`, `mgcv`, `nlme`, `survival`, `splines`,
  `cluster`, `boot`, `KernSmooth`, `nnet`, `rpart`, `spatial`), **FLINT 3 / Arb**
  (`/usr/include/flint`), **MPFR** (`/usr/include/mpfr.h`), **PARI/GP**, and
  Rune's own certified arbitrary-precision **`lib/math/realinf`** (`RealBall` /
  `ComplexBall`).

---

## Critical Review of Draft & Comparative System Survey

The draft (`docs/plans/math/nag.md`) explicitly asked us to read critically
and object wherever improvements are warranted. Positioning Rune's SML '97
numerical architecture across six reference numerical computing ecosystems
exposes both the unique strengths to adopt from NAG Mark 31.1 and the exact
pitfalls to avoid:

| System | Type & API Model | Error, State & Precision | Strengths to Adopt | Pitfalls to Avoid in Rune |
|---|---|---|---|---|
| **NAG Library Mark 31.1** | 1,953 Fortran/C routines across 51 chapters: 6-char short names (`e04raf`), descriptive long names (`nag_opt_handle_init`), `irevcm` reverse-comm, NOMS & `G05` handles | IEEE-754 `double` + `X03` extended dot; explicit `ifail` codes, Fortran `IWORK`/`RWORK`/`LDA`, mutable handles & OpenMP | Unmatched numerical breadth, industrial edge-case rigor, unified NOMS optimization handle model, `F10` RNLA, `F12` FEAST, `D02`/`D03`/`D05`/`D06`, `G05` QMC/processes, `S30` option Greeks | Never expose `IWORK`/`RWORK`/`LDA` boilerplate or mutable handles in Layer 1; never leak Fortran reverse-comm where closures shine; never duplicate `lib/{tensor,sparse,fft,stats}` |
| **SciPy / NumPy / scikit-learn** | Python arrays + keyword-argument drivers wrapping LAPACK/SuperLU/ARPACK/QUADPACK/ODEPACK/FITPACK/HiGHS | Untyped runtime checks, dynamic dict/object returns | Clean ergonomic defaults, strong modern algorithm set (HiGHS, Radau, BDF, TRF, QMC, L-BFGS-B), prime offline oracle | Avoid Python dynamic typing & untyped string method dispatch; use static algebraic datatypes and typed result records |
| **R 4.3 (`stats`/`MASS`/`mgcv`/`nlme`/`survival`)** | Statistical formula DSL + S3/S4 model objects | IEEE-754 `double`, `NA`-aware data frames, formula design matrices | Gold-standard statistical rigor & reference oracle for `G01`-`G13`, `G22`, ANOVA, mixed models, survival, smoothing splines | Avoid implicit global RNG (`.Random.seed`) and ad-hoc S3 duck typing; keep `Random.gen` explicit and results strongly typed |
| **GSL / LAPACK / SuiteSparse / ARPACK / FEAST** | Low-level C/Fortran routines with explicit workspace structs & column-major raw pointers | Explicit integer error codes, caller-allocated scratch | Battle-tested numerical kernels (Golub-Kahan, MRRR, Bunch-Kaufman, Thick-Restart Lanczos, FEAST contour, QUADPACK) | Never require manual workspace management in SML '97; use internal unboxed `RealArray` scratch inside pure calls |
| **Julia SciML / JuMP** | Multiple-dispatch problem/algorithm/solution decoupling (`ODEProblem`, `Model`) | Generic element types, AD-integrated solvers | Clean separation of problem specification (`OptModel`, `IvpProblem`, `BvpProblem`, `PdeProblem`) from solver algorithm selection & `Autograd` hooks | Avoid JIT/dynamic-dispatch complexity; SML '97 records, ADTs, and explicit closures give zero-surprise static typing |
| **MATLAB** | Matrix-first scripting with string-keyed `optimoptions`/`odeset` | Implicit mutable globals & 1-based indexing | Clear high-level ODE (`ode45`, `ode15s`, `bvp4c`), optimization, and signal workflows | Never replicate mutable globals or mixed 1-based indexing; keep Rune's SML-native 0-based indexing uniform |

### Six Critical Objections to the Draft (and Adopted Resolutions)

1. **Objection 1 (Massive existing numerical overlap outside `lib/math/*` -- putting all of NAG blindly under `lib/math/*` would duplicate ~100K+ lines of existing Rune code!):**
   Codebase inspection revealed that unlike PARI/GP and Magma (pure algebra/NT),
   NAG's core chapters overlap heavily with Rune's already-mature numerical
   libraries outside `lib/math/*`: `lib/tensor` (`Blas` L1-L3, `Lapack` LU/Chol/
   LDLT/QR/SVD/EVD/QZ/Schur/`expm`/`logm`/`sqrtm`/`sylvester`), `lib/sparse`
   (6 formats, 5 orderings, supernodal Chol, KLU LU, SPQR, 15 preconditioners
   incl. AMG, 14 Krylov solvers, Thick-Restart Lanczos/Krylov-Schur/SVDS),
   `lib/fft` (1D/2D/ND FFT/DCT/DST/CZT/NUFFT/STFT/Wavelets), `lib/stats` +
   `lib/stats/core` (40+ distributions, copulas, hypothesis tests, regression,
   GLM, GAM, mixed effects, survival, time series, Kalman, MCMC), `lib/finance`
   (Black-Scholes, Heston, 1D CN PDE, LSM MC, SVI/SABR), `lib/geom2d`/`lib/mesh`,
   `lib/simplex`, `lib/graph`, and `lib/ml`. Moreover, `lib-refactor4` (`D3`/`D5`)
   enforces a strict **zero-`tensor` invariant** on `lib/math/float` and
   `lib/stats/core` because `lib/tensor` depends on `lib/math/float`.
   - **Resolution (`D3`):** Extend existing domain libraries in-place (`tensor`,
     `sparse`, `fft`, `stats*`, `finance`, `geom2d`, `mesh`, `random`,
     `collections`, `simplex`, `math/float`), extract a shared pure
     **`lib/stats/multivar`** sub-library so `lib/stats` and `lib/ml` never
     duplicate classical multivariate/regularized-regression kernels, and add
     only **four** new pure-SML numerical libraries under `lib/math/*` above
     `lib/tensor`/`lib/sparse` (**`lib/math/interp`**, **`lib/math/diffeq`**,
     **`lib/math/pde`**, **`lib/math/opt`** + **`lib/math/opt/io`**), preserving
     the zero-`tensor` invariant on `lib/math/float`, `lib/stats/core`, and all
     23 algebraic `lib/math/*` libraries.
2. **Objection 2 (Vector-type & error-type friction across existing libraries):**
   `lib/math/float` currently mixes boxed `real vector` (`Optimize`, `Spline`,
   `Ode`) and unboxed `RealVector.vector` (`Integrate.gauss*`), forcing O(n)
   boxing copies at every `Tensor.f64` boundary; `MlHpo` hides a private Sobol
   generator while `lib/random` only has SplitMix64; `MeshError`/`Geom2dMesh`/
   `TensorOptimize` carry residual error drift; and tensor/sparse-backed
   numerical stacks follow `<Lib>Error` + `<Lib>Limits` (`Area: Numerical
   computing and statistics`) rather than algebraic `MathError.Error`.
   - **Resolution (`D4`, `D5`):** In Pillar 0, unify `lib/math/float`
     (`Optimize`, `Spline`, `Ode`) onto unboxed `RealVector.vector` (~24 `lib/`,
     10 `tests/`, 1 `examples/` files), lift `RandomEngine` + `Qmc` into
     `lib/random`, normalize `MeshError`/`Geom2dError`/`TensorOptimize`, and give
     each of the four new `lib/math/{interp,diffeq,pde,opt}` libraries its own
     `<Lib>Error` + `<Lib>Limits` (`Area: Numerical computing and statistics`)
     matching `lib/tensor` and `lib/sparse`.
3. **Objection 3 (Scale -- 51 chapters and 1,953 routines cannot fit cleanly in one monolithic document, and ~300-400 legacy Fortran routines plus platform chapters need explicit policy):**
   NAG Mark 31.1 includes platform/license/OpenMP/Fortran-I/O chapters (`A00`,
   `P01`, `X04`, `X06`, `X07`), utility chapters already in Rune (`M01`, `X05`),
   and ~300-400 scheduled-for-withdrawal legacy routines superseded by `F07`/`F08`
   LAPACK, modern `E04` NOMS, modern `G05`, and modern `C06`.
   - **Resolution (`D1`, `D2`):** Account mechanically for all 51 chapters in
     one master umbrella (`docs/plans/math/nag.md`, Pillar 0 + 14 compiler-
     verified signatures) plus **10** cohesive pillar sub-roadmaps
     (`docs/plans/math/nag/*.md`) each opening with a mandatory `Pk.M0` verified
     signature gate. Exclude `A00`/`P01`/`X04`/`X06`/`X07`, map `M01`/`X05` to
     `lib/collections`/`lib/calendar`, and alias legacy routines in
     `lib/compat/nag` onto their modern replacements.
4. **Objection 4 (Commercial NAG `E04` relies on licensed third-party C/Fortran solvers and mutable handles):**
   NAG's NOMS (`e04ra`-`e04zz`) wraps IPOPT, SNOPT, PENNON, and commercial LP/MILP
   kernels behind mutable C handles.
   - **Resolution (`D8`):** Implement genuine textbook/research-grade 100% pure-
     SML solvers over `lib/tensor`, `lib/sparse`, and `lib/autograd` for every
     class (revised dual simplex + Mehrotra LP IPM, Nesterov-Todd QP/SOCP IPM +
     active-set QP + ADMM, primal-dual SDP + PENNON augmented Lagrangian, filter-
     line-search NLP IPM over `SparseLdlt`, active-set SQP, BXNL/TRF NLLS,
     BOBYQA/NEWUOA/COBYLA/DFO-LS, MCS/PSO/DE global opt, branch-and-cut MILP,
     outer-approximation MINLP) behind a **dual Layer 1 API**: an immutable
     composable `OptModel` builder + direct typed per-class entry points.
5. **Objection 5 (Fortran reverse communication `irevcm` and `IWORK`/`RWORK` workspaces are anti-idiomatic in SML '97):**
   NAG uses `irevcm` loops in `C05`, `D01`, `E04`, `F11`, and `F12` solely
   because Fortran 77 lacked closures.
   - **Resolution (`D7`, `D10`):** Layer 1 uses first-class closures,
     `LinearOp.t`, immutable public handles, explicit `Random.gen`, and internal
     unboxed `RealArray` scratch inside pure calls; pure step-state reverse-
     communication adapters are provided ONLY where NAG explicitly specifies
     `irevcm` inside `lib/compat/nag` (and optional resumable iterative drivers).
6. **Objection 6 (No commercial NAG installation is available as an automated CI oracle):**
   Unlike PARI/GP (open source) or Magma (public web calculator), NAG is
   commercial proprietary software.
   - **Resolution (`D12`):** Build a 100%-offline multi-oracle harness
     (`bin/rune-external nagconf`) backed by already-installed independent
     reference implementations (**SciPy 1.11 / NumPy 1.26 / mpmath 1.2 / SymPy
     1.12 / PyWavelets 1.1 / scikit-learn 1.4**, **R 4.3.3** with `stats`/
     `MASS`/`Matrix`/`mgcv`/`nlme`/`survival`/`splines`/`cluster`, **FLINT 3 /
     MPFR / PARI**, and Rune's certified **`RealBall`/`ComplexBall`**), paired
     with independent mathematical self-verifiers and committed published
     standard benchmark fixtures (**NIST StRD**, **DLMF/Cody/Amos**,
     **Hock-Schittkowski**, **Mor\'e-Garbow-Hillstrom**, **Hairer-Wanner/DETEST**,
     **Netlib LP / Maros-M\'esz\'aros QP**, **Matrix Market**, **Haug S30**).

---

## Architectural Decisions (`D1`-`D12`)

```mermaid
flowchart BT
  col["lib/collections (Tier-A + Rank M01)"]
  rnd["lib/random (SplitMix64 + RandomEngine + Qmc G05)"]
  cal["lib/calendar (X05)"]
  alg["lib/math/algebra (MathError, MathBudget)"]
  ri["lib/math/realinf (RealBall, ComplexBall, X03 oracle)"]
  flt["lib/math/float (ZERO-TENSOR: FloatConst, DotAcc, Complex, Special S01-S22, PolyRoots C02, RootFind C05, Series C06, NumDiff D04, Integrate D01, Spline E01, Optimize, Ode)"]
  g2d["lib/geom2d (+ Geom2dError, CDT/AdvFront D06)"]
  msh["lib/mesh (+ MeshError.Error, 3D tet D06)"]
  smp["lib/simplex (exact/float LP)"]
  grp["lib/graph (+ Network Simplex, Hungarian, exact TSP)"]
  fd["lib/fd (CP branch-and-bound)"]

  ten["lib/tensor (Blas, Lapack F01-F08/F16, RandLinAlg F10, TensorOptimize)"]
  ag["lib/autograd (Dual, Reverse AD, GradLapack)"]
  sp["lib/sparse (Direct, Precond/Schwarz, Krylov, Eigen/FEAST F11-F12)"]
  fft["lib/fft (Fft, Dct, FGT C06, Wavelet 1D/2D/3D C09)"]
  sc["lib/stats/core (ZERO-TENSOR: Stats, Dist, StatsError, StatsLimits)"]
  smv["lib/stats/multivar (SHARED: PCA, FA/Rot, CCA, MDS, Procrustes, Cluster, NearestCorr, Ridge/Lasso/LARS)"]
  st["lib/stats (G01-G13, G22: Genz MV CDF, DoE, Smoothing, Survival, VARMA/EKF/PELT, Processes)"]
  ml["lib/ml (reuses lib/stats/multivar + lib/random/Qmc)"]
  fin["lib/finance (+ OptionPricing S30 standalone + Pricing)"]

  intp["lib/math/interp (NEW: E01 gridded/Shepard/RBF/Delaunay, E02 B-spline surfaces, Chebyshev, L1/minimax, Pade/AAA)"]
  deq["lib/math/diffeq (NEW: D02 DOP853/ABM/BDF/Radau/DAE/BVP/SL, D05 Fredholm/Volterra/Abel)"]
  pde["lib/math/pde (NEW: D03 1D/2D MOL, Riemann, 2D/3D Elliptic, 2D FEM, BS PDE)"]
  opt["lib/math/opt (NEW: E04 NOMS OptModel/LP/QP/SOCP/SDP/NLP/NLLS/DFO, E05 Global, H MILP/MINLP/OR)"]
  optio["lib/math/opt/io (I/O BOUNDARY: MPS, QPS, SDPA, binary handle codecs)"]

  cnag["lib/compat/nag/* + lib/compat/nag (VENDOR ISOLATED: NagC02..NagS..NagS30 + Nag)"]

  col --> alg
  col --> flt
  alg --> flt
  rnd --> flt
  flt --> ten
  col --> ten
  rnd --> ten
  ten --> ag
  ten --> sp
  alg --> sp
  flt --> fft
  ten --> fft
  sc --> fft
  col --> sc
  rnd --> sc
  flt --> sc
  g2d --> msh
  ten --> smv
  sp --> smv
  sc --> smv
  rnd --> smv
  smv --> st
  fft --> st
  ag --> st
  smv --> ml
  flt --> fin
  sc --> fin
  ten --> fin
  cal --> fin

  ten --> intp
  flt --> intp
  g2d --> intp
  msh --> intp
  ten --> deq
  sp --> deq
  flt --> deq
  deq --> pde
  fft --> pde
  g2d --> pde
  msh --> pde
  ten --> opt
  sp --> opt
  ag --> opt
  flt --> opt
  smp --> opt
  grp --> opt
  fd --> opt
  opt --> optio

  intp --> cnag
  pde --> cnag
  opt --> cnag
  optio --> cnag
  st --> cnag
  fin --> cnag
  ri --> cnag
  cal --> cnag
```

### `D1` -- Master Umbrella Roadmap + Ten Domain Pillar Sub-Roadmaps & Per-Pillar `M0` Signature Gates
`docs/plans/math/nag.md` is the master architectural blueprint, refactoring
specification, complete 51-chapter Mark 31.1 ledger, and Pillar 0 roadmap
(embedding **14** compiler-verified verbatim `*_sig.sml` headers upfront). Ten
cohesive pillar sub-roadmaps under `docs/plans/math/nag/*.md` (`P1`-`P10`) hold
domain algorithmic specifications, acyclic `library.build` blueprints,
verification matrices, 16 MiB bomb bounds, and milestone DAGs. Every pillar
`P1`-`P10` opens with a mandatory `Pk.M0` gate that drafts and verifies all
verbatim `*_sig.sml` headers for that pillar with `rune --typecheck-only` and
`runedoc --lint` before any implementation begins.

### `D2` -- Exact NAG Mark 31.1 Functional Scope (51 FL / 50 CL Chapter Accounting)
Every single one of the **51** FL (**50** CL) chapters in NAG Mark 31.1
(**1,953** FL / **1,664** CL routines) is accounted for mechanically:
- **44 Active Mathematical & Statistical Chapters (`InScopeMath`):** `A02`,
  `C02`, `C05`, `C06`, `C09`, `D01`-`D06`, `E01`, `E02`, `E04`, `E05`,
  `F01`-`F08`, `F10` (*Randomized Numerical Linear Algebra*), `F11`, `F12`,
  `F16`, `G01`-`G13`, `G22`, `H`, `S` (all sub-chapters `S01`-`S22` plus `S30`
  *Options Schemes*), and `X01`-`X03`.
- **2 Utility Chapters Mapped to Existing Rune Libraries (`MappedExisting`):**
  `M01` (sorting, ranking, searching -> `lib/collections` `ListSort`/
  `ArraySort`/`VectorSort`/`BinarySearch`/`Rank` + `lib/tensor`) and `X05`
  (date/time -> `lib/calendar` + Basis `Time`/`Date`).
- **5 Platform / Non-Math Chapters Explicitly Excluded (`ExcludedPlatform`):**
  `A00` (commercial license & library ID), `P01` (FL-only `ifail` error trap),
  `X04` (Fortran/C file unit & formatted matrix I/O; Rune uses `*Pretty` /
  `PrettyRepl`), `X06` (OpenMP thread-count controls; Rune VM is single-
  threaded), and `X07` (C99/IEEE hardware sticky exception flags).
- **Superseded / Scheduled-for-Withdrawal Legacy Routines:** Mapped in
  `lib/compat/nag/*` onto their modern Mark 31.1 replacements (with thin
  aliases only where mathematically distinct behavior exists, never duplicating
  algorithms in Layer 1).

### `D3` -- Acyclic Library Taxonomy, `lib/stats/multivar` Extraction & Zero-`tensor` Invariant
Extend existing libraries in-place (`lib/math/float`, `lib/random`,
`lib/collections`, `lib/tensor`, `lib/sparse`, `lib/fft`, `lib/stats/core`,
`lib/stats`, `lib/finance`, `lib/geom2d`, `lib/mesh`, `lib/simplex`), extract
the pure shared **`lib/stats/multivar`** sub-library consumed by both
`lib/stats` and `lib/ml`, and add exactly **four** new pure-SML numerical
libraries under `lib/math/*` above `lib/tensor`/`lib/sparse`:
`lib/math/interp`, `lib/math/diffeq`, `lib/math/pde`, and `lib/math/opt` (plus
`lib/math/opt/io` for file/compressed I/O). Strictly preserve the **zero-`tensor`
invariant** (`lib-refactor4` D3/D5) on `lib/math/float`, `lib/stats/core`, and
all 23 existing algebraic `lib/math/*` libraries! Note: `lib/math/float` adds
`random` as its one lightweight dependency (zero `tensor`, zero `rational`,
zero `io`) so QMC quadrature (`D01`) lives cleanly alongside `Integrate`!

### `D4` -- Canonical `<Lib>Error` / `<Lib>Limits` & `Area:` Conventions
- `lib/math/float` (and all 23 algebraic `lib/math/*` libraries) stays unified
  on `MathError.Error` + `MathBudget.t` with `Area: Mathematics` (zero breaking
  changes to `MathError.kind`).
- Each of the four new tensor/sparse-backed numerical libraries
  (`lib/math/{interp,diffeq,pde,opt}`) defines its own canonical `<Lib>Error`
  (`InterpError`, `DiffEqError`, `PdeError`, `OptError` with
  `exception Error of info`, `codeToString`, `format`, `fail`) and `<Lib>Limits`
  (`IntInf.int` pre-allocation cell/matrix/iteration/byte ceilings with
  `default`, `strict`, `unlimited`, `validate`), plus optional `<Lib>Pretty` /
  `<Lib>Repl`, tagged `Area: Numerical computing and statistics` (matching
  `lib/tensor`, `lib/sparse`, `lib/fft`, and `lib/stats`).
- `lib/stats/multivar` uses `StatsError.Error` + `StatsLimits.t`
  (`Area: Numerical computing and statistics`).
- Pillar 0 normalizes residual drift across sibling libraries: `MeshError` adds
  canonical `exception Error` aliased to `MeshError`; `lib/geom2d` adds
  `Geom2dError.Error` replacing raw `Domain` in `Geom2dMesh`; and
  `TensorOptimize` catches internal `MathError.Error` and raises solely
  `TensorError.Error`.

### `D5` -- Pillar 0 Unboxed `RealVector.vector` Unification & Deduplication
- Standardize hot-path `f64` vector APIs in `lib/math/float` (`Optimize`,
  `Spline`, `Ode`) onto unboxed `RealVector.vector` (matching `Integrate.gauss*`
  and bridging zero-copy to `Tensor.f64` via `Tensor.fromRealVector` /
  `toRealVector`), updating all ~24 external `lib/` files, 10 `tests/` files,
  and 1 `examples/` file atomically in `P0.M2`.
- Extend `lib/random` (Rune-only, outside the 17-library Tier-A closure) with
  pure immutable `RandomEngine` and `Qmc`, migrating `lib/ml/MlHpo` off its
  private Sobol generator so `Integrate`, `Stats`, `MlHpo`, `Finance`, and `Opt`
  share one canonical QMC/PRNG stack.
- Add Tier-A portable `Rank` (`M01`) in `lib/collections` (using only Standard
  Basis `'a vector`/`'a array`/`real vector`, 100% MLton/Poly/ML portable).
- Decouple standalone `OptionPricing` (`S30`) scalar & `Tensor.f64`-vectorized
  kernels inside `lib/finance` so `Pricing` delegates to them cleanly.

### `D6` -- IEEE-754 Binary64 Primary Precision & `lib/math/realinf` Cross-Check Role
All NAG algorithms target IEEE-754 `real` (`binary64`) and `Complex.t` for
native speed and exact NAG semantic alignment. `X03` extended-precision inner
products are provided directly inside zero-`realinf` `lib/math/float/DotAcc`
via Ogita-Rump-Oishi `dot2`/`dotK` and Shewchuk correctly-rounded `dotExact` /
`complexDotExact`; `lib/math/realinf` (`RealBall`/`ComplexBall`) serves as an
independent high-precision internal oracle in `nagconf` (verifying `S01`-`S22`,
`D01`, `D04`, `C02`, `C05`, `X03` to full 53-bit ULP accuracy) and receives
selective arbitrary-precision additions only where a new NAG algorithm
naturally fills a `SpecialBall`/`BallAnalysis` gap (e.g., Mathieu functions or
general `funm` in `BallLinAlg`).

### `D7` -- Pure SML '97, Immutable Public Handles, Internal Scratch & Reverse-Communication Adapters
- 100% pure SML '97 (zero `_prim`, zero C FFI, zero non-ASCII bytes, zero
  top-level `open`, Rune-only outside Tier-A `lib/collections`), preserving the
  existing optional pluggable `Backend` hooks in `Blas`, `Lapack`,
  `SparseBackend`, and `FftBackend`.
- Public domain types and solver handles (`OptModel.t`, `RandomEngine.state`,
  `Qmc.state`, `Spline.t`, `Interp.t`, `Ode.solution`, `Bvp.solution`,
  `Pde.solution`, `Formula.handle`) are strictly **immutable values** with zero
  hidden `ref` caches and explicit `Random.gen` / deterministic seeds.
- Inside pure function calls, algorithms freely allocate local unboxed
  `RealArray.array` scratch buffers (matching `lib/tensor`, `lib/sparse`, and
  `lib/fft`) for zero-boxing numerical throughput.
- Layer 1 uses first-class closures and `LinearOp.t` everywhere; pure step-state
  reverse-communication adapters (`step : state -> response -> step_result`)
  are exposed ONLY where NAG explicitly specifies `irevcm` (`C05`, `D01`, `E04`,
  `F11`, `F12`) inside `lib/compat/nag/*` (and optional resumable iterative
  drivers).

### `D8` -- Dual Layer 1 Optimization API (`lib/math/opt`) & Pure-SML Solver Suite
`lib/math/opt` exposes both:
1. **Composable Immutable `OptModel` Builder ADT** (`OptModel.empty |> setLinObj
   |> setQuadObj |> addLinCon |> addQuadCon |> addSocCon |> addSdpCon |>
   setNonlinObj |> setNonlinCon |> setBounds |> setVarTypes`) -- directly
   backing NAG `E04` NOMS (`e04ra`-`e04zz`), MPS/QPS/SDPA codecs, and future
   Layer 2/3 (`lib/symbolic`, `src/rsym`) symbolic optimization modeling; and
2. **Direct Typed Per-Class Entry Points** (`OptLp`, `OptQp`, `OptSocp`,
   `OptSdp`, `OptNlp`, `OptNls`, `OptDfo`, `OptGlobal`, `OptMilp`, `OptMinlp`,
   `OptOr`) plus optional `lib/autograd` bridges (`OptAutograd`) for automatic
   exact gradients, sparse colored Jacobians, Hessian-vector products, and
   derivative checking (`e04ya`).
Every optimization class ships a genuine textbook/research-grade pure-SML
algorithm over `lib/tensor` and `lib/sparse` (zero toy stubs).

### `D9` -- Strict I/O Isolation (`lib/math/opt/io`)
Core `lib/math/{interp,diffeq,pde,opt}` libraries remain 100% free of `lib/io`
and `lib/compress` (matching all 23 algebraic `lib/math/*` libraries and
`lib/tensor`/`lib/ml`). Pure string/byte parsers and serializers for MPS, QPS,
SDPA, and binary `OptModel` snapshots (`e04sa`/`e04sb`) live in `lib/math/opt`,
while all file and compressed-stream I/O lives strictly in `lib/math/opt/io`
(mirroring `lib/tensor/io`, `lib/sparse/io`, and `lib/ml/io`).

### `D10` -- Per-Vendor Isolated Hybrid `lib/compat/nag/*` Facade
Each pillar `P1`-`P9` ships its vertically sliced chapter-scoped compat library
under `lib/compat/nag/<domain>` (`NagC02`, `NagC05`, `NagC06`, `NagC09`,
`NagD01`-`NagD06`, `NagE01`, `NagE02`, `NagE04`, `NagE05`, `NagF01`-`NagF08`,
`NagF10`, `NagF11`, `NagF12`, `NagF16`, `NagG01`-`NagG13`, `NagG22`, `NagH`,
`NagM01`, `NagS`, `NagS30`, `NagX01`-`NagX03`, `NagX05`), unified in `P10`
under `lib/compat/nag` (`Nag`). Every compat module:
- exposes canonical NAG short names (`c02af`, `d01rj`, `e04ra`, `f07ad`,
  `g01ea`, `s15ae`, `s30aa`) alongside descriptive long-name aliases
  (`nag_zeros_poly_complex`, `nag_opt_handle_init`, ...);
- replaces Fortran `IWORK`/`RWORK`/`LDA`/`ifail` boilerplate with clean SML
  records, tuples, and structured errors (or explicit status codes where NAG
  returns informative warning codes);
- models `E04` NOMS, `G05` RNG/QMC, `G22` formula, `C09` wavelet, and `F11`/
  `F12` communication handles as pure immutable SML values;
- holds zero mathematical algorithms (shallow delegation only); and
- passes the existing per-vendor `docs-compat-isolation` check (`lib/` outside
  `lib/compat/*` never imports `compat/*`, and `compat/nag/*` never imports
  `compat/pari*` or `compat/magma*`), flattening docs to 2 levels
  (`docs/lib/compat/nag-<domain>`).

### `D11` -- Vertical-Slice Delivery, `Equivalents:`, 16 MiB Bombs & Benchmarks
Every pillar `P1`-`P9` closes only when its Layer 1 modules, its
`lib/compat/nag/<domain>` compat slice, its `nagconf` multi-oracle tests, its
QuickCheck property suite (`props.sml`), its 16 MiB fixed-heap bomb proofs, and
its `runedoc` pages (with checked `Equivalents: NAG Mark 31.1 ...` clauses and
REPL `:load` support) are green. Pillar 10 adds cross-pillar `-O2 --count`
benchmarks (`tests/lib/math/nag_bench.sml`), full 16 MiB bomb coverage, and six
standalone `RuneOnly` examples under `examples/math/`.

### `D12` -- 100%-Offline Multi-Oracle Verification (`bin/rune-external nagconf`)
`tests/runner/nagconf.sml` follows `ConfHarness` (`--oracle-check`,
`--no-oracle`, `--only`, `--filter`, `--list`, zero hardcoded host paths) and
verifies both Layer 1 libraries and `lib/compat/nag/*` across five 100%-offline
tiers:
1. **Python Scientific Stack:** `SciPy 1.11.4` + `NumPy 1.26.4` + `mpmath 1.2.1`
   (50-100 digit precision oracle for `S01`-`S22`, `D01`, `D04`, `C02`, `C05`) +
   `SymPy 1.12` + `PyWavelets 1.1.1` + `scikit-learn 1.4.1` + `NetworkX 2.8.8`.
2. **R 4.3.3 Statistical Stack:** `stats`, `MASS`, `Matrix`, `mgcv`, `nlme`,
   `survival`, `splines`, `cluster`, `boot`, `KernSmooth`, `spatial` -- gold
   standard for `G01`-`G13`, `G22`, and `E01`/`E02` splines.
3. **High-Precision C & Rune Certified Oracles:** **FLINT 3 / Arb**, **MPFR**,
   **PARI/GP**, and Rune's own **`lib/math/realinf`** (`RealBall`/`ComplexBall`)
   for ULP-accurate validation of `S`, `X03`, `C02`, `D01`, and `F01`.
4. **Independent Mathematical Self-Verifiers:** KKT optimality & strong duality
   residuals, backward stability $\|Ax-b\|/(\|A\|\|x\|)$, orthogonality
   $\|Q^T Q - I\|$, ODE/DAE/BVP/PDE/IE order-of-convergence and residual checks,
   special-function Wronskians/recurrences, quadrature degree-of-exactness,
   put-call & analytic-vs-PDE option parity.
5. **Committed Published Reference Datasets (`tests/external/nag/golden/`):**
   **NIST StRD** (linear/nonlinear regression, ANOVA, univariate summary),
   **DLMF / Cody / Amos** special-function edge vectors, **Hock-Schittkowski**
   NLP suite, **Mor\'e-Garbow-Hillstrom** NLLS/root suite, **Hairer-Wanner /
   DETEST** stiff/DAE/BVP ODE problems, **Netlib LP / Maros-M\'esz\'aros QP /
   MIPLIB-small**, **Matrix Market**, **Joe-Kuo Sobol** direction vectors, and
   **Haug** `S30` option tables -- plus soft-detection of optional extra local
   packages (`statsmodels`, `cvxpy`, `glpsol`, `octave`) if installed.

---

## Master Pillar DAG (`P0`-`P10`) & Sub-Roadmap Index

| Pillar | Sub-Roadmap | NAG Mark 31.1 Chapters | Target Libraries | Depends on | State |
|---|---|---|---|---|---|
| **P0** | [nag.md](nag.md) (this doc, `P0.M0`-`P0.M7`) | `A02`, `X01`-`X03`, `M01`, `X05`, `G05` core + foundations | `math/float` refactor, `random`, `collections`, `mesh`, `geom2d`, `tensor`, `stats/multivar` boundary, `finance/OptionPricing` contract | `magma.md` `P9` | **done** |
| **P1** | [nag/special-roots-quad.md](nag/special-roots-quad.md) | `S01`-`S22`, `C02`, `C05`, `C06` (series/Laplace), `D04`, `D01` | `lib/math/float`, `lib/compat/nag/core` | `P0` | **done** |
| **P2** | [nag/linalg-dense.md](nag/linalg-dense.md) | `F01`-`F08`, `F10`, `F16` | `lib/tensor` (`Blas`, `Lapack`, `RandLinAlg`), `lib/compat/nag/linalg` | `P0` | **done** |
| **P3** | [nag/sparse-fft.md](nag/sparse-fft.md) | `F11`, `F12`, `C06` (FFT/FGT), `C09` | `lib/sparse`, `lib/fft`, `lib/compat/nag/sparsefft` | `P0`, `P2` (for FEAST/QEP dense helpers) | **done** |
| **P4** | [nag/interp-fit.md](nag/interp-fit.md) | `E01`, `E02` | `lib/math/interp`, `lib/math/float/Spline`, `lib/compat/nag/interp` | `P0`, `P1`, `P2` | **done** |
| **P5** | [nag/diffeq.md](nag/diffeq.md) | `D02`, `D05` | `lib/math/diffeq`, `lib/math/float/Ode`, `lib/compat/nag/diffeq` | `P0`, `P1`, `P2`, `P3` | **done** |
| **P6** | [nag/pde-mesh.md](nag/pde-mesh.md) | `D03`, `D06` | `lib/math/pde`, `lib/geom2d`, `lib/mesh`, `lib/compat/nag/pde` | `P0`, `P3`, `P5` | **done** |
| **P7** | [nag/opt-or.md](nag/opt-or.md) | `E04`, `E05`, `H` | `lib/math/opt`, `lib/math/opt/io`, `lib/compat/nag/opt` | `P0`, `P2`, `P3` | **done** |
| **P8** | [nag/stats-g.md](nag/stats-g.md) | `G01`-`G13`, `G22` | `lib/stats/core`, `lib/stats/multivar`, `lib/stats`, `lib/ml`, `lib/compat/nag/stats` | `P0`, `P1`, `P2`, `P4`, `P7` (opt hooks) | **done** |
| **P9** | [nag/finance-s30.md](nag/finance-s30.md) | `S30` | `lib/finance` (`OptionPricing`, `Pricing`), `lib/compat/nag/finance` | `P0`, `P1` | **done** |
| **P10** | [nag/compat-oracle.md](nag/compat-oracle.md) | All 46 active/mapped chapters unified | `lib/compat/nag`, `tests/runner/nagconf.sml`, golden fixtures, bombs, benches, examples, docs | `P1`-`P9` | **done** |

### Parallelism Across Pillars

- Immediately after **`P0`** lands, **four independent tracks** execute in parallel:
  1. **`P1` (`special-roots-quad`) -> `P9` (`finance-s30`)**
  2. **`P2` (`linalg-dense`) -> `P3` (`sparse-fft`)**
  3. **`P4` (`interp-fit`)** (1D/2D/Shepard/RBF/B-spline core starts immediately after `P0`; $L_1$/$L_\infty$ syncs on `P2`/`P7` LP)
  4. **`P8` lower track** (`G01` Genz MV CDF, `G04` DoE, `G05` processes/copulas, `G07`/`G08`/`G11`/`G12`/`G22`) runs in parallel with `P2`-`P7`, syncing only `G02` nearest-correlation/PLS/LARS and `G10` smoothing splines on `P2`/`P4`/`P7`.
- Once **`P2` + `P3`** complete, **`P5` (`diffeq`)** and **`P7` (`opt-or`)** run fully in parallel.
- Once **`P5`** completes, **`P6` (`pde-mesh`)** runs in parallel with **`P7`** and **`P8`** closing (with `D06` 2D CDT/Advancing-Front meshing in `lib/geom2d` executable even earlier right after `P0`!).
- **`P10`** integrates unified `lib/compat/nag`, full `nagconf`, 16 MiB bombs, benchmarks, standalone examples, and full docs once `P1`-`P9` close.

---

## Complete 51-Chapter NAG Mark 31.1 Completeness Ledger

Every one of the **51** FL (**50** CL) chapters in NAG Mark 31.1 (**1,953** FL /
**1,664** CL routines) is accounted for mechanically below:

| Ch | Mark 31.1 Chapter Title | ~FL | Status | Existing Rune Baseline | Gaps Closed by Roadmap | Target Layer 1 Library | `lib/compat/nag` | Pillar | Primary Oracles |
|---|---|---:|---|---|---|---|---|---|---|
| `A00` | Library Identification | 3 | `ExcludedPlatform` | -- | Commercial license/mark query N/A in Rune | -- | -- | -- | -- |
| `A02` | Complex Arithmetic | 3 | `InScopeMath` | `math/float/Complex` (exceeds A02) | Add `expm1`, `log1p`, `hypot` | `lib/math/float` | `NagA02` | `P0` | `mpmath`, `RealBall` |
| `C02` | Zeros of Polynomials | 6 | `InScopeMath` | `math/poly/PolyFactor` (exact/ball) | Fast `f64`/`Complex` Jenkins-Traub, Laguerre, quadratic/cubic/quartic | `lib/math/float` (`PolyRoots`) | `NagC02` | `P1` | NumPy/SciPy, `mpmath`, `PolyFactor` |
| `C05` | Roots of Transcendental Equations | 15 | `InScopeMath` | `Optimize.brent` (1D only) | 1D Newton/Halley/TOMS-748, Lambert $W$, nD Powell hybrid, Broyden, damped Newton, Anderson, JFNK | `lib/math/float` (`RootFind`) | `NagC05` | `P1` | SciPy `root`, `mpmath`, residuals |
| `C06` | Summation of Series & FFT | 40 | `InScopeMath` | `lib/fft` (exceeds FFT/DCT/DST) | `f64` Wynn/Levin acceleration, Crump/Weeks/Talbot inverse Laplace, Fast Gauss Transform | `lib/math/float` (`Series`), `lib/fft` | `NagC06` | `P1`, `P3` | SciPy/NumPy FFT, `mpmath` |
| `C09` | Wavelet Transforms | 20 | `InScopeMath` | `lib/fft/Wavelet` (1D/2D DWT, SWT, CWT, packets) | 3D single/multi-level DWT, 2D packets, MODWT parity, integer lifting | `lib/fft` (`Wavelet`) | `NagC09` | `P3` | `PyWavelets`, energy/recon checks |
| `D01` | Quadrature | 55 | `InScopeMath` | `Integrate` (`QAGS`/`QAGI`, GL/GH/GLa) | `QAWO`/`QAWF`/`QAWC`/`QAWS`/`QAGP`, Jacobi/Cheb/Lobatto/Radau/CC/tanh-sinh, Gill-Miller, multi-D Genz-Malik/Smolyak/QMC | `lib/math/float` (`Integrate`) | `NagD01` | `P1` | SciPy `quad`/`nquad`, `mpmath`, `RealBall` |
| `D02` | Ordinary Differential Equations | 85 | `InScopeMath` | `Ode` (`RK45`, `Rosenbrock23`) | `DOP853`, ABM, stiff BDF/Radau IIA (banded/sparse Jac, mass matrix, events), DAE, BVP collocation/FD/shooting, Sturm-Liouville | `lib/math/diffeq`, `lib/math/float/Ode` | `NagD02` | `P5` | SciPy `solve_ivp`/`solve_bvp`, Hairer-Wanner |
| `D03` | Partial Differential Equations | 45 | `InScopeMath` | Finance 1D CN PDE only | 1D MOL (FD/Cheb/Keller/moving-mesh), hyperbolic Riemann (Roe/Osher/HLL/WENO), 2D MOL AMR, 2D/3D elliptic (SIP/FFT/MG), 2D FEM, BS PDE | `lib/math/pde` | `NagD03` | `P6` | Manufactured solutions, SciPy/FFT, `finance` |
| `D04` | Numerical Differentiation | 2 | `InScopeMath` | `lib/autograd`, `BallAnalysis.derivNum` | `f64` Neville/Lyness-Moler high-order (`d04aa`), Richardson grad/Jac/Hess, complex-step, Savitzky-Golay | `lib/math/float` (`NumDiff`) | `NagD04` | `P1` | `mpmath`, `Autograd`, exact derivs |
| `D05` | Integral Equations | 10 | `InScopeMath` | None | Linear Fredholm 2nd-kind (El-Gendi/Nystr\"om), Volterra 1st/2nd-kind, weakly-singular Abel fractional multistep | `lib/math/diffeq` (`IntEq`) | `NagD05` | `P5` | Analytic kernels, `mpmath`, residual checks |
| `D06` | Mesh Generation | 20 | `InScopeMath` | `Geom2dMesh` (Delaunay/Voronoi), `MeshHull` (3D) | 2D boundary discr., CDT w/ Ruppert/Chew refinement, Advancing-Front, smoothing, anisotropic metric, 2D FEM sparsity (`d06cb`) | `lib/geom2d`, `lib/mesh`, `lib/math/pde` | `NagD06` | `P6` | SciPy `Delaunay`, Euler/angle/area checks |
| `E01` | Interpolation | 30 | `InScopeMath` | `Spline` (5 1D cubics + bases) | Barycentric/Floater-Hormann, periodic cubic, exact spline integral, 2D/nD gridded bicubic/B-spline, scattered Shepard/RBF/Delaunay/Clough-Tocher | `lib/math/interp`, `lib/math/float/Spline` | `NagE01` | `P4` | SciPy `interpolate`, R `splines` |
| `E02` | Curve and Surface Fitting | 55 | `InScopeMath` | `Spline` bases, `Gam`, `Stats.polyFit` | FITPACK weighted LS & smoothing B-spline curves/surfaces w/ auto-knots & constraints, 1D/2D Chebyshev, $L_1$/$L_\infty$ Remez, Pad\'e/AAA | `lib/math/interp` | `NagE02` | `P4` | SciPy `FITPACK`/`chebyshev`, `mpmath` |
| `E04` | Minimizing or Maximizing a Function | 120 | `InScopeMath` | `Optimize` (6 routines), `TensorOptimize` | Full NOMS `OptModel`, sparse LP (dual simplex/IPM), QP/QCQP/SOCP/SDP/BMI-SDP, sparse NLP (IPM/SQP/AL/TR/FOAS), NLLS BXNL/robust, DFO (`BOBYQA`/`NEWUOA`/`COBYLA`/`DFO-LS`), `Autograd` | `lib/math/opt`, `lib/math/opt/io` | `NagE04` | `P7` | SciPy HiGHS/SLSQP/`trust-constr`/`least_squares`, HS/MGH/Netlib, KKT |
| `E05` | Global Optimization | 10 | `InScopeMath` | `MlHpo` (GP BO coupled to ML) | MCS (`e05jb`), PSO (`e05sa`), Multi-start SQP (`e05uc`), Differential Evolution, Dual Annealing, standalone BO | `lib/math/opt` (`OptGlobal`) | `NagE05` | `P7` | SciPy `differential_evolution`/`dual_annealing`, known global optima |
| `F01` | Matrix Operations & Functions | 75 | `InScopeMath` | `Lapack` (`expm`, `logm`, `sqrtm`, `matrixPower`, `polar`, `sylvester`, `lyapunov`) | `sinm`/`cosm`/`sinhm`/`coshm`, real power $A^p$, Schur-Parlett `funm`, Fr\'echet derivs & cond, CARE/DARE Riccati, format conversions | `lib/tensor` (`Lapack`) | `NagF01` | `P2` | SciPy `linalg`, `mpmath`, identities |
| `F02` | Eigenvalues and Eigenvectors | 25 | `InScopeMath` | `Lapack` (`eigh`, `eig`, `eigGen`, `svd`) | High-level F02 drivers, **QEP/PEP** quadratic/polynomial eigenproblems, left eigenvectors | `lib/tensor` (`Lapack`) | `NagF02` | `P2` | SciPy `linalg`, residual $\|Av-\lambda Bv\|$ |
| `F03` | Determinants | 5 | `InScopeMath` | `Lapack.{det,slogdet}` | Banded/symmetric determinant convenience wrappers over `F07` | `lib/tensor` (`Lapack`) | `NagF03` | `P2` | NumPy/SciPy `slogdet` |
| `F04` | Simultaneous Linear Equations | 45 | `InScopeMath` | `Lapack` dense/banded/tridiag/LS | Toeplitz Levinson-Durbin/Trench solvers, dense iterative refinement & equilibration (`gesvx`) | `lib/tensor` (`Lapack`) | `NagF04` | `P2` | SciPy `solve_toeplitz`/LAPACK |
| `F05` | Orthogonalization | 3 | `InScopeMath` | `Lapack.qr` | Modified Gram-Schmidt w/ reorthogonalization & Householder orthogonalizer | `lib/tensor` (`Lapack`) | `NagF05` | `P2` | SciPy/NumPy, $\|Q^T Q - I\|$ |
| `F06` | Linear Algebra Support (BLAS) | 170 | `InScopeMath` | `Blas` (full L1-L3 dense across 6 float/complex dtypes) | Banded & packed BLAS L2 (`gbmv`/`sbmv`/`hbmv`/`tbmv`/`tbsv`/`spmv`/`hpmv`/`tpmv`/`tpsv`/`spr`/`hpr`/`spr2`/`hpr2`), Givens `rotm`/`rotmg` | `lib/tensor` (`Blas`) | `NagF06` | `P2` | SciPy `linalg.blas`, NumPy |
| `F07` | Linear Equations (LAPACK) | 430 | `InScopeMath` | `Lapack` (LU, Chol, LDLT, tridiag, banded) | Banded Cholesky (`pbtrf`/`pbtrs`), packed (`pptrf`/`sptrf`/`hptrf`), RFP, equilibration (`geequ`/`poequ`), expert `gesvx`/`posvx`/`sysvx`, Cholesky rank-1 updates | `lib/tensor` (`Lapack`) | `NagF07` | `P2` | SciPy `linalg.lapack` |
| `F08` | Least Squares & Eigenvalues (LAPACK) | 500 | `InScopeMath` | `Lapack` (QR/LQ/RQ, SVD, `eigh`, Schur, QZ) | `GSVD` (`ggsvd3`), `GQR`/`GRQ`, `gglse`/`ggglm`, `sbev`/`stevr` MRRR, subset `syevr`/`syevx`, ordered Schur/QZ (`trsen`/`tgsen`), `trsna`, QR rank-1 updates | `lib/tensor` (`Lapack`) | `NagF08` | `P2` | SciPy `linalg.lapack`, backward stability |
| `F10` | Randomized Numerical Linear Algebra | 5 | `InScopeMath` | `SparseEigen.svdsRandomized` | Mark 31.1 `f10ca` dense RSVD (power iterations + subspace), `f10da` fast DCT random projections, randomized QB / Nystr\"om | `lib/tensor` (`RandLinAlg`) | `NagF10` | `P2` | NumPy/SciPy SVD error bounds |
| `F11` | Large Scale Linear Systems | 60 | `InScopeMath` | `lib/sparse` (LU, Chol, LDLT, QR, 15 preconds incl. AMG, 14 Krylov) | Additive Schwarz domain-decomposition precond (`f11d*`), pure step-state `irevcm` Krylov adapters, exact NAG F11 driver parity | `lib/sparse` | `NagF11` | `P3` | SciPy `sparse.linalg`, Matrix Market |
| `F12` | Large Scale Eigenproblems | 35 | `InScopeMath` | `SparseEigen` (Thick-Restart Lanczos, Krylov-Schur, LOBPCG, SVDS) | **FEAST** contour-integration subspace eigensolver (`f12j*`), sparse QEP/PEP, pure step-state ARPACK/FEAST `irevcm` adapters | `lib/sparse` (`SparseEigen`) | `NagF12` | `P3` | SciPy `eigsh`/`eigs`, dense `Lapack` |
| `F16` | Further Linear Algebra Support | 55 | `InScopeMath` | `Blas` + `Tensor` reductions | Extended-precision BLAS L1/L2 (`DotAcc` bridge), integer vector ops, Frobenius/1/inf/max matrix norms & scaling | `lib/tensor` (`Blas`) | `NagF16` | `P2` | NumPy/SciPy, `DotAcc` exact |
| `G01` | Simple Calculations on Statistical Data | 60 | `InScopeMath` | `stats/core` (`Stats`, `Dist`), `StatsDist` | Bivariate & multivariate Normal/Student-$t$ CDF (Genz QMC `g01ha`/`hb`/`hc`), Studentized range/KS/AD dists, Grubbs, exact DW | `lib/stats/core`, `lib/stats` | `NagG01` | `P8` | R 4.3 `stats`, SciPy `stats`, NIST StRD |
| `G02` | Correlation & Regression Analysis | 85 | `InScopeMath` | `Regression`, `Glm`, `MixedEffects`, `MlLinear` | Nearest correlation matrix (`g02a*` Qi-Sun), partial/robust corr, stepwise/best-subsets, PLS/PCR, unified Ridge/Lasso/LARS in `stats/multivar` | `lib/stats/multivar`, `lib/stats` | `NagG02` | `P8` | R 4.3 `stats`/`MASS`/`nlme`, NIST StRD |
| `G03` | Multivariate Methods | 35 | `InScopeMath` | `MlDimReduce`, `MlCluster`, `MlLinear` (LDA/QDA) | Shared `stats/multivar`: CCA, MANOVA, Procrustes, Factor rotations (Varimax/Quartimax/Promax/Oblimin), Hotelling $T^2$/Box's M, Correspondence Analysis | `lib/stats/multivar`, `lib/stats` | `NagG03` | `P8` | R 4.3 `stats`/`MASS`/`cluster`, sklearn |
| `G04` | Analysis of Variance | 15 | `InScopeMath` | `HypothesisTest` (1-way, factorial, RM ANOVA, Tukey) | DoE (Latin square, split-plot, BIBD, fractional factorial, CCD/Box-Behnken, D-optimal), Newman-Keuls/Duncan/Bonferroni, contrasts, Cochran's $Q$ | `lib/stats` | `NagG04` | `P8` | R 4.3 `stats::aov`, NIST StRD |
| `G05` | Random Number Generators | 75 | `InScopeMath` | `Random` (SplitMix64), `Dist`/`StatsDist` sampling | `RandomEngine` (MT19937-64/MRG32k3a/WH/PCG64/Xoshiro, skip/leapfrog), `Qmc` (Sobol/Halton/Faure/Niederreiter/Owen/LHS), Brownian bridge, circulant-embed GRF/fBm, ARMA/VARMA/GARCH sim | `lib/random`, `lib/stats` | `NagG05` | `P0`, `P8` | SciPy `qmc`/`stats`, Joe-Kuo/statistical tests |
| `G07` | Univariate Estimation | 20 | `InScopeMath` | `StatsDist.mleFit`, `Stats` | Grouped/censored Normal/Weibull/GPD MLE & CIs, Huber M-estimator location/scale, trimmed/Winsorized means, Peirce outliers | `lib/stats` | `NagG07` | `P8` | R 4.3 `MASS`/`stats`, SciPy `stats` |
| `G08` | Nonparametric Statistics | 25 | `InScopeMath` | `HypothesisTest` (Sign/Wilcoxon/MWU/KW/Friedman/KS/AD/Runs) | Exact small-sample MWU/Wilcoxon/KS/AD tables & recursions, Mood & Siegel-Tukey scale tests, Cochran $Q$ | `lib/stats` | `NagG08` | `P8` | R 4.3 `stats`, SciPy `stats` |
| `G10` | Smoothing in Statistics | 12 | `InScopeMath` | `Stats.kde1d`/`loess`, `Gam` | Reinsch cubic smoothing spline w/ GCV (`smooth.spline`), running medians (4253H/3RSSH), isotonic regression (PAVA) | `lib/stats` | `NagG10` | `P8` | R 4.3 `smooth.spline`/`isoreg`/`runmed` |
| `G11` | Contingency Table Analysis | 8 | `InScopeMath` | `HypothesisTest` ($\chi^2$/G/Fisher/McNemar/CMH) | Multi-way marginal/conditional tables, iterative proportional fitting log-linear models, latent-variable probit | `lib/stats` | `NagG11` | `P8` | R 4.3 `stats::loglin`/`MASS` |
| `G12` | Survival Analysis | 8 | `InScopeMath` | `Survival` (KM, NA, Cox PH, AFT, competing risks) | Actuarial life tables (`g12aa`), full NAG G12 parity wrappers | `lib/stats` (`Survival`) | `NagG12` | `P8` | R 4.3 `survival` |
| `G13` | Time Series Analysis | 65 | `InScopeMath` | `TimeSeries` (ARIMA/ETS/VAR/GARCH), `StateSpace` (Kalman) | Multivariate VARMA, square-root Kalman + EKF/UKF/Particle Filter, transfer functions/pre-whitening, BEKK/CCC-GARCH, inhomogeneous EMA, PELT & BinSeg changepoints | `lib/stats` (`TimeSeries`, `StateSpace`) | `NagG13` | `P8` | R 4.3 `stats::arima`/`KalmanLike`, SciPy |
| `G22` | Linear Model Specification | 10 | `InScopeMath` | `StatsFormula` (Wilkinson/R formulas) | Handle-based incremental formula/submodel/design-matrix builder (`g22ya`/`g22za`) over `StatsFormula` | `lib/stats` (`StatsFormula`) | `NagG22` | `P8` | R 4.3 `model.matrix` |
| `H` | Operations Research | 10 | `InScopeMath` | `lib/simplex`, `lib/fd`, `lib/graph` (MCF/Hungarian/TSP) | Sparse Branch-and-Cut MILP (`h02bk`), Outer-Approximation/B&B MINLP (`h02da`), Transportation (`h03ab`), TSP (`h03bb`), Best-Subset (`h05aa`) | `lib/math/opt` (`OptMilp`, `OptOr`) | `NagH` | `P7` | SciPy HiGHS `milp`, `NetworkX`, exact checks |
| `M01` | Sorting and Searching | 30 | `MappedExisting` | `collections` sort/bsearch, `Tensor.sort` | Add portable `Rank` tie-breaking & permutation utilities (`m01da`/`ea`/`za`/`zb`) | `lib/collections`, `lib/tensor` | `NagM01` | `P0` | R `rank`/`order`, NumPy `argsort` |
| `P01` | Error Trapping (FL-only) | 1 | `ExcludedPlatform` | -- | Legacy Fortran `ifail` trapper replaced by SML exceptions | -- | -- | -- | -- |
| `S` (`S01`-`S22`) | Approximations of Special Functions | 115 | `InScopeMath` | `Special` (33 fns), `SpecialBall` (broad arbitrary-prec) | Full `f64`/`Complex` parity: Bessel $J/Y/I/K$ real/complex, Hankel, spherical, zeros, Airy, Kelvin, Struve, Fresnel, $\mathrm{Ei}/E_1/E_n/\mathrm{Si}/\mathrm{Ci}$, Carlson/Legendre elliptic & Jacobi, ${}_1F_1/U/{}_2F_1$, Mathieu, `wofz`/Dawson, Lambert $W$, inc. gamma/beta inverses, ortho polys & $Y_\ell^m$ | `lib/math/float` (`Special`) | `NagS` | `P1` | `mpmath` (50 digits), `SciPy.special`, `RealBall`, DLMF |
| `S` (`S30`) | Options Schemes (Financial Math) | 25 | `InScopeMath` | `finance/Pricing` (BS/GK/Black76/Bachelier/Heston/PDE1d) | Standalone scalar + vectorized `OptionPricing`: Merton jump-diff, Bates, Reiner-Rubinstein Barrier, Geom/Arith Asian, Lookback, Digital/Gap/Chooser/Compound/Exchange/Spread/Quanto, Bjerksund-Stensland/BAW American, trees, Heston Greeks, normal/J\"ackel IV | `lib/finance` (`OptionPricing`) | `NagS30` | `P9` | Haug fixtures, `mpmath`, MC/PDE cross-check |
| `X01` | Mathematical Constants | 2 | `InScopeMath` | Basis `Math.{pi,e}`, `RealConst` | Fast `f64` `FloatConst` ($\pi, e, \gamma, G, \ln 2, \dots$) | `lib/math/float` (`FloatConst`) | `NagX01` | `P0` | `RealConst`, `mpmath` |
| `X02` | Machine Constants | 15 | `InScopeMath` | Basis `Real.*` | Complete `FloatConst` IEEE-754 inquiries (`machineEps`, `unitRoundoff`, `safeMin`, `minExp`, `maxExp`, `ulp`, ...) | `lib/math/float` (`FloatConst`) | `NagX02` | `P0` | NumPy `finfo`, IEEE-754 spec |
| `X03` | Inner Products | 2 | `InScopeMath` | `Tensor` Neumaier sum | `DotAcc` Ogita-Rump-Oishi `dot2`/`dotK` + Shewchuk `dotExact`/`complexDotExact` | `lib/math/float` (`DotAcc`) | `NagX03` | `P0` | `RealBall`, Python `math.sumprod` |
| `X04` | Input/Output Utilities | 15 | `ExcludedPlatform` | `*Pretty`, `PrettyRepl` | Fortran unit/file I/O N/A; Rune uses `*Pretty` / `PrettyRepl` | -- | -- | -- | -- |
| `X05` | Date and Time Utilities | 4 | `MappedExisting` | `lib/calendar`, Basis `Time`/`Date` | Thin adapter in `lib/compat/nag` | `lib/calendar`, Basis | `NagX05` | `P0` | `lib/calendar` tests |
| `X06` | OpenMP Utilities | 10 | `ExcludedPlatform` | -- | Rune VM is single-threaded; OpenMP thread controls N/A | -- | -- | -- | -- |
| `X07` | IEEE Arithmetic (Sticky Flags) | 6 | `ExcludedPlatform` | Basis `IEEEReal`, `Real.isNan`/`isFinite` | Hardware sticky exception flags require C runtime prims; excluded | -- | -- | -- | -- |

**Accounting Totals:** `44 InScopeMath` + `2 MappedExisting` + `5 ExcludedPlatform` = **`51` FL chapters (`50` CL chapters, `100%` of NAG Mark 31.1 accounted for, zero omissions).**

---

## Pillar 0 Detailed Specification & Milestone DAG (`P0.M0`-`P0.M7`)

Pillar 0 establishes every cross-cutting foundation, unboxed vector contract,
PRNG/QMC engine, shared multivariate boundary, error-type normalization, and
oracle harness scaffold so Pillars `P1`-`P9` execute cleanly in parallel with
zero duplication and zero breaking churn.

| Milestone | What | Depends on | State |
|---|---|---|---|
| **P0.M0** | **Upfront Verified Signature Gate (Complete in this document):** All **14** verbatim Pillar 0 `*_sig.sml` headers verified with `/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings, `0` non-ASCII, `0` `_prim`, `docs/doc-comments.md` compliant) | -- | **done** |
| **P0.M1** | **Add `FloatConst` (`X01`/`X02`), `DotAcc` (`X03`), and `Complex.{expm1,log1p,hypot}` (`A02`) to `lib/math/float`:** Implement Ogita-Rump-Oishi `twoSum`/`twoProd`/`sum2`/`sumK`/`dot2`/`dotK`/`complexDot2` and Shewchuk adaptive exact `sumExact`/`dotExact`/`complexDotExact`; add `lib/collections/Rank` (`M01`, Tier-A MLton/Poly/ML portable); verify `DotAcc` against `RealBall` and Python `math.fsum`/`sumprod` | `P0.M0` | **done** |
| **P0.M2** | **Unboxed `RealVector.vector` Unification in `lib/math/float` (`Optimize`, `Spline` + `PeriodicCubic`/`integrate`, `Ode`):** Refactor `lib/math/float/{optimize,spline,ode}.{sml,sig}` onto `RealVector.vector` and atomically update all ~24 external `lib/` files (`tensor/tensor_optimize.sml`, `stats/*`, `ml/*`, `finance/*`, `plot/*`, `chem/*`, `astro/*`, `bio/*`), 10 `tests/` files, and `examples/plot/math_gallery.sml`; verify zero regressions across all existing suites | `P0.M1` | **done** |
| **P0.M3** | **Multi-Engine PRNGs & QMC in `lib/random` (`RandomEngine`, `Qmc` for `G05`):** Implement `SplitMix64`, `MT19937-64`, `MRG32k3a` (exact matrix skip-ahead), `Wichmann-Hill` (273 generators), `NagBasic`, `PCG64-DXSM`, `Xoshiro256++`, leapfrog/skip-ahead, plus `Qmc` (`Sobol` w/ Joe-Kuo direction numbers, `Halton`, `Faure`, `Niederreiter`, digital shift & Owen/Matousek LMS scrambling, `latinHypercube`); refactor `lib/ml/MlHpo` to consume `Qmc` (deleting its private Sobol code) | `P0.M0` | **done** |
| **P0.M4** | **Error-Type Normalization Across Sibling Libraries (`MeshError`, `Geom2dError`, `TensorOptimize`):** Add canonical `exception Error = MeshError` alias in `lib/mesh/mesh_error.sml`; add `Geom2dError` in `lib/geom2d` replacing raw `Domain` in `Geom2dMesh`; update `TensorOptimize` to wrap internal `MathError.Error` into `TensorError.Error` using zero-copy `Tensor.toRealVector`/`fromRealVector`; update affected callers/tests | `P0.M2` | **done** |
| **P0.M5** | **Extract Shared `lib/stats/multivar` Core & Standalone `lib/finance/OptionPricing` Contract:** Create `lib/stats/multivar/library.build` (`requires collections random tensor sparse math/algebra math/float stats/core`) extracting shared PCA/FA/MDS/KMeans/Hierarchical/Ridge/Lasso/LARS kernels from `lib/ml` and adding initial Nearest Correlation / CCA / Procrustes / Rotation foundations; refactor `lib/ml` and `lib/stats` to depend on `lib/stats/multivar` with zero duplicated kernels; add `lib/finance/option_pricing_sig.sml` and route existing `Pricing` closed-form kernels through `OptionPricing` | `P0.M2`, `P0.M3` | **done** |
| **P0.M6** | **Scaffold `lib/compat/nag/base` (`NagA02`, `NagM01`, `NagX01`-`NagX03`, `NagX05`) & `tests/runner/nagconf.sml`:** Wire `nagconf` into `tests/runner/external-main.sml`, `Makefile` (`EXTERNAL_SRCS`, `CONF_TARGETS`), and `tests/runner/components.tsv`; verify `docs-compat-isolation` isolates `lib/compat/nag/*` from both `compat/pari*` and `compat/magma*`; verify Pillar 0 suites against `mpmath`/`SciPy`/`NumPy`/`R 4.3`/`RealBall` | `P0.M1`-`P0.M5` | **done** |
| **P0.M7** | **Pillar 0 Verification Gate:** Run `make plans`, `make docs`, `make check-docs`, `make check-docs-generated`, `bin/rune-test run --level milestone --changed` (strictly `-j 4` under `systemd-run` memory scope), `bin/rune-external nagconf --only p0 --oracle-check`, and `make check-hosts HOSTS='mlton polyml'` for Tier-A `lib/collections/Rank` | `P0.M6` | **done** |

### Key Pillar 0 Implementation Notes

- **Zero-`tensor` Invariant on `lib/math/float` and `lib/stats/core`:** `lib/math/float/library.build` becomes `requires collections random math/algebra end` -- strictly zero `tensor`, zero `sparse`, zero `realinf`, zero `io`. `lib/stats/core/library.build` stays `requires collections random math/float end`.
- **Exact `RealVector.vector` Blast Radius Verified:** Only `Optimize` (multivariate functions), `Spline`, and `Ode` change from `real vector` to `RealVector.vector` (`Complex`, `Special`, `Integrate`, `Optimize.brent`, `Optimize.brentMin` have zero breaking call sites). Audited total across the entire repository: 24 `lib/` files, 10 `tests/` files, 1 `examples/` file.
- **Tier-A Portability for `lib/collections/Rank`:** Because `lib/collections` is in the 17-library Tier-A closure compiled by MLton and Poly/ML, `rank_sig.sml` and `rank.sml` use strictly Standard Basis `'a vector`, `'a array`, `int vector`, `real vector`, and `order` (no Rune-only `RealVector`).
- **Per-Vendor Compat Isolation Already Enforced:** `tests/runner/docchecks.sml` (`compatIsolation`) mechanically checks every `lib/compat/<vendor>/*` build file; adding `lib/compat/nag/*` automatically inherits full isolation from `compat/pari*` and `compat/magma*` with zero weakening of `docs-compat-isolation`.
- **Joe-Kuo Sobol Table Compression (`lib/random/Qmc`):** Store compact built-in Joe-Kuo direction numbers up to dimension 1,000 directly as pure SML integer tables (small bytecode footprint, zero I/O), with an optional hook to load full 21,201-dimension Joe-Kuo tables via `lib/math/data` (`MathTables`) when needed.

---

## Verbatim Compiler-Verified Pillar 0 Signatures (14 Files)

All **14** signatures below were verified verbatim with
`/home/ruud/.local/bin/rune --typecheck-only` (`0` errors, `0` warnings, `0`
non-ASCII bytes, `0` `_prim`, all first paragraphs `<= 160` characters, usage
heads on every function `val`, canonical `Area:`, `Equivalents:`, and `Raises:`
tags).

### Group A: `lib/math/float` Constants, Compensated Inner Products & Unboxed `RealVector` Core (6 Files)

#### `lib/math/float/float_const_sig.sml`

```sml
(* Mathematical constants and IEEE-754 binary64 machine-precision inquiries.

   Zero-tensor pure SML '97 constants for numerical algorithms in
   `lib/math/float` and higher numerical libraries.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X01` (`x01aa`, `x01ab`), `X02` (`x02aj`,
   `x02ak`, `x02al`, `x02am`, `x02be`, `x02bh`, `x02bj`, `x02bk`, `x02bl`,
   `x02da`, `x02dj`); C `<float.h>` / `<math.h>`; NumPy `np.finfo(np.float64)`. *)
signature FLOAT_CONST =
sig
  (* ---- Mathematical constants (`X01`) ---- *)

  (* Ratio of a circle's circumference to its diameter (`3.1415926535897932...`).

     Equivalents: NAG `x01aa` (`nag_pi`). *)
  val pi : real

  (* Constant `2 * pi`. *)
  val twoPi : real

  (* Constant `pi / 2`. *)
  val halfPi : real

  (* Constant `1 / pi`. *)
  val invPi : real

  (* Constant `2 / sqrt(pi)`. *)
  val twoOverSqrtPi : real

  (* Euler's number `e = exp(1)`. *)
  val e : real

  (* Natural logarithm `ln 2`. *)
  val ln2 : real

  (* Natural logarithm `ln 10`. *)
  val ln10 : real

  (* Euler-Mascheroni constant `gamma` (`0.5772156649015328...`).

     Equivalents: NAG `x01ab` (`nag_euler`). *)
  val eulerGamma : real

  (* Catalan's constant `G` (`0.9159655941772190...`). *)
  val catalan : real

  (* Square root `sqrt 2`. *)
  val sqrt2 : real

  (* Square root `sqrt pi`. *)
  val sqrtPi : real

  (* Square root `sqrt(2 * pi)`. *)
  val sqrt2Pi : real

  (* Natural logarithm `ln(sqrt(2 * pi))`. *)
  val lnSqrt2Pi : real

  (* Golden ratio `(1 + sqrt 5) / 2`. *)
  val goldenRatio : real

  (* ---- IEEE-754 binary64 machine constants (`X02`) ---- *)

  (* Floating-point radix (`2`).

     Equivalents: NAG `x02bh` (`nag_machine_radix`). *)
  val radix : int

  (* Number of significand bits (`53`).

     Equivalents: NAG `x02bj` (`nag_machine_digits`). *)
  val digits : int

  (* Base-10 precision digits (`15`).

     Equivalents: NAG `x02be` (`nag_machine_decimal_digits`). *)
  val decimalDigits : int

  (* Machine epsilon `2^~52` (distance from `1.0` to the next representable `real`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`, scaled by 2); NumPy `finfo.eps`. *)
  val machineEps : real

  (* Unit roundoff `2^~53` (`0.5 * machineEps`, matching NAG `x02aj`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`). *)
  val unitRoundoff : real

  (* Smallest positive normal number (`2^~1022`).

     Equivalents: NAG `x02ak` (`nag_real_smallest_positive`). *)
  val minNormalPos : real

  (* Smallest positive subnormal number (`2^~1074`). *)
  val minSubnormalPos : real

  (* Safe positive threshold `safeMin` such that `1.0 / safeMin` does not overflow.

     Equivalents: NAG `x02am` (`nag_real_safe_small_number`); LAPACK `dlamch("S")`. *)
  val safeMin : real

  (* Largest finite representable `real`.

     Equivalents: NAG `x02al` (`nag_real_largest_number`). *)
  val maxFinite : real

  (* Minimum unbiased normal exponent (`~1021` in LAPACK/NAG 1-based convention).

     Equivalents: NAG `x02bk` (`nag_real_min_exp`). *)
  val minExp : int

  (* Maximum unbiased normal exponent (`1024` in LAPACK/NAG 1-based convention).

     Equivalents: NAG `x02bl` (`nag_real_max_exp`). *)
  val maxExp : int

  (* `true` when IEEE-754 gradual underflow (subnormals) is supported.

     Equivalents: NAG `x02da` (`nag_underflow_gradual`). *)
  val hasSubnormals : bool

  (* `true` when arithmetic rounds to nearest even by default.

     Equivalents: NAG `x02dj` (`nag_machine_rounds`). *)
  val roundsToNearest : bool

  (* `ulp x` returns the unit in the last place at finite `x`.

     Raises: `MathError.Error` with `MathError.Domain` if `x` is non-finite. *)
  val ulp : real -> real
end
```

#### `lib/math/float/dot_acc_sig.sml`

```sml
(* Compensated and exact-rounding extended-precision summation and inner products.

   Implements Ogita-Rump-Oishi (2005) K-fold error-free transformations
   (`TwoSum`, `TwoProd` via Dekker splitting) and Shewchuk adaptive exact
   accumulation over unboxed `RealVector.vector` and `Complex.t vector` with
   zero `lib/tensor` or `lib/math/realinf` dependencies.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `X03` (`x03aa`, `x03ab`); XBLAS `BLAS_ddot_x`;
   Python `math.fsum` / `math.sumprod`. *)
signature DOT_ACC =
sig
  (* ---- Error-free scalar building blocks ---- *)

  (* `twoSum (a, b)` returns `(s, e)` with `s = fl(a + b)` and exact error `a + b = s + e`. *)
  val twoSum : real * real -> real * real

  (* `twoProd (a, b)` returns `(p, e)` with `p = fl(a * b)` and exact error `a * b = p + e` via Dekker splitting. *)
  val twoProd : real * real -> real * real

  (* ---- Real summation and inner products (`X03`) ---- *)

  (* `sum2 xs` computes the sum of `xs` with double-double (2-fold) error compensation.

     Equivalents: Ogita-Rump-Oishi `Sum2`. *)
  val sum2 : RealVector.vector -> real

  (* `sumK (k, xs)` computes the sum of `xs` with `k`-fold error compensation (`k >= 1`).

     Raises: `MathError.Error` with `MathError.Domain` if `k < 1`.

     Equivalents: Ogita-Rump-Oishi `SumK`. *)
  val sumK : int * RealVector.vector -> real

  (* `sumExact xs` computes the correctly rounded sum of all finite elements of `xs` via Shewchuk expansion arithmetic.

     Equivalents: Python `math.fsum`; Shewchuk (1997) `Grow-Expansion`. *)
  val sumExact : RealVector.vector -> real

  (* `dot2 (xs, ys)` computes `sum_i xs[i] * ys[i]` with double-double (2-fold) error compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod`); Ogita-Rump-Oishi `Dot2`. *)
  val dot2 : RealVector.vector * RealVector.vector -> real

  (* `dotAdd2 (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` with 2-fold error compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if `xs` and `ys` lengths differ.

     Equivalents: NAG `x03aa` (`nag_real_inner_prod` with initial accumulator). *)
  val dotAdd2 : real * RealVector.vector * RealVector.vector -> real

  (* `dotK (k, xs, ys)` computes `sum_i xs[i] * ys[i]` with `k`-fold error compensation (`k >= 1`).

     Raises: `MathError.Error` with `MathError.Domain` if `k < 1`.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ. *)
  val dotK : int * RealVector.vector * RealVector.vector -> real

  (* `dotExact (xs, ys)` computes the correctly rounded inner product of `xs` and `ys` via Dekker `twoProd` and Shewchuk expansion summation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: Python `math.sumprod`; NAG `x03aa` exact-rounding mode. *)
  val dotExact : RealVector.vector * RealVector.vector -> real

  (* ---- Complex summation and inner products (`X03`) ---- *)

  (* `complexSum2 zs` computes the complex sum of `zs` using 2-fold compensation on real and imaginary parts. *)
  val complexSum2 : Complex.t vector -> Complex.t

  (* `complexDot2 (zs, ws)` computes the unconjugated complex inner product `sum_i zs[i] * ws[i]` with 2-fold compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03ab` (`nag_complex_inner_prod`). *)
  val complexDot2 : Complex.t vector * Complex.t vector -> Complex.t

  (* `complexDotConj2 (zs, ws)` computes the Hermitian inner product `sum_i conj(zs[i]) * ws[i]` with 2-fold compensation.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ. *)
  val complexDotConj2 : Complex.t vector * Complex.t vector -> Complex.t

  (* `complexDotExact (zs, ws)` computes the correctly rounded unconjugated complex inner product of `zs` and `ws`.

     Raises: `MathError.Error` with `MathError.DimensionMismatch` if lengths differ.

     Equivalents: NAG `x03ab` exact-rounding mode. *)
  val complexDotExact : Complex.t vector * Complex.t vector -> Complex.t
end
```

#### `lib/math/float/complex_sig.sml`

```sml
(* Overflow-safe complex arithmetic, principal elementary functions, Lanczos
   complex Gamma, and Borwein complex Riemann Zeta.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `A02` (`a02aa`, `a02ab`, `a02ac`), `S01`
   (`s01ba`, `s01ea`); C99 `<complex.h>` Annex G; Python `cmath`. *)
signature COMPLEX =
sig
  (* A complex number `re + i * im` in rectangular Cartesian form. *)
  type t = {re : real, im : real}

  (* Additive identity `0 + 0i`. *)
  val zero : t

  (* Multiplicative identity `1 + 0i`. *)
  val one : t

  (* Principal imaginary unit `0 + 1i`. *)
  val i : t

  (* `rect (re, im)` constructs the complex number `re + i * im`.

     Example: `Real.== (#re (rect (3.0, 4.0)), 3.0) andalso Real.== (#im (rect (3.0, 4.0)), 4.0)` *)
  val rect : real * real -> t

  (* `polar (r, theta)` constructs the complex number `r * (cos theta + i * sin theta)`. *)
  val polar : real * real -> t

  (* `fromReal x` embeds the real number `x` as `x + 0i`. *)
  val fromReal : real -> t

  (* `isFinite z` returns `true` when both the real and imaginary parts of `z` are finite. *)
  val isFinite : t -> bool

  (* `isNan z` returns `true` when either the real or imaginary part of `z` is NaN. *)
  val isNan : t -> bool

  (* `add (z, w)` computes the complex sum `z + w`. *)
  val add : t * t -> t

  (* `sub (z, w)` computes the complex difference `z - w`. *)
  val sub : t * t -> t

  (* `mul (z, w)` computes the complex product `z * w`. *)
  val mul : t * t -> t

  (* `divide (z, w)` computes the complex quotient `z / w` via power-of-two scaled Smith division.

     Operands near `1e200` or `1e~200` do not spuriously overflow or underflow.

     Equivalents: NAG `a02ac` (`nag_complex_divide`). *)
  val divide : t * t -> t

  (* `neg z` returns the additive inverse `-z`. *)
  val neg : t -> t

  (* `scale (s, z)` multiplies both components of `z` by the real scalar `s`. *)
  val scale : real * t -> t

  (* `conj z` returns the complex conjugate `re - i * im`. *)
  val conj : t -> t

  (* `abs z` computes the overflow-safe modulus `sqrt(re^2 + im^2)`.

     Equivalents: NAG `a02ab` (`nag_complex_abs`). *)
  val abs : t -> real

  (* `absSq z` computes the squared modulus `re^2 + im^2`. *)
  val absSq : t -> real

  (* `hypot (z, w)` computes overflow-safe `sqrt(|z|^2 + |w|^2)`. *)
  val hypot : t * t -> real

  (* `arg z` returns the principal argument of `z` in `(-pi, pi]`. *)
  val arg : t -> real

  (* `exp z` computes the complex exponential `e^z`.

     Equivalents: NAG `s01ea` (`nag_complex_exp`). *)
  val exp : t -> t

  (* `expm1 z` computes `e^z - 1` accurately for small `|z|` without catastrophic cancellation. *)
  val expm1 : t -> t

  (* `ln z` computes the principal complex natural logarithm with branch cut along `(-inf, 0)`. *)
  val ln : t -> t

  (* `log1p z` computes the principal branch of `ln(1 + z)` accurately for small `|z|`.

     Equivalents: NAG `s01ba` (`nag_real_log1p`, extended to complex arguments). *)
  val log1p : t -> t

  (* `sqrt z` computes the principal complex square root with non-negative real part and branch cut along `(-inf, 0)`.

     Equivalents: NAG `a02aa` (`nag_complex_sqrt`). *)
  val sqrt : t -> t

  (* `pow (z, w)` computes the principal complex power `z^w = exp(w * ln z)`. *)
  val pow : t * t -> t

  (* `powReal (z, p)` computes the principal real power `z^p`. *)
  val powReal : t * real -> t

  (* `sin z` computes the complex sine of `z`. *)
  val sin : t -> t

  (* `cos z` computes the complex cosine of `z`. *)
  val cos : t -> t

  (* `tan z` computes the complex tangent of `z` without overflow at large imaginary parts. *)
  val tan : t -> t

  (* `asin z` computes the principal complex inverse sine following C99 branch cuts. *)
  val asin : t -> t

  (* `acos z` computes the principal complex inverse cosine following C99 branch cuts. *)
  val acos : t -> t

  (* `atan z` computes the principal complex inverse tangent following C99 branch cuts. *)
  val atan : t -> t

  (* `sinh z` computes the complex hyperbolic sine of `z`. *)
  val sinh : t -> t

  (* `cosh z` computes the complex hyperbolic cosine of `z`. *)
  val cosh : t -> t

  (* `tanh z` computes the complex hyperbolic tangent of `z` without overflow at large real parts. *)
  val tanh : t -> t

  (* `asinh z` computes the principal complex inverse hyperbolic sine following C99 Annex G branch cuts. *)
  val asinh : t -> t

  (* `acosh z` computes the principal complex inverse hyperbolic cosine following C99 Annex G branch cuts. *)
  val acosh : t -> t

  (* `atanh z` computes the principal complex inverse hyperbolic tangent following C99 Annex G branch cuts. *)
  val atanh : t -> t

  (* `gamma z` evaluates the complex Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection. *)
  val gamma : t -> t

  (* `zeta s` evaluates the complex Riemann Zeta function via Borwein's accelerated alternating Dirichlet eta series and the functional equation. *)
  val zeta : t -> t
end
```

#### `lib/math/float/optimize_sig.sml`

```sml
(* 1D root-finding, bounded 1D minimization, and multivariate nonlinear optimization.

   Zero-tensor algorithms over `real` and unboxed `RealVector.vector` (zero-copy
   compatible with `Tensor.f64`), unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C05` (`c05ay`), `E04` (`e04ab`, `e04cb`,
   `e04dg`, `e04lb`, `e04fc`); SciPy `scipy.optimize` (`brentq`,
   `minimize_scalar`, `least_squares`, `minimize`); R `uniroot`, `optimize`, `optim`. *)
signature OPTIMIZE =
sig
  (* Result of a safeguarded 1D root solve. *)
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a safeguarded 1D bounded scalar minimization. *)
  type min1d_result = {
    argMin : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a multivariate optimization solve over unboxed `RealVector.vector`. *)
  type opt_result = {
    params : RealVector.vector,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` using Brent's method.

     Raises: `MathError.Error` with `MathError.Domain` if `f a` and `f b` do not bracket a root or return non-finite values.

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`); SciPy `scipy.optimize.brentq`; R `uniroot`. *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `brentMin spec` minimizes scalar `f` on closed interval `[a, b]` using Brent's golden-section / parabolic interpolation method (Brent 1973, Ch. 5).

     Raises: `MathError.Error` with `MathError.Domain` if `a >= b`, `tol <= 0.0`, `maxIter <= 0`, or `f` returns non-finite values.

     Equivalents: NAG `e04ab` (`nag_opt_one_var_no_deriv`); SciPy `scipy.optimize.minimize_scalar(method="bounded")`. *)
  val brentMin : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> min1d_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `MathError.Error` on empty initial vector, inconsistent residual lengths, or non-finite residual evaluations.

     Equivalents: NAG `e04fc` (`nag_opt_lsq_no_deriv`); SciPy `scipy.optimize.least_squares(method="lm")`; MINPACK `lmdif`. *)
  val levenbergMarquardt : {
    residuals : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `MathError.Error` on empty initial vector, mismatched `step` length, or non-finite objective evaluations.

     Equivalents: NAG `e04cb` (`nag_opt_simplex`); SciPy `scipy.optimize.minimize(method="Nelder-Mead")`. *)
  val nelderMead : {
    objective : RealVector.vector -> real,
    initial : RealVector.vector,
    step : RealVector.vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

     Uses Nocedal-Wright two-loop recursion with `historySize` curvature pairs and stops when `||g||_inf <= gradTol` or `||s||_inf <= stepTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`; Nocedal-Wright `L-BFGS`. *)
  val lbfgs : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` via Polak-Ribiere+ conjugate gradients and strong Wolfe line search.

     Applies automatic Powell orthogonality restarts and stops when `||g||_inf <= gradTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Equivalents: NAG `e04dg` (`nag_opt_conj_grad`); SciPy `scipy.optimize.minimize(method="CG")`. *)
  val conjugateGradient : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    gradTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

     Uses Byrd-Lu-Nocedal-Zhu generalized Cauchy point and compact L-BFGS subspace minimization over the free variables.

     Raises: `MathError.Error` on invalid bounds, mismatched bound/gradient lengths, empty initial vector, or non-finite values.

     Equivalents: NAG `e04kf` (`nag_opt_handle_solve_bounds_foas`); SciPy `scipy.optimize.minimize(method="L-BFGS-B")`. *)
  val lbfgsB : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` via Orthant-Wise L-BFGS.

     Uses Andrew-Gao (2007) pseudo-gradients and orthant-projected backtracking line search.

     Raises: `MathError.Error` on negative or mismatched `l1Weights`, invalid parameters, or non-finite values.

     Equivalents: Andrew-Gao (2007) OWL-QN; `liblbfgs` orthant-wise mode. *)
  val owlqn : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    l1Weights : RealVector.vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result
end
```

#### `lib/math/float/spline_sig.sml`

```sml
(* Piecewise cubic interpolants and Cox-de Boor B-spline / natural cubic regression bases.

   Unboxed `RealVector.vector` zero-tensor API shared by `lib/stats`, `lib/ml`,
   `lib/finance`, and `lib/math/interp`, unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E01` (`e01ba`, `e01be`, `e01bf`, `e01bg`, `e01bh`),
   `E02` (`e02bb`, `e02bc`, `e02bd`); SciPy `scipy.interpolate` (`CubicSpline`,
   `PchipInterpolator`, `Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`. *)
signature SPLINE =
sig
  (* ---- Interpolating splines ---- *)

  (* A fitted one-dimensional piecewise cubic spline interpolant. *)
  type t

  (* Spline boundary condition and slope-estimation strategy. *)
  datatype kind =
      NaturalCubic                 (* Zero second derivatives at both endpoints. *)
    | ClampedCubic of real * real  (* Prescribed endpoint slopes `(dy0, dyn)`. *)
    | NotAKnotCubic                (* Continuous third derivatives at first and last interior knots. *)
    | PeriodicCubic                (* Periodic value, first, and second derivatives across endpoints. *)
    | MonotonePchip                (* Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. *)
    | Akima                        (* Akima local-slope piecewise cubic interpolant resistant to outliers. *)

  (* `fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on invalid knots.

     Equivalents: NAG `e01ba`, `e01be`; SciPy `CubicSpline`, `PchipInterpolator`, `Akima1DInterpolator`. *)
  val fit : kind -> RealVector.vector * RealVector.vector -> t

  (* `domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`. *)
  val domain : t -> real * real

  (* `eval (s, x)` evaluates `s` at `x` (extrapolating smoothly via the boundary cubic outside `domain s`).

     Equivalents: NAG `e01bf`, `e02bb`. *)
  val eval : t * real -> real

  (* `deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`.

     Equivalents: NAG `e01bg`, `e02bc`. *)
  val deriv : t * real -> real

  (* `secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`. *)
  val secondDeriv : t * real -> real

  (* `integrate (s, a, b)` computes the exact definite integral of `s` from `a` to `b`.

     Raises: `MathError.Error` with `MathError.Domain` if `a` or `b` is non-finite.

     Equivalents: NAG `e01bh`, `e02bd`; SciPy `CubicSpline.integrate`. *)
  val integrate : t * real * real -> real

  (* `sample (s, n)` evaluates `s` at `n` evenly spaced points across `domain s`.

     Raises: `MathError.Error` with `MathError.Domain` if `n < 1`. *)
  val sample : t * int -> (real * real) vector

  (* ---- B-spline and natural cubic regression bases ---- *)

  (* Extrapolation policy outside boundary knots `[t_k, t_{m-k-1}]`. *)
  datatype extrap_mode =
      ExtrapZero       (* Evaluate basis functions to `0.0` outside boundary knots. *)
    | ExtrapClamp      (* Clamp `x` to boundary knot interval before evaluation. *)
    | ExtrapLinear     (* Linear Taylor extrapolation using boundary values and first derivatives. *)
    | ExtrapPeriodic   (* Wrap `x` periodically modulo boundary knot span. *)

  (* `clampedKnotVector {interiorKnots, degree, lo, hi}` builds a `(degree + 1)`-clamped non-decreasing B-spline knot vector.

     Raises: `MathError.Error` with `MathError.Domain` on negative degree, `lo >= hi`, or unsorted knots. *)
  val clampedKnotVector : {
    interiorKnots : RealVector.vector,
    degree : int,
    lo : real,
    hi : real
  } -> RealVector.vector

  (* `bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, or non-finite `x`.

     Equivalents: R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`. *)
  val bsplineBasis : {
    knots : RealVector.vector,
    degree : int,
    extrap : extrap_mode
  } -> real -> RealVector.vector

  (* `bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

     Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`-th derivative vector across all basis functions.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`. *)
  val bsplineBasisAndDerivs : {
    knots : RealVector.vector,
    degree : int,
    maxDeriv : int,
    extrap : extrap_mode
  } -> real -> RealVector.vector vector

  (* `naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x`.

     Extrapolates linearly outside the boundary knots with zero second derivatives.

     Raises: `MathError.Error` with `MathError.Domain` if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

     Equivalents: R `splines::ns`; Patsy `cr`. *)
  val naturalCubicBasis : {
    knots : RealVector.vector,
    includeIntercept : bool
  } -> real -> RealVector.vector
end
```

#### `lib/math/float/ode_sig.sml`

```sml
(* Adaptive initial-value ODE solvers over unboxed `RealVector.vector`:
   FSAL Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23.

   Zero-tensor lightweight ODE solver in `lib/math/float`; stiff BDF/Radau IIA,
   DAE, BVP, and Sturm-Liouville solvers live in `lib/math/diffeq`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D02` (`d02pe`, `d02pv`); SciPy
   `scipy.integrate.solve_ivp` (`RK45`, `ode23s`); MATLAB `ode45`, `ode23s`. *)
signature ODE =
sig
  (* Time-integration scheme for initial-value problems. *)
  datatype method =
      DormandPrince45    (* Explicit 7-stage FSAL Dormand-Prince 5(4) Runge-Kutta method with Shampine 4th-order dense output. *)
    | Rosenbrock23Stiff  (* Linearly implicit Shampine-Reichelt 2(3) Rosenbrock-W solver (`ode23s`) for stiff systems. *)

  (* Termination status of an initial-value integration. *)
  datatype status =
      Completed          (* Integration reached `t1` within tolerances. *)
    | StepLimitReached   (* Integration stopped after taking `maxSteps` accepted steps. *)
    | StepUnderflow      (* Step size shrank below `minStep` while meeting error tolerances. *)
    | StiffOrNonFinite   (* Derivative, state, or Jacobian became non-finite or singular. *)

  (* Adaptive solver configuration controlling method, tolerances, and step bounds. *)
  type options = {
    method : method,
    rtol : real,
    atol : real,
    minStep : real,
    maxStep : real option,
    initialStep : real option,
    maxSteps : int
  }

  (* Integration trajectory and continuous dense-output interpolant over `RealVector.vector`. *)
  type solution = {
    status : status,
    stepsTaken : int,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    eval : real -> RealVector.vector
  }

  (* Default solver options (`DormandPrince45`, `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-12`, `maxSteps = 100000`). *)
  val defaultOptions : options

  (* `solveIvp opts prob` integrates `y'(t) = rhs (t, y)` from `t0` to `t1` starting at `y0` under `opts`.

     Raises: `MathError.Error` with `MathError.Domain` if tolerances, step bounds, or initial state are invalid. *)
  val solveIvp : options -> {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector
  } -> solution
end
```

### Group B: `lib/random` Multi-Engine PRNGs & QMC (`G05`) and `lib/collections` Ranking (`M01`) (3 Files)

#### `lib/random/random_engine_sig.sml`

```sml
(* Pure immutable multi-engine pseudo-random number generators with skip-ahead
   and leapfrog independent substream support.

   Extends `lib/random` beyond SplitMix64 to cover all NAG `G05` base
   generators plus modern high-quality statistical engines (`PCG64`,
   `Xoshiro256++`) with strictly zero global mutable state.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G05` (`g05kf`, `g05kg`, `g05kh`, `g05kj`,
   `g05sa`, `g05sb`); NumPy `numpy.random.BitGenerator` (`PCG64`, `MT19937`,
   `Philox`); L'Ecuyer `RngStreams` (`MRG32k3a`). *)
signature RANDOM_ENGINE =
sig
  (* ---- Generator families and immutable state ---- *)

  (* Supported deterministic base pseudo-random number generator families. *)
  datatype engine =
      SplitMix64             (* Vigna SplitMix64 splittable 64-bit generator (`Random.gen`). *)
    | Mt19937_64             (* Matsumoto-Nishimura 64-bit Mersenne Twister (`2^19937 - 1`). *)
    | Mrg32k3a               (* L'Ecuyer combined multiple recursive generator (`2^191`, NAG `G05` ID 3). *)
    | WichmannHill of int    (* Wichmann-Hill II independent generator family (sub-ID `1..273`, NAG `G05` ID 2). *)
    | NagBasic               (* Classical NAG 59-bit multiplicative congruential generator (`G05` ID 1). *)
    | Pcg64                  (* O'Neill PCG64-DXSM 128-bit state generator (NumPy default). *)
    | Xoshiro256pp           (* Blackman-Vigna `xoshiro256++` 256-bit state generator. *)

  (* Immutable generator state value; every draw returns the updated state. *)
  type state

  (* ---- Initialization and substream partitioning ---- *)

  (* `init (eng, seed)` initializes engine `eng` from 64-bit integer `seed`.

     Raises: `Domain` if `eng` is `WichmannHill k` with `k < 1` or `k > 273`.

     Equivalents: NAG `g05kf` (`nag_rand_init_repeat`). *)
  val init : engine * Word64.word -> state

  (* `initArray (eng, seeds)` initializes engine `eng` from an arbitrary non-empty seed array.

     Raises: `Domain` if `seeds` is empty or `eng` has an out-of-range sub-ID. *)
  val initArray : engine * Word64.word vector -> state

  (* `engineOf s` returns the generator family of `s`. *)
  val engineOf : state -> engine

  (* `skipAhead (steps, s)` advances `s` deterministically by `steps >= 0` raw draws in O(log steps) or polynomial matrix time.

     Raises: `Domain` if `steps < 0`.

     Equivalents: NAG `g05kj` (`nag_rand_skip_ahead`). *)
  val skipAhead : IntInf.int * state -> state

  (* `leapfrog {streams, index} s` configures `s` to take every `streams`-th output starting at `0 <= index < streams`.

     Raises: `Domain` if `streams <= 0`, `index < 0`, or `index >= streams`.

     Equivalents: NAG `g05kh` (`nag_rand_leap_frog`). *)
  val leapfrog : {streams : int, index : int} -> state -> state

  (* `split s` derives two independent generator states from `s`. *)
  val split : state -> state * state

  (* ---- Uniform scalar and vector draws ---- *)

  (* `word64 s` draws a uniform 64-bit unsigned word and returns `(w, s')`. *)
  val word64 : state -> Word64.word * state

  (* `real s` draws a uniform double in `[0, 1)` (53-bit dyadic) and returns `(x, s')`.

     Equivalents: NAG `g05sa` (`nag_rand_basic`). *)
  val real : state -> real * state

  (* `realOpen s` draws a uniform double strictly inside `(0, 1)` (safe for `Math.ln` and inverse CDFs). *)
  val realOpen : state -> real * state

  (* `int (lo, hi) s` draws a uniform integer in `[lo, hi]` via Lemire rejection.

     Raises: `Domain` if `hi < lo`. *)
  val int : int * int -> state -> int * state

  (* `fillReal (n, s)` draws `n` uniform `[0, 1)` doubles into an unboxed `RealVector.vector`.

     Raises: `Domain` if `n < 0`. *)
  val fillReal : int * state -> RealVector.vector * state

  (* `fillRealOpen (n, s)` draws `n` uniform `(0, 1)` doubles into an unboxed `RealVector.vector`.

     Raises: `Domain` if `n < 0`. *)
  val fillRealOpen : int * state -> RealVector.vector * state

  (* ---- Serialization and `Random.gen` bridge ---- *)

  (* `toString s` encodes the full generator family and internal state as a portable ASCII token. *)
  val toString : state -> string

  (* `fromString tok` restores a generator state from `toString` output, or returns `NONE` if malformed. *)
  val fromString : string -> state option

  (* `toRandomGen s` derives a `Random.gen` seeded from `s` alongside the advanced state `s'`. *)
  val toRandomGen : state -> Random.gen * state
end
```

#### `lib/random/qmc_sig.sml`

```sml
(* Pure immutable quasi-Monte Carlo (QMC) low-discrepancy sequences and Latin
   Hypercube designs.

   Shared across `lib/math/float` (`Integrate` QMC quadrature), `lib/stats`
   (Genz multivariate Normal/t CDF, G05 simulation), `lib/ml` (`MlHpo`),
   `lib/finance` (`MonteCarlo`), and `lib/math/opt` (global optimization).

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G05` (`g05yl`, `g05ym`, `g05yn`, `g05yp`,
   `g05yq`); SciPy `scipy.stats.qmc` (`Sobol`, `Halton`, `LatinHypercube`). *)
signature QMC =
sig
  (* ---- Sequence families and scrambling ---- *)

  (* Supported low-discrepancy sequence constructions. *)
  datatype sequence =
      Sobol        (* Sobol digital net using Joe-Kuo (2010) direction numbers (up to 21,201 dimensions). *)
    | Halton       (* Halton radical-inverse prime-base sequence. *)
    | Faure        (* Faure base-p digital sequence over the smallest prime `p >= dim`. *)
    | Niederreiter (* Niederreiter base-2 digital net over irreducible polynomials in `GF(2)[x]`. *)

  (* Optional randomization preserving low discrepancy for unbiased variance estimation. *)
  datatype scrambling =
      Unscrambled                  (* Pure deterministic low-discrepancy point set. *)
    | DigitalShift of Random.gen   (* Cranley-Patterson / XOR digital shift seeded by `Random.gen`. *)
    | OwenScramble of Random.gen   (* Nested uniform / Matousek linear matrix scrambling (LMS + digital shift). *)

  (* Immutable quasi-random sequence state; every draw returns the updated state. *)
  type state

  (* ---- Lifecycle and point generation ---- *)

  (* `init {sequence, dim, scrambling, skip}` creates a `dim`-dimensional QMC generator starting at point index `skip >= 0`.

     Raises: `Domain` if `dim < 1`, `dim` exceeds the sequence's maximum dimension, or `skip < 0`.

     Equivalents: NAG `g05yl` (`nag_rand_quasi_init`), `g05yn` (`nag_rand_quasi_init_scrambled`). *)
  val init : {
    sequence : sequence,
    dim : int,
    scrambling : scrambling,
    skip : int
  } -> state

  (* `dim s` returns the dimension of points produced by `s`. *)
  val dim : state -> int

  (* `index s` returns the 0-based index of the next point to be drawn from `s`. *)
  val index : state -> int

  (* `fastForward (k, s)` advances `s` by `k >= 0` points in O(dim) Gray-code / radical-inverse time.

     Raises: `Domain` if `k < 0`. *)
  val fastForward : int * state -> state

  (* `next s` produces the next point in `[0, 1)^dim` as an unboxed `RealVector.vector` and returns `(pt, s')`. *)
  val next : state -> RealVector.vector * state

  (* `take (n, s)` produces `n` consecutive points in `[0, 1)^dim` and returns `(pts, s')`.

     Raises: `Domain` if `n < 0`.

     Equivalents: NAG `g05ym` (`nag_rand_quasi_uniform`). *)
  val take : int * state -> RealVector.vector vector * state

  (* ---- Latin Hypercube Sampling ---- *)

  (* `latinHypercube {dim, n, centered, rng}` generates an `n`-point stratified Latin Hypercube sample in `[0, 1)^dim`.

     When `centered = true`, points sit at stratum midpoints; otherwise each stratum is jittered uniformly via `rng`.

     Raises: `Domain` if `dim < 1` or `n < 1`.

     Equivalents: SciPy `scipy.stats.qmc.LatinHypercube`. *)
  val latinHypercube : {
    dim : int,
    n : int,
    centered : bool,
    rng : Random.gen
  } -> RealVector.vector vector * Random.gen
end
```

#### `lib/collections/rank_sig.sml`

```sml
(* Ranking with tie-breaking, sort-order index vectors, and permutation utilities.

   Portable Tier-A SML '97 module (zero Rune-only Basis extensions) serving
   `lib/stats`, `lib/math/*`, and NAG `M01` compatibility.

   Area: Data structures, binary, and I/O

   Equivalents: NAG Mark 31.1 `M01` (`m01da`, `m01db`, `m01dc`, `m01ea`,
   `m01eb`, `m01za`, `m01zb`); R `rank`, `order`; SciPy `scipy.stats.rankdata`. *)
signature RANK =
sig
  (* Tie-breaking policy for equal elements during ranking. *)
  datatype tie_method =
      Average (* Assign the arithmetic mean of 1-based ordinal positions to tied elements (midranks). *)
    | Min     (* Assign the minimum 1-based position to all tied elements (competition ranking). *)
    | Max     (* Assign the maximum 1-based position to all tied elements. *)
    | Dense   (* Assign consecutive 1-based ranks with no gaps after ties. *)
    | Ordinal (* Assign distinct 1-based ranks in stable input order. *)

  (* `orderBy cmp v` returns a 0-based index permutation `p` such that `v[p[0]] <= v[p[1]] <= ...` stably.

     Equivalents: NAG `m01da`; R `order`; NumPy `argsort(kind="stable")`. *)
  val orderBy : ('a * 'a -> order) -> 'a vector -> int vector

  (* `orderReal v` returns a 0-based index permutation sorting finite `real` values ascending stably.

     Raises: `Domain` if any element of `v` is `NaN`. *)
  val orderReal : real vector -> int vector

  (* `rankBy tie cmp v` assigns 1-based `real` ranks to each element of `v` under comparator `cmp` and tie rule `tie`.

     Equivalents: R `rank(ties.method=...)`; SciPy `scipy.stats.rankdata`. *)
  val rankBy : tie_method -> ('a * 'a -> order) -> 'a vector -> real vector

  (* `rankReal tie v` assigns 1-based `real` ranks to finite elements of `v` under tie rule `tie`.

     Raises: `Domain` if any element of `v` is `NaN`. *)
  val rankReal : tie_method -> real vector -> real vector

  (* `isValidPerm p` returns `true` when `p` is a bijection on `{0, ..., length p - 1}`.

     Equivalents: NAG `m01zb` (`nag_check_perm`). *)
  val isValidPerm : int vector -> bool

  (* `invertPerm p` returns the inverse 0-based permutation `q` satisfying `q[p[i]] = i`.

     Raises: `Domain` if `p` is not a valid 0-based permutation.

     Equivalents: NAG `m01za` (`nag_invert_perm`). *)
  val invertPerm : int vector -> int vector

  (* `applyPerm (p, v)` returns the reordered vector `w` with `w[i] = v[p[i]]`.

     Raises: `Domain` if `p` is not a valid permutation of length `Vector.length v`.

     Equivalents: NAG `m01ea` (`nag_reorder_vector`). *)
  val applyPerm : int vector * 'a vector -> 'a vector

  (* `applyPermInPlace (p, a)` reorders array `a` in-place via cycle decomposition so `a'[i] = a[p[i]]`.

     Raises: `Domain` if `p` is not a valid permutation of length `Array.length a`. *)
  val applyPermInPlace : int vector * 'a array -> unit
end
```

### Group C: Error-Type Normalization & Cross-Library Refactoring Boundaries (5 Files)

#### `lib/mesh/mesh_error_sig.sml`

```sml
(* Structured diagnostic error categories and formatting for `lib/mesh`,
   `lib/mesh/csg`, `lib/mesh/geom`, `lib/mesh/io`, and `lib/mesh/draw`.

   Normalizes the canonical `Error` exception alias alongside `MeshError` so
   `lib/mesh` matches Rune's `<Lib>Error.Error` convention.

   Area: Graphics *)
signature MESH_ERROR =
sig
  (* ---- Types and exceptions ---- *)

  (* Structured error classification across geometry, topology, CSG, codecs, and rendering. *)
  datatype category =
      Syntax           (* Lexical or grammatical error in a text mesh or scene format. *)
    | Format           (* Structural violation of a binary or container mesh specification. *)
    | Topology         (* Invalid topological invariant such as inconsistent orientation or broken links. *)
    | NonManifold      (* Non-manifold edge, vertex, or face encountered where a manifold surface is required. *)
    | Degenerate       (* Degenerate geometry such as zero-area triangles, NaN/Inf coordinates, or singular transforms. *)
    | InvalidAttribute (* Mismatched attribute channel length, stride, component count, or normalization. *)
    | InvalidIndex     (* Vertex, face, material, node, skin, or buffer index out of range. *)
    | Unsupported      (* Unrecognized format version, extension, compression scheme, or pixel layout. *)
    | LimitExceeded    (* Pre-allocation or recursion budget exceeded under `MeshLimits.limits`. *)
    | Convergence      (* Iterative numerical solver or registration failed to converge. *)
    | CsgFailure       (* CSG arrangement or classification encountered an unrecoverable invalid input. *)
    | Compression      (* Corrupted or unsupported Draco, meshopt, zlib, or ZIP compressed bitstream. *)
    | ExternalRef      (* Blocked, missing, or path-traversing external buffer, MTL, or texture URI. *)
    | IoError          (* Underlying file or stream read/write error. *)

  (* Diagnostic payload carried by `Error` and `MeshError`. *)
  type error = {
    category : category,
    code : string,
    message : string
  }

  (* Canonical exception raised across `lib/mesh*` (identical to `MeshError`). *)
  exception Error of error

  (* Legacy exception alias for `Error` preserved for existing callers. *)
  exception MeshError of error

  (* ---- Formatting and helpers ---- *)

  (* `categoryToString cat` returns a canonical short ASCII label for `cat`. *)
  val categoryToString : category -> string

  (* `formatError err` renders `err` as a single human-readable diagnostic line. *)
  val formatError : error -> string

  (* `fail (cat, code, msg)` raises `Error` (`MeshError`).

     Raises: `Error` unconditionally. *)
  val fail : category * string * string -> 'a
end
```

#### `lib/geom2d/geom2d_error_sig.sml`

```sml
(* Structured diagnostic error codes and formatting for `lib/geom2d` (including
   2D FEM mesh generation and CDT refinement for NAG `D06`).

   Replaces raw Basis `Domain` raises in `Geom2dMesh` with Rune's canonical
   `<Lib>Error.Error` convention.

   Area: Graphics

   Equivalents: `MeshError`; CGAL exception hierarchy. *)
signature GEOM2D_ERROR =
sig
  (* Diagnostic error classification for 2D computational geometry and planar meshing. *)
  datatype error_code =
      InvalidInput         (* Malformed parameter, empty point set, or invalid quality threshold. *)
    | DegenerateGeometry   (* Coincident vertices, zero-length boundary edge, or zero-area triangle. *)
    | NonSimplePolygon     (* Self-intersecting boundary or intersecting constrained segments. *)
    | NonFiniteInput       (* Coordinate or metric value is `NaN` or infinite. *)
    | ConvergenceFailure   (* Iterative Ruppert/Chew refinement, smoothing, or VPSC solver did not converge. *)
    | LimitExceeded        (* Pre-allocation vertex, triangle, or iteration cap exceeded. *)
    | UnsupportedOperation (* Unsupported planar meshing or geometry option. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Canonical exception raised across `lib/geom2d`. *)
  exception Error of info

  (* `codeToString code` returns a canonical short ASCII label for `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
```

#### `lib/tensor/tensor_optimize_sig.sml`

```sml
(* Continuous nonlinear optimization over `Tensor.f64` parameters.

   Provides L-BFGS, box-constrained L-BFGS-B, orthant-wise L1-regularized
   OWL-QN, and Polak-Ribiere+ conjugate gradients, built zero-copy over
   `lib/math/float` `Optimize` and unified strictly on `TensorError.Error`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.optimize.minimize` (`L-BFGS-B`, `CG`);
   PyTorch `torch.optim.LBFGS`; Julia `Optim.jl`. *)
signature TENSOR_OPTIMIZE =
sig
  (* Outcome of a `Tensor.f64` optimization solve. *)
  type opt_result = {
    params : Tensor.f64,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `lbfgs spec` minimizes `objective` over `Tensor.f64` parameters via limited-memory BFGS with strong Wolfe line search.

     Raises: `TensorError.Error` on invalid parameters, shape mismatch, or non-finite values. *)
  val lbfgs : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` over `Tensor.f64` subject to elementwise box bounds `lower <= x <= upper`.

     Raises: `TensorError.Error` on invalid bounds, shape mismatch, or non-finite values. *)
  val lbfgsB : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over `Tensor.f64` via Orthant-Wise L-BFGS.

     Raises: `TensorError.Error` on invalid weights, shape mismatch, or non-finite values. *)
  val owlqn : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    l1Weights : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` over `Tensor.f64` via Polak-Ribiere+ conjugate gradients with Powell restarts.

     Raises: `TensorError.Error` on invalid parameters, shape mismatch, or non-finite values. *)
  val conjugateGradient : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    gradTol : real,
    maxIter : int
  } -> opt_result
end
```

#### `lib/stats/multivar/stats_multivar_sig.sml`

```sml
(* Shared pure-SML classical multivariate statistics and regularized linear
   modeling core (`lib/stats/multivar`).

   Consumed by both `lib/stats` and `lib/ml` so PCA, Factor Analysis + factor
   rotations, Canonical Correlation Analysis, MDS, Procrustes, LDA/QDA,
   K-Means / Hierarchical / GMM clustering, Nearest Correlation Matrix, and
   Ridge / Lasso / LARS / ElasticNet share one zero-duplication kernel suite
   under `StatsError.Error` and `StatsLimits.t`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G02` (`g02aa`..`g02ap`, `g02ka`, `g02ma`),
   `G03` (`g03aa`..`g03ga`); R `stats` (`prcomp`, `factanal`, `cancor`,
   `cmdscale`, `kmeans`, `hclust`), `MASS` (`lda`, `qda`), `glmnet`, `lars`;
   scikit-learn `decomposition`, `cluster`, `discriminant_analysis`, `linear_model`. *)
signature STATS_MULTIVAR =
sig
  (* ---- Principal Component Analysis & Factor Analysis (`G03`) ---- *)

  (* Orthogonal or oblique factor loading rotation rule. *)
  datatype rotation =
      NoRotation        (* Retain unrotated principal loadings. *)
    | Varimax           (* Kaiser orthogonal Varimax rotation maximizing squared-loading column variance. *)
    | Quartimax         (* Orthogonal Quartimax rotation simplifying row loadings. *)
    | Equamax           (* Orthogonal Equamax compromise between Varimax and Quartimax. *)
    | Promax of real    (* Hendrickson-White oblique Promax rotation with target power `kappa > 1.0`. *)
    | Oblimin of real   (* Jennrich-Sampson oblique Direct Oblimin rotation with parameter `gamma`. *)

  (* Fitted Principal Component Analysis model. *)
  type pca_result = {
    mean : Tensor.f64,
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    scores : Tensor.f64
  }

  (* Fitted Factor Analysis model with optional rotation. *)
  type factor_result = {
    loadings : Tensor.f64,
    uniquenesses : Tensor.f64,
    rotationMatrix : Tensor.f64,
    factorCorr : Tensor.f64,
    logLik : real,
    chiSqStat : real,
    df : int,
    converged : bool
  }

  (* `pca {limits, data, nComponents, standardize}` fits exact SVD-based PCA on `(n x p)` matrix `data`.

     Raises: `StatsError.Error` on invalid shape, non-finite values, or limit violation.

     Equivalents: NAG `g03aa` (`nag_mv_prin_comp`); R `prcomp`. *)
  val pca : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    nComponents : int option,
    standardize : bool
  } -> pca_result

  (* `factorAnalysis {limits, data, nFactors, rotation, maxIter, tol}` fits maximum-likelihood factor analysis with optional Kaiser/oblique rotation.

     Raises: `StatsError.Error` on invalid configuration, rank deficiency, or limit violation.

     Equivalents: NAG `g03ca`, `g03ba`; R `factanal`. *)
  val factorAnalysis : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    nFactors : int,
    rotation : rotation,
    maxIter : int,
    tol : real
  } -> factor_result

  (* `rotateLoadings {loadings, rotation, kaiserNormalize, maxIter, tol}` applies orthogonal or oblique rotation to a `(p x k)` loading matrix.

     Raises: `StatsError.Error` on invalid shape, non-finite values, or invalid rotation parameters.

     Equivalents: NAG `g03ba` (`nag_mv_orthog_rot`), `g03bb`. *)
  val rotateLoadings : {
    loadings : Tensor.f64,
    rotation : rotation,
    kaiserNormalize : bool,
    maxIter : int,
    tol : real
  } -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}

  (* ---- Canonical Correlation, MDS, Procrustes & Discriminant Analysis ---- *)

  (* Fitted Canonical Correlation Analysis model between blocks `X` and `Y`. *)
  type cca_result = {
    correlations : Tensor.f64,
    xWeights : Tensor.f64,
    yWeights : Tensor.f64,
    xScores : Tensor.f64,
    yScores : Tensor.f64,
    wilksLambda : Tensor.f64,
    pValues : Tensor.f64
  }

  (* `cca {limits, x, y}` computes Canonical Correlation Analysis and Bartlett/Wilks significance tests.

     Raises: `StatsError.Error` on row mismatch, insufficient observations, or limit violation.

     Equivalents: NAG `g03ad` (`nag_mv_canon_corr`); R `cancor`. *)
  val cca : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> cca_result

  (* `mdsClassical {limits, distMatrix, nComponents}` performs Torgerson-Gower classical metric multidimensional scaling.

     Raises: `StatsError.Error` on non-square/non-symmetric distance matrix or limit violation.

     Equivalents: NAG `g03fa` (`nag_mv_mds`); R `cmdscale`. *)
  val mdsClassical : {
    limits : StatsLimits.t,
    distMatrix : Tensor.f64,
    nComponents : int
  } -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}

  (* `procrustes {target, source, allowScaling, allowReflection}` finds the optimal orthogonal/similarity alignment of `source` onto `target`.

     Raises: `StatsError.Error` on shape mismatch or non-finite inputs.

     Equivalents: NAG `g03bc` (`nag_mv_proc_rot`); SciPy `scipy.spatial.procrustes`. *)
  val procrustes : {
    target : Tensor.f64,
    source : Tensor.f64,
    allowScaling : bool,
    allowReflection : bool
  } -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}

  (* ---- Nearest Correlation Matrix (`G02`) ---- *)

  (* Result of Qi-Sun / Higham nearest correlation matrix projection. *)
  type nearest_corr_result = {
    matrix : Tensor.f64,
    frobError : real,
    iterations : int,
    converged : bool
  }

  (* `nearestCorrelation {limits, matrix, weights, minEigenvalue, tol, maxIter}` computes the nearest valid correlation matrix via Qi-Sun semismooth Newton.

     Raises: `StatsError.Error` on non-square matrix, invalid weights, or limit violation.

     Equivalents: NAG `g02aa`, `g02ab`, `g02aj` (`nag_correg_corrmat_nearest`); Higham (2002) / Qi-Sun (2006). *)
  val nearestCorrelation : {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    weights : Tensor.f64 option,
    minEigenvalue : real,
    tol : real,
    maxIter : int
  } -> nearest_corr_result

  (* ---- Clustering, Discriminant Analysis & Regularized Linear Models ---- *)

  (* Agglomerative hierarchical linkage criterion. *)
  datatype linkage = Single | Complete | Average | Ward | Centroid | Median

  (* `kmeans {limits, data, k, maxIter, tol, nInit, rng}` partitions `data` into `k` clusters using K-Means++ initialization and Elkan/Lloyd refinement.

     Raises: `StatsError.Error` on invalid `k`, empty data, or limit violation.

     Equivalents: NAG `g03ef` (`nag_mv_kmeans_cluster_analysis`); R `kmeans`. *)
  val kmeans : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    k : int,
    maxIter : int,
    tol : real,
    nInit : int,
    rng : Random.gen
  } -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}

  (* `hierarchicalCluster {limits, distMatrix, linkage}` computes an agglomerative dendrogram via nearest-neighbor chain / Lance-Williams updates.

     Raises: `StatsError.Error` on invalid distance matrix or limit violation.

     Equivalents: NAG `g03ec` (`nag_mv_hierar_cluster_analysis`); R `hclust`. *)
  val hierarchicalCluster : {
    limits : StatsLimits.t,
    distMatrix : Tensor.f64,
    linkage : linkage
  } -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}

  (* `larsPath {limits, x, y, lassoMode, maxSteps}` computes the exact LARS or LASSO piecewise-linear regularization path.

     Raises: `StatsError.Error` on shape mismatch, non-finite values, or limit violation.

     Equivalents: NAG `g02ma`, `g02mb` (`nag_correg_lars`); R `lars::lars`; scikit-learn `lars_path`. *)
  val larsPath : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    lassoMode : bool,
    maxSteps : int option
  } -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}

  (* `ridgeFit {limits, x, y, lambda, fitIntercept}` fits L2-penalized Ridge regression via SVD with optional GCV score.

     Raises: `StatsError.Error` on negative `lambda`, shape mismatch, or limit violation.

     Equivalents: NAG `g02ka`, `g02kb` (`nag_correg_ridge`); scikit-learn `Ridge`. *)
  val ridgeFit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    lambda : real,
    fitIntercept : bool
  } -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}
end
```

#### `lib/finance/option_pricing_sig.sml`

```sml
(* Standalone scalar and `Tensor.f64`-vectorized option-pricing kernels, Greeks,
   and implied volatility inverters covering NAG Chapter `S30`.

   Decoupled from institutional `Market.t` and `Instrument.t` containers while
   reused internally by `Pricing`, unified on `FinanceError.Error` and
   `FinanceLimits.t`.

   Area: Time and finance

   Equivalents: NAG Mark 31.1 `S30` (`s30aa`..`s30sc`); Haug *Complete Guide to
   Option Pricing Formulas*; QuantLib analytic option engines. *)
signature OPTION_PRICING =
sig
  (* ---- Option flavors and model parameter records ---- *)

  (* Barrier activation direction and knock-in / knock-out style. *)
  datatype barrier_kind =
      UpAndIn | UpAndOut | DownAndIn | DownAndOut

  (* Lookback option strike convention. *)
  datatype lookback_kind =
      FloatingStrike | FixedStrike

  (* Digital (binary) option payoff convention. *)
  datatype digital_kind =
      CashOrNothing of real   (* Fixed cash payout `Q` when finishing in-the-money. *)
    | AssetOrNothing          (* Pays terminal asset price `S_T` when finishing in-the-money. *)

  (* Price plus first- and second-order analytical option Greeks. *)
  type greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    theta : real,
    rho : real,
    vanna : real,
    volga : real
  }

  (* Heston (1993) stochastic-volatility model parameters. *)
  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  (* Merton (1976) lognormal jump-diffusion parameters. *)
  type merton_jump_params = {
    vol : real,
    lambda : real,
    jumpMean : real,
    jumpVol : real
  }

  (* ---- Vanilla, Heston & Jump-Diffusion (`s30aa`..`s30nc`) ---- *)

  (* `blackScholes spec` computes exact Black-Scholes-Merton price and analytical Greeks.

     Raises: `FinanceError.Error` if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

     Equivalents: NAG `s30aa`, `s30ab` (`nag_opt_bsm_price`, `nag_opt_bsm_greeks`). *)
  val blackScholes : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `blackScholesGrid spec` evaluates Black-Scholes prices across 1D `Tensor.f64` strike and expiry grids (`[nStrikes, nExpiries]`).

     Raises: `FinanceError.Error` on invalid shapes, non-positive inputs, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30aa` (`nag_opt_bsm_price` vectorized strike-maturity grid). *)
  val blackScholesGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    rate : real,
    divYield : real,
    vol : real
  } -> Tensor.f64

  (* `heston spec` computes Heston stochastic-volatility European price and analytical Greeks via Little-Trap Fourier integration.

     Raises: `FinanceError.Error` on invalid parameters or non-convergence.

     Equivalents: NAG `s30na`, `s30nb` (`nag_opt_heston_price`, `nag_opt_heston_greeks`). *)
  val heston : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : heston_params
  } -> greeks

  (* `mertonJump spec` evaluates the Merton (1976) jump-diffusion European price and Greeks via truncated Poisson series.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ja`, `s30jb` (`nag_opt_jumpdiff_price`, `nag_opt_jumpdiff_greeks`). *)
  val mertonJump : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : merton_jump_params
  } -> greeks

  (* ---- Path-Dependent, Exotic & American Approximations (`s30ba`..`s30sc`) ---- *)

  (* `barrier spec` computes closed-form Reiner-Rubinstein single-barrier option price and Greeks with optional cash rebate.

     Raises: `FinanceError.Error` on invalid spot, strike, barrier, or volatility.

     Equivalents: NAG `s30fa`, `s30fb` (`nag_opt_barrier_price`, `nag_opt_barrier_greeks`). *)
  val barrier : {
    kind : Instrument.call_put,
    barrierKind : barrier_kind,
    spot : real,
    strike : real,
    barrierLevel : real,
    rebate : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `asianGeometric spec` computes exact continuous geometric-average Asian option price and Greeks (Kemna-Vorst).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sa`, `s30sb` (`nag_opt_asian_geom_price`). *)
  val asianGeometric : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `asianArithmetic spec` computes analytical Turnbull-Wakeman / Levy / Curran arithmetic-average Asian option price.

     Raises: `FinanceError.Error` on invalid parameters. *)
  val asianArithmetic : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `lookback spec` computes closed-form Conze-Viswanathan floating- or fixed-strike lookback option price and Greeks.

     Raises: `FinanceError.Error` on invalid spot, extremum, strike, or volatility.

     Equivalents: NAG `s30ba`, `s30bb` (`nag_opt_lookback_fl_price`, `nag_opt_lookback_fx_price`). *)
  val lookback : {
    kind : Instrument.call_put,
    lookbackKind : lookback_kind,
    spot : real,
    strike : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `digital spec` computes exact cash-or-nothing or asset-or-nothing European binary option price and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ca`, `s30cb` (`nag_opt_binary_cash_price`, `nag_opt_binary_asset_price`). *)
  val digital : {
    kind : Instrument.call_put,
    digitalKind : digital_kind,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `americanBjerksundStensland spec` computes the Bjerksund-Stensland (2002) closed-form American option approximation and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qc`, `s30qd` (`nag_opt_amer_bs_price`, `nag_opt_amer_bs_greeks`). *)
  val americanBjerksundStensland : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `impliedVolNormal spec` inverts the Bachelier normal model to recover exact normal implied volatility (supporting negative strikes/forwards).

     Raises: `FinanceError.Error` if `targetPrice` violates no-arbitrage bounds.

     Equivalents: Jaeckel (2017) `Let's Be Rational` normal IV; NAG `S30` normal vol inversion. *)
  val impliedVolNormal : {
    kind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    expiry : real,
    targetPrice : real
  } -> real
end
```

---

## Outcome

Completed on 2026-12-30 across all eleven pillars (**P0** through **P10**):

- **All 51 FL / 50 CL NAG Mark 31.1 Chapters Accounted For:** `44 InScopeMath`
  + `2 MappedExisting` (`M01`, `X05`) + `5 ExcludedPlatform` (`A00`, `P01`,
  `X04`, `X06`, `X07`), verified mechanically by `Nag.chapters` and
  `nagconf --only ledger` against `tests/external/nag/golden/chapters_mark31_1.tsv`.
- **New Pure-SML Libraries Shipped (17 libraries total):**
  - Core numerical libraries (`Area: Numerical computing and statistics`,
    strict `<Lib>Error` + `<Lib>Limits`, zero `lib/io` in core):
    `lib/math/interp`, `lib/math/diffeq`, `lib/math/pde`, `lib/math/opt`,
    `lib/math/opt/io` (isolated file/Gzip I/O boundary), and shared
    `lib/stats/multivar` (deduplicating `lib/stats` and `lib/ml`).
  - Per-vendor-isolated NAG compatibility facades (`Area: Mathematics`, zero
    algorithmic code, zero `compat/pari*`/`compat/magma*` dependencies):
    `lib/compat/nag/{base,core,linalg,sparsefft,interp,diffeq,pde,opt,stats,finance}`
    unified under `lib/compat/nag` (`Nag`, exposing 48 chapter sub-structures
    and 52 short + 52 descriptive long flagship aliases).
- **In-Place Domain Library Extensions & Refactors:**
  - `lib/collections/Rank` (`M01`, Tier-A Standard Basis portable);
  - `lib/random/{RandomEngine,Qmc}` (`G05`: 7 pure immutable PRNG engines +
    1,111-dim Joe-Kuo Sobol/Halton/Faure/Niederreiter/Owen/LHS; `lib/ml/MlHpo`
    migrated to `Qmc` with `skip = 0` preserving `(t, m, s)`-net balance);
  - `lib/math/float` (`FloatConst`, `DotAcc`, `Complex`, `Special` 135 functions
    covering `S01`-`S22`, `PolyRoots`, `RootFind`, `Series`, `NumDiff`,
    `Integrate` QUADPACK/Genz-Malik/Smolyak/QMC, unboxed `RealVector.vector`
    unification across `Optimize`/`Spline`/`Ode` + 52 call sites, zero `tensor`);
  - `lib/math/realinf/SpecialBall` (certified arbitrary-precision Mathieu
    functions); `lib/stats/core/Dist` deduplicated onto `Special`;
  - `lib/tensor` (`Blas` banded/packed/`F16`, `Lapack` RFP/GSVD/GQR/GRQ/GGLSE/
    GGGLM/SBEV/STEVR/SYEVR/TRSEN/TGSEN/TRSNA/QEP/PEP/`funm`/Frechet/CARE/DARE +
    `packedBkFactor2D` zero-diagonal TPS regression fix, `RandLinAlg` `F10`,
    `TensorOptimize` unified on `TensorError.Error`);
  - `lib/sparse` (`SparsePrecond` Schwarz, `SparseKrylovRev`, `SparseEigen`
    FEAST/QEP/PEP/rev-comm Arnoldi) and `lib/fft` (`Fgt` + `Wavelet` 3D DWT,
    2D packets, MODWT, Sweldens lifting);
  - `lib/geom2d` (`Geom2dError`, `Geom2dFemMesh` CDT/Ruppert/Advancing-Front/
    smoothing/metric adaptation/P1-P2 CSR) and `lib/mesh` (`MeshError.Error`
    alias, `MeshTetQuality`);
  - `lib/stats` (`StatsMvProb`, `StatsRobust`, `Doe`, `StatsSim`, `StatsSmooth`,
    `Contingency`, `Changepoint`, `StatsFormula`, `StateSpace` EKF/UKF/PF,
    `TimeSeries` VARMA/GARCH/inhomogeneous-EMA) and `lib/finance/OptionPricing`
    (all 34 `S30` models/grids + Jaeckel implied volatility).
- **Standalone Examples, Bombs, Benchmarks, REPL & Goldens:**
  - Six standalone `RuneOnly` examples registered in `ExampleProjects.projects`:
    `examples/math/{chemical_dae_pde,fem_mesh_poisson,portfolio_conic_opt,scattered_surface_fit,time_series_changepoints,exotic_options_desk}.{build,sml}`;
  - 16 MiB fixed-heap bomb suite `tests/runner/nag-bomb-bound.sml` (`lib/math/@nag-bomb-bound`):
    **10/10 bomb classes (100 adversarial sub-checks) PASS** under
    `--heap-size 16777216 --heap-limit 16777216` with zero OOMs;
  - Deterministic `-O2 --count` benchmark suite `tests/lib/math/nag_bench.sml`
    (`lib/math/nag-bench`): **11/11 workloads PASS** in 0.93s inside 16 MiB
    (`161,579,000` instructions, `99,408,064` bytes, `3,120,947` objects);
  - Seven committed offline published golden suites under
    `tests/external/nag/golden/` (`chapters_mark31_1.tsv`, `dlmf_special.tsv`,
    `nist_strd.tsv`, `mgh_hs_opt.tsv`, `hairer_wanner_ode.tsv`,
    `haug_s30_options.tsv`, `joe_kuo_sobol.tsv`);
  - REPL transcript `tests/repl/library_nag.{in,expected}`.
- **Verification Summary:**
  - `make -j 1 JOBS=1 plans`: PASS.
  - `make -j 2 JOBS=2 docs` & `make -j 2 JOBS=2 check-docs`: PASS (`basis-check: OK`,
    `lint-docs: OK`, 62 overview files written, all generated docs up to date,
    `docs-consistency: PASS 13 of 13`, `docs-compat-isolation: OK (319 build files)`).
  - `bin/rune-test run -j 4 --tier test-lib` across all 31 new/modified NAG
    components: **345 of 345 PASS** (including all 6 new examples,
    `lib/math/@nag-bomb-bound`, `lib/math/nag-bench`, and all 11 `compat/nag*`
    slices).
  - `bin/rune-test run -j 4 --tier test-doc`: **PASS 44 of 44**.
  - `bin/rune-test run -j 2 repl/default`: **PASS 6 of 6** (including `library_nag`).
  - `bin/rune-external nagconf --oracle-check`: **PASS 519/519 (0 fail, 0 skipped)**
    across all 5 live/offline oracle tiers (Python 3.12 `NumPy`/`SciPy`/`mpmath`/
    `PyWavelets`/`scikit-learn`, R 4.3.3, PARI/GP 2.15.4 + Rune `RealBall`/
    `ComplexBall`/`SpecialBall`, Self-Verifiers, and Tier 5 golden fixtures).
  - `bin/rune-external nagconf --no-oracle`: **PASS 362/362 (0 fail, 0 skipped)**.
  - `bin/rune-external pariconf --no-oracle`: **PASS 20/20**;
    `bin/rune-external magmaconf --no-oracle`: **PASS 25/25**.
  - Local MLton / Poly/ML host compiler builds (`make check-hosts`) skipped on
    workstation per user instruction (handled by CI).
