# Arbitrary-precision real and complex numbers

Pure Standard ML arbitrary-precision dyadic floating-point ([`BigFloat`](str/BigFloat.md)),
rigorous midpoint-radius ball arithmetic ([`Mag`](str/Mag.md), [`RealBall`](str/RealBall.md), [`ComplexBall`](str/ComplexBall.md)),
high-precision constants, elementary and special functions (including Jacobi
theta and Weierstrass elliptic functions), truncated power series
([`BallSeries`](str/BallSeries.md)), arbitrary-precision linear algebra with LLL and PSLQ
([`BallLinAlg`](str/BallLinAlg.md)), certified numerical calculus ([`BallCalc`](str/BallCalc.md)), demand-driven exact
real and complex numbers ([`RealInf`](str/RealInf.md), [`ComplexInf`](str/ComplexInf.md)), and REPL pretty-printing
([`RealInfRepl`](str/RealInfRepl.md)).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf` and
`lib/rational`, with zero C FFI (`_prim`) and zero graphics dependencies.
Compiled, documented, and executed exclusively with `rune` and `runevm` per
`docs/plans/lib/realinf.md` `D13`.

\#\# Modules

- [`Mag`](str/Mag.md) ([`MAG`](sig/MAG.md)): Fast \$O(1)\$ unsigned 30-bit-significand + arbitrary-exponent
  error bounds rounded strictly upward, plus `*Lower` downward bounds.
- [`BigFloat`](str/BigFloat.md) ([`BIG_FLOAT`](sig/BIG_FLOAT.md)): Canonical odd-mantissa arbitrary-precision dyadic
  floats with all five IEEE-754 rounding modes, Newton `isqrt`, `fma`, and
  lossless `Rational`/`Real`/decimal/hexadecimal codecs.
- [`RealBall`](str/RealBall.md) ([`REAL_BALL`](sig/REAL_BALL.md)): Arb-style midpoint-radius real intervals with
  three-valued certified comparisons (`tri`) and scoped `refine` loops.
- [`ComplexBall`](str/ComplexBall.md) ([`COMPLEX_BALL`](sig/COMPLEX_BALL.md)): Rectangular complex ball arithmetic with
  Gauss 3-multiply product and overflow-safe [`divide`](sig/REAL_INF.md#val-op-slash)/`abs`/`sqrt`.
- [`RealConst`](str/RealConst.md) ([`REAL_CONST`](sig/REAL_CONST.md)): Monotonically cached constants (`pi`, `tau`,
  `halfPi`, `e`, `ln2`, `ln10`, `eulerGamma`, `catalan`, `apery`,
  `goldenRatio`, `sqrt2`, `sqrtPi`, `lnPi`, `glaisher`, `khinchin`).
- [`RealElem`](str/RealElem.md) ([`REAL_ELEM`](sig/REAL_ELEM.md)): Real exponential, logarithmic, power, AGM,
  trigonometric, inverse trigonometric, and hyperbolic functions.
- [`ComplexElem`](str/ComplexElem.md) ([`COMPLEX_ELEM`](sig/COMPLEX_ELEM.md)): Complex elementary functions following
  NIST DLMF / Kahan (1987) principal branch cuts with cut-crossing widening.
- [`BallSeries`](str/BallSeries.md) ([`BALL_SERIES`](sig/BALL_SERIES.md)): Truncated power series and automatic
  differentiation jets over [`RealBall`](str/RealBall.md) and [`ComplexBall`](str/ComplexBall.md).
- [`SpecialBall`](str/SpecialBall.md) ([`SPECIAL_BALL`](sig/SPECIAL_BALL.md)): Bernoulli numbers, Gamma/Beta/incomplete
  functions, `erf`/`Fresnel`/`Ei`/`Si`/`Ci`, Riemann/Hurwitz zeta,
  polylogarithms, Bessel/Airy, orthogonal polynomials, hypergeometric functions,
  elliptic integrals, Jacobi theta, Weierstrass elliptic functions, and
  Lambert `W`.
- [`BallLinAlg`](str/BallLinAlg.md) ([`BALL_LINALG`](sig/BALL_LINALG.md)): Certified dense real/complex linear algebra,
  eigenvalues, arbitrary-precision `lllReduce`, and `pslq`.
- [`BallCalc`](str/BallCalc.md) ([`BALL_CALC`](sig/BALL_CALC.md)): Certified adaptive Gauss-Legendre and tanh-sinh
  quadrature, Euler-Maclaurin summation, interval Newton / Krawczyk roots, and
  exact polynomial root isolation.
- [`RealInf`](str/RealInf.md) ([`REAL_INF`](sig/REAL_INF.md)): Demand-driven exact computable reals with a
  `Rational.t` fast-path, budgeted comparisons, and always-terminating
  formatting.
- [`ComplexInf`](str/ComplexInf.md) ([`COMPLEX_INF`](sig/COMPLEX_INF.md)): Demand-driven exact computable complexes with
  a Gaussian-rational fast-path and CAS lifting constructors.
- [`RealInfRepl`](str/RealInfRepl.md) ([`REAL_INF_REPL`](sig/REAL_INF_REPL.md)): Automatic `Compiler.addPrettyPrinter`
  registrations and REPL display formatting controls.

\#\# Quick start

```sml
(* Load via `rune --library rational --library realinf` or `:load realinf` in `rune-repl`. *)
val b = BigFloat.sqrt (128, BigFloat.ToNearestEven, BigFloat.fromInt 2)
val s = BigFloat.toDecimalString (20, BigFloat.ToNearestEven, b)
```

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [w](index/w.md) [z](index/z.md) [symbols](index/symbols.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`BALL_CALC`](sig/BALL_CALC.md) | Certified arbitrary-precision numerical calculus: adaptive Gauss-Legendre and tanh-sinh quadrature, Euler-Maclaurin summation, interval Newton / Krawczyk root finding, and exact-polynomial root isolation and polishing. |
| [`BALL_LINALG`](sig/BALL_LINALG.md) | Certified arbitrary-precision real and complex dense linear algebra, plus arbitrary-precision LLL lattice reduction and PSLQ integer-relation finding. |
| [`BALL_SERIES`](sig/BALL_SERIES.md) | Truncated power series (automatic differentiation jets) and dense polynomials over [`RealBall.t`](sig/REAL_BALL.md#type-t) and [`ComplexBall.t`](sig/COMPLEX_BALL.md#type-t). |
| [`BIG_FLOAT`](sig/BIG_FLOAT.md) | Canonical arbitrary-precision dyadic floating-point numbers with explicit bit precision and all five IEEE-754 rounding modes. |
| [`COMPLEX_BALL`](sig/COMPLEX_BALL.md) | Rigorous complex rectangular ball arithmetic `re + i * im`, modeled on Fredrik Johansson's Arb (`acb_t`). |
| [`COMPLEX_ELEM`](sig/COMPLEX_ELEM.md) | Rigorous complex elementary functions on [`ComplexBall.t`](sig/COMPLEX_BALL.md#type-t) following NIST DLMF and Kahan (1987) principal branch cuts, with certified branch-cut crossing detection. |
| [`COMPLEX_INF`](sig/COMPLEX_INF.md) | Demand-driven arbitrary-precision exact complex numbers combining an exact Gaussian-rational fast-path, precision-cached Arb [`ComplexBall.t`](sig/COMPLEX_BALL.md#type-t) evaluation, NIST DLMF principal branch cuts, CAS lifting, and REPL formatting. |
| [`MAG`](sig/MAG.md) | Fast unsigned error-radius bounds with 30-bit significand and unbounded exponent, modeled on Arb `mag_t`. |
| [`REAL_BALL`](sig/REAL_BALL.md) | Rigorous real midpoint-radius ball arithmetic `[mid - rad, mid + rad]`, modeled on Fredrik Johansson's Arb (`arb_t`). |
| [`REAL_CONST`](sig/REAL_CONST.md) | High-precision certified mathematical constants computed with asymptotically fast binary splitting and Brent-McMillan algorithms, cached monotonically by precision. |
| [`REAL_ELEM`](sig/REAL_ELEM.md) | Rigorous real elementary functions on [`RealBall.t`](sig/REAL_BALL.md#type-t) using range reduction, Paterson-Stockmeyer rectangular splitting, binary splitting, and AGM. |
| [`REAL_INF`](sig/REAL_INF.md) | Demand-driven arbitrary-precision exact real numbers combining an exact `Rational.t` fast-path, precision-cached Arb ball evaluation, CAS lifting constructors, always-terminating formatters, and REPL display settings. |
| [`REAL_INF_REPL`](sig/REAL_INF_REPL.md) | REPL display precision controls and `Compiler.addPrettyPrinter` hooks for [`BigFloat.t`](sig/BIG_FLOAT.md#type-t), [`RealBall.t`](sig/REAL_BALL.md#type-t), [`ComplexBall.t`](sig/COMPLEX_BALL.md#type-t), [`RealInf.t`](sig/REAL_INF.md#type-t), and [`ComplexInf.t`](sig/COMPLEX_INF.md#type-t). |
| [`SPECIAL_BALL`](sig/SPECIAL_BALL.md) | Rigorous real and complex special mathematical functions on [`RealBall.t`](sig/REAL_BALL.md#type-t) and [`ComplexBall.t`](sig/COMPLEX_BALL.md#type-t) with mathematically proven truncation and asymptotic bounds. |

---

<sub>Generated by runedoc; do not edit.</sub>
