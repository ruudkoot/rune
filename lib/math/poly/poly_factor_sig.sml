(* Exact univariate factorization over `Z[x]`, `Q[x]`, rational function fields
   `K(t)[x]`, local rings `(Z/p^k Z)[x]`, algebraic extensions `Q(alpha)[x]`,
   and `AlgClosure`, plus root bounds, Sturm counting, VCA real root isolation,
   and certified complex roots.

   Uses Hensel lifting and van Hoeij LLL recombination over `Z[x]`/`Q[x]`,
   Gauss content and bivariate factorization over `K(t)[x]`, Weierstrass
   preparation and Hensel lifting over `(Z/p^k Z)[x]`, Trager norm
   factorization over `Q(alpha)[x]`, Vincent-Collins-Akritas (VCA) for real
   root isolation, and Aberth-Ehrlich / Krawczyk certification for complex
   roots.

   Area: Mathematics

   Equivalents: Magma `Factorization`, `Roots`; PARI/GP `factor`,
   `polisirreducible`, `polrootsbound`, `polsturm`, `polrootsreal`, `polroots`;
   FLINT `fmpz_poly_factor`, `arb_fmpz_poly`; SageMath `Polynomial.factor`,
   `Polynomial.roots`. *)
signature POLY_FACTOR =
sig
  (* Result of Hensel factorization over local ring `(Z/p^k Z)[x]`. *)
  type prime_power_factorization = {
    pVal : int,
    unitPoly : IntPoly.t,
    factors : (IntPoly.t * int) list
  }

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

  (* ---- Factorization over `K(t)[x]`, `(Z/p^k Z)[x]`, `Q(alpha)[x]`, and `AlgClosure` ---- *)

  (* `factorRatFuncQ p` factors `p in Q(t)[x]` into `(leadCoeff, [(irredMonic, mult)])` via Gauss content and bivariate factoring.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization` over `FldFunRat`. *)
  val factorRatFuncQ :
      Rational.t RatFunc.rfrac PolyCtx.poly
      -> Rational.t RatFunc.rfrac * (Rational.t RatFunc.rfrac PolyCtx.poly * int) list

  (* `factorRatFuncFiniteField ffctx p` factors `p in F_q(t)[x]` via Gauss content and bivariate finite-field factoring.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization` over `FldFunRat`. *)
  val factorRatFuncFiniteField :
      'a RingCtx.finite_field_ctx
      -> 'a RatFunc.rfrac PolyCtx.poly
      -> 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list

  (* `factorRatFuncField fctx factorUni p` factors `p in K(t)[x]` using base-field univariate factorizer `factorUni`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization` over `FldFunRat`. *)
  val factorRatFuncField :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a RatFunc.rfrac PolyCtx.poly
      -> 'a RatFunc.rfrac * ('a RatFunc.rfrac PolyCtx.poly * int) list

  (* `factorModPrimePower {prime, exp, poly}` factors `poly` over local ring `(Z/prime^exp Z)[x]` via Weierstrass preparation and Hensel lifting.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `prime` is not prime, `exp < 1`, or `poly` vanishes mod `prime^exp`.

     Equivalents: Magma `Factorization` over `RngIntRes`; PARI/GP `polhensellift`. *)
  val factorModPrimePower :
      {prime : IntInf.int, exp : int, poly : IntPoly.t} -> prime_power_factorization

  (* `factorAlgExtQ (minPoly, p)` factors `p in Q(alpha)[x]` where `minPoly` is irreducible over `Q` via Trager's norm algorithm.

     Raises: `MathError.Error` with `NotIrreducible` or `Domain` on invalid inputs.

     Equivalents: Magma `Factorization` over `FldNum`. *)
  val factorAlgExtQ :
      RatPoly.t * Rational.t PolyCtx.poly PolyCtx.poly
      -> Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly PolyCtx.poly * int) list

  (* `factorAlgClosure (ac, p)` splits `p` over algebraic closure `ac` into `(ac', (leadCoeff, [(x - r_i, mult)]))`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization` over `FldAC`. *)
  val factorAlgClosure :
      'k AlgClosure.closure * 'k AlgClosure.elt PolyCtx.poly
      -> 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt PolyCtx.poly * int) list)

  (* `splitAlgClosure (ac, p)` lifts base-field polynomial `p in K[x]` into `ac` and returns `(ac', (leadCoeff, [(root, mult)]))`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Roots` over `FldAC`. *)
  val splitAlgClosure :
      'k AlgClosure.closure * 'k PolyCtx.poly
      -> 'k AlgClosure.closure * ('k AlgClosure.elt * ('k AlgClosure.elt * int) list)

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
