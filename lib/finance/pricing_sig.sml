(* Fair-value pricing dispatcher combining exact closed-form / Fourier
   analytical kernels, 1D Crank-Nicolson-Rannacher-PSOR finite-difference PDE,
   and contract-lowered Monte Carlo, plus fixed-income, swap, CDS, and option
   analytics.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `PricingEngine` / `FdBlackScholesVanillaEngine` / `AnalyticHestonEngine`; OpenGamma Strata `Pricer`. *)
signature PRICING =
sig
  (* Maximum `(spaceNodes * timeSteps)` cell cap (`5000000`) and single-axis node cap (`50000`) for 1D PDE grids. *)
  val maxPdeGridNodes : int

  (* 1D log-spot Crank-Nicolson finite-difference PDE configuration with Rannacher half-step smoothing. *)
  type pde_config = {
    spaceNodes : int,
    timeSteps : int,
    rannacherSteps : int,
    stdDevs : real
  }

  (* Heston (1993) stochastic-volatility parameters for Fourier characteristic-function pricing. *)
  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  (* Pricing engine selection strategy. *)
  datatype method =
      Analytical                       (* Exact closed-form, multi-curve, ISDA CDS, or Levy moment-matched analytical engine. *)
    | HestonFourier of heston_params   (* Semi-analytical Heston (1993) Little-Trap Fourier quadrature over `Complex`. *)
    | Pde1d of pde_config              (* 1D Crank-Nicolson + Rannacher + PSOR finite-difference PDE solver. *)
    | MonteCarloMethod of MonteCarlo.config (* Universal `Contract.t`-lowered correlated Monte Carlo engine. *)
    | AutoMethod                       (* Dispatches `Analytical` for closed-form vanilla, `Pde1d` for single-asset American/barrier, and `MonteCarloMethod` for baskets/exotics. *)

  (* Fair-value pricing result in reporting currency plus native multi-currency PV breakdown. *)
  type valuation = {
    npv : Money.amount,
    nativeNpv : Money.bag,
    methodUsed : string,
    stdError : real option
  }

  (* Complete first- and second-order analytical or PDE/FD option Greeks. *)
  type option_greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    thetaPerDay : real,
    rho : real,
    foreignRho : real option,
    vanna : real,
    volga : real
  }

  (* Institutional fixed-income bond analytics. *)
  type bond_metrics = {
    cleanPricePct : real,
    dirtyPricePct : real,
    accruedInterestPct : real,
    npv : Money.amount,
    ytm : real,
    macaulayDuration : real,
    modifiedDuration : real,
    convexity : real,
    zSpreadBps : real
  }

  (* Multi-curve interest-rate swap analytics. *)
  type swap_metrics = {
    npv : Money.amount,
    parRate : real,
    annuity : real,
    fixedLegPv : real,
    floatLegPv : real
  }

  (* ISDA standard Credit Default Swap analytics. *)
  type cds_metrics = {
    npv : Money.amount,
    cleanNpv : real,
    parSpreadBps : real,
    rpv01 : real,
    protectionLegPv : real,
    premiumLegPv : real,
    accruedPremium : real
  }

  (* Default 1D PDE configuration (`200` space nodes, `100` time steps, `4` Rannacher half-steps, `6.0` stdDevs). *)
  val defaultPdeConfig : pde_config

  (* `blackScholes spec` evaluates exact Black-Scholes-Merton (1973) price and first/second-order Greeks.

     Raises: `FinanceError.Error` if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

     Example: `let val g = blackScholes {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0} in Real.abs (#price g - 10.450583572185565) < 1.0e~9 end` *)
  val blackScholes : {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> option_greeks

  (* `garmanKohlhagen spec` evaluates exact Garman-Kohlhagen (1983) FX option price and domestic/foreign Greeks. *)
  val garmanKohlhagen : {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    domRate : real,
    forRate : real,
    vol : real,
    expiry : real
  } -> option_greeks

  (* `black76 spec` evaluates the Black (1976) lognormal forward-measure option price and forward Greeks. *)
  val black76 : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    vol : real,
    expiry : real
  } -> {price : real, deltaFwd : real, gammaFwd : real, vega : real}

  (* `bachelier spec` evaluates the Bachelier (1900) normal forward-measure option price and Greeks (supporting negative rates/strikes). *)
  val bachelier : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    normalVol : real,
    expiry : real
  } -> {price : real, deltaFwd : real, gammaFwd : real, normalVega : real}

  (* `hestonEuropean params spec` evaluates a European option under Heston (1993) stochastic volatility via Little-Trap Fourier quadrature. *)
  val hestonEuropean : heston_params -> {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real
  } -> real

  (* `impliedVolBlack spec` inverts `black76` via safeguarded Brent root-finding to recover lognormal Black implied volatility.

     Raises: `FinanceError.Error` if `#targetPrice spec` violates no-arbitrage intrinsic bounds. *)
  val impliedVolBlack : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    expiry : real,
    targetPrice : real
  } -> real

  (* `priceContract cfg env c` prices arbitrary `Contract.t` `c` via `MonteCarlo.priceContract`. *)
  val priceContract : MonteCarlo.config -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency
  } -> Contract.t -> valuation

  (* `priceInstrument meth env inst` prices any `Instrument.t` under pricing strategy `meth`.

     Raises: `FinanceError.Error` if `meth` is incompatible with `inst` (e.g. `Pde1d` on a 5-stock basket) or market inputs are missing. *)
  val priceInstrument : method -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency
  } -> Instrument.t -> valuation

  (* `priceInstrumentWithLimits lim meth env inst` prices `inst` under `meth` while enforcing `FinanceLimits.t` bounds `lim`.

     Raises: `FinanceError.Error` if `lim` is invalid or any PDE / Monte Carlo resource limit is exceeded. *)
  val priceInstrumentWithLimits : FinanceLimits.t -> method -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency
  } -> Instrument.t -> valuation

  (* `priceTrade meth env tr` prices directed `Instrument.trade` `tr` from `#perspective env` (`+1` for `ourParty`, `-1` for `counterparty`). *)
  val priceTrade : method -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    perspective : Legal.party_id
  } -> Instrument.trade -> valuation

  (* `optionGreeks meth env inst` computes first- and second-order option Greeks for `FxOption` or `EquityOption`. *)
  val optionGreeks : method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> option_greeks

  (* `bondMetrics env inst` computes clean/dirty price, accrued interest, YTM, Macaulay/Modified duration, convexity, and Z-spread for `Instrument.Bond`. *)
  val bondMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> bond_metrics

  (* `swapMetrics env inst` computes NPV, par fixed rate, annuity, and leg present values for `Instrument.InterestRateSwap`. *)
  val swapMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> swap_metrics

  (* `cdsMetrics env inst` computes NPV, clean NPV, par spread (bps), risky PV01, and protection/premium legs for `Instrument.CreditDefaultSwap`. *)
  val cdsMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> cds_metrics
end
