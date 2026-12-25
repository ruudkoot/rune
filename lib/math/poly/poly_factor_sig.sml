(* Exact univariate factorization over `Z[x]` and `Q[x]`, root bounds, Sturm
   counting, VCA real root isolation, and complex root certification.

   Uses Hensel lifting and van Hoeij LLL recombination for factorization,
   Vincent-Collins-Akritas (VCA) for real root isolation, and Schonhage /
   Aberth-Ehrlich / Krawczyk certification for complex roots.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factor`, `polisirreducible`, `polrootsbound`,
   `polsturm`, `polrootsreal`, `polroots`; FLINT `fmpz_poly_factor`,
   `arb_fmpz_poly`; SageMath `Polynomial.factor`, `Polynomial.roots`. *)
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
end
