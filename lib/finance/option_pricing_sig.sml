(* Standalone scalar and `Tensor.f64`-vectorized option-pricing kernels, Greeks,
   and implied volatility inverters covering NAG Chapter `S30`.

   Decoupled from institutional `Market.t` and `Instrument.t` containers while
   reused internally by `Pricing`, unified on `FinanceError.Error` and
   `FinanceLimits.t`.

   Area: Time and finance

   Equivalents: NAG Mark 31.1 `S30` (`s30aa`..`s30sc`); Haug *Complete Guide to
   Option Pricing Formulas*; QuantLib analytic option engines. *)
signature OPTION_PRICING =
sig
  (* ---- Option flavors and model parameter records ---- *)

  (* Barrier activation direction and knock-in / knock-out style. *)
  datatype barrier_kind =
      UpAndIn | UpAndOut | DownAndIn | DownAndOut

  (* Double-barrier knock-out or knock-in style. *)
  datatype double_barrier_kind =
      DoubleKnockOut (* Knocks out if spot hits either `lowerBarrier` or `upperBarrier`. *)
    | DoubleKnockIn  (* Activates if spot hits either `lowerBarrier` or `upperBarrier`. *)

  (* Lookback option strike convention. *)
  datatype lookback_kind =
      FloatingStrike | FixedStrike

  (* Digital (binary) option payoff convention. *)
  datatype digital_kind =
      CashOrNothing of real   (* Fixed cash payout `Q` when finishing in-the-money. *)
    | AssetOrNothing          (* Pays terminal asset price `S_T` when finishing in-the-money. *)

  (* Binomial tree lattice construction method for American options. *)
  datatype tree_method =
      CoxRossRubinstein (* Standard Cox-Ross-Rubinstein (1979) symmetric multiplicative lattice. *)
    | LeisenReimer      (* Odd-step Leisen-Reimer (1996) Peizer-Pratt Method 2 centered lattice. *)

  (* Simple or complex Rubinstein chooser option specification. *)
  datatype chooser_kind =
      SimpleChooser of {
        strike : real,
        expiry : real
      } (* Single strike `strike` and single maturity `expiry` for both call and put choices. *)
    | ComplexChooser of {
        callStrike : real,
        callExpiry : real,
        putStrike : real,
        putExpiry : real
      } (* Distinct strike and maturity pairs for the call and put choices. *)

  (* Geske (1979) compound option payoff style (outer option on inner option). *)
  datatype compound_kind =
      CallOnCall (* Right to buy a European call at `expiry1` for `strike1`. *)
    | CallOnPut  (* Right to buy a European put at `expiry1` for `strike1`. *)
    | PutOnCall  (* Right to sell a European call at `expiry1` for `strike1`. *)
    | PutOnPut   (* Right to sell a European put at `expiry1` for `strike1`. *)

  (* Analytical two-asset spread option approximation formula. *)
  datatype spread_method =
      Kirk                   (* Kirk (1995) shifted-lognormal spread approximation. *)
    | BjerksundStensland2014 (* Bjerksund-Stensland (2014) closed-form lower-bound spread formula. *)

  (* Price plus first- and second-order analytical option Greeks. *)
  type greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    theta : real,
    rho : real,
    vanna : real,
    volga : real
  }

  (* Multi-asset price and analytical Greeks for Margrabe exchange options. *)
  type exchange_greeks = {
    price : real,
    delta1 : real,
    delta2 : real,
    gamma1 : real,
    gamma2 : real,
    crossGamma : real,
    vega1 : real,
    vega2 : real,
    theta : real
  }

  (* Binomial tree price and lattice-derived Greeks (`delta`, `gamma`, `theta`). *)
  type tree_result = {
    price : real,
    delta : real,
    gamma : real,
    theta : real
  }

  (* Curran (1994) geometric-conditioning arithmetic Asian price and analytical bounds. *)
  type curran_result = {
    price : real,
    lowerBound : real,
    upperBound : real
  }

  (* Heston (1993) stochastic-volatility model parameters. *)
  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  (* Piecewise-constant Heston term-structure segment ending at `endTime`. *)
  type heston_segment = {
    endTime : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  (* Single market option price quote used in Heston surface calibration. *)
  type heston_quote = {
    kind : Instrument.call_put,
    strike : real,
    expiry : real,
    marketPrice : real,
    weight : real
  }

  (* Calibrated Heston parameters and fit diagnostics returned by `hestonCalibrate`. *)
  type heston_calibration_result = {
    params : heston_params,
    rmse : real,
    maxAbsError : real,
    iterations : int,
    converged : bool
  }

  (* Merton (1976) lognormal jump-diffusion parameters. *)
  type merton_jump_params = {
    vol : real,
    lambda : real,
    jumpMean : real,
    jumpVol : real
  }

  (* Bates (1996) Heston stochastic-volatility plus lognormal jump-diffusion parameters. *)
  type bates_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real,
    lambda : real,
    jumpMean : real,
    jumpVol : real
  }

  (* ---- Vanilla, Heston & Jump-Diffusion (`s30aa`..`s30nc`) ---- *)

  (* `blackScholes spec` computes exact Black-Scholes-Merton price and analytical Greeks.

     Raises: `FinanceError.Error` if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

     Equivalents: NAG `s30aa`, `s30ab` (`nag_opt_bsm_price`, `nag_opt_bsm_greeks`). *)
  val blackScholes : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `blackScholesGrid spec` evaluates Black-Scholes prices across 1D `Tensor.f64` strike and expiry grids (`[nStrikes, nExpiries]`).

     Raises: `FinanceError.Error` on invalid shapes, non-positive inputs, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30aa` (`nag_opt_bsm_price` vectorized strike-maturity grid). *)
  val blackScholesGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    rate : real,
    divYield : real,
    vol : real
  } -> Tensor.f64

  (* `heston spec` computes Heston stochastic-volatility European price and analytical Greeks via Little-Trap Fourier integration.

     Raises: `FinanceError.Error` on invalid parameters or non-convergence.

     Equivalents: NAG `s30na`, `s30nb` (`nag_opt_heston_price`, `nag_opt_heston_greeks`). *)
  val heston : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : heston_params
  } -> greeks

  (* `hestonGrid spec` evaluates Heston prices across 1D `Tensor.f64` strike and expiry grids (`[nStrikes, nExpiries]`).

     Shares characteristic-function evaluations across strikes per expiry for high throughput.

     Raises: `FinanceError.Error` on invalid shapes, invalid parameters, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30na` (`nag_opt_heston_price` vectorized strike-maturity grid). *)
  val hestonGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    rate : real,
    divYield : real,
    params : heston_params
  } -> Tensor.f64

  (* `hestonTermStructure spec` computes Mikhailov-Nogel piecewise-constant term-structure Heston price and analytical Greeks.

     Segments must have strictly increasing positive `endTime`; the last segment extends flat beyond its `endTime`.

     Raises: `FinanceError.Error` on empty or unordered `segments` or invalid Heston parameters.

     Equivalents: NAG `s30nc` (`nag_opt_heston_term_price`). *)
  val hestonTermStructure : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    v0 : real,
    segments : heston_segment vector
  } -> greeks

  (* `hestonCalibrate spec` calibrates Heston parameters `(v0, kappa, theta, xi, rho)` to market option quotes via `Optimize.lbfgsB` and Levenberg-Marquardt.

     Minimizes weighted squared pricing residuals subject to strict Heston domain box bounds.

     Raises: `FinanceError.Error` on empty quotes, invalid market inputs, or non-positive tolerances/iterations.

     Equivalents: QuantLib `HestonModel` calibration. *)
  val hestonCalibrate : {
    spot : real,
    rate : real,
    divYield : real,
    quotes : heston_quote vector,
    initial : heston_params option,
    maxIter : int,
    tol : real
  } -> heston_calibration_result

  (* `mertonJump spec` evaluates the Merton (1976) jump-diffusion European price and Greeks via truncated Poisson series.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ja`, `s30jb` (`nag_opt_jumpdiff_price`, `nag_opt_jumpdiff_greeks`). *)
  val mertonJump : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : merton_jump_params
  } -> greeks

  (* `bates spec` evaluates the Bates (1996) jump-stochastic-volatility European price and analytical Greeks via Lewis Fourier integration.

     Reduces cleanly to `heston` as `lambda -> 0` and to `mertonJump` as `xi -> 0` with `v0 = theta`.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: Bates (1996); QuantLib `BatesEngine`. *)
  val bates : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : bates_params
  } -> greeks

  (* ---- Path-Dependent, Exotic & American Approximations (`s30ba`..`s30sc`) ---- *)

  (* `barrier spec` computes closed-form Reiner-Rubinstein single-barrier option price and Greeks with optional cash rebate.

     Raises: `FinanceError.Error` on invalid spot, strike, barrier, or volatility.

     Equivalents: NAG `s30fa`, `s30fb` (`nag_opt_barrier_price`, `nag_opt_barrier_greeks`). *)
  val barrier : {
    kind : Instrument.call_put,
    barrierKind : barrier_kind,
    spot : real,
    strike : real,
    barrierLevel : real,
    rebate : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `barrierDiscrete spec` computes Broadie-Glasserman-Kou (1997) discrete-monitoring adjusted single-barrier price and Greeks.

     Shifts upper barriers up and lower barriers down by `exp(+-beta * vol * sqrt(expiry / monitoringSteps))`.

     Raises: `FinanceError.Error` on invalid parameters or `monitoringSteps <= 0`.

     Equivalents: QuantLib `AnalyticBarrierEngine` (BGK discrete adjustment); Haug Sec. 4.17.6. *)
  val barrierDiscrete : {
    kind : Instrument.call_put,
    barrierKind : barrier_kind,
    spot : real,
    strike : real,
    barrierLevel : real,
    rebate : real,
    monitoringSteps : int,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `barrierGrid spec` evaluates Reiner-Rubinstein single-barrier prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

     Raises: `FinanceError.Error` on invalid shapes, invalid parameters, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30fa` (`nag_opt_barrier_price` vectorized grid). *)
  val barrierGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    barrierKind : barrier_kind,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    barrierLevel : real,
    rebate : real,
    rate : real,
    divYield : real,
    vol : real
  } -> Tensor.f64

  (* `doubleBarrier spec` computes Ikeda-Kunitomo (1992) double-barrier price and Greeks with optional BGK discrete monitoring.

     Switches automatically to the spectral sine eigenfunction expansion on narrow corridors to prevent image-series cancellation. Rebate is paid at expiry.

     Raises: `FinanceError.Error` if `lowerBarrier >= upperBarrier`, `monitoringSteps <= 0`, or inputs are invalid.

     Equivalents: QuantLib `AnalyticDoubleBarrierEngine`; Ikeda-Kunitomo (1992). *)
  val doubleBarrier : {
    kind : Instrument.call_put,
    doubleBarrierKind : double_barrier_kind,
    spot : real,
    strike : real,
    lowerBarrier : real,
    upperBarrier : real,
    rebate : real,
    monitoringSteps : int option,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `asianGeometric spec` computes exact continuous geometric-average Asian option price and Greeks (Kemna-Vorst).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sa`, `s30sb` (`nag_opt_asian_geom_price`). *)
  val asianGeometric : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `asianArithmetic spec` computes analytical Turnbull-Wakeman / Levy / Curran arithmetic-average Asian option price.

     Raises: `FinanceError.Error` on invalid parameters. *)
  val asianArithmetic : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `asianArithmeticCurran spec` computes Curran (1994) geometric-conditioning arithmetic Asian price with Rogers-Shi lower and upper bounds.

     Provides much tighter accuracy than lognormal moment-matching (`asianArithmetic`) while preserving exact put-call parity.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: QuantLib `TurnbullWakemanAsianEngine` / `Curran` conditioning bounds. *)
  val asianArithmeticCurran : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> curran_result

  (* `lookback spec` computes closed-form Conze-Viswanathan floating- or fixed-strike lookback option price and Greeks.

     Raises: `FinanceError.Error` on invalid spot, extremum, strike, or volatility.

     Equivalents: NAG `s30ba`, `s30bb` (`nag_opt_lookback_fl_price`, `nag_opt_lookback_fx_price`). *)
  val lookback : {
    kind : Instrument.call_put,
    lookbackKind : lookback_kind,
    spot : real,
    strike : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `lookbackGrid spec` evaluates lookback prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

     Raises: `FinanceError.Error` on invalid shapes, invalid parameters, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30ba`, `s30bc` vectorized strike-maturity grids. *)
  val lookbackGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    lookbackKind : lookback_kind,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real
  } -> Tensor.f64

  (* `digital spec` computes exact cash-or-nothing or asset-or-nothing European binary option price and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ca`, `s30cb` (`nag_opt_binary_cash_price`, `nag_opt_binary_asset_price`). *)
  val digital : {
    kind : Instrument.call_put,
    digitalKind : digital_kind,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `gap spec` computes exact Reiner-Rubinstein European gap option price and analytical Greeks.

     Pays `S_T - payoffStrike` when `S_T > triggerStrike` (Call) or `payoffStrike - S_T` when `S_T < triggerStrike` (Put).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: Haug Sec. 4.2.1; NAG `S30` digital/gap family. *)
  val gap : {
    kind : Instrument.call_put,
    spot : real,
    payoffStrike : real,
    triggerStrike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `supershare spec` computes exact Hakansson (1976) supershare option price and analytical Greeks.

     Pays `S_T / lowerStrike` if `lowerStrike <= S_T < upperStrike`, and zero otherwise.

     Raises: `FinanceError.Error` if `lowerStrike >= upperStrike` or inputs are invalid.

     Equivalents: QuantLib `SupersharePayoff`; Hakansson (1976). *)
  val supershare : {
    spot : real,
    lowerStrike : real,
    upperStrike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `americanBjerksundStensland spec` computes the Bjerksund-Stensland (2002) closed-form American option approximation and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qc`, `s30qd` (`nag_opt_amer_bs_price`, `nag_opt_amer_bs_greeks`). *)
  val americanBjerksundStensland : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `americanBaw spec` computes the Barone-Adesi-Whaley (1987) quadratic American option approximation and analytical Greeks.

     Solves the smooth-pasting critical spot equation and applies implicit differentiation for all seven Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: QuantLib `BaroneAdesiWhaleyApproximationEngine`; Haug Sec. 3.2.1. *)
  val americanBaw : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `americanTree spec` prices an American option on a Cox-Ross-Rubinstein or odd-step Leisen-Reimer binomial tree.

     Optionally applies Richardson extrapolation and extracts `delta`, `gamma`, and drift-adjusted `theta` in O(steps) memory.

     Raises: `FinanceError.Error` if `steps < 2`, `steps > 10000`, or market inputs are invalid.

     Equivalents: QuantLib `BinomialVanillaEngine` (`CoxRossRubinstein`, `LeisenReimer`). *)
  val americanTree : {
    kind : Instrument.call_put,
    method : tree_method,
    steps : int,
    richardson : bool,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> tree_result

  (* `americanGrid spec` evaluates Bjerksund-Stensland (2002) American option prices across 1D strike and expiry grids (`[nStrikes, nExpiries]`).

     Raises: `FinanceError.Error` on invalid shapes, invalid parameters, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30qc` (`nag_opt_amer_bs_price` vectorized grid). *)
  val americanGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    spot : real,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    rate : real,
    divYield : real,
    vol : real
  } -> Tensor.f64

  (* ---- Exotics & Multi-Asset Analytical Formulas ---- *)

  (* `chooser spec` computes exact Rubinstein (1991) simple or complex chooser option price via bivariate normal CDF.

     Raises: `FinanceError.Error` if `choiceTime` is not strictly between `0` and the underlying expiry, or inputs are invalid.

     Equivalents: QuantLib `AnalyticSimpleChooserEngine`, `AnalyticComplexChooserEngine`. *)
  val chooser : {
    chooserKind : chooser_kind,
    spot : real,
    choiceTime : real,
    rate : real,
    divYield : real,
    vol : real
  } -> real

  (* `compound spec` computes exact Geske (1979) compound option price (call/put on call/put) via bivariate normal CDF.

     Raises: `FinanceError.Error` if `expiry1 <= 0`, `expiry2 <= expiry1`, or inputs are invalid.

     Equivalents: QuantLib `AnalyticCompoundOptionEngine`; Geske (1979). *)
  val compound : {
    compoundKind : compound_kind,
    spot : real,
    strike1 : real,
    strike2 : real,
    expiry1 : real,
    expiry2 : real,
    rate : real,
    divYield : real,
    vol : real
  } -> real

  (* `forwardStart spec` computes exact Rubinstein (1991) forward-start option price and analytical Greeks.

     Strike is set at `startTime` to `strikeRatio * S(startTime)` for an option expiring at `expiry > startTime`.

     Raises: `FinanceError.Error` if `startTime < 0`, `expiry < startTime`, `strikeRatio <= 0`, or inputs are invalid.

     Equivalents: QuantLib `ForwardVanillaEngine`; Rubinstein (1991). *)
  val forwardStart : {
    kind : Instrument.call_put,
    spot : real,
    strikeRatio : real,
    startTime : real,
    expiry : real,
    rate : real,
    divYield : real,
    vol : real
  } -> greeks

  (* `exchange spec` computes exact Margrabe (1978) option-to-exchange price and multi-asset analytical Greeks.

     Pays `max(quantity1 * S_1(T) - quantity2 * S_2(T), 0)` at maturity, independent of the risk-free rate.

     Raises: `FinanceError.Error` if `|corr| > 1` or spots, quantities, vols, or expiry are invalid.

     Equivalents: QuantLib `MargrabeOption`; Margrabe (1978). *)
  val exchange : {
    spot1 : real,
    spot2 : real,
    quantity1 : real,
    quantity2 : real,
    divYield1 : real,
    divYield2 : real,
    vol1 : real,
    vol2 : real,
    corr : real,
    expiry : real
  } -> exchange_greeks

  (* `spread spec` computes two-asset spread option price via Kirk (1995) or Bjerksund-Stensland (2014).

     Pays `max(S_1(T) - S_2(T) - strike, 0)` (Call) or `max(strike - (S_1(T) - S_2(T)), 0)` (Put) for any real `strike`.

     Raises: `FinanceError.Error` if `|corr| > 1` or spots, vols, rates, or expiry are invalid.

     Equivalents: QuantLib `KirkEngine`, `BjerksundStenslandSpreadEngine`. *)
  val spread : {
    kind : Instrument.call_put,
    method : spread_method,
    spot1 : real,
    spot2 : real,
    strike : real,
    rate : real,
    divYield1 : real,
    divYield2 : real,
    vol1 : real,
    vol2 : real,
    corr : real,
    expiry : real
  } -> real

  (* `quanto spec` computes exact Reiner (1992) fixed-exchange-rate quanto option price and analytical Greeks.

     `fxCorr` is the correlation between the foreign asset and the domestic-per-foreign FX rate; `fixedFxRate` converts payoff to domestic currency.

     Raises: `FinanceError.Error` if `|fxCorr| > 1`, `fixedFxRate <= 0`, or inputs are invalid.

     Equivalents: QuantLib `QuantoVanillaOption`; Reiner (1992). *)
  val quanto : {
    kind : Instrument.call_put,
    spot : real,
    strike : real,
    fixedFxRate : real,
    domRate : real,
    forRate : real,
    forDivYield : real,
    assetVol : real,
    fxVol : real,
    fxCorr : real,
    expiry : real
  } -> greeks

  (* ---- Implied Volatility Inversion (Scalar & Vectorized Grids) ---- *)

  (* `impliedVolBlack spec` inverts Black-76 to machine precision via rational-asymptotic initialization and Householder-3 refinement.

     Uses cancellation-free scaled complementary error functions across deep OTM/ITM wings and extreme expiries.

     Raises: `FinanceError.Error` if `targetPrice` violates Black-76 no-arbitrage bounds or inputs are invalid.

     Equivalents: Jaeckel (2015) *Let's Be Rational*; NAG `S30` Black implied volatility. *)
  val impliedVolBlack : {
    kind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    expiry : real,
    targetPrice : real
  } -> real

  (* `impliedVolBlackGrid spec` inverts a 2D `[nStrikes, nExpiries]` grid of Black-76 prices to implied volatilities.

     `forwards` and `discountFactors` are 1D `[nExpiries]` tensors aligned with `expiries`.

     Raises: `FinanceError.Error` on shape mismatch, no-arbitrage violation, or `FinanceLimits.t` violation.

     Equivalents: Jaeckel (2015) `Let's Be Rational` vectorized Black IV inversion. *)
  val impliedVolBlackGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    forwards : Tensor.f64,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    discountFactors : Tensor.f64,
    targetPrices : Tensor.f64
  } -> Tensor.f64

  (* `impliedVolNormal spec` inverts the Bachelier normal model to recover exact normal implied volatility (supporting negative strikes/forwards).

     Raises: `FinanceError.Error` if `targetPrice` violates no-arbitrage bounds.

     Equivalents: Jaeckel (2017) `Let's Be Rational` normal IV; NAG `S30` normal vol inversion. *)
  val impliedVolNormal : {
    kind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    expiry : real,
    targetPrice : real
  } -> real

  (* `impliedVolNormalGrid spec` inverts a 2D `[nStrikes, nExpiries]` grid of Bachelier prices to normal implied volatilities.

     `forwards` and `discountFactors` are 1D `[nExpiries]` tensors aligned with `expiries`.

     Raises: `FinanceError.Error` on shape mismatch, no-arbitrage violation, or `FinanceLimits.t` violation.

     Equivalents: Jaeckel (2017) `Let's Be Rational` vectorized normal IV inversion. *)
  val impliedVolNormalGrid : {
    limits : FinanceLimits.t,
    kind : Instrument.call_put,
    forwards : Tensor.f64,
    strikes : Tensor.f64,
    expiries : Tensor.f64,
    discountFactors : Tensor.f64,
    targetPrices : Tensor.f64
  } -> Tensor.f64
end
