# Number Theory

Elementary and computational number theory in pure Standard ML '97 over Rune's
GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`, and
`lib/math/realinf`.

\#\# Modules

- [`Prime`](str/Prime.md) ([`PRIME`](sig/PRIME.md)): Baillie-PSW pseudoprimality, deterministic `< 2^64` and
  unconditional `>= 2^64` primality, Pocklington and Atkin-Morain ECPP
  primality certificates (`provePrime`, `verifyCert`, `exportCert`), segmented
  wheel sieves (`primesInRange`, `firstPrimes`), exact Meissel-Lehmer prime
  counting (`primePi`), `randomPrime`, and Kummer regularity (`isRegularPrime`).
- [`FactorInt`](str/FactorInt.md) ([`FACTOR_INT`](sig/FACTOR_INT.md)): Multi-stage integer factorization (trial division,
  perfect-power splitting, Brent Pollard rho, Shanks SQUFOF, Montgomery ECM,
  and Self-Initializing MPQS) with explicit `Proven | Probable` provenance and
  `MathBudget` caps, plus Lehmer `gcd`/`gcdExt`/`halfGcd`, `divRem`, `divisors`,
  and Coppersmith/Lenstra `divisorsLenstra`.
- [`ArithFn`](str/ArithFn.md) ([`ARITH_FN`](sig/ARITH_FN.md)): Classical arithmetic functions (`eulerPhi`,
  `isTotient`, `moebius`, `sigma`, `numDiv`, `omega`, `bigOmega`, `core`,
  `coreDisc`, `isFundamental`, `isSquareFree`, `isPowerful`), Kronecker and
  local Hilbert symbols, exact Euclidean Dedekind sums (`sumDedekind`),
  `ramanujanTau`, divisor sums (`sumDiv`, `sumDivMult`), and Dirichlet series
  arithmetic (`dirMul`, `dirDiv`, `dirEuler`, `dirPowers`, `dirPowersSum`).
- [`ZnStar`](str/ZnStar.md) ([`ZN_STAR`](sig/ZN_STAR.md)): Multiplicative group structure `(Z/NZ)^*` (`init`,
  `primRoot`, `elemOrder`, Pohlig-Hellman/BSGS/rho `dlog`, `subgroupGenerators`),
  Coppersmith small-root finder (`coppersmith`), and Conrey Dirichlet
  characters (`conreyChar`, `conreyExp`, `conreyLog`, conductor, primitivization,
  induction, decomposition, Kronecker character, `charEval`, and `charGauss`).
- [`Comb`](str/Comb.md) ([`COMB`](sig/COMB.md)): Binary-splitting `factorial` and `binomial`, fast-doubling
  `fibonacci`, Stirling numbers (`stirling1`, `stirling2`), `harmonic`,
  Bernoulli and Euler numbers (`bernFrac`/`bernReal`/`bernVec`,
  `eulerFrac`/`eulerReal`/`eulerVec`), certified Hardy-Ramanujan-Rademacher
  `numbPart`, and budget-guarded `partitions`.
- [`MathIter`](str/MathIter.md) ([`MATH_ITER`](sig/MATH_ITER.md)): Pure lazy streams (`Nil | Cons`, `fold`, `app`,
  `take`) for all 12 pure-math generators (`primes`, `primeStep`, `composites`,
  `divisors`, `divisorsFactored`, segmented-sieve `factored`, `squareFree`,
  `parts`, `perms`, `subgroups`, `subsets`, `vecs`).
- [`Qfb`](str/Qfb.md) ([`QFB`](sig/QFB.md)): Binary quadratic forms of definite (`D < 0`) and indefinite
  (`D > 0`) discriminant: Gauss/Zagier reduction with explicit `SL_2(Z)`
  matrices (`red`, `redSl2`), composition (`comp`, `compRaw`, Shanks `nucomp`),
  exponentiation (`pow`, `powRaw`, `nupow`), `primeForm`, `classNo`,
  `hurwitzClassNo`, `cornacchia`, `cornacchia4`, and `solve` (`qfbsolve`).

\#\# Quick start

```sml
(* Load via `rune --library rational --library random --library math/algebra --library math/realinf --library math/nt` *)
val cert = Option.valOf (Prime.provePrime (IntInf.fromInt 1000000007))
val ok = Prime.verifyCert cert
val fac = FactorInt.factorInt (IntInf.fromInt 360360)
val tau10 = ArithFn.ramanujanTau (IntInf.fromInt 10)
val h23 = Qfb.classNo (IntInf.fromInt ~23)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ARITH_FN`](sig/ARITH_FN.md) | Classical multiplicative arithmetic functions, quadratic/Hilbert symbols, Dedekind sums, Ramanujan tau, finite Dirichlet series arithmetic, rational continued fractions, and shared exact integer LLL lattice reduction. |
| [`COMB`](sig/COMB.md) | Exact combinatorics: factorials, binomials, multinomials, Fibonacci, Stirling, Bell, Catalan, Eulerian, harmonic, Bernoulli, and Euler numbers, integer partitions, and combinatorial enumerations. |
| [`FACTOR_INT`](sig/FACTOR_INT.md) | Multi-stage arbitrary-precision integer factorization (trial division, Pollard rho/Brent, Shanks SQUFOF, Lenstra ECM, and MPQS), fast Lehmer/ half-GCD arithmetic, and divisor enumeration with explicit proof provenance. |
| [`MATH_ITER`](sig/MATH_ITER.md) | Lazy mathematical streams and fold iterators covering all 12 pure-math number-theoretic and combinatorial `for*` generators from PARI/GP 2.19.1. |
| [`PRIME`](sig/PRIME.md) | Prime generation, sieves, primality testing (BPSW, APR-CL, ECPP), independently verifiable primality certificates, and prime counting. |
| [`QFB`](sig/QFB.md) | Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with `SL_2(Z)` transforms, class numbers, class groups, ambiguous forms, genus characters, Hurwitz class numbers, Cornacchia's algorithm, prime representation, Hilbert/Weber class polynomials, and representation solving. |
| [`ZN_STAR`](sig/ZN_STAR.md) | Multiplicative groups `(Z/NZ)^*`, primitive roots, discrete logarithms, Coppersmith small-root attack, and Conrey Dirichlet characters with Gauss sums and conductor decomposition. |

---

<sub>Generated by runedoc; do not edit.</sub>
