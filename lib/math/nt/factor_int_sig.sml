(* Multi-stage arbitrary-precision integer factorization (trial division,
   Pollard rho/Brent, Shanks SQUFOF, Lenstra ECM, and MPQS), fast Lehmer/
   half-GCD arithmetic, and divisor enumeration with explicit proof provenance.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factorint`, `factorback`, `divisors`,
   `divisorslenstra`, `gcd`, `gcdext`, `bezout`, `halfgcd`, `lcm`, `divrem`,
   `addprimes`, `removeprimes`; FLINT `fmpz_factor`, `qsieve`; SageMath
   `factor`; SymPy `factorint`. *)
signature FACTOR_INT =
sig
  (* ---- Types ---- *)

  (* Explicit factorization options replacing PARI's global `factor_proven`, `factorlimit`, and `addprimes`. *)
  type opts = {
    prove : bool,                      (* If `true`, prove every prime factor unconditionally (`Proven`). *)
    trialLimit : IntInf.int option,    (* Optional partial trial-division bound (`NONE` = complete factorization). *)
    extraPrimes : IntInf.int list,     (* Explicit auxiliary primes tested before general factoring (replaces `addprimes`). *)
    budget : MathBudget.t              (* Work budget capping ECM/MPQS effort. *)
  }

  (* Canonical prime-power factorization of a nonzero integer `n = sign * prod p_i^e_i`. *)
  type factorization = {
    sign : int,                           (* `1` for positive, `~1` for negative, `0` for zero. *)
    factors : (IntInf.int * int) list,    (* Strictly ascending `(prime, positiveExponent)` pairs. *)
    provenance : MathError.provenance     (* `Proven` iff every factor passed unconditional primality proof. *)
  }

  (* Default options: complete factorization with BPSW primality (`prove = false`) and `MathBudget.default`. *)
  val defaultOpts : opts

  (* ---- Integer factorization ---- *)

  (* `factor opts n` factors `n` into canonical prime powers according to `opts`.

     Equivalents: PARI/GP `factorint`; FLINT `fmpz_factor`; Mathematica `FactorInteger`; SymPy `factorint`. *)
  val factor : opts -> IntInf.int -> factorization

  (* `factorInt n` factors `n` completely using `defaultOpts`.

     Equivalents: PARI/GP `factorint(n)`. *)
  val factorInt : IntInf.int -> factorization

  (* `factorIntProven n` factors `n` completely with unconditional primality proofs on every factor.

     Equivalents: PARI/GP `factorint` with `factor_proven = 1`. *)
  val factorIntProven : IntInf.int -> factorization

  (* `factorRational opts r` factors nonzero rational `r` into signed prime powers (negative exponents for denominator primes).

     Raises: `MathError.Error` with `Domain` if `Rational.isZero r`.

     Equivalents: PARI/GP `factor(p/q)`. *)
  val factorRational : opts -> Rational.t -> {sign : int, factors : (IntInf.int * int) list, provenance : MathError.provenance}

  (* `factorBack f` multiplies `sign * prod p^e` back into an exact `IntInf.int`.

     Equivalents: PARI/GP `factorback`. *)
  val factorBack : factorization -> IntInf.int

  (* `factorBackList (pairs, modOpt)` multiplies `prod b_i^e_i` (optionally reduced modulo `m`).

     Equivalents: PARI/GP `factorback(fa, nf_or_mod)`. *)
  val factorBackList : (IntInf.int * int) list * IntInf.int option -> IntInf.int

  (* ---- Divisors and GCD / half-GCD ---- *)

  (* `divisors n` returns all positive divisors of `|n|` in ascending order.

     Raises: `MathError.Error` with `Domain` if `n = 0`.

     Equivalents: PARI/GP `divisors`; SymPy `divisors`; Mathematica `Divisors`. *)
  val divisors : IntInf.int -> IntInf.int vector

  (* `divisorsFactored n` returns each positive divisor of `|n|` paired with its prime factorization. *)
  val divisorsFactored : IntInf.int -> (IntInf.int * factorization) vector

  (* `divisorsLenstra (n, r, s)` returns all divisors `d` of `n` satisfying `d = r (mod s)` with `s > n^(1/3)` via Coppersmith/Lenstra.

     Raises: `MathError.Error` with `Domain` if `s <= 0` or `n <= 0`.

     Equivalents: PARI/GP `divisorslenstra`. *)
  val divisorsLenstra : IntInf.int * IntInf.int * IntInf.int -> IntInf.int list

  (* `gcd (a, b)` computes the non-negative greatest common divisor of `a` and `b` via Lehmer/binary GCD.

     Equivalents: PARI/GP `gcd`; FLINT `fmpz_gcd`. *)
  val gcd : IntInf.int * IntInf.int -> IntInf.int

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`.

     Equivalents: PARI/GP `gcdext`, `bezout`; FLINT `fmpz_xgcd`. *)
  val gcdExt : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}

  (* `halfGcd (a, b)` performs one Lehmer/Schonhage half-GCD step returning the `2x2` unimodular matrix `M` and reduced pair `(a', b')`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfGcd : IntInf.int * IntInf.int -> {m00 : IntInf.int, m01 : IntInf.int, m10 : IntInf.int, m11 : IntInf.int, a : IntInf.int, b : IntInf.int}

  (* `lcm (a, b)` computes the non-negative least common multiple of `a` and `b`.

     Equivalents: PARI/GP `lcm`; FLINT `fmpz_lcm`. *)
  val lcm : IntInf.int * IntInf.int -> IntInf.int

  (* `divRem (a, b)` returns Euclidean quotient and remainder `(q, r)` matching PARI's `divrem`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`.

     Equivalents: PARI/GP `divrem`. *)
  val divRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int
end
