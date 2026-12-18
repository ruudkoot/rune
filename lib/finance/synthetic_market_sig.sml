(* Reproducible arbitrage-free synthetic market data generators seeded by
   `Random.gen`: Nelson-Siegel-Svensson yield curves, SVI equity smirks, SABR
   FX/IR smiles, rating-tiered CDS curves, PSD cross-asset correlation matrices,
   historical fixing paths, and a standard multi-currency environment.

   Area: Mathematics, time, and finance *)
signature SYNTHETIC_MARKET =
sig
  (* Parametric yield-curve regime shape for Nelson-Siegel-Svensson quote generation. *)
  datatype curve_shape =
      NormalUpward  (* Upward-sloping normal term structure. *)
    | InvertedCurve (* Short-end policy-tightening inversion. *)
    | HumpedCurve   (* Mid-belly hump around 2Y-5Y maturities. *)
    | LowRateCurve  (* Low / near-zero front-end regime testing normal-vol stability. *)

  (* Broad credit quality tier controlling par CDS spread levels and curve slope. *)
  datatype credit_tier =
      TierAAA (* Prime sovereign / supranational spread tier (~15-30 bps). *)
    | TierAA  (* High-grade financial / corporate spread tier (~30-55 bps). *)
    | TierA   (* Upper-medium investment-grade spread tier (~55-90 bps). *)
    | TierBBB (* Lower-medium investment-grade spread tier (~100-175 bps). *)
    | TierBB  (* High-yield crossover spread tier (~220-350 bps). *)
    | TierB   (* Non-investment-grade spread tier (~400-600 bps). *)
    | TierCCC (* Distressed / inverted hazard curve tier (~850+ bps). *)

  (* Nelson-Siegel-Svensson 6-parameter continuous zero-rate model. *)
  type nss_params = {
    beta0 : real,
    beta1 : real,
    beta2 : real,
    beta3 : real,
    tau1 : real,
    tau2 : real
  }

  (* `defaultNss shape` returns calibrated realistic NSS parameters for `shape`. *)
  val defaultNss : curve_shape -> nss_params

  (* `nssZeroRate params tYears` evaluates the NSS continuous zero rate at `tYears >= 0.0`.

     Example: `Real.abs (nssZeroRate (defaultNss NormalUpward) 0.0 - (#beta0 (defaultNss NormalUpward) + #beta1 (defaultNss NormalUpward))) < 1.0e~12` *)
  val nssZeroRate : nss_params -> real -> real

  (* `genYieldHelpers spec rng` generates deposit and OIS/IBOR swap calibration helpers from `#shape spec`.

     Applies optional bounded random quote jitter according to `#jitterBps spec`. *)
  val genYieldHelpers : {
    asOf : CivilDate.t,
    currency : Money.currency,
    calendar : BusinessCalendar.t,
    shape : curve_shape,
    iborBasisBps : real option,
    jitterBps : real
  } -> Random.gen -> YieldCurve.rate_helper list * Random.gen

  (* `genEquitySviSurface spec rng` builds a calendar- and butterfly-arbitrage-free multi-expiry SVI equity volatility surface.

     Encodes realistic negative downside skew controlled by `#skew spec`. *)
  val genEquitySviSurface : {
    id : string,
    asOf : CivilDate.t,
    spot : real,
    rate : real,
    divYield : real,
    atmVol1Y : real,
    skew : real
  } -> Random.gen -> VolSurface.t * Random.gen

  (* `genFxSabrSurface spec rng` builds an arbitrage-free multi-expiry SABR FX volatility surface matching `#atmVol1Y spec`, `#rr25 spec`, and `#bf25 spec`. *)
  val genFxSabrSurface : {
    id : string,
    asOf : CivilDate.t,
    spot : real,
    domRate : real,
    forRate : real,
    atmVol1Y : real,
    rr25 : real,
    bf25 : real
  } -> Random.gen -> VolSurface.t * Random.gen

  (* `genCdsQuotes spec rng` generates realistic 1Y/3Y/5Y/7Y/10Y par CDS quotes and standard recovery rate for `#tier spec`. *)
  val genCdsQuotes : {
    asOf : CivilDate.t,
    calendar : BusinessCalendar.t,
    tier : credit_tier,
    jitterBps : real
  } -> Random.gen -> {recoveryRate : real, quotes : CreditCurve.cds_quote list} * Random.gen

  (* `genCorrelationMatrix spec rng` generates a realistic factor-structured PSD `Market.correlation_matrix` over `#factors spec`. *)
  val genCorrelationMatrix : {
    factors : string vector,
    numLatentFactors : int
  } -> Random.gen -> Market.correlation_matrix * Random.gen

  (* `genFixingHistory spec rng` generates deterministic daily historical fixings via OU or GBM dynamics.

     Samples `#calendar spec` business days across `[#startDate spec .. #endDate spec]`. *)
  val genFixingHistory : {
    indexId : string,
    calendar : BusinessCalendar.t,
    startDate : CivilDate.t,
    endDate : CivilDate.t,
    initialValue : real,
    meanRevertLevel : real,
    speed : real,
    vol : real,
    lognormal : bool
  } -> Random.gen -> (CivilDate.t * real) list * Random.gen

  (* `standardMultiCurrency asOf rng` builds a calibrated 4-currency (`USD`, `EUR`, `GBP`, `JPY`) multi-curve market plus 1-year historical fixings.

     Includes OIS/IBOR curves, FX spots, 5 equities with SVI/SABR surfaces, 6 credit entities, and a PSD cross-asset correlation matrix. *)
  val standardMultiCurrency : CivilDate.t -> Random.gen -> {
    market : Market.t,
    fixings : Market.fixings,
    nextGen : Random.gen
  }
end
