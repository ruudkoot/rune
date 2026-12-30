(* Typed Magma V2.30 multivariate polynomial ring facade (`H25`: `RngMPol`),
   dispatching directly to `MPoly`.

   Implements: MAGMA_RNG_MPOL *)
structure MagmaRngMPol :> MAGMA_RNG_MPOL =
struct
  type 'a rng_mpol = {
    field : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec
  }

  type 'a rng_mpol_elt = 'a MPoly.mpoly

  fun PolynomialRing (fctx : 'a RingCtx.field_ctx, vars : string vector) : 'a rng_mpol =
    {field = fctx, spec = {vars = vars}}

  fun Rank (p : 'a rng_mpol) : int =
    Vector.length (#vars (#spec p))

  fun Name (p : 'a rng_mpol, i : int) : 'a rng_mpol_elt =
    MPoly.var (#ring (#field p)) (#spec p, i)

  fun TotalDegree (f : 'a rng_mpol_elt) : int =
    MPoly.totalDegree f

  fun Degree (f : 'a rng_mpol_elt, i : int) : int =
    MPoly.degreeIn (f, i)

  fun Derivative (p : 'a rng_mpol, f : 'a rng_mpol_elt, i : int) : 'a rng_mpol_elt =
    MPoly.deriv (#ring (#field p)) (f, i)

  fun Evaluate (p : 'a rng_mpol, f : 'a rng_mpol_elt, pt : 'a vector) : 'a =
    MPoly.eval (#ring (#field p)) (f, pt)

  fun IsDivisibleBy (p : 'a rng_mpol, a : 'a rng_mpol_elt, b : 'a rng_mpol_elt)
        : bool * 'a rng_mpol_elt =
    case MPoly.exactDivField (#field p) (a, b) of
      SOME q => (true, q)
    | NONE => (false, MPoly.zero (#spec p))

  fun Gcd (p : 'a rng_mpol, a : 'a rng_mpol_elt, b : 'a rng_mpol_elt) : 'a rng_mpol_elt =
    MPoly.gcdField (#field p) (a, b)

  fun GcdInt (a : IntInf.int rng_mpol_elt, b : IntInf.int rng_mpol_elt)
        : IntInf.int rng_mpol_elt =
    MPoly.gcdInt (a, b)

  fun Resultant (p : 'a rng_mpol, a : 'a rng_mpol_elt, b : 'a rng_mpol_elt, varIdx : int)
        : 'a rng_mpol_elt =
    MPoly.resultantField (#field p) (a, b, varIdx)

  fun Discriminant (p : 'a rng_mpol, f : 'a rng_mpol_elt, varIdx : int) : 'a rng_mpol_elt =
    MPoly.discriminantField (#field p) (f, varIdx)

  fun FactorizationQ (f : Rational.t rng_mpol_elt)
        : (Rational.t rng_mpol_elt * int) list * Rational.t =
    let
      val (lc, facs) = MPoly.factorRat f
    in
      (facs, lc)
    end

  fun FactorizationFF (ffctx : 'a RingCtx.finite_field_ctx, f : 'a rng_mpol_elt)
        : ('a rng_mpol_elt * int) list * 'a =
    let
      val (lc, facs) = MPoly.factorFiniteField ffctx f
    in
      (facs, lc)
    end

  fun FactorizationAlgExtQ
        (minPoly : RatPoly.t, f : Rational.t PolyCtx.poly rng_mpol_elt)
        : (Rational.t PolyCtx.poly rng_mpol_elt * int) list * Rational.t PolyCtx.poly =
    let
      val (lc, facs) = MPoly.factorAlgExtQ minPoly f
    in
      (facs, lc)
    end
end
