(* Typed Magma V2.30 univariate polynomial ring facade (`H24`: `RngPol`),
   wrapping `IntPoly`, `RatPoly`, `PolyCtx`, and `PolyFactor` over `Z`, `Q`,
   finite fields, rational function fields `K(t)`, local rings `Z/p^k Z`,
   algebraic extensions, and `AlgClosure`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H24 (`RngUPol`). *)
signature MAGMA_RNG_POL =
sig
  (* Univariate polynomial ring parent handle over coefficient type `'a`. *)
  type 'a rng_upol

  (* Univariate polynomial element belonging to an `'a rng_upol`. *)
  type 'a rng_upol_elt = 'a PolyCtx.poly

  (* `PolynomialRing ctx` constructs the univariate polynomial ring `R[x]` over `ctx`.

     Equivalents: Magma V2.30 `PolynomialRing(R)`. *)
  val PolynomialRing : 'a RingCtx.field_ctx -> 'a rng_upol

  (* `Degree f` returns the degree of `f` (`~1` for zero).

     Equivalents: Magma V2.30 `Degree`. *)
  val Degree : 'a rng_upol_elt -> int

  (* `LeadingCoefficient (P, f)` returns the leading coefficient of `f` in `P`.

     Equivalents: Magma V2.30 `LeadingCoefficient`. *)
  val LeadingCoefficient : 'a rng_upol * 'a rng_upol_elt -> 'a

  (* `Derivative (P, f)` computes the formal derivative `f'` in `P`.

     Equivalents: Magma V2.30 `Derivative`. *)
  val Derivative : 'a rng_upol * 'a rng_upol_elt -> 'a rng_upol_elt

  (* `Gcd (P, f, g)` returns the monic GCD of `f` and `g` in `P`.

     Equivalents: Magma V2.30 `GCD`. *)
  val Gcd : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a rng_upol_elt

  (* `Xgcd (P, f, g)` returns `(g, u, v)` satisfying `u*f + v*g = gcd(f, g)` in `P`.

     Equivalents: Magma V2.30 `XGCD`. *)
  val Xgcd : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a rng_upol_elt * 'a rng_upol_elt * 'a rng_upol_elt

  (* `Resultant (P, f, g)` computes `Res(f, g)` in the base field of `P`.

     Equivalents: Magma V2.30 `Resultant`. *)
  val Resultant : 'a rng_upol * 'a rng_upol_elt * 'a rng_upol_elt -> 'a

  (* `Discriminant (P, f)` computes `Disc(f)` in the base field of `P`.

     Equivalents: Magma V2.30 `Discriminant`. *)
  val Discriminant : 'a rng_upol * 'a rng_upol_elt -> 'a

  (* `FactorizationQ f` factors `f in Q[x]` returning `(factors, leadCoeff)` in Magma multi-return order.

     Equivalents: Magma V2.30 `Factorization`. *)
  val FactorizationQ : RatPoly.t -> (RatPoly.t * int) list * Rational.t

  (* `FactorizationFF (ffctx, f)` factors `f in F_q[x]` returning `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorization`. *)
  val FactorizationFF : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -> ('a rng_upol_elt * int) list * 'a

  (* `FactorizationRatFuncQ f` factors `f in Q(t)[x]` returning `(factors, leadCoeff)`.

     Equivalents: Magma V2.30 `Factorization` over `FldFunRat`. *)
  val FactorizationRatFuncQ :
      Rational.t RatFunc.rfrac rng_upol_elt
      -> (Rational.t RatFunc.rfrac rng_upol_elt * int) list * Rational.t RatFunc.rfrac

  (* `FactorizationPrimePower {prime, exp, poly}` factors `poly` over local ring `(Z/prime^exp Z)[x]`.

     Equivalents: Magma V2.30 `Factorization` over `RngIntRes`. *)
  val FactorizationPrimePower :
      {prime : IntInf.int, exp : int, poly : IntPoly.t} -> PolyFactor.prime_power_factorization

  (* `FactorizationAlgClosure (ac, f)` splits `f` completely into linear factors over `AlgClosure`.

     Equivalents: Magma V2.30 `Factorization` over `FldAC`. *)
  val FactorizationAlgClosure :
      'k AlgClosure.closure * 'k AlgClosure.elt rng_upol_elt
      -> 'k AlgClosure.closure * (('k AlgClosure.elt rng_upol_elt * int) list * 'k AlgClosure.elt)

  (* `RootsFF (ffctx, f)` returns all roots of `f` in finite field `ffctx` with multiplicities.

     Equivalents: Magma V2.30 `Roots`. *)
  val RootsFF : 'a RingCtx.finite_field_ctx * 'a rng_upol_elt -> ('a * int) list

  (* `RootsAlgClosure (ac, f)` returns all roots of `f` in `AlgClosure` with multiplicities.

     Equivalents: Magma V2.30 `Roots` over `FldAC`. *)
  val RootsAlgClosure :
      'k AlgClosure.closure * 'k rng_upol_elt
      -> 'k AlgClosure.closure * ('k AlgClosure.elt * int) list
end
