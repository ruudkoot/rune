(* Typed Magma V2.30 power, Laurent, and Puiseux series facade (`H51`: `RngSer`),
   wrapping `PowerSeries` and `PuiseuxSeries`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H51 (`RngSerPow`, `RngSerLaur`,
   `RngSerPuis`). *)
signature MAGMA_RNG_SER =
sig
  (* Laurent series ring handle `K((x))` with default precision. *)
  type 'a rng_ser_laur

  (* Puiseux series ring handle `K{{x}}` with default precision. *)
  type 'a rng_ser_puis

  (* `LaurentSeriesRing (fctx, defaultPrec)` constructs `K((x))` with default precision `defaultPrec`.

     Equivalents: Magma V2.30 `LaurentSeriesRing`. *)
  val LaurentSeriesRing : 'a RingCtx.field_ctx * int -> 'a rng_ser_laur

  (* `PuiseuxSeriesRing (fctx, defaultPrec)` constructs `K{{x}}` with default precision `defaultPrec`.

     Equivalents: Magma V2.30 `PuiseuxSeriesRing`. *)
  val PuiseuxSeriesRing : 'a RingCtx.field_ctx * int -> 'a rng_ser_puis

  (* `Valuation s` returns the exact rational valuation of Puiseux series `s`.

     Equivalents: Magma V2.30 `Valuation`. *)
  val Valuation : 'a PuiseuxSeries.pser -> Rational.t

  (* `ExponentDenominator s` returns the normalized fractional exponent denominator of `s`.

     Equivalents: Magma V2.30 `ExponentDenominator`. *)
  val ExponentDenominator : 'a PuiseuxSeries.pser -> int

  (* `AbsolutePrecision s` returns the absolute rational truncation precision of `s`.

     Equivalents: Magma V2.30 `AbsolutePrecision`. *)
  val AbsolutePrecision : 'a PuiseuxSeries.pser -> Rational.t

  (* `RelativePrecision s` returns the relative rational precision of `s`.

     Equivalents: Magma V2.30 `RelativePrecision`. *)
  val RelativePrecision : 'a PuiseuxSeries.pser -> Rational.t

  (* `Coefficient (R, s, q)` extracts the coefficient of `x^q` in `s`.

     Equivalents: Magma V2.30 `Coefficient`. *)
  val Coefficient : 'a rng_ser_puis * 'a PuiseuxSeries.pser * Rational.t -> 'a

  (* `Derivative (R, s)` differentiates Puiseux series `s`.

     Equivalents: Magma V2.30 `Derivative`. *)
  val Derivative : 'a rng_ser_puis * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser

  (* `Integral (R, s)` formally integrates Puiseux series `s`.

     Equivalents: Magma V2.30 `Integral`. *)
  val Integral : 'a rng_ser_puis * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser

  (* `Reversion (R, rootFn, s)` computes the compositional inverse of Puiseux series `s`.

     Equivalents: Magma V2.30 `Reversion`. *)
  val Reversion :
      'a rng_ser_puis * ('a * int -> 'a option) * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser

  (* `Roots (ac, poly, precTerms)` extracts all Puiseux series roots of `poly(y)` over `AlgClosure`.

     Equivalents: Magma V2.30 `Roots` over `RngSerPuis`. *)
  val Roots :
      'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
      -> 'k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * int) list

  (* `Factorization (ac, poly, precTerms)` factors `poly(y)` over `AlgClosure` Puiseux series.

     Equivalents: Magma V2.30 `Factorization` over `RngSerPuis`. *)
  val Factorization :
      'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
      -> 'k AlgClosure.closure
         * (('k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int) list * 'k AlgClosure.elt PuiseuxSeries.pser)
end
