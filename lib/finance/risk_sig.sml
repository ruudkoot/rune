(* Dependency-filtered incremental bump-and-reprice sensitivity engine with
   valuation caching, CRN variance reduction, ISDA SIMM CRIF / Basel III FRTB
   SBA-ready risk records, Fair Value and XVA Greeks, and desk risk ladders.

   Area: Mathematics, time, and finance *)
signature RISK =
sig
  (* Finite-difference numerical differentiation stencil. *)
  datatype diff_scheme =
      ForwardDiff (* One-sided `(V(x + h) - V(x)) / scale` (half the bump count). *)
    | CentralDiff (* Symmetric `(V(x + h) - V(x - h)) / (2 * scale)` (second-order accurate, also yields Gamma/Curvature). *)

  (* Standardized sensitivity measure tag aligned with ISDA SIMM CRIF and FRTB SBA. *)
  datatype measure_kind =
      BaseValue        (* Unbumped base present value or XVA. *)
    | DeltaMeasure     (* First-order linear sensitivity (`DV01`, `CS01`, FX/Equity Delta). *)
    | GammaMeasure     (* Second-order local convexity / Gamma sensitivity. *)
    | VegaMeasure      (* First-order implied volatility sensitivity (per +1% vol shift). *)
    | CurvatureMeasure (* FRTB-style nonlinear curvature risk charge component. *)
    | ThetaMeasure     (* Time-decay sensitivity over `#thetaDays` calendar/business days. *)

  (* Standard bump sizes and differencing stencil configuration. *)
  type bump_config = {
    scheme : diff_scheme,
    rateBumpBps : real,
    creditBumpBps : real,
    fxSpotPct : real,
    equitySpotPct : real,
    volShiftAbs : real,
    correlationShift : real,
    thetaDays : int
  }

  (* Structured additive sensitivity record ready for downstream VaR, ISDA SIMM CRIF, and FRTB SBA aggregation. *)
  type sensitivity = {
    tradeId : string option,
    nettingSetId : string option,
    riskClass : Money.risk_class,
    factor : Money.risk_factor_key,
    bucket : string,
    tenor : string option,
    qualifier : string option,
    measure : measure_kind,
    currency : Money.currency,
    value : real
  }

  (* Mutable incremental pricing cache keyed by `(tradeId, dependencySha256Fingerprints)` skipping unaffected trades and curves on bumps. *)
  type valuation_cache

  (* Maximum distinct risk factors permitted in one automatic bump sweep (`4096`). *)
  val maxBumpFactors : int

  (* Default desk bump configuration (`CentralDiff`, 1 bp rate/credit, 1% FX/equity, 1% vol, 1% corr, 1-day Theta). *)
  val defaultBumpConfig : bump_config

  (* `newCache ()` creates an empty incremental `valuation_cache`.

     Example: `#tradeHits (cacheStats (newCache ())) = 0` *)
  val newCache : unit -> valuation_cache

  (* `clearCache cache` evicts all cached valuations and resets hit/miss counters. *)
  val clearCache : valuation_cache -> unit

  (* `cacheStats cache` returns cumulative incremental cache telemetry `(tradeHits, tradeMisses, curveRebuildsSaved)`. *)
  val cacheStats : valuation_cache -> {
    tradeHits : int,
    tradeMisses : int,
    curveRebuildsSaved : int
  }

  (* `pricePortfolioCached cache meth env pf` values `pf` reusing cached trade PVs whenever a trade's `Instrument.dependencies` fingerprints are unchanged. *)
  val pricePortfolioCached : valuation_cache -> Pricing.method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> Xva.portfolio_fair_value

  (* `fairValueSensitivities opts env pf` computes dependency-filtered bump-and-reprice Fair Value sensitivities for `pf`.

     Bumps `#factors opts`, or all `Market.riskFactors` relevant to `pf` when `NONE`. *)
  val fairValueSensitivities : {
    cache : valuation_cache option,
    method : Pricing.method,
    bumps : bump_config,
    factors : Money.risk_factor_key list option
  } -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> sensitivity vector

  (* `xvaSensitivities opts env pf` computes Fair Value, CVA, and Total XVA sensitivities across `#factors opts` on shared `CRN` streams.

     Re-simulates only netting sets whose trade and legal dependencies are dirtied by each bump. *)
  val xvaSensitivities : {
    cache : valuation_cache option,
    xvaConfig : Xva.config,
    bumps : bump_config,
    factors : Money.risk_factor_key list option
  } -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book
  } -> Instrument.portfolio -> {
    fairValueRisks : sensitivity vector,
    cvaRisks : sensitivity vector,
    totalXvaRisks : sensitivity vector
  }

  (* `pv01 opts env pf` computes parallel +1 bp Present Value of a Basis Point on `#curveId opts`. *)
  val pv01 : {
    cache : valuation_cache option,
    method : Pricing.method,
    curveId : string
  } -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> Money.amount

  (* `dv01Ladder (risks, curveId)` extracts sorted `(tenorLabel, dv01Value)` pillars for `curveId` from `risks`. *)
  val dv01Ladder : sensitivity vector * string -> (string * real) vector

  (* `cs01Ladder (risks, entityId)` extracts sorted `(tenorLabel, cs01Value)` credit pillars for `entityId` from `risks`. *)
  val cs01Ladder : sensitivity vector * string -> (string * real) vector

  (* `fxDeltaTable risks` aggregates net FX spot delta per currency pair from `risks`. *)
  val fxDeltaTable : sensitivity vector -> {pair : string, delta : real} vector

  (* `eqGreeksTable risks` aggregates net equity Delta, Gamma, and Vega per ticker from `risks`. *)
  val eqGreeksTable : sensitivity vector -> {ticker : string, delta : real, gamma : real, vega : real} vector

  (* `vegaMatrix (risks, surfaceId)` pivots surface Vega sensitivities for `surfaceId` into an expiry-by-strike `LinAlg.mat`. *)
  val vegaMatrix : sensitivity vector * string -> {
    expiries : string vector,
    strikes : string vector,
    values : LinAlg.mat
  }
end
