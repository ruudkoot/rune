# Floating-point numerical mathematics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML floating-point numerical analysis, special mathematical
functions, adaptive numerical integration, dense and sparse linear algebra,
nonlinear optimization, piecewise cubic and monotone splines, and adaptive stiff
and non-stiff ODE solvers.

Provides `Complex` for overflow-safe complex arithmetic, principal elementary
functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta; `Special`
for Cody `erf`/`erfc`/`erfcx`, `logNdtr`, `erfinv`, `gamma`/`lgamma`/`digamma`/
`trigamma`/`polygamma`/`beta`/`lbeta`, regularized incomplete gamma and beta
functions, Owen's `T`, Bessel `J0`/`J1`/`Jn` and modified Bessel `I`/`Ie`/`K`/
`Ke`, `sinc`/`sincPi`, and overflow-safe `expm1`/`log1p`/`log1mexp`/`log1pexp`/
`logit`/`expit`/`hypot`; `Integrate` for adaptive 21-point Gauss-Kronrod
QUADPACK `QAGS`/`QAGI` quadrature with Wynn epsilon extrapolation and
Golub-Welsch `gaussLegendre`/`gaussHermite`/`gaussLaguerre` rules; `LinAlg` for
dense real linear algebra backed by unboxed `Tensor.f64` (`lib/tensor`) with
partial-pivot LU, SPD Cholesky, Householder QR least squares, exact 2x2 and 3x3
SVD, general symmetric eigendecomposition, PSD lower factorization, Thomas
tridiagonal solving, and zero-copy `toTensor`/`fromTensor` interop; `SparseLinAlg`
for CSR sparse matrices, SpMV, RCM ordering, preconditioned Conjugate Gradient,
sparse LDL^T solving and reusable `spd_factor` (`factorSparseSpd`, `solveFactor`,
`solveFactorMat`, `logDetFactor`), Lanczos eigensolvers, and power iteration;
`Optimize` for safeguarded Brent root finding, L-BFGS, L-BFGS-B, OWL-QN,
nonlinear conjugate gradient, Levenberg-Marquardt nonlinear least squares, and
Nelder-Mead simplex optimization; `Spline` for natural, clamped, and not-a-knot
cubic splines, monotone Fritsch-Carlson PCHIP, and Akima interpolation; and `Ode`
for FSAL Dormand-Prince `RK45` with Shampine 4th-order dense output and stiff
`Rosenbrock23Stiff` (`ode23s`).

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
