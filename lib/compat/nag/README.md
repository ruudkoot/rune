# NAG Mark 31.1 Compatibility Facade

<!-- Area: Mathematics -->

Unified NAG Mark 31.1 compatibility facade (`lib/compat/nag`) exposing the
`Nag` top-level structure (`NAG`), the mechanical 51-chapter Mark 31.1 coverage
ledger, all 48 chapter sub-structures across the ten domain-scoped slices, and
flagship short-name and long-name convenience aliases.

## Isolation Boundary

`lib/compat/nag` is a strictly isolated vendor compatibility facade. It never
imports `compat/pari*` or `compat/magma*`, and zero libraries under `lib/`
outside `lib/compat/nag*` may depend on `lib/compat/nag*`. Every chapter
sub-structure and convenience alias in `Nag` is a pure re-export over the ten
vertical slices under `lib/compat/nag/*`, with zero mathematical algorithms
implemented in the compatibility layer.

## Ten Chapter-Scoped Slices

- **`compat/nag/base`:** `NagA02`, `NagM01`, `NagX01`, `NagX02`, `NagX03`,
  `NagX05` (complex arithmetic, sorting/ranking, mathematical and machine
  constants, extended-precision inner products, and date/time utilities).
- **`compat/nag/core`:** `NagC02`, `NagC05`, `NagC06Series`, `NagD01`,
  `NagD04`, `NagS` (polynomial and transcendental roots, series acceleration
  and inverse Laplace, quadrature, numerical differentiation, and special
  functions `S01`-`S22`).
- **`compat/nag/linalg`:** `NagF01`, `NagF02`, `NagF03`, `NagF04`, `NagF05`,
  `NagF06`, `NagF07`, `NagF08`, `NagF10`, `NagF16` (dense matrix functions,
  eigenproblems, determinants, linear equations, orthogonalization, BLAS,
  LAPACK, randomized numerical linear algebra, and extended BLAS).
- **`compat/nag/sparsefft`:** `NagC06`, `NagC09`, `NagF11`, `NagF12` (FFT and
  Fast Gauss Transform, 1D/2D/3D wavelets, large-scale sparse linear systems,
  and large-scale sparse eigenproblems including FEAST).
- **`compat/nag/interp`:** `NagE01`, `NagE02` (1D/2D/nD gridded and scattered
  interpolation, FITPACK B-spline curves and surfaces, Chebyshev series,
  minimax Remez, and Pade/AAA rational approximation).
- **`compat/nag/diffeq`:** `NagD02`, `NagD05` (explicit/stiff ODE IVPs, DAEs,
  BVPs, Sturm-Liouville eigenproblems, and Fredholm/Volterra/Abel integral
  equations).
- **`compat/nag/pde`:** `NagD03`, `NagD06` (1D/2D MOL parabolic and hyperbolic
  PDEs, 2D/3D elliptic solvers, 2D FEM, Black-Scholes PDE, and 2D quality
  meshing).
- **`compat/nag/opt`:** `NagE04`, `NagE05`, `NagH` (NOMS optimization handle
  suite for LP/QP/QCQP/SOCP/SDP/NLP/NLLS/DFO, global optimization, and
  operations research including MILP/MINLP/transportation/TSP/best-subset).
- **`compat/nag/stats`:** `NagG01`, `NagG02`, `NagG03`, `NagG04`, `NagG05`,
  `NagG07`, `NagG08`, `NagG10`, `NagG11`, `NagG12`, `NagG13`, `NagG22`
  (distributions, correlation and regression, multivariate methods, ANOVA and
  DoE, PRNG/QMC/processes, univariate/nonparametric/smoothing/contingency/
  survival analysis, time series/state space/changepoints, and Wilkinson
  formulas).
- **`compat/nag/finance`:** `NagS30` (Black-Scholes-Merton, Heston, jump-
  diffusion, barrier, Asian, lookback, American, exotic options, analytical
  Greeks, and implied volatility).

## 51-Chapter Mark 31.1 Ledger

All 51 NAG Mark 31.1 Fortran Library chapters (50 C Library chapters, since
`P01` is FL-only) are accounted for mechanically in `Nag.chapters`:

- **44 `InScopeMath` chapters:** `A02`, `C02`, `C05`, `C06`, `C09`,
  `D01`-`D06`, `E01`, `E02`, `E04`, `E05`, `F01`-`F08`, `F10`, `F11`, `F12`,
  `F16`, `G01`-`G05`, `G07`, `G08`, `G10`-`G13`, `G22`, `H`, `S` (covering
  `S01`-`S22` and `S30`), and `X01`-`X03`.
- **2 `MappedExisting` chapters:** `M01` (sorting and searching mapped to
  `collections` and `tensor`) and `X05` (date and time mapped to `calendar`
  and the Standard Basis Library).
- **5 `ExcludedPlatform` chapters:** `A00` (commercial license identification),
  `P01` (Fortran `ifail` error trapping), `X04` (Fortran/C file unit I/O),
  `X06` (OpenMP thread-count controls), and `X07` (hardware IEEE sticky
  exception flags).
