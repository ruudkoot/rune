(* Exact univariate factorization over `Z[x]` and `Q[x]`, root bounds, Sturm
   counting, VCA real root isolation, complex root certification, and Pade/CF.

   Uses Hensel lifting and van Hoeij LLL recombination for factorization,
   Vincent-Collins-Akritas (VCA) for real root isolation, Schonhage /
   Aberth-Ehrlich / Krawczyk certification for complex roots, and continued
   fractions / Pade rational approximation.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factor`, `polisirreducible`, `polrootsbound`,
   `polsturm`, `polrootsreal`, `polroots`, `contfrac`, `contfracpnqn`,
   `bestappr`, `bestapprPade`; FLINT `fmpz_poly_factor`, `arb_fmpz_poly`;
   SageMath `Polynomial.factor`, `Polynomial.roots`. *)
signature POLY_FACTOR =
sig
  (* ---- Factorization over `Z[x]` and `Q[x]` ---- *)

  (* `factorIntPoly p` factors `p in Z[x]` into `(content, [(irredPrimitive, mult)])` via Hensel + van Hoeij LLL.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `factor(P)`; FLINT `fmpz_poly_factor`; SymPy `factor_list`. *)
  val factorIntPoly : IntPoly.t -> IntInf.int * (IntPoly.t * int) list

  (* `factorRatPoly p` factors `p in Q[x]` into `(leadCoeff, [(irredMonic, mult)])`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `factor(P)`; FLINT `fmpq_poly_factor`. *)
  val factorRatPoly : RatPoly.t -> Rational.t * (RatPoly.t * int) list

  (* `isIrreducibleInt p` tests irreducibility of primitive `p in Z[x]`.

     Equivalents: PARI/GP `polisirreducible`. *)
  val isIrreducibleInt : IntPoly.t -> bool

  (* `isIrreducibleRat p` tests irreducibility of `p in Q[x]`. *)
  val isIrreducibleRat : RatPoly.t -> bool

  (* ---- Root bounds, Sturm sequences, real and complex roots ---- *)

  (* `rootsBound prec p` computes a sharp certified upper bound (Fujiwara/Cauchy/Graeffe) on `max |z|` over roots of `p`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `polrootsbound`. *)
  val rootsBound : int -> RatPoly.t -> RealBall.t

  (* `sturmCount (p, rangeOpt)` returns the exact number of distinct real roots of `p` in `(a, b]` (or `(-oo, +oo)` when `NONE`).

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `polsturm`; SymPy `count_roots`. *)
  val sturmCount : RatPoly.t * (Rational.t * Rational.t) option -> int

  (* `rootsReal prec (p, rangeOpt)` computes certified ascending `RealBall.t` enclosures of all real roots of `p` in `[a, b]` (with multiplicities).

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `polrootsreal`; FLINT `arb_fmpz_poly_complex_roots`. *)
  val rootsReal : int -> RatPoly.t * (Rational.t * Rational.t) option -> (RealBall.t * int) list

  (* `rootsComplex prec p` computes certified `ComplexBall.t` enclosures of all complex roots of `p` with multiplicities.

     Uses square-free decomposition, Aberth-Ehrlich iteration, and Krawczyk / Smith disk certification.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `polroots`; FLINT `arb_fmpz_poly_complex_roots`. *)
  val rootsComplex : int -> RatPoly.t -> (ComplexBall.t * int) list

  (* `rootsComplexBall prec coeffs` computes certified roots of an arbitrary-precision complex ball polynomial `sum c_k z^k`.

     Equivalents: PARI/GP `polroots` on `t_REAL`/`t_COMPLEX` polynomials. *)
  val rootsComplexBall : int -> ComplexBall.t vector -> ComplexBall.t list

  (* ---- Continued fractions and Pade / rational approximation ---- *)

  (* `contFracRat r` returns the exact canonical finite simple continued fraction `[a_0, a_1, ..., a_k]` of rational `r`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracRat : Rational.t -> IntInf.int list

  (* `contFracBall (x, maxTerms)` extracts provably determined simple continued fraction quotients of `x`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracBall : RealBall.t * int -> IntInf.int list

  (* `contFracPnqn (terms, keepAll)` computes convergents `(p_k, q_k)` from partial quotients `terms`.

     Equivalents: PARI/GP `contfracpnqn`. *)
  val contFracPnqn : IntInf.int list * bool -> (IntInf.int * IntInf.int) list

  (* `bestAppr (x, maxDenom)` finds the best rational approximation `p/q` (`1 <= q <= maxDenom`) to `x`.

     Raises: `MathError.Error` with `Domain` if `maxDenom < 1` or `x` is non-finite.

     Equivalents: PARI/GP `bestappr`. *)
  val bestAppr : RealBall.t * IntInf.int -> Rational.t

  (* `bestApprPade {series, numDeg, denDeg}` computes the `[numDeg / denDeg]` Pade rational approximant `(P, Q)` of `series`.

     Raises: `MathError.Error` with `Domain` if degrees are negative or `Precision` if `series` is too short.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestApprPade : {series : Rational.t vector, numDeg : int, denDeg : int} -> RatPoly.t * RatPoly.t
end
