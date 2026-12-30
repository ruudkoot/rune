# Floating-point numerical mathematics

Pure Standard ML floating-point numerical analysis, IEEE-754 constants,
compensated and exact-rounding inner products, special mathematical functions,
polynomial and transcendental root finding, series acceleration and inverse
Laplace transforms, numerical differentiation, 1D and multidimensional
quadrature, nonlinear optimization, piecewise cubic/monotone splines and
regression bases, and adaptive stiff and non-stiff ODE solvers with zero
`lib/tensor` dependency, unified on `MathError.Error`.

Provides [`FloatConst`](str/FloatConst.md) for IEEE-754 binary64 mathematical and machine-precision
constants and `ulp`; [`DotAcc`](str/DotAcc.md) for Ogita-Rump-Oishi compensated `sum2`/`sumK`/
`dot2`/`dotAdd2`/`dotK`/`complexSum2`/`complexDot2`/`complexDotConj2` and
Shewchuk exact-rounding `sumExact`/`dotExact`/`complexDotExact`; [`Complex`](str/Complex.md) for
overflow-safe complex arithmetic, `expm1`/`log1p`/`hypot`, principal elementary
functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta; [`Special`](str/Special.md)
for full NAG `S01`\-`S22` parity including Cody `erf`/`erfc`/`erfcx`, `erfinv`,
`erfcinv`, `erfi`, Dawson's integral, complex Faddeeva `faddeeva`, `logNdtr`,
Owen's `T`, real/complex Lambert `W`, `gamma`/`lgamma`/`clgamma`/`digamma`/
`trigamma`/`polygamma`/`beta`/`lbeta`, regularized incomplete gamma and beta
functions and their inverses, exponential/logarithmic/trigonometric/hyperbolic
and Fresnel integrals, real/complex/scaled Airy, Bessel `J`/`Y`/`I`/`K`,
Hankel `H1`/`H2`, spherical Bessel, Bessel zeros, Kelvin and Struve functions,
Carlson and Legendre elliptic integrals, Jacobian elliptic `sn`/`cn`/`dn`,
Kummer `1F1`, Tricomi `U`, real/complex Gauss `2F1`, Mathieu characteristic
values and periodic/radial functions, orthogonal polynomials, spherical
harmonics, Riemann/Hurwitz zeta, dilogarithm, and overflow-safe elementary
utilities; [`PolyRoots`](str/PolyRoots.md) for overflow-safe quadratic/cubic/quartic solvers and
general-degree real and complex polynomial zero finders with backward-error
certificates; [`RootFind`](str/RootFind.md) for 1D bracketing, Brent, TOMS 748, safeguarded Newton
and Halley, and dense multivariate Powell hybrid (`hybrd`/`hybrj`), damped
Newton, Good/Bad Broyden, and Type-I/II Anderson acceleration over
`RealVector.vector`; [`Series`](str/Series.md) for Wynn epsilon, Levin `u`/`t`/`d`, Euler
alternating acceleration, Clenshaw Chebyshev summation, and Talbot, Crump, and
Weeks numerical inverse Laplace transforms; [`NumDiff`](str/NumDiff.md) for Lyness-Moler /
Neville high-order 1D derivatives up to order 14, Richardson 1D/gradient/
Jacobian/Hessian differentiation, complex-step derivatives, and uniform or
non-uniform Savitzky-Golay weights and filters; [`Integrate`](str/Integrate.md) for 1D QUADPACK
`QAGS`/`QAGI`/`QAGP`/`QAWO`/`QAWF`/`QAWC`/`QAWS`, Golub-Welsch Gaussian,
Clenshaw-Curtis, tanh-sinh, and tabular trapezoidal/Simpson/Gill-Miller rules,
iterated 2D/3D quadrature, Genz-Malik adaptive cubature, Smolyak sparse grids,
and explicit-RNG Monte Carlo / QMC integration; [`Optimize`](str/Optimize.md) for safeguarded
Brent root finding and bounded 1D minimization (`brentMin`),
Levenberg-Marquardt nonlinear least squares, Nelder-Mead simplex search,
L-BFGS, L-BFGS-B, OWL-QN, and nonlinear conjugate gradients over unboxed
`RealVector.vector` (while `Tensor.f64` variants reside in `lib/tensor`'s
`TensorOptimize`); [`Spline`](str/Spline.md) for natural, clamped, not-a-knot, and periodic
cubic splines, monotone Fritsch-Carlson PCHIP, Akima interpolation, exact
definite integration, and Cox-de Boor B-spline / natural cubic regression
bases over `RealVector.vector`; and [`Ode`](str/Ode.md) for FSAL Dormand-Prince `RK45` with
Shampine 4th-order dense output and stiff `Rosenbrock23Stiff` (`ode23s`) over
`RealVector.vector`.

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`COMPLEX`](sig/COMPLEX.md) | Overflow-safe complex arithmetic, principal elementary functions, Lanczos complex Gamma, and Borwein complex Riemann Zeta. |
| [`DOT_ACC`](sig/DOT_ACC.md) | Compensated and exact-rounding extended-precision summation and inner products. |
| [`FLOAT_CONST`](sig/FLOAT_CONST.md) | Mathematical constants and IEEE-754 binary64 machine-precision inquiries. |
| [`INTEGRATE`](sig/INTEGRATE.md) | 1D QUADPACK adaptive quadrature, Gaussian/Clenshaw-Curtis/tanh-sinh and tabular rules, iterated 2D/3D quadrature, Genz-Malik cubature, Smolyak sparse grids, and Monte Carlo / QMC integration. |
| [`NUM_DIFF`](sig/NUM_DIFF.md) | High-order 1D numerical differentiation, multivariate Richardson derivatives, complex-step differentiation, and Savitzky-Golay polynomial filters. |
| [`ODE`](sig/ODE.md) | Adaptive initial-value ODE solvers over unboxed `RealVector.vector`: FSAL Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23. |
| [`OPTIMIZE`](sig/OPTIMIZE.md) | 1D root-finding, bounded 1D minimization, and multivariate nonlinear optimization. |
| [`POLY_ROOTS`](sig/POLY_ROOTS.md) | Real and complex polynomial zero finders and overflow-safe low-degree solvers. |
| [`ROOT_FIND`](sig/ROOT_FIND.md) | Scalar root-finding and dense multivariate nonlinear system solvers. |
| [`SERIES`](sig/SERIES.md) | Series convergence acceleration, Chebyshev summation, and inverse Laplace transforms. |
| [`SPECIAL`](sig/SPECIAL.md) | Special mathematical functions: NAG Mark 31.1 `S01`\-`S22` parity on IEEE-754 binary64 reals and [`Complex.t`](sig/COMPLEX.md#type-t). |
| [`SPLINE`](sig/SPLINE.md) | Piecewise cubic interpolants and Cox-de Boor B-spline / natural cubic regression bases. |

---

<sub>Generated by runedoc; do not edit.</sub>
