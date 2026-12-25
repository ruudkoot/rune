# Polynomials

<!-- Area: Mathematics, time, and finance -->

Univariate and multivariate polynomials over `Z`, `Q`, static `RING` functors,
and runtime `RingCtx` / `FieldCtx` / `FiniteFieldCtx` domains in pure Standard
ML '97 over Rune's GMP-backed `IntInf`, `lib/rational`, `lib/math/algebra`,
`lib/math/nt`, and `lib/math/realinf`.

## Modules

- `IntPoly` (`INT_POLY`): Canonical dense univariate integer polynomials over
  `IntInf.int` with schoolbook/Karatsuba/Kronecker multiplication, content and
  primitive part, pseudo-division, exact division, modular/subresultant GCD,
  Sylvester resultants and extended resultants, discriminants and reduced
  discriminants, Newton power sums, formal calculus, Graeffe and reciprocal
  transforms, and quadratic Hensel lifting.
- `RatPoly` (`RAT_POLY`): Canonical dense univariate rational polynomials over
  `Rational.t` forming a Euclidean domain with denominator-clearing conversions
  to `IntPoly`, Euclidean division, GCD, extended GCD, recursive half-GCD,
  LCM, resultants, discriminants, formal integration and summation
  (`intFormal`, `sumFormal`), Newton interpolation, and `fromRoots`.
- `PolyFn` (`POLY`): Static functor building univariate polynomials over any
  compile-time `RING`.
- `PolyCtx` (`POLY_CTX`): Generic polynomial arithmetic and Euclidean operations
  over runtime `RingCtx.ring_ctx` and `RingCtx.field_ctx`, plus finite-field
  square-free (`factorSqf`), distinct-degree (`factorDdf`), Cantor-Zassenhaus
  (`factorCantor`), full factorization (`factorFiniteField`, `factorModPrime`,
  `factorModCyclo`), Rabin irreducibility testing, and root finding over `F_p`
  and `F_{p^n}`.
- `PolyFactor` (`POLY_FACTOR`): Exact univariate factorization over `Z[x]` and
  `Q[x]` via quadratic Hensel lifting and van Hoeij LLL knapsack
  recombination, irreducibility testing, Fujiwara/Graeffe root bounds, Sturm
  exact real-root counting, VCA real root isolation with certified `RealBall.t`
  refinement, and certified complex root enclosures via Aberth-Ehrlich +
  Krawczyk / Smith disks (`rootsComplex`, `rootsComplexBall`).
- `SpecialPoly` (`SPECIAL_POLY`): Exact cyclotomic (`cyclo`, `cycloFactors`,
  `isCyclo`, `isCycloProd`) and subcyclotomic (`subcyclo`, `subcycloFast`)
  polynomials, Chebyshev, Legendre, Hermite, Laguerre, Bernoulli, Euler,
  Eulerian, and Zagier polynomials, Hilbert/Weber/double-eta class polynomials
  (`hilbertClassPoly`, `isClassPoly`), and bivariate modular polynomials
  (`modularPoly` via `seadata` or on-the-fly exact `q`-expansion).
- `MPoly` (`MPOLY_CTX`): Sparse GrevLex-canonical multivariate polynomials over any
  `RingCtx.ring_ctx` with partial derivatives, evaluation, simultaneous parallel
  substitution (`substVec`), repeated differential operators (`diffOp`), and
  complete multivariate integer polynomial factorization (`factorIntMPoly`) via
  subresultant GCD, Yun square-free decomposition, and monic ideal-adic Hensel
  lifting.
- `GroebnerFn` (`GROEBNER`, with canonical `RatGroebner` and `Gf2Groebner`
  structures): Multivariate polynomial Groebner bases (Buchberger's algorithm
  with Gebauer-Moeller criteria and Sugar selection), reduced bases, cofactor
  certificates, ideal membership, and elimination ideals over any `FIELD`.
- `RatFunc` (`RAT_FUNC_CTX`): Canonical reduced univariate rational function fields
  `K(x)` over any `RingCtx.field_ctx` with Henrici GCD-reduced arithmetic,
  formal derivatives, evaluation, rational Pade approximation (`bestApprPade`),
  and first-class `fieldCtx` exposure.
- `PowerSeries` (`POWER_SERIES_CTX`): Truncated formal Laurent and power series
  `K((x))` over any `RingCtx.ring_ctx` / `RingCtx.field_ctx` with Karatsuba
  truncated multiplication, high-half Newton inversion, Brent-Kung composition,
  Newton compositional reversion (`reverse` / `serreverse`), Hadamard convolution
  (`convol`), Borel-Laplace transform (`laplace`), rational Taylor/Laurent
  expansion (`taylor`), `exp`/`log`/`sqrt`, minimal-degree algebraic and
  differential dependence detection (`algDep`, `diffDep`), and `valuedFieldCtx`
  exposure.
- `Ntt` (`NTT`): Exact modular Number-Theoretic Transforms over prime fields
  (zero-`IntInf`-allocation `Word64`/Montgomery NTT for primes `< 2^62`,
  `IntInf` NTT for larger primes, mixed-radix / Bluestein) and exact or
  arbitrary-modulus integer polynomial convolution via 3-prime Garner CRT.

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/realinf --library math/poly` *)
    val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~2])
    val d = IntPoly.disc p
    val (lc, fac) = PolyFactor.factorIntPoly p
