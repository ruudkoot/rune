# Polynomials

Univariate and multivariate polynomials, runtime Groebner bases, formal
Laurent/Puiseux/lazy/algebraic power series, and Newton polygons over `Z`, `Q`,
static `RING` functors, and runtime `RingCtx` / `FieldCtx` / `FiniteFieldCtx`
domains in pure Standard ML '97.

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
  over runtime `RingCtx.ring_ctx` and `RingCtx.field_ctx`, algebraic extension
  field contexts (`algExtFieldCtx`), square-free decomposition, finite-field
  factorization (`factorSqf`, `factorDdf`, `factorCantor`, `factorFiniteField`,
  `factorModPrime`, `factorModCyclo`), Rabin irreducibility testing, and root
  finding over `F_p` and `F_{p^n}`.
- [`PolyFactor`](str/PolyFactor.md) ([`POLY_FACTOR`](sig/POLY_FACTOR.md)): Exact univariate factorization over `Z[x]` and
  `Q[x]` (Hensel + van Hoeij LLL), rational function fields `K(t)[x]` (Gauss
  content + bivariate factoring), local rings `(Z/p^k Z)[x]` (Weierstrass
  preparation + Hensel lifting), algebraic extensions `Q(alpha)[x]` (Trager),
  and `AlgClosure` splitting, plus Fujiwara/Graeffe root bounds, Sturm exact
  real-root counting, VCA real root isolation, and certified complex roots.
- [`SpecialPoly`](str/SpecialPoly.md) ([`SPECIAL_POLY`](sig/SPECIAL_POLY.md)): Exact cyclotomic, subcyclotomic, Chebyshev,
  Legendre, Hermite, Laguerre, Bernoulli, Euler, Eulerian, Zagier, Hilbert/
  Weber/double-eta class polynomials, and bivariate modular polynomials.
- [`MPoly`](str/MPoly.md) ([`MPOLY_CTX`](sig/MPOLY_CTX.md)): Sparse GrevLex-canonical multivariate polynomials over
  any `RingCtx.ring_ctx` with partial derivatives, evaluation, simultaneous
  substitution (`substVec`), differential operators (`diffOp`), exact division,
  Zippel sparse modular GCD over `Z`, EEZ-GCD over `F_q`, subresultant PRS GCD
  and resultants/discriminants over arbitrary `FieldCtx`, complete multivariate
  factorization over `Z`, `Q`, `F_q`, `FieldCtx`, and `Q(alpha)`, and
  [`MPoly.ringCtx`](sig/MPOLY_CTX.md#val-ringctx) / [`MPoly.integralDomainCtx`](sig/MPOLY_CTX.md#val-integraldomainctx).
- [`GroebnerFn`](fun/GroebnerFn.md) ([`GROEBNER`](sig/GROEBNER.md), [`RatGroebner`](str/RatGroebner.md), [`Gf2Groebner`](str/Gf2Groebner.md)): Static functor
  Buchberger Groebner bases over compile-time `FIELD` domains.
- [`GroebnerCtx`](str/GroebnerCtx.md) ([`GROEBNER_CTX`](sig/GROEBNER_CTX.md)): Runtime-context Groebner and standard bases
  over arbitrary `RingCtx.field_ctx` and `RingCtx.euclidean_ctx`
  (Kandri-Rody-Kapur strong Groebner bases over `Z` via D-polynomials and
  S-polynomials), supporting `Lex`, `GrLex`, `GrevLex`, `NegLex`, `NegGrevLex`,
  `Block`, `ProductOrder`, `Weighted`, and `MatrixOrder`, with Mora ecart
  normal forms on local/mixed orders and `MathBudget.t` / `MathError.decision`.
- [`RatFunc`](str/RatFunc.md) ([`RAT_FUNC_CTX`](sig/RAT_FUNC_CTX.md)): Canonical reduced univariate rational function
  fields `K(x)` over any `RingCtx.field_ctx` with Henrici GCD-reduced
  arithmetic, formal derivatives, evaluation, rational Pade approximation, and
  `fieldCtx`.
- [`PowerSeries`](str/PowerSeries.md) ([`POWER_SERIES_CTX`](sig/POWER_SERIES_CTX.md)): Truncated formal Laurent and power series
  `K((x))` with Karatsuba multiplication, Newton inversion, Brent-Kung
  composition, reversion, Hadamard convolution, Borel-Laplace transform, Taylor
  expansion, `exp`/`log`/`sqrt`, `algDep`/`diffDep`, and `valuedFieldCtx`.
- [`PuiseuxSeries`](str/PuiseuxSeries.md) ([`PUISEUX_SERIES_CTX`](sig/PUISEUX_SERIES_CTX.md)): Normalized fractional-exponent series
  `sum c_k x^{(v+k)/e}` over `FieldCtx` with exact rational valuation,
  arithmetic, inversion, quadratic Newton `n`\-th roots, rational powers,
  reversion, Newton-Puiseux root extraction, and factorization over
  `AlgClosure`.
- [`LazySeries`](str/LazySeries.md) ([`LAZY_SERIES_CTX`](sig/LAZY_SERIES_CTX.md)): Pure immutable thunk-backed univariate and
  multivariate lazy power series streams with zero mutable caches, supporting
  causal recursive fixed-point definitions (`uFix`, `mFix`), on-demand
  truncation, arithmetic, composition, reversion, derivative, and integral.
- [`AlgSeries`](str/AlgSeries.md) ([`ALG_SERIES_CTX`](sig/ALG_SERIES_CTX.md)): Exact algebraic power series in
  `K[[x_1, ..., x_n]]_alg` represented by a square-free implicit defining
  polynomial and root-separating Hensel-lifted truncation, with resultant-based
  arithmetic, arbitrary-degree expansion, and exact equality testing.
- [`NewtonPoly`](str/NewtonPoly.md) ([`NEWTON_POLY`](sig/NEWTON_POLY.md)): Lower convex hull Newton polygons of valuation
  and degree points, vertices, faces, slopes, primitive normals, `p`\-adic
  Newton polygons, face polynomials, and full plane-curve Newton-Puiseux branch
  and place expansions over `AlgClosure`.
- [`Ntt`](str/Ntt.md) ([`NTT`](sig/NTT.md)): Exact modular Number-Theoretic Transforms and 3-prime CRT
  integer polynomial convolution.

\#\# Quick start

```sml
(* Load via `rune --library collections --library random --library rational --library math/algebra --library math/nt --library math/realinf --library math/poly` *)
val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, ~2])
val d = IntPoly.disc p
val (lc, fac) = PolyFactor.factorIntPoly p
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ALG_SERIES_CTX`](sig/ALG_SERIES_CTX.md) | Exact algebraic formal power series in `K[[x_1, ..., x_n]]_alg` using the Alonso-Castro-Jimenez / Duval representation: a square-free implicit defining polynomial `F(x_1, ..., x_n, y) = 0` paired with a root-separating Hensel-liftable truncation. |
| [`GROEBNER`](sig/GROEBNER.md) | Multivariate polynomial Groebner bases (Buchberger with Gebauer-Moller criteria, Sugar selection, reduced bases, cofactor certificates, and ideal operations) over `FIELD`, `RingCtx.field_ctx`, [`MPoly.mono`](sig/MPOLY_CTX.md#type-mono), `MathError.Error`, and `MathBudget.t`. |
| [`GROEBNER_CTX`](sig/GROEBNER_CTX.md) | Runtime-context multivariate Groebner and standard bases over arbitrary `RingCtx.field_ctx` and `RingCtx.euclidean_ctx` (including Kandri-Rody-Kapur strong Groebner bases over `Z` via D-polynomials and S-polynomials). |
| [`INT_POLY`](sig/INT_POLY.md) | Dense univariate polynomials over `Z` (`IntInf.int`) with Karatsuba/Kronecker multiplication, subresultant PRS, half-GCD, resultants, discriminants, Hensel lifting, and symbolic calculus. |
| [`LAZY_SERIES_CTX`](sig/LAZY_SERIES_CTX.md) | Pure immutable thunk-backed univariate and multivariate lazy formal power series streams over any `RingCtx` or `FieldCtx` with zero hidden mutable caches. |
| [`MATH_POLY_REPL`](sig/MATH_POLY_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`IntPoly.t`](sig/INT_POLY.md#type-t) and [`RatPoly.t`](sig/RAT_POLY.md#type-t). |
| [`MPOLY_CTX`](sig/MPOLY_CTX.md) | Sparse multivariate polynomials over any `RingCtx`, multivariate substitution, differential operators (`diffop`), exact division, Zippel/EEZ and subresultant multivariate GCD, multivariate resultants and discriminants, and multivariate factorization over `Z`, `Q`, finite fields, and arbitrary `FieldCtx` domains. |
| [`NEWTON_POLY`](sig/NEWTON_POLY.md) | Lower convex hull Newton polygons of valuation and degree points, vertices, faces, edge slopes, primitive inner normals, face polynomials, `p`\-adic Newton polygons, and full Newton-Puiseux branch and place expansions for plane algebraic curves `f(x, y) = 0`. |
| [`NTT`](sig/NTT.md) | Exact modular Number-Theoretic Transforms (NTT) over prime fields and exact integer polynomial convolution via 3-prime CRT. |
| [`POLY`](sig/POLY.md) | Static functor signature for univariate polynomials over a compile-time `RING`. |
| [`POLY_CTX`](sig/POLY_CTX.md) | Runtime-context univariate polynomials over any `RingCtx` / `FieldCtx` / `FiniteFieldCtx`, plus finite-field factorization. |
| [`POLY_FACTOR`](sig/POLY_FACTOR.md) | Exact univariate factorization over `Z[x]`, `Q[x]`, rational function fields `K(t)[x]`, local rings `(Z/p^k Z)[x]`, algebraic extensions `Q(alpha)[x]`, and `AlgClosure`, plus root bounds, Sturm counting, VCA real root isolation, and certified complex roots. |
| [`POWER_SERIES_CTX`](sig/POWER_SERIES_CTX.md) | Formal power and Laurent series `K((x))` over any `RingCtx` or `FieldCtx`. |
| [`PUISEUX_SERIES_CTX`](sig/PUISEUX_SERIES_CTX.md) | Truncated formal Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})` with normalized fractional exponents over any `RingCtx` or `FieldCtx`, supporting exact rational valuation, arithmetic, inversion, `n`\-th roots, rational powers, formal calculus, composition, reversion, and Newton-Puiseux root extraction and factorization over `AlgClosure`. |
| [`RAT_FUNC_CTX`](sig/RAT_FUNC_CTX.md) | Univariate rational function fields `K(x)` in canonical reduced form over any `FieldCtx`, plus rational Pade approximation. |
| [`RAT_POLY`](sig/RAT_POLY.md) | Dense univariate polynomials over `Q` (`Rational.t`) forming a Euclidean domain with Lagrange interpolation, formal integration/summation, half-GCD, and exact `Z[x]` primitive-part conversions. |
| [`SPECIAL_POLY`](sig/SPECIAL_POLY.md) | Named families of exact number-theoretic, orthogonal, and modular polynomials. |

## Functors

| Functor |  |
| --- | --- |
| [`PolyFn`](fun/PolyFn.md) | PolyFn: static functor building univariate polynomials over any compile-time `RING`. |
| [`GroebnerFn`](fun/GroebnerFn.md) | Multivariate polynomial Groebner bases (Buchberger's algorithm with Gebauer-Moeller criteria, Sugar selection, reduced bases, cofactor certificates, and elimination ideals) over `FIELD`, [`MPoly`](str/MPoly.md), `RingCtx`, `MathError`, and `MathBudget`. |

---

<sub>Generated by runedoc; do not edit.</sub>
