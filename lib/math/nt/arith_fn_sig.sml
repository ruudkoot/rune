(* Classical multiplicative arithmetic functions, quadratic/Hilbert symbols,
   Dedekind sums, Ramanujan tau, finite Dirichlet series arithmetic, rational
   continued fractions, and shared exact integer LLL lattice reduction.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `eulerphi`, `moebius`, `sigma`, `numdiv`, `omega`,
   `bigomega`, `core`, `coredisc`, `isfundamental`, `issquarefree`,
   `ispowerful`, `istotient`, `kronecker`, `hilbert`, `sumdedekind`,
   `ramanujantau`, `dirmul`, `dirdiv`, `direuler`, `dirpowers`,
   `dirpowerssum`, `sumdiv`, `sumdivmult`, `contfrac`, `contfracpnqn`,
   `qflll`, `qflllgram`; FLINT `arith.h`, `fmpz_lll.h`; SymPy `ntheory`. *)
signature ARITH_FN =
sig
  (* ---- Classical arithmetic functions ---- *)

  (* `eulerPhi n` computes Euler's totient function `phi(|n|)`.

     Equivalents: PARI/GP `eulerphi`; FLINT `fmpz_euler_phi`; Mathematica `EulerPhi`; SymPy `totient`. *)
  val eulerPhi : IntInf.int -> IntInf.int

  (* `isTotient n` returns `SOME k` if `eulerPhi k = n`, or `NONE` if `n` is a nontotient.

     Equivalents: PARI/GP `istotient`. *)
  val isTotient : IntInf.int -> IntInf.int option

  (* `moebius n` returns the Mobius function `mu(n)` in `{~1, 0, 1}`.

     Equivalents: PARI/GP `moebius`; FLINT `fmpz_moebius_mu`; Mathematica `MoebiusMu`; SymPy `mobius`. *)
  val moebius : IntInf.int -> int

  (* `sigma (n, k)` returns the sum of `k`-th powers of positive divisors `sigma_k(n)` (`k >= 0`).

     Equivalents: PARI/GP `sigma`; FLINT `fmpz_divisor_sigma`; Mathematica `DivisorSigma`. *)
  val sigma : IntInf.int * int -> IntInf.int

  (* `numDiv n` returns the number of positive divisors `d(n) = sigma_0(n)`.

     Equivalents: PARI/GP `numdiv`; Mathematica `DivisorSigma[0, n]`. *)
  val numDiv : IntInf.int -> IntInf.int

  (* `omega n` returns the number of distinct prime factors of `n`.

     Equivalents: PARI/GP `omega`; Mathematica `PrimeNu`. *)
  val omega : IntInf.int -> int

  (* `bigOmega n` returns the number of prime factors of `n` counted with multiplicity.

     Equivalents: PARI/GP `bigomega`; Mathematica `PrimeOmega`. *)
  val bigOmega : IntInf.int -> int

  (* `core n` returns `(c, f)` with `n = c * f^2` where `c` is squarefree (`f >= 0`).

     Equivalents: PARI/GP `core`; SageMath `squarefree_part`. *)
  val core : IntInf.int -> IntInf.int * IntInf.int

  (* `coreDisc n` returns `(d, f)` with `n = d * f^2` where `d` is a fundamental discriminant (or `1`).

     Equivalents: PARI/GP `coredisc`; SageMath `fundamental_discriminant`. *)
  val coreDisc : IntInf.int -> IntInf.int * IntInf.int

  (* `isFundamental d` returns `true` iff `d` is a fundamental discriminant (`d = 1` or field discriminant of a quadratic field).

     Equivalents: PARI/GP `isfundamental`; SageMath `is_fundamental_discriminant`. *)
  val isFundamental : IntInf.int -> bool

  (* `isSquareFree n` returns `true` iff `n <> 0` and no square prime divides `n`.

     Equivalents: PARI/GP `issquarefree`. *)
  val isSquareFree : IntInf.int -> bool

  (* `isPowerful n` returns `true` iff every prime factor of `n` divides `n` at least twice.

     Equivalents: PARI/GP `ispowerful`. *)
  val isPowerful : IntInf.int -> bool

  (* ---- Quadratic reciprocity, Hilbert symbol, Dedekind sums, Ramanujan tau ---- *)

  (* `kronecker (a, b)` computes the Kronecker-Jacobi-Legendre symbol `(a / b)` in `{~1, 0, 1}`.

     Equivalents: PARI/GP `kronecker`; FLINT `fmpz_jacobi`; SageMath `kronecker_symbol`. *)
  val kronecker : IntInf.int * IntInf.int -> int

  (* `hilbert (a, b, pOpt)` computes the local Hilbert symbol `(a, b)_p` in `{~1, 1}` (`NONE` = real archimedean place `oo`).

     Raises: `MathError.Error` with `Domain` if `a = 0`, `b = 0`, or `p` is not prime.

     Equivalents: PARI/GP `hilbert`; SageMath `hilbert_symbol`. *)
  val hilbert : Rational.t * Rational.t * IntInf.int option -> int

  (* `sumDedekind (h, k)` computes the exact Dedekind sum `s(h, k)` for `k > 0`, `gcd (h, k) = 1`.

     Raises: `MathError.Error` with `Domain` if `k <= 0` or `gcd (h, k) <> 1`.

     Equivalents: PARI/GP `sumdedekind`; FLINT `arith_dedekind_sum`; Mathematica `DedekindSum`. *)
  val sumDedekind : IntInf.int * IntInf.int -> Rational.t

  (* `ramanujanTau n` computes Ramanujan's tau function `tau(n)` (coefficient of `q^n` in `Delta(q)`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `ramanujantau`; FLINT `arith_ramanujan_tau`; Mathematica `RamanujanTau`. *)
  val ramanujanTau : IntInf.int -> IntInf.int

  (* ---- Divisor sums and Dirichlet series ---- *)

  (* `sumDiv ctx (n, f)` computes `sum_{d | n} f(d)` in ring context `ctx`.

     Equivalents: PARI/GP `sumdiv`. *)
  val sumDiv : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int -> 'a) -> 'a

  (* `sumDivMult ctx (n, f)` computes `sum_{d | n} f(d)` exploiting multiplicativity of `f` on prime powers.

     Equivalents: PARI/GP `sumdivmult`. *)
  val sumDivMult : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int * int -> 'a) -> 'a

  (* `dirMul ctx (a, b)` computes the Dirichlet convolution `(a * b)(n) = sum_{d | n} a(d) b(n/d)` on 1-based coefficient vectors.

     Equivalents: PARI/GP `dirmul`. *)
  val dirMul : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector

  (* `dirDiv ctx (a, b)` computes the Dirichlet quotient `a / b` (requires `b(1)` invertible in `ctx`).

     Raises: `MathError.Error` with `DivByZero` if `b(1)` is not invertible.

     Equivalents: PARI/GP `dirdiv`. *)
  val dirDiv : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector

  (* `dirEuler ctx (localFactor, maxN)` expands an Euler product `prod_{p <= maxN} F_p(p^(-s))^(-1)` up to `maxN`.

     Equivalents: PARI/GP `direuler`. *)
  val dirEuler : 'a RingCtx.ring_ctx -> (IntInf.int -> 'a vector) * int -> 'a vector

  (* `dirPowers prec (n, s)` returns `[1^s, 2^s, ..., n^s]` as `ComplexBall.t` values.

     Equivalents: PARI/GP `dirpowers`. *)
  val dirPowers : int -> int * ComplexBall.t -> ComplexBall.t vector

  (* `dirPowersSum prec (n, s, fOpt)` computes `sum_{k=1}^n f(k) k^s` (`fOpt = NONE` means `f(k) = 1`).

     Equivalents: PARI/GP `dirpowerssum`. *)
  val dirPowersSum : int -> int * ComplexBall.t * (IntInf.int -> ComplexBall.t) option -> ComplexBall.t

  (* ---- Rational continued fractions ---- *)

  (* `contFracRat r` returns the exact canonical finite simple continued fraction `[a_0, a_1, ..., a_k]` of rational `r`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracRat : Rational.t -> IntInf.int list

  (* `contFracPnqn (terms, keepAll)` computes convergents `(p_k, q_k)` from partial quotients `terms`.

     Equivalents: PARI/GP `contfracpnqn`. *)
  val contFracPnqn : IntInf.int list * bool -> (IntInf.int * IntInf.int) list

  (* ---- Exact integer LLL lattice reduction ---- *)

  (* `integralLll {delta} rows` applies exact Cohen/de Weger `delta`-LLL to integer row vectors, returning `(reducedRows, exactD)` with `||b_i^*||^2 = d[i+1]/d[i]`.

     Raises: `MathError.Error` with `Domain` if `delta` is not in `(1/4, 1]` or `DimensionMismatch` if rows have unequal lengths.

     Equivalents: PARI/GP `qflll`; FLINT `fmpz_lll`. *)
  val integralLll : {delta : Rational.t} -> IntInf.int list list -> IntInf.int array array * IntInf.int array

  (* `lllGramCore {delta} gram` runs exact integral MLLL on a symmetric PSD Gram matrix, returning transform `u` and orthogonalization metadata.

     Raises: `MathError.Error` with `DimensionMismatch` if `gram` is not square or `Domain` if `delta` is not in `(1/4, 1]`, asymmetric, or non-PSD.

     Equivalents: PARI/GP `qflllgram`. *)
  val lllGramCore : {delta : Rational.t} -> IntInf.int array array -> {
    u : IntInf.int array array,
    d : IntInf.int array,
    lam : IntInf.int array array,
    zeroCount : int
  }
end
