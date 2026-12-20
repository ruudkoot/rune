# Polynomials

Univariate and multivariate polynomials over `Z`, `Q`, static `RING` functors,
and runtime `RingCtx` / `FieldCtx` / `FiniteFieldCtx` domains in pure Standard
ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`, `lib/math/algebra`,
`lib/math/nt`, and `lib/math/realinf`.

\#\# Modules

- [`IntPoly`](str/IntPoly.md) ([`INT_POLY`](sig/INT_POLY.md)): Canonical dense univariate integer polynomials over
  `IntInf.int` with schoolbook/Karatsuba/Kronecker multiplication, content and
  primitive part, pseudo-division, exact division, modular/subresultant GCD,
  Sylvester resultants and extended resultants, discriminants and reduced
  discriminants, Newton power sums, formal calculus, Graeffe and reciprocal
  transforms, and quadratic Hensel lifting.
- [`RatPoly`](str/RatPoly.md) ([`RAT_POLY`](sig/RAT_POLY.md)): Canonical dense univariate rational polynomials over
  `Rational.t` forming a Euclidean domain with denominator-clearing conversions
  to [`IntPoly`](str/IntPoly.md), Euclidean division, GCD, extended GCD, recursive half-GCD,
  LCM, resultants, discriminants, formal integration and summation
  (`intFormal`, `sumFormal`), Newton interpolation, and `fromRoots`.
- [`PolyFn`](fun/PolyFn.md) ([`POLY`](sig/POLY.md)): Static functor building univariate polynomials over any
  compile-time `RING`.
- [`PolyCtx`](str/PolyCtx.md) ([`POLY_CTX`](sig/POLY_CTX.md)): Generic polynomial arithmetic and Euclidean operations
  over runtime `RingCtx.ring_ctx` and `RingCtx.field_ctx`, plus finite-field
  square-free (`factorSqf`), distinct-degree (`factorDdf`), Cantor-Zassenhaus
  (`factorCantor`), full factorization (`factorFiniteField`, `factorModPrime`,
  `factorModCyclo`), Rabin irreducibility testing, root finding over `F_p` and
  `F_{p^n}`, and radix-2 complex ball FFT / inverse FFT (`fft`, `fftInv`,
  with `fftInv` normalized by `1/N`).
- [`PolyFactor`](str/PolyFactor.md) ([`POLY_FACTOR`](sig/POLY_FACTOR.md)): Exact univariate factorization over `Z[x]` and
  `Q[x]` via quadratic Hensel lifting and self-contained van Hoeij LLL knapsack
  recombination, irreducibility testing, Fujiwara/Graeffe root bounds, Sturm
  exact real-root counting, VCA real root isolation with certified `RealBall.t`
  refinement, certified complex root enclosures via Aberth-Ehrlich + Krawczyk /
  Smith disks (`rootsComplex`, `rootsComplexBall`), continued fractions, and
  rational / Pade approximation (`bestAppr`, `bestApprPade`).
- [`SpecialPoly`](str/SpecialPoly.md) ([`SPECIAL_POLY`](sig/SPECIAL_POLY.md)): Exact cyclotomic (`cyclo`, `cycloFactors`,
  `isCyclo`, `isCycloProd`) and subcyclotomic (`subcyclo`, `subcycloFast`)
  polynomials, Chebyshev, Legendre, Hermite, Laguerre, Bernoulli, Euler,
  Eulerian, and Zagier polynomials, Hilbert/Weber/double-eta class polynomials
  (`hilbertClassPoly`, `isClassPoly`), and bivariate modular polynomials
  (`modularPoly` via `seadata` or on-the-fly exact `q`\-expansion).
- [`MPoly`](str/MPoly.md) ([`MPOLY_CTX`](sig/MPOLY_CTX.md)): Sparse GrevLex-canonical multivariate polynomials over any
  `RingCtx.ring_ctx` with partial derivatives, evaluation, simultaneous parallel
  substitution (`substVec`), repeated differential operators (`diffOp`), and
  complete multivariate integer polynomial factorization (`factorIntMPoly`) via
  subresultant GCD, Yun square-free decomposition, and monic ideal-adic Hensel
  lifting.
- [`RatFunc`](str/RatFunc.md) ([`RAT_FUNC_CTX`](sig/RAT_FUNC_CTX.md)): Canonical reduced univariate rational function fields
  `K(x)` over any `RingCtx.field_ctx` with Henrici GCD-reduced arithmetic,
  formal derivatives, evaluation, and first-class `fieldCtx` exposure.
- [`PowerSeries`](str/PowerSeries.md) ([`POWER_SERIES_CTX`](sig/POWER_SERIES_CTX.md)): Truncated formal Laurent and power series
  `K((x))` over any `RingCtx.ring_ctx` / `RingCtx.field_ctx` with Karatsuba
  truncated multiplication, high-half Newton inversion, Brent-Kung composition,
  Newton compositional reversion (`reverse` / `serreverse`), Hadamard convolution
  (`convol`), Borel-Laplace transform (`laplace`), rational Taylor/Laurent
  expansion (`taylor`), `exp`/`log`/`sqrt`, minimal-degree algebraic and
  differential dependence detection (`algDep`, `diffDep`), and `valuedFieldCtx`
  exposure.

\#\# Quick start

```sml
(* Load via `rune --library rational --library math/algebra --library math/nt --library math/realinf --library math/poly` *)
val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~2])
val d = IntPoly.disc p
val (lc, fac) = PolyFactor.factorIntPoly p
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics, time, and finance

| Signature |  |
| --- | --- |
| [`INT_POLY`](sig/INT_POLY.md) | Dense univariate polynomials over `Z` (`IntInf.int`) with Karatsuba/Kronecker multiplication, subresultant PRS, half-GCD, resultants, discriminants, Hensel lifting, and symbolic calculus. |
| [`MPOLY_CTX`](sig/MPOLY_CTX.md) | Sparse multivariate polynomials over any `RingCtx`, multivariate substitution, differential operators (`diffop`), and multivariate integer factorization. |
| [`POLY`](sig/POLY.md) | Static functor signature for univariate polynomials over a compile-time `RING`. |
| [`POLY_CTX`](sig/POLY_CTX.md) | Runtime-context univariate polynomials over any `RingCtx` / `FieldCtx` / `FiniteFieldCtx`, plus finite-field factorization and complex FFT. |
| [`POLY_FACTOR`](sig/POLY_FACTOR.md) | Exact univariate factorization over `Z[x]` and `Q[x]`, root bounds, Sturm counting, VCA real root isolation, complex root certification, and Pade/CF. |
| [`POWER_SERIES_CTX`](sig/POWER_SERIES_CTX.md) | Formal power and Laurent series `K((x))` over any `RingCtx` or `FieldCtx`. |
| [`RAT_FUNC_CTX`](sig/RAT_FUNC_CTX.md) | Univariate rational function fields `K(x)` in canonical reduced form over any `FieldCtx`. |
| [`RAT_POLY`](sig/RAT_POLY.md) | Dense univariate polynomials over `Q` (`Rational.t`) forming a Euclidean domain with Lagrange interpolation, formal integration/summation, half-GCD, and exact `Z[x]` primitive-part conversions. |
| [`SPECIAL_POLY`](sig/SPECIAL_POLY.md) | Named families of exact number-theoretic, orthogonal, and modular polynomials. |

## Functors

| Functor |  |
| --- | --- |
| [`PolyFn`](fun/PolyFn.md) | PolyFn: static functor building univariate polynomials over any compile-time `RING`. |

---

<sub>Generated by runedoc; do not edit.</sub>
