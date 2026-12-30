(* Typed Magma V2.30 algebraic power series ring facade (`H53`: `RngPowAlg`),
   dispatching directly to `AlgSeries`.

   Implements: MAGMA_RNG_POW_ALG *)
structure MagmaRngPowAlg :> MAGMA_RNG_POW_ALG =
struct
  type 'a rng_pow_alg = {
    field : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec
  }

  fun AlgebraicPowerSeriesDomain (fctx : 'a RingCtx.field_ctx, vars : string vector)
        : 'a rng_pow_alg =
    {field = fctx, spec = {vars = vars}}

  fun AlgebraicPowerSeries
        (d : 'a rng_pow_alg,
         {poly, initApprox, initPrec}
           : {poly : 'a MPoly.mpoly, initApprox : 'a MPoly.mpoly, initPrec : int})
        : 'a AlgSeries.aser =
    AlgSeries.fromImplicit (#field d)
      {spec = #spec d, poly = poly, initApprox = initApprox, initPrec = initPrec}

  fun PolyToSeries (d : 'a rng_pow_alg, p : 'a MPoly.mpoly) : 'a AlgSeries.aser =
    AlgSeries.fromPoly (#field d) p

  fun DefiningPolynomial (s : 'a AlgSeries.aser) : 'a MPoly.mpoly =
    AlgSeries.definingPoly s

  fun Expand (d : 'a rng_pow_alg, s : 'a AlgSeries.aser, deg : int) : 'a MPoly.mpoly =
    AlgSeries.expand (#field d) (s, deg)

  fun IsEqual (d : 'a rng_pow_alg, a : 'a AlgSeries.aser, b : 'a AlgSeries.aser) : bool =
    AlgSeries.equal (#field d) (a, b)

  fun Add (d : 'a rng_pow_alg, a : 'a AlgSeries.aser, b : 'a AlgSeries.aser)
        : 'a AlgSeries.aser =
    AlgSeries.add (#field d) (a, b)

  fun Mul (d : 'a rng_pow_alg, a : 'a AlgSeries.aser, b : 'a AlgSeries.aser)
        : 'a AlgSeries.aser =
    AlgSeries.mul (#field d) (a, b)

  fun Evaluate (d : 'a rng_pow_alg, s : 'a AlgSeries.aser, replacements : 'a MPoly.mpoly vector)
        : 'a AlgSeries.aser =
    AlgSeries.subst (#field d) (s, replacements)
end
