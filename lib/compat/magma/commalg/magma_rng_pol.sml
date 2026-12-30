(* Typed Magma V2.30 univariate polynomial ring facade (`H24`: `RngPol`),
   dispatching directly to `PolyCtx` and `PolyFactor`.

   Implements: MAGMA_RNG_POL *)
structure MagmaRngPol :> MAGMA_RNG_POL =
struct
  type 'a rng_upol = 'a RingCtx.field_ctx
  type 'a rng_upol_elt = 'a PolyCtx.poly

  fun PolynomialRing (fctx : 'a RingCtx.field_ctx) : 'a rng_upol = fctx

  fun Degree (f : 'a rng_upol_elt) : int = PolyCtx.degree f

  fun LeadingCoefficient (p : 'a rng_upol, f : 'a rng_upol_elt) : 'a =
    let
      val rCtx = #ring p
      val nf = PolyCtx.normalize rCtx f
      val n = Vector.length nf
    in
      if n = 0 then #zero rCtx else Vector.sub (nf, n - 1)
    end

  fun Derivative (p : 'a rng_upol, f : 'a rng_upol_elt) : 'a rng_upol_elt =
    PolyCtx.deriv (#ring p) f

  fun Gcd (p : 'a rng_upol, f : 'a rng_upol_elt, g : 'a rng_upol_elt) : 'a rng_upol_elt =
    PolyCtx.gcd p (f, g)

  fun Xgcd (p : 'a rng_upol, f : 'a rng_upol_elt, g : 'a rng_upol_elt)
        : 'a rng_upol_elt * 'a rng_upol_elt * 'a rng_upol_elt =
    let
      val {g = d, u, v} = PolyCtx.gcdExt p (f, g)
    in
      (d, u, v)
    end

  fun Resultant (p : 'a rng_upol, f : 'a rng_upol_elt, g : 'a rng_upol_elt) : 'a =
    PolyCtx.resultant p (f, g)

  fun Discriminant (p : 'a rng_upol, f : 'a rng_upol_elt) : 'a =
    PolyCtx.disc p f

  fun FactorizationQ (f : RatPoly.t) : (RatPoly.t * int) list * Rational.t =
    let
      val (lc, facs) = PolyFactor.factorRatPoly f
    in
      (facs, lc)
    end

  fun FactorizationFF (ffctx : 'a RingCtx.finite_field_ctx, f : 'a rng_upol_elt)
        : ('a rng_upol_elt * int) list * 'a =
    let
      val (lc, facs) = PolyCtx.factorFiniteField ffctx f
    in
      (facs, lc)
    end

  fun FactorizationRatFuncQ (f : Rational.t RatFunc.rfrac rng_upol_elt)
        : (Rational.t RatFunc.rfrac rng_upol_elt * int) list * Rational.t RatFunc.rfrac =
    let
      val (lc, facs) = PolyFactor.factorRatFuncQ f
    in
      (facs, lc)
    end

  fun FactorizationPrimePower (args : {prime : IntInf.int, exp : int, poly : IntPoly.t})
        : PolyFactor.prime_power_factorization =
    PolyFactor.factorModPrimePower args

  fun FactorizationAlgClosure
        (ac : 'k AlgClosure.closure, f : 'k AlgClosure.elt rng_upol_elt)
        : 'k AlgClosure.closure * (('k AlgClosure.elt rng_upol_elt * int) list * 'k AlgClosure.elt) =
    let
      val (ac', (lc, facs)) = PolyFactor.factorAlgClosure (ac, f)
    in
      (ac', (facs, lc))
    end

  fun RootsFF (ffctx : 'a RingCtx.finite_field_ctx, f : 'a rng_upol_elt) : ('a * int) list =
    PolyCtx.rootsFiniteField ffctx f

  fun RootsAlgClosure (ac : 'k AlgClosure.closure, f : 'k rng_upol_elt)
        : 'k AlgClosure.closure * ('k AlgClosure.elt * int) list =
    let
      val (ac', (_, roots)) = PolyFactor.splitAlgClosure (ac, f)
    in
      (ac', roots)
    end
end
