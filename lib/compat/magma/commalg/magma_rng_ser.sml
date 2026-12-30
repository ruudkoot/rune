(* Typed Magma V2.30 power, Laurent, and Puiseux series facade (`H51`: `RngSer`),
   dispatching directly to `PuiseuxSeries`.

   Implements: MAGMA_RNG_SER *)
structure MagmaRngSer :> MAGMA_RNG_SER =
struct
  type 'a rng_ser_laur = {
    field : 'a RingCtx.field_ctx,
    defaultPrec : int
  }

  type 'a rng_ser_puis = {
    field : 'a RingCtx.field_ctx,
    defaultPrec : int
  }

  fun LaurentSeriesRing (fctx : 'a RingCtx.field_ctx, defaultPrec : int) : 'a rng_ser_laur =
    if defaultPrec < 0 then
      MathError.raiseError (MathError.Domain, "MagmaRngSer.LaurentSeriesRing",
        "default precision must be non-negative")
    else
      {field = fctx, defaultPrec = defaultPrec}

  fun PuiseuxSeriesRing (fctx : 'a RingCtx.field_ctx, defaultPrec : int) : 'a rng_ser_puis =
    if defaultPrec < 0 then
      MathError.raiseError (MathError.Domain, "MagmaRngSer.PuiseuxSeriesRing",
        "default precision must be non-negative")
    else
      {field = fctx, defaultPrec = defaultPrec}

  fun Valuation (s : 'a PuiseuxSeries.pser) : Rational.t =
    PuiseuxSeries.valuation s

  fun ExponentDenominator (s : 'a PuiseuxSeries.pser) : int =
    PuiseuxSeries.ramification s

  fun AbsolutePrecision (s : 'a PuiseuxSeries.pser) : Rational.t =
    PuiseuxSeries.absPrec s

  fun RelativePrecision (s : 'a PuiseuxSeries.pser) : Rational.t =
    PuiseuxSeries.relPrec s

  fun Coefficient (r : 'a rng_ser_puis, s : 'a PuiseuxSeries.pser, q : Rational.t) : 'a =
    PuiseuxSeries.coeff (#ring (#field r)) (s, q)

  fun Derivative (r : 'a rng_ser_puis, s : 'a PuiseuxSeries.pser) : 'a PuiseuxSeries.pser =
    PuiseuxSeries.deriv (#field r) s

  fun Integral (r : 'a rng_ser_puis, s : 'a PuiseuxSeries.pser) : 'a PuiseuxSeries.pser =
    PuiseuxSeries.intFormal (#field r) s

  fun Reversion
        (r : 'a rng_ser_puis, rootFn : 'a * int -> 'a option, s : 'a PuiseuxSeries.pser)
        : 'a PuiseuxSeries.pser =
    PuiseuxSeries.reversion (#field r) rootFn s

  fun Roots
        (ac : 'k AlgClosure.closure,
         poly : 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly,
         precTerms : int)
        : 'k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * int) list =
    PuiseuxSeries.puiseuxRoots (ac, poly, precTerms)

  fun Factorization
        (ac : 'k AlgClosure.closure,
         poly : 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly,
         precTerms : int)
        : 'k AlgClosure.closure
          * (('k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int) list
             * 'k AlgClosure.elt PuiseuxSeries.pser) =
    let
      val (ac', (lc, facs)) = PuiseuxSeries.factor (ac, poly, precTerms)
    in
      (ac', (facs, lc))
    end
end
