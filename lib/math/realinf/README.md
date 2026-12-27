# Arbitrary-precision real and complex numbers

<!-- Area: Mathematics -->

Pure Standard ML arbitrary-precision dyadic floating-point (`BigFloat`),
rigorous midpoint-radius ball arithmetic (`Mag`, `RealBall`, `ComplexBall`),
high-precision constants, elementary and special functions (including Jacobi
theta and Weierstrass elliptic functions), truncated power series
(`BallSeries`), arbitrary-precision linear algebra (`BallLinAlg`), certified
numerical calculus (`BallCalc`), numerical integration, summation, and
extrapolation (`BallAnalysis`), analytic functional-equation L-series
(`LSeries`), demand-driven exact real and complex numbers (`RealInf`,
`ComplexInf`), and REPL pretty-printing (`RealInfRepl`).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf`,
`lib/rational`, `lib/collections`, `lib/math/algebra`, `lib/pretty`, and
`lib/pretty/repl`, with zero C FFI (`_prim`) and zero graphics dependencies.
Compiled, documented, and executed exclusively with `rune` and `runevm` per
`docs/plans/lib/realinf.md` `D13`.

## Modules

- `Mag` (`MAG`): Fast $O(1)$ unsigned 30-bit-significand + arbitrary-exponent
  error bounds rounded strictly upward, plus `*Lower` downward bounds.
- `BigFloat` (`BIG_FLOAT`): Canonical odd-mantissa arbitrary-precision dyadic
  floats with all five IEEE-754 rounding modes, Newton `isqrt`, `fma`, and
  lossless `Rational`/`Real`/decimal/hexadecimal codecs.
- `RealBall` (`REAL_BALL`): Arb-style midpoint-radius real intervals with
  three-valued certified comparisons (`tri`) and scoped `refine` loops.
- `ComplexBall` (`COMPLEX_BALL`): Rectangular complex ball arithmetic with
  Gauss 3-multiply product and overflow-safe `divide`/`abs`/`sqrt`.
- `RealConst` (`REAL_CONST`): Monotonically cached constants (`pi`, `tau`,
  `halfPi`, `e`, `ln2`, `ln10`, `eulerGamma`, `catalan`, `apery`,
  `goldenRatio`, `sqrt2`, `sqrtPi`, `lnPi`, `glaisher`, `khinchin`).
- `RealElem` (`REAL_ELEM`): Real exponential, logarithmic, power, AGM,
  trigonometric, inverse trigonometric, and hyperbolic functions.
- `ComplexElem` (`COMPLEX_ELEM`): Complex elementary functions following
  NIST DLMF / Kahan (1987) principal branch cuts with cut-crossing widening.
- `BallSeries` (`BALL_SERIES`): Truncated power series and automatic
  differentiation jets over `RealBall` and `ComplexBall`.
- `SpecialBall` (`SPECIAL_BALL`): Bernoulli numbers, Gamma/Beta/incomplete
  functions, `erf`/`Fresnel`/`Ei`/`Si`/`Ci`, Riemann/Hurwitz zeta,
  polylogarithms, Bessel/Airy, orthogonal polynomials, hypergeometric functions,
  elliptic integrals, Jacobi theta, Weierstrass elliptic functions, and
  Lambert `W`.
- `BallLinAlg` (`BALL_LINALG`): Certified dense real/complex linear algebra,
  Cholesky, Jacobi eigendecomposition, QR/Householder, eigenvalues, and L2/Lp norms.
- `BallCalc` (`BALL_CALC`): Certified adaptive Gauss-Legendre and tanh-sinh
  quadrature, Euler-Maclaurin summation, interval Newton / Krawczyk roots, and
  exact polynomial root isolation.
- `BallAnalysis` (`BALL_ANALYSIS`): Double-exponential quadrature (`intNum`),
  oscillatory and Romberg integration, Cauchy contours, CVZ/van Wijngaarden/
  Euler-Maclaurin/Abel-Plana/Lagrange/Monien/Sidi/rational summation, prime
  Euler sums and products, Zagier limit/asymptotic extrapolation, numerical
  derivatives, Brent root finding, QD continued fractions, and Laurent series.
- `LSeries` (`L_SERIES`): Analytic Dokchitser / Cohen-Molin functional-equation
  L-series evaluator, Hardy `Z`-function, critical-line zero isolation,
  central vanishing order, functional-equation verification, root-number/residue
  recovery, theta series, and algebraic combinators.
- `RealInf` (`REAL_INF`): Demand-driven exact computable reals with a
  `Rational.t` fast-path, budgeted comparisons, and always-terminating
  formatting.
- `ComplexInf` (`COMPLEX_INF`): Demand-driven exact computable complexes with
  a Gaussian-rational fast-path and CAS lifting constructors.
- `RealInfRepl` (`REAL_INF_REPL`): Automatic `Compiler.addPrettyPrinter`
  registrations and REPL display formatting controls.

## Quick start

    (* Load via `rune --library rational --library collections --library math/algebra --library pretty --library pretty/repl --library math/realinf` or `:load math/realinf` in `rune-repl`. *)
    val b = BigFloat.sqrt (128, BigFloat.ToNearestEven, BigFloat.fromInt 2)
    val s = BigFloat.toDecimalString (20, BigFloat.ToNearestEven, b)
