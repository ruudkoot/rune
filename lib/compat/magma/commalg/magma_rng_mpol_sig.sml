(* Typed Magma V2.30 multivariate polynomial ring facade (`H25`: `RngMPol`),
   wrapping `MPoly` GCD, exact division, resultants, discriminants, evaluation,
   substitution, and multivariate factorization over `Z`, `Q`, `F_q`, and
   arbitrary `FieldCtx` domains.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H25 (`RngMPol`). *)
signature MAGMA_RNG_MPOL =
sig
  (* Multivariate polynomial ring parent handle over coefficient type `'a`. *)
  type 'a rng_mpol

  (* Multivariate polynomial element belonging to an `'a rng_mpol`. *)
  type 'a rng_mpol_elt = 'a MPoly.mpoly

  (* `PolynomialRing (fctx, vars)` constructs `K[vars_0, ..., vars_{n-1}]`.

     Equivalents: Magma V2.30 `PolynomialRing(K, n)`. *)
  val PolynomialRing : 'a RingCtx.field_ctx * string vector -> 'a rng_mpol

  (* `Rank P` returns the number of indeterminates of `P`.

     Equivalents: Magma V2.30 `Rank`. *)
  val Rank : 'a rng_mpol -> int

  (* `Name (P, i)` returns the `i`-th indeterminate `x_i` (0-based) of `P`.

     Equivalents: Magma V2.30 `P.i`. *)
  val Name : 'a rng_mpol * int -> 'a rng_mpol_elt

  (* `TotalDegree f` returns the total degree of `f` (`~1` for zero).

     Equivalents: Magma V2.30 `TotalDegree`. *)
  val TotalDegree : 'a rng_mpol_elt -> int

  (* `Degree (f, i)` returns the degree of `f` in variable `i`.

     Equivalents: Magma V2.30 `Degree`. *)
  val Degree : 'a rng_mpol_elt * int -> int

  (* `Derivative (P, f, i)` returns the partial derivative `df / dx_i`.

     Equivalents: Magma V2.30 `Derivative`. *)
  val Derivative : 'a rng_mpol * 'a rng_mpol_elt * int -> 'a rng_mpol_elt

  (* `Evaluate (P, f, pt)` evaluates `f` at coordinate vector `pt`.

     Equivalents: Magma V2.30 `Evaluate`. *)
  val Evaluate : 'a rng_mpol * 'a rng_mpol_elt * 'a vector -> 'a

  (* `IsDivisibleBy (P, a, b)` returns `(true, q)` if `b | a` in `P`, else `(false, zero)`.

     Equivalents: Magma V2.30 `IsDivisibleBy`. *)
  val IsDivisibleBy : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -> bool * 'a rng_mpol_elt

  (* `Gcd (P, a, b)` computes the canonical multivariate GCD in `P`.

     Equivalents: Magma V2.30 `GCD`. *)
  val Gcd : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt -> 'a rng_mpol_elt

  (* `GcdInt (a, b)` computes the exact multivariate GCD in `Z[x_1, ..., x_n]`.

     Equivalents: Magma V2.30 `GCD`. *)
  val GcdInt : IntInf.int rng_mpol_elt * IntInf.int rng_mpol_elt -> IntInf.int rng_mpol_elt

  (* `Resultant (P, a, b, varIdx)` computes `Res_{x_{varIdx}}(a, b)` in `P`.

     Equivalents: Magma V2.30 `Resultant`. *)
  val Resultant : 'a rng_mpol * 'a rng_mpol_elt * 'a rng_mpol_elt * int -> 'a rng_mpol_elt

  (* `Discriminant (P, f, varIdx)` computes `Disc_{x_{varIdx}}(f)` in `P`.

     Equivalents: Magma V2.30 `Discriminant`. *)
  val Discriminant : 'a rng_mpol * 'a rng_mpol_elt * int -> 'a rng_mpol_elt

  (* `FactorizationQ f` factors `f in Q[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorization`. *)
  val FactorizationQ : Rational.t rng_mpol_elt -> (Rational.t rng_mpol_elt * int) list * Rational.t

  (* `FactorizationFF (ffctx, f)` factors `f in F_q[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorization`. *)
  val FactorizationFF : 'a RingCtx.finite_field_ctx * 'a rng_mpol_elt -> ('a rng_mpol_elt * int) list * 'a

  (* `FactorizationAlgExtQ (minPoly, f)` factors `f in Q(alpha)[x_1, ..., x_n]` returning `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorization`. *)
  val FactorizationAlgExtQ :
      RatPoly.t * Rational.t PolyCtx.poly rng_mpol_elt
      -> (Rational.t PolyCtx.poly rng_mpol_elt * int) list * Rational.t PolyCtx.poly
end
