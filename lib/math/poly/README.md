# Polynomials

<!-- Area: Mathematics, time, and finance -->

Univariate polynomials over `Z`, `Q`, static `RING` functors, and runtime
`RingCtx` / `FieldCtx` / `FiniteFieldCtx` domains in pure Standard ML '97 over
Rune's GMP-backed `IntInf`, `lib/rational`, `lib/math/algebra`, `lib/math/nt`,
and `lib/math/realinf`.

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
  `factorModCyclo`), Rabin irreducibility testing, root finding over `F_p` and
  `F_{p^n}`, and radix-2 complex ball FFT / inverse FFT (`fft`, `fftInv`,
  with `fftInv` normalized by `1/N`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/realinf --library math/poly` *)
    val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~2])
    val d = IntPoly.disc p
    val (lc, fac) = PolyCtx.factorModPrime (IntInf.fromInt 5, p)
