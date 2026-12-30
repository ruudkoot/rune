(* Typed Magma V2.30 lazy power series ring facade (`H52`: `RngLaz`),
   dispatching directly to pure immutable `LazySeries`.

   Implements: MAGMA_RNG_LAZ *)
structure MagmaRngLaz :> MAGMA_RNG_LAZ =
struct
  type 'a rng_laz = {
    field : 'a RingCtx.field_ctx,
    spec : MPoly.ring_spec
  }

  fun LazyPowerSeriesRing (fctx : 'a RingCtx.field_ctx, vars : string vector) : 'a rng_laz =
    {field = fctx, spec = {vars = vars}}

  fun Elt (r : 'a rng_laz, f : MPoly.mono -> 'a) : 'a LazySeries.mser =
    LazySeries.mFromFn (#ring (#field r)) (#spec r, f)

  fun Coefficient (r : 'a rng_laz, s : 'a LazySeries.mser, m : MPoly.mono) : 'a =
    LazySeries.mCoeff (#ring (#field r)) (s, m)

  fun PolynomialCoefficient (r : 'a rng_laz, s : 'a LazySeries.mser, d : int)
        : 'a MPoly.mpoly =
    LazySeries.mHomogeneousPart (#ring (#field r)) (s, d)

  fun Truncate (s : 'a LazySeries.mser, d : int) : 'a MPoly.mpoly =
    LazySeries.mTruncate (s, d)

  fun Derivative (r : 'a rng_laz, s : 'a LazySeries.mser, varIdx : int)
        : 'a LazySeries.mser =
    LazySeries.mDeriv (#ring (#field r)) (s, varIdx)

  fun Integral (r : 'a rng_laz, s : 'a LazySeries.mser, varIdx : int)
        : 'a LazySeries.mser =
    LazySeries.mIntegral (#field r) (s, varIdx)

  fun Evaluate (r : 'a rng_laz, f : 'a LazySeries.mser, gs : 'a LazySeries.mser vector)
        : 'a LazySeries.mser =
    LazySeries.mCompose (#ring (#field r)) (f, gs)

  fun Reversion (r : 'a rng_laz, gs : 'a LazySeries.mser vector)
        : 'a LazySeries.mser vector =
    LazySeries.mReversion (#field r) gs

  fun RecursiveSeries (r : 'a rng_laz, phi : 'a LazySeries.mser -> 'a LazySeries.mser)
        : 'a LazySeries.mser =
    LazySeries.mFix (#ring (#field r)) (#spec r, phi)
end
