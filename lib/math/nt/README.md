# Number Theory

<!-- Area: Mathematics, time, and finance -->

Elementary and computational number theory in pure Standard ML '97 over Rune's
GMP-backed `IntInf`, `lib/rational`, `lib/random`, and `lib/math/algebra`.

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

## Quick start

    (* Load via `rune --library rational --library random --library math/algebra --library math/nt` *)
    val cert = Option.valOf (Prime.provePrime (IntInf.fromInt 1000000007))
    val ok = Prime.verifyCert cert
    val fac = FactorInt.factorInt (IntInf.fromInt 360360)
