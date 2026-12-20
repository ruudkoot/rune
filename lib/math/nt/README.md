# Number Theory

<!-- Area: Mathematics, time, and finance -->

Elementary and computational number theory in pure Standard ML '97 over Rune's
GMP-backed `IntInf`, `lib/rational`, `lib/random`, `lib/math/algebra`, and
`lib/math/realinf`.

## Modules

- `Prime` (`PRIME`): Baillie-PSW pseudoprimality, deterministic `< 2^64` and
  unconditional `>= 2^64` primality, Pocklington and Atkin-Morain ECPP
  primality certificates (`provePrime`, `verifyCert`, `exportCert`), segmented
  wheel sieves (`primesInRange`, `firstPrimes`), exact Meissel-Lehmer prime
  counting (`primePi`), `randomPrime`, and Kummer regularity (`isRegularPrime`).
- `FactorInt` (`FACTOR_INT`): Multi-stage integer factorization (trial division,
  perfect-power splitting, Brent Pollard rho, Shanks SQUFOF, Montgomery ECM,
  and Self-Initializing MPQS) with explicit `Proven | Probable` provenance and
  `MathBudget` caps, plus Lehmer `gcd`/`gcdExt`/`halfGcd`, `divRem`, `divisors`,
  and Coppersmith/Lenstra `divisorsLenstra`.
- `ArithFn` (`ARITH_FN`): Classical arithmetic functions (`eulerPhi`,
  `isTotient`, `moebius`, `sigma`, `numDiv`, `omega`, `bigOmega`, `core`,
  `coreDisc`, `isFundamental`, `isSquareFree`, `isPowerful`), Kronecker and
  local Hilbert symbols, exact Euclidean Dedekind sums (`sumDedekind`),
  `ramanujanTau`, divisor sums (`sumDiv`, `sumDivMult`), and Dirichlet series
  arithmetic (`dirMul`, `dirDiv`, `dirEuler`, `dirPowers`, `dirPowersSum`).
- `ZnStar` (`ZN_STAR`): Multiplicative group structure `(Z/NZ)^*` (`init`,
  `primRoot`, `elemOrder`, Pohlig-Hellman/BSGS/rho `dlog`, `subgroupGenerators`),
  Coppersmith small-root finder (`coppersmith`), and Conrey Dirichlet
  characters (`conreyChar`, `conreyExp`, `conreyLog`, conductor, primitivization,
  induction, decomposition, Kronecker character, `charEval`, and `charGauss`).
- `Comb` (`COMB`): Binary-splitting `factorial` and `binomial`, fast-doubling
  `fibonacci`, Stirling numbers (`stirling1`, `stirling2`), `harmonic`,
  Bernoulli and Euler numbers (`bernFrac`/`bernReal`/`bernVec`,
  `eulerFrac`/`eulerReal`/`eulerVec`), certified Hardy-Ramanujan-Rademacher
  `numbPart`, and budget-guarded `partitions`.
- `MathIter` (`MATH_ITER`): Pure lazy streams (`Nil | Cons`, `fold`, `app`,
  `take`) for all 12 pure-math generators (`primes`, `primeStep`, `composites`,
  `divisors`, `divisorsFactored`, segmented-sieve `factored`, `squareFree`,
  `parts`, `perms`, `subgroups`, `subsets`, `vecs`).
- `Qfb` (`QFB`): Binary quadratic forms of definite (`D < 0`) and indefinite
  (`D > 0`) discriminant: Gauss/Zagier reduction with explicit `SL_2(Z)`
  matrices (`red`, `redSl2`), composition (`comp`, `compRaw`, Shanks `nucomp`),
  exponentiation (`pow`, `powRaw`, `nupow`), `primeForm`, `classNo`,
  `hurwitzClassNo`, `cornacchia`, `cornacchia4`, and `solve` (`qfbsolve`).

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/realinf --library math/nt` *)
    val cert = Option.valOf (Prime.provePrime (IntInf.fromInt 1000000007))
    val ok = Prime.verifyCert cert
    val fac = FactorInt.factorInt (IntInf.fromInt 360360)
    val tau10 = ArithFn.ramanujanTau (IntInf.fromInt 10)
    val h23 = Qfb.classNo (IntInf.fromInt ~23)
