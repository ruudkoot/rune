# Numerical mathematics and statistics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML numerical analysis, special mathematical functions, dense
linear algebra, piecewise cubic and monotone splines, adaptive stiff and
non-stiff ODE solvers, continuous probability distributions, and R-compatible
statistical computing.

Provides `Complex` for overflow-safe complex arithmetic, principal elementary
functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta; `Special`
for Cody `erf`/`erfc`, `erfinv`, `gamma`/`lgamma`/`digamma`/`beta`/`lbeta`,
regularized incomplete gamma and beta functions, Bessel `J0`/`J1`/`Jn`, `sinc`, and
normalized `sincPi`; `LinAlg` for dense real linear algebra backed by unboxed `Tensor.f64`
(`lib/tensor`) with partial-pivot LU, SPD Cholesky, Householder QR least
squares, exact 2x2 SVD, general symmetric eigendecomposition, PSD lower
factorization, Thomas tridiagonal solving, and zero-copy `toTensor`/`fromTensor`
interop;
`SparseLinAlg` for CSR sparse matrices, SpMV, RCM ordering, preconditioned
Conjugate Gradient, sparse LDL^T solving, Lanczos eigensolvers, and power
iteration;
`Spline` for natural, clamped, and not-a-knot cubic splines, monotone
Fritsch-Carlson PCHIP, and Akima interpolation; `Ode` for FSAL Dormand-Prince
`RK45` with Shampine 4th-order dense output and stiff `Rosenbrock23Stiff`
(`ode23s`); `Dist` for 10 continuous probability distribution families; and
`Stats` for Welford descriptive summaries, Hyndman-Fan `R1`..`R9` quantiles,
Tukey notched boxplots, histograms, 1D/2D KDE with Silverman, Scott, and
Sheather-Jones bandwidths, ECDF with 95% DKW bands, Q-Q plots, centered QR
OLS/polynomial regression with 95% CI/PI bands, and Cleveland `LOESS`.

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
