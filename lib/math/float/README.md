# Floating-point numerical mathematics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML floating-point numerical analysis, special mathematical
functions, adaptive numerical integration, nonlinear optimization, piecewise
cubic/monotone splines and regression bases, and adaptive stiff and non-stiff
ODE solvers with zero `lib/tensor` dependency, unified on `MathError.Error`.

Provides `Complex` for overflow-safe complex arithmetic, principal elementary
functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta; `Special`
for Cody `erf`/`erfc`/`erfcx`, `logNdtr`, `erfinv`, `gamma`/`lgamma`/`clgamma`/
`digamma`/`trigamma`/`polygamma`/`beta`/`lbeta`, regularized incomplete gamma
and beta functions, Owen's `T`, Bessel `J0`/`J1`/`Jn` and modified Bessel
`I`/`Ie`/`K`/`Ke`, `sinc`/`sincPi`, and overflow-safe `expm1`/`log1p`/
`log1mexp`/`log1pexp`/`logit`/`expit`/`hypot`; `Integrate` for adaptive
21-point Gauss-Kronrod QUADPACK `QAGS`/`QAGI` quadrature with Wynn epsilon
extrapolation and pure-SML symmetric tridiagonal Golub-Welsch
`gaussLegendre`/`gaussHermite`/`gaussLaguerre` rules; `Optimize` for
safeguarded Brent root finding and bounded 1D minimization (`brentMin`),
Levenberg-Marquardt nonlinear least squares, Nelder-Mead simplex search,
L-BFGS, L-BFGS-B, OWL-QN, and nonlinear conjugate gradients over `real vector`
(while `Tensor.f64` variants reside in `lib/tensor`'s `TensorOptimize`);
`Spline` for natural, clamped, and not-a-knot cubic splines, monotone
Fritsch-Carlson PCHIP, Akima interpolation, and Cox-de Boor B-spline / natural
cubic regression bases; and `Ode` for FSAL Dormand-Prince `RK45` with Shampine
4th-order dense output and stiff `Rosenbrock23Stiff` (`ode23s`).

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
