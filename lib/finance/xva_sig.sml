(* Portfolio fair-value and linearized bilateral XVA valuation engine:
   ISDA Master Agreement netting-set resolution, CSA collateral dynamics with
   Margin Period of Risk (MPoR), exposure profiles (EPE/ENE/EffEPE/PFE),
   CVA/DVA/FCA/FBA/ColVA/MVA, and pre-deal marginal incremental XVA.

   Area: Mathematics, time, and finance *)
signature XVA =
sig
  (* Linearized XVA valuation scope controlling bilateral survival conditioning and funding terms. *)
  datatype xva_mode =
      UnilateralCva   (* Counterparty CVA only (`S_own = 1`, `DVA = FVA = ColVA = MVA = 0`). *)
    | BilateralCvaDva (* Bilateral survival-conditioned CVA and DVA (`FVA = ColVA = MVA = 0`). *)
    | FullLinearXva   (* Full linearized decomposition: CVA + DVA + FVA (`FCA + FBA`) + ColVA + MVA. *)

  (* Portfolio XVA simulation and quantile configuration. *)
  type config = {
    mode : xva_mode,
    mc : MonteCarlo.config,
    pfeQuantile1 : real,
    pfeQuantile2 : real,
    mvaInitialMarginQuantile : real,
    wrongWayCorrelation : bool
  }

  (* Term-structure exposure profile on the simulation grid for plotting and regulatory reporting. *)
  type exposure_profile = {
    dates : CivilDate.t vector,
    yearFracs : real vector,
    expectedMtM : real vector,
    epe : real vector,
    ene : real vector,
    effectiveEpe : real vector,
    pfe1 : real vector,
    pfe2 : real vector,
    expectedCollateral : real vector
  }

  (* Signed valuation adjustments in reporting currency (`adjustedValue = baseFairValue + totalXva`, with `cva <= 0`, `dva >= 0`). *)
  type xva_amounts = {
    currency : Money.currency,
    baseFairValue : real,
    cva : real,
    dva : real,
    fca : real,
    fba : real,
    fva : real,
    colva : real,
    mva : real,
    totalXva : real,
    adjustedValue : real
  }

  (* Per-netting-set XVA report comparing uncollateralized and CSA-collateralized exposure profiles. *)
  type netting_set_report = {
    nettingSet : Legal.netting_set,
    uncollateralizedProfile : exposure_profile,
    collateralizedProfile : exposure_profile,
    amounts : xva_amounts
  }

  (* Portfolio Fair Value mode summary with per-trade valuations. *)
  type portfolio_fair_value = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totalNpv : Money.amount,
    tradeNpvs : (string * Money.amount) vector
  }

  (* Complete portfolio XVA report aggregating all unnetted singletons and ISDA netting sets. *)
  type portfolio_xva_report = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totals : xva_amounts,
    unnettedEpePeak : real,
    nettedUncollateralizedEpePeak : real,
    collateralizedEpePeak : real,
    nettingBenefitRatio : real,
    nettingSets : netting_set_report vector
  }

  (* Default XVA configuration (`FullLinearXva`, `pfeQuantile1 = 0.95`, `pfeQuantile2 = 0.99`, `mvaInitialMarginQuantile = 0.99`). *)
  val defaultConfig : config

  (* `valuePortfolioFairValue meth env pf` values all trades in `pf` in Fair Value mode under `meth` (zero credit/funding adjustments).

     Example: `let val pf = {id = "EMPTY", ourParty = "US", reportingCurrency = Money.usd, trades = Vector.fromList []} val m = Market.empty (CivilDate.fromYmd {year = 2026, month = 1, day = 1}) val fv = valuePortfolioFairValue Pricing.Analytical {market = m, fixings = Market.emptyFixings} pf in Real.abs (#amount (#totalNpv fv)) < 1.0e~15 end` *)
  val valuePortfolioFairValue : Pricing.method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> portfolio_fair_value

  (* `valuePortfolioXva cfg env pf` resolves netting sets, simulates joint correlated scenarios, models CSA `MPoR` collateral, and computes portfolio XVA.

     Evaluates pathwise trade MtMs without nested MC using `Legal.resolveNettingSets` as of `Market.asOf (#market env)`. *)
  val valuePortfolioXva : config -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book
  } -> Instrument.portfolio -> portfolio_xva_report

  (* `incrementalXva cfg env` computes both standalone XVA and pre-deal marginal XVA (`XVA(pf + trade) - XVA(pf)`) of `#candidateTrade env` on common random numbers. *)
  val incrementalXva : config -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book,
    existingPortfolio : Instrument.portfolio,
    candidateTrade : Instrument.trade
  } -> {standaloneXva : xva_amounts, marginalXva : xva_amounts}
end
