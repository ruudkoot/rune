(* Typed Magma V2.30 lazy power series ring facade (`H52`: `RngLaz`), wrapping
   pure immutable `LazySeries` univariate and multivariate streams.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H52 (`RngSerLaz`). *)
signature MAGMA_RNG_LAZ =
sig
  (* Lazy multivariate power series ring handle `K[[x_0, ..., x_{n-1}]]`. *)
  type 'a rng_laz

  (* `LazyPowerSeriesRing (fctx, vars)` constructs the multivariate lazy power series ring over `fctx`.

     Equivalents: Magma V2.30 `LazyPowerSeriesRing`. *)
  val LazyPowerSeriesRing : 'a RingCtx.field_ctx * string vector -> 'a rng_laz

  (* `Elt (R, f)` constructs a multivariate lazy series from monomial coefficient function `f`.

     Equivalents: Magma V2.30 `elt<R | map>`. *)
  val Elt : 'a rng_laz * (MPoly.mono -> 'a) -> 'a LazySeries.mser

  (* `Coefficient (R, s, m)` returns the exact coefficient of monomial `m` in `s`.

     Equivalents: Magma V2.30 `Coefficient`. *)
  val Coefficient : 'a rng_laz * 'a LazySeries.mser * MPoly.mono -> 'a

  (* `PolynomialCoefficient (R, s, d)` returns the homogeneous polynomial component of total degree `d`.

     Equivalents: Magma V2.30 `PolynomialCoefficient`. *)
  val PolynomialCoefficient : 'a rng_laz * 'a LazySeries.mser * int -> 'a MPoly.mpoly

  (* `Truncate (s, d)` returns the exact polynomial truncation up to total degree `d`.

     Equivalents: Magma V2.30 `Truncate`. *)
  val Truncate : 'a LazySeries.mser * int -> 'a MPoly.mpoly

  (* `Derivative (R, s, varIdx)` returns the partial derivative of `s` with respect to `x_{varIdx}`.

     Equivalents: Magma V2.30 `Derivative`. *)
  val Derivative : 'a rng_laz * 'a LazySeries.mser * int -> 'a LazySeries.mser

  (* `Integral (R, s, varIdx)` returns the formal partial integral of `s` with respect to `x_{varIdx}`.

     Equivalents: Magma V2.30 `Integral`. *)
  val Integral : 'a rng_laz * 'a LazySeries.mser * int -> 'a LazySeries.mser

  (* `Evaluate (R, f, gs)` composes `f` with zero-constant-term lazy series vector `gs`.

     Equivalents: Magma V2.30 `Evaluate`. *)
  val Evaluate : 'a rng_laz * 'a LazySeries.mser * 'a LazySeries.mser vector -> 'a LazySeries.mser

  (* `Reversion (R, gs)` computes the compositional inverse of multivariate lazy series tuple `gs`.

     Equivalents: Magma V2.30 `Reversion`. *)
  val Reversion : 'a rng_laz * 'a LazySeries.mser vector -> 'a LazySeries.mser vector

  (* `RecursiveSeries (R, phi)` defines the unique causal fixed-point series `s = phi s`.

     Equivalents: Magma V2.30 `Assign` (pure functional equivalent). *)
  val RecursiveSeries : 'a rng_laz * ('a LazySeries.mser -> 'a LazySeries.mser) -> 'a LazySeries.mser
end
