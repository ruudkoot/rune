(* Sparse multivariate polynomials over any `RingCtx`, multivariate
   substitution, differential operators (`diffop`), exact division, Zippel/EEZ
   and subresultant multivariate GCD, multivariate resultants and
   discriminants, and multivariate factorization over `Z`, `Q`, finite fields,
   and arbitrary `FieldCtx` domains.

   Area: Mathematics

   Equivalents: Magma `PolynomialRing`, `GCD`, `ExactQuotient`, `Resultant`,
   `Discriminant`, `Factorization`; PARI/GP `substvec`, `diffop`, `variables`,
   `factor`; FLINT `fmpz_mpoly.h`, `fmpq_mpoly.h`; SageMath `MPolynomialRing`. *)
signature MPOLY_CTX =
sig
  (* Sparse canonical multivariate polynomial over coefficient type `'a`. *)
  type 'a mpoly

  (* Monomial exponent tuple `[e_0, ..., e_{n-1}]`. *)
  type mono = int vector

  (* Variable ordering descriptor. *)
  type ring_spec = {vars : string vector}

  (* ---- Construction and inspection ---- *)

  (* `zero spec` returns the zero multivariate polynomial in `spec`. *)
  val zero : ring_spec -> 'a mpoly

  (* `const ctx (spec, c)` returns the constant polynomial `c`. *)
  val const : 'a RingCtx.ring_ctx -> ring_spec * 'a -> 'a mpoly

  (* `var ctx (spec, idx)` returns the `idx`-th indeterminate `x_idx`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of bounds. *)
  val var : 'a RingCtx.ring_ctx -> ring_spec * int -> 'a mpoly

  (* `fromTerms ctx (spec, terms)` builds a canonical multivariate polynomial from `(coeff, mono)` terms.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid monomials. *)
  val fromTerms : 'a RingCtx.ring_ctx -> ring_spec * ('a * mono) list -> 'a mpoly

  (* `toTerms p` extracts canonical sorted `(coeff, mono)` pairs. *)
  val toTerms : 'a mpoly -> ('a * mono) list

  (* `spec p` returns the variable descriptor of `p`. *)
  val spec : 'a mpoly -> ring_spec

  (* `isZero p` returns `true` iff `p` has no nonzero terms. *)
  val isZero : 'a mpoly -> bool

  (* `totalDegree p` returns the total degree of `p` (`~1` for zero). *)
  val totalDegree : 'a mpoly -> int

  (* `degreeIn (p, varIdx)` returns the degree of `p` in variable `varIdx` (`~1` for zero).

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds. *)
  val degreeIn : 'a mpoly * int -> int

  (* `variables p` returns the list of variable names appearing with positive degree in `p`.

     Equivalents: PARI/GP `variables`. *)
  val variables : 'a mpoly -> string list

  (* `equal ctx (a, b)` tests equality of `a` and `b` over `ctx`. *)
  val equal : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> bool

  (* `compare ctx (a, b)` orders `a` and `b` canonically by GrevLex terms and coefficients. *)
  val compare : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> order

  (* `toString ctx p` formats `p` in canonical ASCII polynomial notation. *)
  val toString : 'a RingCtx.ring_ctx -> 'a mpoly -> string

  (* ---- Arithmetic, calculus, evaluation, and substitution ---- *)

  (* `add ctx (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val add : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `sub ctx (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val sub : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a mpoly -> 'a mpoly

  (* `scale ctx (c, a)` returns `c * a`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a mpoly -> 'a mpoly

  (* `mul ctx (a, b)` returns `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `pow ctx (a, e)` returns `a^e` for `e >= 0`.

     Raises: `MathError.Error` with `Domain` if `e < 0`. *)
  val pow : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly

  (* `deriv ctx (p, varIdx)` computes the partial derivative `dp / dx_{varIdx}`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly

  (* `eval ctx (p, vals)` evaluates `p` at point `vals`.

     Raises: `MathError.Error` with `DimensionMismatch` if `vals` length mismatches `p`. *)
  val eval : 'a RingCtx.ring_ctx -> 'a mpoly * 'a vector -> 'a

  (* `substVec ctx (p, varIndices, replacements)` performs simultaneous parallel substitution of multiple variables.

     Raises: `MathError.Error` with `DimensionMismatch`, `Domain`, or `RingMismatch` on invalid inputs.

     Equivalents: PARI/GP `substvec`. *)
  val substVec : 'a RingCtx.ring_ctx -> 'a mpoly * int vector * 'a mpoly vector -> 'a mpoly

  (* `diffOp ctx {expr, derivs, order}` applies the derivation `D = sum derivs_i * d/dx_i` `order` times to `expr`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `RingMismatch` on invalid inputs.

     Equivalents: PARI/GP `diffop`. *)
  val diffOp : 'a RingCtx.ring_ctx -> {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} -> 'a mpoly

  (* ---- Exact division, multivariate GCD, resultants, and discriminants ---- *)

  (* `exactDivInt (a, b)` returns `SOME q` with `a = q * b` in `Z[x_1, ..., x_n]`, or `NONE`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `IsDivisibleBy`, `ExactQuotient`. *)
  val exactDivInt : IntInf.int mpoly * IntInf.int mpoly -> IntInf.int mpoly option

  (* `exactDivField ctx (a, b)` returns `SOME q` with `a = q * b` in `K[x_1, ..., x_n]`, or `NONE`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `IsDivisibleBy`, `ExactQuotient`. *)
  val exactDivField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly option

  (* `exactDivDomain ctx (a, b)` returns `SOME q` with `a = q * b` over integral domain `ctx`, or `NONE`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ. *)
  val exactDivDomain : 'a RingCtx.integral_domain_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly option

  (* `gcdInt (a, b)` computes the exact canonical GCD in `Z[x_1, ..., x_n]` via Zippel sparse modular GCD with PRS fallback.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `GCD`; FLINT `fmpz_mpoly_gcd`. *)
  val gcdInt : IntInf.int mpoly * IntInf.int mpoly -> IntInf.int mpoly

  (* `gcdRat (a, b)` computes the canonical GrevLex-monic GCD in `Q[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `GCD`; FLINT `fmpq_mpoly_gcd`. *)
  val gcdRat : Rational.t mpoly * Rational.t mpoly -> Rational.t mpoly

  (* `gcdFiniteField ctx (a, b)` computes the GrevLex-monic GCD in `F_q[x_1, ..., x_n]` via EEZ-GCD and subresultant PRS.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `GCD`; FLINT `fq_nmod_mpoly_gcd`. *)
  val gcdFiniteField : 'a RingCtx.finite_field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `gcdField ctx (a, b)` computes the GrevLex-monic GCD in `K[x_1, ..., x_n]` over any exact field `ctx` via subresultant PRS.

     Raises: `MathError.Error` with `RingMismatch` if variable specs differ.

     Equivalents: Magma `GCD`. *)
  val gcdField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `resultantInt (a, b, varIdx)` computes the exact multivariate resultant `Res_{x_{varIdx}}(a, b)` in `Z[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on mismatched specs or invalid `varIdx`.

     Equivalents: Magma `Resultant`; FLINT `fmpz_mpoly_resultant`. *)
  val resultantInt : IntInf.int mpoly * IntInf.int mpoly * int -> IntInf.int mpoly

  (* `resultantField ctx (a, b, varIdx)` computes `Res_{x_{varIdx}}(a, b)` in `K[x_1, ..., x_n]` via Collins subresultant PRS.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on mismatched specs or invalid `varIdx`.

     Equivalents: Magma `Resultant`. *)
  val resultantField : 'a RingCtx.field_ctx -> 'a mpoly * 'a mpoly * int -> 'a mpoly

  (* `discriminantInt (p, varIdx)` computes `Disc_{x_{varIdx}}(p)` in `Z[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds.

     Equivalents: Magma `Discriminant`; FLINT `fmpz_mpoly_discriminant`. *)
  val discriminantInt : IntInf.int mpoly * int -> IntInf.int mpoly

  (* `discriminantField ctx (p, varIdx)` computes `Disc_{x_{varIdx}}(p)` in `K[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `Domain` if `varIdx` is out of bounds.

     Equivalents: Magma `Discriminant`. *)
  val discriminantField : 'a RingCtx.field_ctx -> 'a mpoly * int -> 'a mpoly

  (* ---- Multivariate factorization ---- *)

  (* `factorIntMPoly p` completely factors a multivariate integer polynomial over `Z[x_1, ..., x_n]`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: PARI/GP `factor` on multivariate polynomials; FLINT `fmpz_mpoly_factor`. *)
  val factorIntMPoly : IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list

  (* `factorRat p` completely factors `p` over `Q[x_1, ..., x_n]` into `(leadCoeff, [(irredMonic, mult)])`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization`; FLINT `fmpq_mpoly_factor`. *)
  val factorRat : Rational.t mpoly -> Rational.t * (Rational.t mpoly * int) list

  (* `factorFiniteField ctx p` completely factors `p` over `F_q[x_1, ..., x_n]` via multivariate Hensel lifting and recombination.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization`; FLINT `fq_nmod_mpoly_factor`. *)
  val factorFiniteField : 'a RingCtx.finite_field_ctx -> 'a mpoly -> 'a * ('a mpoly * int) list

  (* `factorField ctx factorUni p` factors `p` over `K[x_1, ..., x_n]` given univariate factorizer `factorUni` for `K[x]`.

     Raises: `MathError.Error` with `Domain` if `p` is zero.

     Equivalents: Magma `Factorization`. *)
  val factorField :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      -> 'a mpoly
      -> 'a * ('a mpoly * int) list

  (* `factorAlgExtQ minPoly p` factors `p` over `Q(alpha)[x_1, ..., x_n]` where `alpha` has irreducible minimal polynomial `minPoly` over `Q`.

     Raises: `MathError.Error` with `Domain` or `NotIrreducible` on invalid inputs.

     Equivalents: Magma `Factorization` over number fields. *)
  val factorAlgExtQ :
      RatPoly.t
      -> Rational.t PolyCtx.poly mpoly
      -> Rational.t PolyCtx.poly * (Rational.t PolyCtx.poly mpoly * int) list

  (* ---- Runtime algebraic contexts ---- *)

  (* `ringCtx (ctx, spec)` exposes `R[x_1, ..., x_n]` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : 'a RingCtx.ring_ctx * ring_spec -> 'a mpoly RingCtx.ring_ctx

  (* `integralDomainCtx (ctx, spec)` exposes `K[x_1, ..., x_n]` over field `ctx` as a `RingCtx.integral_domain_ctx`. *)
  val integralDomainCtx : 'a RingCtx.field_ctx * ring_spec -> 'a mpoly RingCtx.integral_domain_ctx
end
