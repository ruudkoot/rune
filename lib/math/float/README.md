# Floating-point numerical mathematics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML floating-point numerical analysis, special mathematical
functions, dense linear algebra, nonlinear optimization, piecewise cubic and
monotone splines, and adaptive stiff and non-stiff ODE solvers.

Provides `Complex` for overflow-safe complex arithmetic, principal elementary
functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta; `Special`
for Cody `erf`/`erfc`, `erfinv`, `gamma`/`lgamma`/`digamma`/`beta`/`lbeta`,
regularized incomplete gamma and beta functions, Bessel `J0`/`J1`/`Jn`, `sinc`,
and normalized `sincPi`; `LinAlg` for partial-pivot LU, SPD Cholesky, Householder
QR least squares, exact 2x2 SVD, and Jacobi symmetric 3x3 eigendecomposition;
`Optimize` for safeguarded Brent root finding, Levenberg-Marquardt nonlinear
least squares, and Nelder-Mead simplex optimization; `Spline` for natural,
clamped, and not-a-knot cubic splines, monotone Fritsch-Carlson PCHIP, and Akima
interpolation; and `Ode` for FSAL Dormand-Prince `RK45` with Shampine 4th-order
dense output and stiff `Rosenbrock23Stiff` (`ode23s`).

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
