# Polynomials

<!-- Area: Mathematics -->

Univariate and multivariate polynomials, runtime Groebner bases, formal
Laurent/Puiseux/lazy/algebraic power series, and Newton polygons over `Z`, `Q`,
static `RING` functors, and runtime `RingCtx` / `FieldCtx` / `FiniteFieldCtx`
domains in pure Standard ML '97.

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
  over runtime `RingCtx.ring_ctx` and `RingCtx.field_ctx`, algebraic extension
  field contexts (`algExtFieldCtx`), square-free decomposition, finite-field
  factorization (`factorSqf`, `factorDdf`, `factorCantor`, `factorFiniteField`,
  `factorModPrime`, `factorModCyclo`), Rabin irreducibility testing, and root
  finding over `F_p` and `F_{p^n}`.
- `PolyFactor` (`POLY_FACTOR`): Exact univariate factorization over `Z[x]` and
  `Q[x]` (Hensel + van Hoeij LLL), rational function fields `K(t)[x]` (Gauss
  content + bivariate factoring), local rings `(Z/p^k Z)[x]` (Weierstrass
  preparation + Hensel lifting), algebraic extensions `Q(alpha)[x]` (Trager),
  and `AlgClosure` splitting, plus Fujiwara/Graeffe root bounds, Sturm exact
  real-root counting, VCA real root isolation, and certified complex roots.
- `SpecialPoly` (`SPECIAL_POLY`): Exact cyclotomic, subcyclotomic, Chebyshev,
  Legendre, Hermite, Laguerre, Bernoulli, Euler, Eulerian, Zagier, Hilbert/
  Weber/double-eta class polynomials, and bivariate modular polynomials.
- `MPoly` (`MPOLY_CTX`): Sparse GrevLex-canonical multivariate polynomials over
  any `RingCtx.ring_ctx` with partial derivatives, evaluation, simultaneous
  substitution (`substVec`), differential operators (`diffOp`), exact division,
  Zippel sparse modular GCD over `Z`, EEZ-GCD over `F_q`, subresultant PRS GCD
  and resultants/discriminants over arbitrary `FieldCtx`, complete multivariate
  factorization over `Z`, `Q`, `F_q`, `FieldCtx`, and `Q(alpha)`, and
  `MPoly.ringCtx` / `MPoly.integralDomainCtx`.
- `GroebnerFn` (`GROEBNER`, `RatGroebner`, `Gf2Groebner`): Static functor
  Buchberger Groebner bases over compile-time `FIELD` domains.
- `GroebnerCtx` (`GROEBNER_CTX`): Runtime-context Groebner and standard bases
  over arbitrary `RingCtx.field_ctx` and `RingCtx.euclidean_ctx`
  (Kandri-Rody-Kapur strong Groebner bases over `Z` via D-polynomials and
  S-polynomials), supporting `Lex`, `GrLex`, `GrevLex`, `NegLex`, `NegGrevLex`,
  `Block`, `ProductOrder`, `Weighted`, and `MatrixOrder`, with Mora ecart
  normal forms on local/mixed orders and `MathBudget.t` / `MathError.decision`.
- `RatFunc` (`RAT_FUNC_CTX`): Canonical reduced univariate rational function
  fields `K(x)` over any `RingCtx.field_ctx` with Henrici GCD-reduced
  arithmetic, formal derivatives, evaluation, rational Pade approximation, and
  `fieldCtx`.
- `PowerSeries` (`POWER_SERIES_CTX`): Truncated formal Laurent and power series
  `K((x))` with Karatsuba multiplication, Newton inversion, Brent-Kung
  composition, reversion, Hadamard convolution, Borel-Laplace transform, Taylor
  expansion, `exp`/`log`/`sqrt`, `algDep`/`diffDep`, and `valuedFieldCtx`.
- `PuiseuxSeries` (`PUISEUX_SERIES_CTX`): Normalized fractional-exponent series
  `sum c_k x^{(v+k)/e}` over `FieldCtx` with exact rational valuation,
  arithmetic, inversion, quadratic Newton `n`-th roots, rational powers,
  reversion, Newton-Puiseux root extraction, and factorization over
  `AlgClosure`.
- `LazySeries` (`LAZY_SERIES_CTX`): Pure immutable thunk-backed univariate and
  multivariate lazy power series streams with zero mutable caches, supporting
  causal recursive fixed-point definitions (`uFix`, `mFix`), on-demand
  truncation, arithmetic, composition, reversion, derivative, and integral.
- `AlgSeries` (`ALG_SERIES_CTX`): Exact algebraic power series in
  `K[[x_1, ..., x_n]]_alg` represented by a square-free implicit defining
  polynomial and root-separating Hensel-lifted truncation, with resultant-based
  arithmetic, arbitrary-degree expansion, and exact equality testing.
- `NewtonPoly` (`NEWTON_POLY`): Lower convex hull Newton polygons of valuation
  and degree points, vertices, faces, slopes, primitive normals, `p`-adic
  Newton polygons, face polynomials, and full plane-curve Newton-Puiseux branch
  and place expansions over `AlgClosure`.
- `Ntt` (`NTT`): Exact modular Number-Theoretic Transforms and 3-prime CRT
  integer polynomial convolution.

## Quick start

    (* Load via `rune --library collections --library random --library rational --library math/algebra --library math/nt --library math/realinf --library math/poly` *)
    val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~2])
    val d = IntPoly.disc p
    val (lc, fac) = PolyFactor.factorIntPoly p
