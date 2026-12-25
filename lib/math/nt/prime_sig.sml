(* Prime generation, sieves, primality testing (BPSW, APR-CL, ECPP),
   independently verifiable primality certificates, and prime counting.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `isprime`, `ispseudoprime`, `isprimepower`,
   `ispseudoprimepower`, `primecert`, `primecertisvalid`, `primecertexport`,
   `prime`, `primes`, `nextprime`, `precprime`, `primepi`, `randomprime`,
   `primeisregular`; FLINT `n_is_prime`, `fmpz_is_probabprime`, `aprcl`;
   SageMath `is_prime`, `next_prime`, `prime_pi`; SymPy `isprime`, `primepi`. *)
signature PRIME =
sig
  (* ---- Types ---- *)

  (* Independently checkable primality certificate (Pratt / Pocklington / Atkin-Morain ECPP chain). *)
  type cert

  (* Output format for exporting primality certificates. *)
  datatype cert_format =
      CertPari     (* PARI/GP nested-vector ECPP/Pratt certificate format. *)
    | CertPrimo    (* Primo-compatible text certificate format. *)
    | CertJson     (* Structured JSON certificate for external verifiers. *)

  (* ---- Primality testing and unconditional certificates ---- *)

  (* `isPseudoPrime n` tests whether `n > 1` is a Baillie-PSW strong pseudoprime.

     Equivalents: PARI/GP `ispseudoprime`; FLINT `fmpz_is_probabprime`; SymPy `isprime`. *)
  val isPseudoPrime : IntInf.int -> bool

  (* `isPseudoPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` a BPSW pseudoprime, or `NONE`.

     Equivalents: PARI/GP `ispseudoprimepower`. *)
  val isPseudoPrimePower : IntInf.int -> (IntInf.int * int) option

  (* `isPrime n` proves unconditionally whether `n > 1` is prime via trial division, deterministic Miller-Rabin, APR-CL, or ECPP.

     Equivalents: PARI/GP `isprime`; FLINT `is_prime_aprcl`; Mathematica `PrimeQ`; SageMath `is_prime`. *)
  val isPrime : IntInf.int -> bool

  (* `isPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` unconditionally prime, or `NONE`.

     Equivalents: PARI/GP `isprimepower`; SageMath `is_prime_power`. *)
  val isPrimePower : IntInf.int -> (IntInf.int * int) option

  (* `provePrime n` constructs an unconditionally checkable ECPP/Pratt primality certificate for `n`, or `NONE` if composite.

     Equivalents: PARI/GP `primecert`. *)
  val provePrime : IntInf.int -> cert option

  (* `verifyCert c` independently checks every step of certificate `c` without trusting the prover.

     Equivalents: PARI/GP `primecertisvalid`. *)
  val verifyCert : cert -> bool

  (* `certifiedPrime c` returns the integer `n` whose primality `c` certifies. *)
  val certifiedPrime : cert -> IntInf.int

  (* `exportCert (fmt, c)` serializes certificate `c` into format `fmt`.

     Equivalents: PARI/GP `primecertexport`. *)
  val exportCert : cert_format * cert -> string

  (* ---- Prime enumeration and counting ---- *)

  (* `nextPrime n` returns the smallest prime `p >= n`.

     Equivalents: PARI/GP `nextprime`; FLINT `fmpz_nextprime`; SymPy `nextprime`. *)
  val nextPrime : IntInf.int -> IntInf.int

  (* `precPrime n` returns `SOME p` for the largest prime `p <= n`, or `NONE` if `n < 2`.

     Equivalents: PARI/GP `precprime`; SymPy `prevprime`. *)
  val precPrime : IntInf.int -> IntInf.int option

  (* `nthPrime k` returns the `k`-th prime (`k >= 1`, with `nthPrime 1 = 2`).

     Raises: `MathError.Error` with `Domain` if `k < 1`.

     Equivalents: PARI/GP `prime`; SymPy `prime`; Mathematica `Prime`. *)
  val nthPrime : int -> IntInf.int

  (* `firstPrimes n` returns the vector of the first `n` primes (`n >= 0`).

     Equivalents: PARI/GP `primes(n)`. *)
  val firstPrimes : int -> IntInf.int vector

  (* `primesInRange (lo, hi)` returns all primes `p` with `lo <= p <= hi` in ascending order.

     Equivalents: PARI/GP `primes([lo, hi])`; SymPy `primerange`. *)
  val primesInRange : IntInf.int * IntInf.int -> IntInf.int vector

  (* `primePi x` computes the exact prime-counting function `pi(x)` (Meissel-Lehmer / Lagarias-Miller-Odlyzko).

     Equivalents: PARI/GP `primepi`; Mathematica `PrimePi`; SymPy `primepi`. *)
  val primePi : IntInf.int -> IntInf.int

  (* `randomPrime (rng, bound, congruenceOpt)` draws a uniform random prime `< bound` (optionally congruent to `a mod q`), returning `(p, nextRng)`.

     Raises: `MathError.Error` with `Domain` if `bound <= 2` or no prime exists in the class.

     Equivalents: PARI/GP `randomprime`; SageMath `random_prime`. *)
  val randomPrime : Random.gen * IntInf.int * (IntInf.int * IntInf.int) option -> IntInf.int * Random.gen

  (* `isRegularPrime p` tests whether odd prime `p` is regular (does not divide the numerators of `B_2, ..., B_{p-3}`).

     Raises: `MathError.Error` with `NotPrime` if `p` is not an odd prime.

     Equivalents: PARI/GP `primeisregular`. *)
  val isRegularPrime : IntInf.int -> bool

  (* ---- Modular square roots ---- *)

  (* `sqrtMod (a, p)` computes a square root `r` of `a` modulo prime `p >= 2` (`r^2 = a (mod p)`), or `NONE` if non-residue.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: PARI/GP `sqrt(Mod(a, p))`; SymPy `sqrt_mod`. *)
  val sqrtMod : IntInf.int * IntInf.int -> IntInf.int option
end
