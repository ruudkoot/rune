(* NAG Mark 31.1 Chapter `S30` financial option pricing compatibility facade.

   Shallow delegation over `OptionPricing` exposing canonical NAG `S30` short
   names (`s30aa`..`s30sb`) and descriptive `nag_opt_*` long-name aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `S30` (`s30aa`, `s30ab`, `s30ba`..`s30bd`,
   `s30ca`..`s30cd`, `s30fa`, `s30fb`, `s30ja`, `s30jb`, `s30na`..`s30nc`,
   `s30qc`, `s30qd`, `s30sa`, `s30sb`). *)
signature NAG_S30 =
sig
  (* ---- Re-exported domain types ---- *)

  (* Option payoff parity (`Instrument.call_put`). *)
  type call_put = Instrument.call_put

  (* Price plus first- and second-order analytical option Greeks (`OptionPricing.greeks`). *)
  type greeks = OptionPricing.greeks

  (* Single-barrier activation direction and knock-in / knock-out style (`OptionPricing.barrier_kind`). *)
  type barrier_kind = OptionPricing.barrier_kind

  (* Double-barrier knock-out or knock-in style (`OptionPricing.double_barrier_kind`). *)
  type double_barrier_kind = OptionPricing.double_barrier_kind

  (* Lookback strike convention (`OptionPricing.lookback_kind`). *)
  type lookback_kind = OptionPricing.lookback_kind

  (* Heston (1993) stochastic-volatility parameter record (`OptionPricing.heston_params`). *)
  type heston_params = OptionPricing.heston_params

  (* Piecewise-constant Heston term-structure segment (`OptionPricing.heston_segment`). *)
  type heston_segment = OptionPricing.heston_segment

  (* Market option quote for Heston calibration (`OptionPricing.heston_quote`). *)
  type heston_quote = OptionPricing.heston_quote

  (* Heston calibration result record (`OptionPricing.heston_calibration_result`). *)
  type heston_calibration_result = OptionPricing.heston_calibration_result

  (* Merton (1976) lognormal jump-diffusion parameters (`OptionPricing.merton_jump_params`). *)
  type merton_jump_params = OptionPricing.merton_jump_params

  (* Bates (1996) jump-stochastic-volatility parameters (`OptionPricing.bates_params`). *)
  type bates_params = OptionPricing.bates_params

  (* Binomial tree lattice method (`OptionPricing.tree_method`). *)
  type tree_method = OptionPricing.tree_method

  (* Binomial tree price and Greeks (`OptionPricing.tree_result`). *)
  type tree_result = OptionPricing.tree_result

  (* Curran (1994) arithmetic Asian price and bounds (`OptionPricing.curran_result`). *)
  type curran_result = OptionPricing.curran_result

  (* Rubinstein chooser option specification (`OptionPricing.chooser_kind`). *)
  type chooser_kind = OptionPricing.chooser_kind

  (* Geske compound option payoff style (`OptionPricing.compound_kind`). *)
  type compound_kind = OptionPricing.compound_kind

  (* Spread option approximation method (`OptionPricing.spread_method`). *)
  type spread_method = OptionPricing.spread_method

  (* Margrabe exchange option price and multi-asset Greeks (`OptionPricing.exchange_greeks`). *)
  type exchange_greeks = OptionPricing.exchange_greeks

  (* ---- Canonical NAG S30 short names ---- *)

  (* `s30aa spec` computes the Black-Scholes-Merton European option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30aa` (`nag_opt_bsm_price`); `OptionPricing.blackScholes`. *)
  val s30aa : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30ab spec` computes the Black-Scholes-Merton European option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ab` (`nag_opt_bsm_greeks`); `OptionPricing.blackScholes`. *)
  val s30ab : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30ba spec` computes the floating-strike lookback option price.

     Raises: `FinanceError.Error` on invalid parameters or extremum ordering.

     Equivalents: NAG `s30ba` (`nag_opt_lookback_fl_price`); `OptionPricing.lookback`. *)
  val s30ba : {
    kind : call_put,
    spot : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30bb spec` computes the floating-strike lookback option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters or extremum ordering.

     Equivalents: NAG `s30bb` (`nag_opt_lookback_fl_greeks`); `OptionPricing.lookback`. *)
  val s30bb : {
    kind : call_put,
    spot : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30bc spec` computes the fixed-strike lookback option price.

     Raises: `FinanceError.Error` on invalid parameters or extremum ordering.

     Equivalents: NAG `s30bc` (`nag_opt_lookback_fx_price`); `OptionPricing.lookback`. *)
  val s30bc : {
    kind : call_put,
    spot : real,
    strike : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30bd spec` computes the fixed-strike lookback option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters or extremum ordering.

     Equivalents: NAG `s30bd` (`nag_opt_lookback_fx_greeks`); `OptionPricing.lookback`. *)
  val s30bd : {
    kind : call_put,
    spot : real,
    strike : real,
    extremum : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30ca spec` computes the cash-or-nothing binary option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ca` (`nag_opt_binary_cash_price`); `OptionPricing.digital`. *)
  val s30ca : {
    kind : call_put,
    payout : real,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30cb spec` computes the cash-or-nothing binary option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cb` (`nag_opt_binary_cash_greeks`); `OptionPricing.digital`. *)
  val s30cb : {
    kind : call_put,
    payout : real,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30cc spec` computes the asset-or-nothing binary option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cc` (`nag_opt_binary_asset_price`); `OptionPricing.digital`. *)
  val s30cc : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30cd spec` computes the asset-or-nothing binary option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cd` (`nag_opt_binary_asset_greeks`); `OptionPricing.digital`. *)
  val s30cd : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30fa spec` computes the Reiner-Rubinstein single-barrier option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30fa` (`nag_opt_barrier_price`); `OptionPricing.barrier`. *)
  val s30fa : {
    kind : call_put,
    barrierKind : barrier_kind,
    spot : real,
    strike : real,
    barrierLevel : real,
    rebate : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30fb spec` computes the Reiner-Rubinstein single-barrier option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30fb` (`nag_opt_barrier_greeks`); `OptionPricing.barrier`. *)
  val s30fb : {
    kind : call_put,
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

  (* `s30ja spec` computes the Merton (1976) jump-diffusion European option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ja` (`nag_opt_jumpdiff_price`); `OptionPricing.mertonJump`. *)
  val s30ja : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : merton_jump_params
  } -> real

  (* `s30jb spec` computes the Merton (1976) jump-diffusion European option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30jb` (`nag_opt_jumpdiff_greeks`); `OptionPricing.mertonJump`. *)
  val s30jb : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : merton_jump_params
  } -> greeks

  (* `s30na spec` computes the Heston stochastic-volatility European option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30na` (`nag_opt_heston_price`); `OptionPricing.heston`. *)
  val s30na : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : heston_params
  } -> real

  (* `s30nb spec` computes the Heston stochastic-volatility European option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30nb` (`nag_opt_heston_greeks`); `OptionPricing.heston`. *)
  val s30nb : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    params : heston_params
  } -> greeks

  (* `s30nc spec` computes the piecewise-constant term-structure Heston European option price.

     Raises: `FinanceError.Error` on invalid segments or parameters.

     Equivalents: NAG `s30nc` (`nag_opt_heston_term_price`); `OptionPricing.hestonTermStructure`. *)
  val s30nc : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real,
    v0 : real,
    segments : heston_segment vector
  } -> real

  (* `s30qc spec` computes the Bjerksund-Stensland (2002) American option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qc` (`nag_opt_amer_bs_price`); `OptionPricing.americanBjerksundStensland`. *)
  val s30qc : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30qd spec` computes the Bjerksund-Stensland (2002) American option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qd` (`nag_opt_amer_bs_greeks`); `OptionPricing.americanBjerksundStensland`. *)
  val s30qd : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* `s30sa spec` computes the continuous geometric-average Asian option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sa` (`nag_opt_asian_geom_price`); `OptionPricing.asianGeometric`. *)
  val s30sa : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30sb spec` computes the continuous geometric-average Asian option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sb` (`nag_opt_asian_geom_greeks`); `OptionPricing.asianGeometric`. *)
  val s30sb : {
    kind : call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> greeks

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_opt_bsm_price spec` computes the Black-Scholes-Merton European option price (`s30aa`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30aa` (`nag_opt_bsm_price`). *)
  val nag_opt_bsm_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_bsm_greeks spec` computes Black-Scholes-Merton price and Greeks (`s30ab`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ab` (`nag_opt_bsm_greeks`). *)
  val nag_opt_bsm_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_bsm_grid spec` evaluates Black-Scholes-Merton prices over a 2D strike-expiry grid.

     Raises: `FinanceError.Error` on shape, parameter, or `FinanceLimits.t` violation.

     Equivalents: NAG `s30aa` vectorized grid; `OptionPricing.blackScholesGrid`. *)
  val nag_opt_bsm_grid : {
    limits : FinanceLimits.t, kind : call_put, spot : real,
    strikes : Tensor.f64, expiries : Tensor.f64,
    rate : real, divYield : real, vol : real
  } -> Tensor.f64

  (* `nag_opt_lookback_fl_price spec` computes the floating-strike lookback price (`s30ba`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ba` (`nag_opt_lookback_fl_price`). *)
  val nag_opt_lookback_fl_price : {
    kind : call_put, spot : real, extremum : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_lookback_fl_greeks spec` computes floating-strike lookback price and Greeks (`s30bb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30bb` (`nag_opt_lookback_fl_greeks`). *)
  val nag_opt_lookback_fl_greeks : {
    kind : call_put, spot : real, extremum : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_lookback_fx_price spec` computes the fixed-strike lookback price (`s30bc`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30bc` (`nag_opt_lookback_fx_price`). *)
  val nag_opt_lookback_fx_price : {
    kind : call_put, spot : real, strike : real, extremum : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_lookback_fx_greeks spec` computes fixed-strike lookback price and Greeks (`s30bd`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30bd` (`nag_opt_lookback_fx_greeks`). *)
  val nag_opt_lookback_fx_greeks : {
    kind : call_put, spot : real, strike : real, extremum : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_lookback_grid spec` evaluates lookback prices over a 2D strike-expiry grid.

     Raises: `FinanceError.Error` on shape, parameter, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.lookbackGrid`. *)
  val nag_opt_lookback_grid : {
    limits : FinanceLimits.t, kind : call_put, lookbackKind : lookback_kind,
    spot : real, strikes : Tensor.f64, expiries : Tensor.f64,
    extremum : real, rate : real, divYield : real, vol : real
  } -> Tensor.f64

  (* `nag_opt_binary_cash_price spec` computes the cash-or-nothing binary price (`s30ca`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ca` (`nag_opt_binary_cash_price`). *)
  val nag_opt_binary_cash_price : {
    kind : call_put, payout : real, spot : real, strike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_binary_cash_greeks spec` computes cash-or-nothing binary price and Greeks (`s30cb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cb` (`nag_opt_binary_cash_greeks`). *)
  val nag_opt_binary_cash_greeks : {
    kind : call_put, payout : real, spot : real, strike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_binary_asset_price spec` computes the asset-or-nothing binary price (`s30cc`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cc` (`nag_opt_binary_asset_price`). *)
  val nag_opt_binary_asset_price : {
    kind : call_put, spot : real, strike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_binary_asset_greeks spec` computes asset-or-nothing binary price and Greeks (`s30cd`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30cd` (`nag_opt_binary_asset_greeks`). *)
  val nag_opt_binary_asset_greeks : {
    kind : call_put, spot : real, strike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_gap_price spec` computes the European gap option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.gap`. *)
  val nag_opt_gap_price : {
    kind : call_put, spot : real, payoffStrike : real, triggerStrike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_gap_greeks spec` computes the European gap option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.gap`. *)
  val nag_opt_gap_greeks : {
    kind : call_put, spot : real, payoffStrike : real, triggerStrike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_supershare_price spec` computes the Hakansson supershare option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.supershare`. *)
  val nag_opt_supershare_price : {
    spot : real, lowerStrike : real, upperStrike : real,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_barrier_price spec` computes the single-barrier option price (`s30fa`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30fa` (`nag_opt_barrier_price`). *)
  val nag_opt_barrier_price : {
    kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
    barrierLevel : real, rebate : real, rate : real, divYield : real,
    vol : real, expiry : real
  } -> real

  (* `nag_opt_barrier_greeks spec` computes single-barrier price and Greeks (`s30fb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30fb` (`nag_opt_barrier_greeks`). *)
  val nag_opt_barrier_greeks : {
    kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
    barrierLevel : real, rebate : real, rate : real, divYield : real,
    vol : real, expiry : real
  } -> greeks

  (* `nag_opt_barrier_discrete_greeks spec` computes BGK discrete-monitoring single-barrier price and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.barrierDiscrete`. *)
  val nag_opt_barrier_discrete_greeks : {
    kind : call_put, barrierKind : barrier_kind, spot : real, strike : real,
    barrierLevel : real, rebate : real, monitoringSteps : int,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_barrier_grid spec` evaluates single-barrier prices over a 2D strike-expiry grid.

     Raises: `FinanceError.Error` on shape, parameter, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.barrierGrid`. *)
  val nag_opt_barrier_grid : {
    limits : FinanceLimits.t, kind : call_put, barrierKind : barrier_kind,
    spot : real, strikes : Tensor.f64, expiries : Tensor.f64,
    barrierLevel : real, rebate : real, rate : real, divYield : real, vol : real
  } -> Tensor.f64

  (* `nag_opt_double_barrier_price spec` computes the Ikeda-Kunitomo double-barrier option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.doubleBarrier`. *)
  val nag_opt_double_barrier_price : {
    kind : call_put, doubleBarrierKind : double_barrier_kind,
    spot : real, strike : real, lowerBarrier : real, upperBarrier : real,
    rebate : real, monitoringSteps : int option,
    rate : real, divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_double_barrier_greeks spec` computes double-barrier price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.doubleBarrier`. *)
  val nag_opt_double_barrier_greeks : {
    kind : call_put, doubleBarrierKind : double_barrier_kind,
    spot : real, strike : real, lowerBarrier : real, upperBarrier : real,
    rebate : real, monitoringSteps : int option,
    rate : real, divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_jumpdiff_price spec` computes the Merton jump-diffusion price (`s30ja`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30ja` (`nag_opt_jumpdiff_price`). *)
  val nag_opt_jumpdiff_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : merton_jump_params
  } -> real

  (* `nag_opt_jumpdiff_greeks spec` computes Merton jump-diffusion price and Greeks (`s30jb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30jb` (`nag_opt_jumpdiff_greeks`). *)
  val nag_opt_jumpdiff_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : merton_jump_params
  } -> greeks

  (* `nag_opt_bates_price spec` computes the Bates (1996) jump-stochastic-volatility option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.bates`. *)
  val nag_opt_bates_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : bates_params
  } -> real

  (* `nag_opt_bates_greeks spec` computes Bates (1996) price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.bates`. *)
  val nag_opt_bates_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : bates_params
  } -> greeks

  (* `nag_opt_heston_price spec` computes the Heston stochastic-volatility price (`s30na`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30na` (`nag_opt_heston_price`). *)
  val nag_opt_heston_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : heston_params
  } -> real

  (* `nag_opt_heston_greeks spec` computes Heston price and analytical Greeks (`s30nb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30nb` (`nag_opt_heston_greeks`). *)
  val nag_opt_heston_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, params : heston_params
  } -> greeks

  (* `nag_opt_heston_grid spec` evaluates Heston prices over a 2D strike-expiry grid.

     Raises: `FinanceError.Error` on shape, parameter, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.hestonGrid`. *)
  val nag_opt_heston_grid : {
    limits : FinanceLimits.t, kind : call_put, spot : real,
    strikes : Tensor.f64, expiries : Tensor.f64,
    rate : real, divYield : real, params : heston_params
  } -> Tensor.f64

  (* `nag_opt_heston_term_price spec` computes term-structure Heston option price (`s30nc`).

     Raises: `FinanceError.Error` on invalid segments or parameters.

     Equivalents: NAG `s30nc` (`nag_opt_heston_term_price`). *)
  val nag_opt_heston_term_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, v0 : real, segments : heston_segment vector
  } -> real

  (* `nag_opt_heston_term_greeks spec` computes term-structure Heston price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid segments or parameters.

     Equivalents: `OptionPricing.hestonTermStructure`. *)
  val nag_opt_heston_term_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, expiry : real, v0 : real, segments : heston_segment vector
  } -> greeks

  (* `nag_opt_heston_calibrate spec` calibrates Heston parameters to market option quotes.

     Raises: `FinanceError.Error` on invalid quotes or tolerances.

     Equivalents: `OptionPricing.hestonCalibrate`. *)
  val nag_opt_heston_calibrate : {
    spot : real, rate : real, divYield : real, quotes : heston_quote vector,
    initial : heston_params option, maxIter : int, tol : real
  } -> heston_calibration_result

  (* `nag_opt_amer_bs_price spec` computes the Bjerksund-Stensland American price (`s30qc`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qc` (`nag_opt_amer_bs_price`). *)
  val nag_opt_amer_bs_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_amer_bs_greeks spec` computes Bjerksund-Stensland American price and Greeks (`s30qd`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30qd` (`nag_opt_amer_bs_greeks`). *)
  val nag_opt_amer_bs_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_amer_grid spec` evaluates American option prices over a 2D strike-expiry grid.

     Raises: `FinanceError.Error` on shape, parameter, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.americanGrid`. *)
  val nag_opt_amer_grid : {
    limits : FinanceLimits.t, kind : call_put, spot : real,
    strikes : Tensor.f64, expiries : Tensor.f64,
    rate : real, divYield : real, vol : real
  } -> Tensor.f64

  (* `nag_opt_amer_baw_price spec` computes the Barone-Adesi-Whaley American option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.americanBaw`. *)
  val nag_opt_amer_baw_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_amer_baw_greeks spec` computes Barone-Adesi-Whaley American price and Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.americanBaw`. *)
  val nag_opt_amer_baw_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_amer_tree spec` prices an American option on a CRR or Leisen-Reimer binomial tree.

     Raises: `FinanceError.Error` on invalid parameters or step count.

     Equivalents: `OptionPricing.americanTree`. *)
  val nag_opt_amer_tree : {
    kind : call_put, method : tree_method, steps : int, richardson : bool,
    spot : real, strike : real, rate : real, divYield : real, vol : real, expiry : real
  } -> tree_result

  (* `nag_opt_asian_geom_price spec` computes the geometric Asian option price (`s30sa`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sa` (`nag_opt_asian_geom_price`). *)
  val nag_opt_asian_geom_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_asian_geom_greeks spec` computes geometric Asian price and Greeks (`s30sb`).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: NAG `s30sb` (`nag_opt_asian_geom_greeks`). *)
  val nag_opt_asian_geom_greeks : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> greeks

  (* `nag_opt_asian_arith_price spec` computes the Turnbull-Wakeman arithmetic Asian price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.asianArithmetic`. *)
  val nag_opt_asian_arith_price : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> real

  (* `nag_opt_asian_arith_curran spec` computes the Curran conditioning arithmetic Asian price and bounds.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.asianArithmeticCurran`. *)
  val nag_opt_asian_arith_curran : {
    kind : call_put, spot : real, strike : real, rate : real,
    divYield : real, vol : real, expiry : real
  } -> curran_result

  (* `nag_opt_chooser_price spec` computes the Rubinstein simple or complex chooser option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.chooser`. *)
  val nag_opt_chooser_price : {
    chooserKind : chooser_kind, spot : real, choiceTime : real,
    rate : real, divYield : real, vol : real
  } -> real

  (* `nag_opt_compound_price spec` computes the Geske compound option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.compound`. *)
  val nag_opt_compound_price : {
    compoundKind : compound_kind, spot : real, strike1 : real, strike2 : real,
    expiry1 : real, expiry2 : real, rate : real, divYield : real, vol : real
  } -> real

  (* `nag_opt_forward_start_price spec` computes the Rubinstein forward-start option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.forwardStart`. *)
  val nag_opt_forward_start_price : {
    kind : call_put, spot : real, strikeRatio : real, startTime : real,
    expiry : real, rate : real, divYield : real, vol : real
  } -> real

  (* `nag_opt_forward_start_greeks spec` computes forward-start price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.forwardStart`. *)
  val nag_opt_forward_start_greeks : {
    kind : call_put, spot : real, strikeRatio : real, startTime : real,
    expiry : real, rate : real, divYield : real, vol : real
  } -> greeks

  (* `nag_opt_exchange_greeks spec` computes the Margrabe exchange option price and multi-asset Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.exchange`. *)
  val nag_opt_exchange_greeks : {
    spot1 : real, spot2 : real, quantity1 : real, quantity2 : real,
    divYield1 : real, divYield2 : real, vol1 : real, vol2 : real,
    corr : real, expiry : real
  } -> exchange_greeks

  (* `nag_opt_spread_price spec` computes the two-asset spread option price (Kirk or Bjerksund-Stensland).

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.spread`. *)
  val nag_opt_spread_price : {
    kind : call_put, method : spread_method, spot1 : real, spot2 : real,
    strike : real, rate : real, divYield1 : real, divYield2 : real,
    vol1 : real, vol2 : real, corr : real, expiry : real
  } -> real

  (* `nag_opt_quanto_price spec` computes the Reiner fixed-FX quanto option price.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.quanto`. *)
  val nag_opt_quanto_price : {
    kind : call_put, spot : real, strike : real, fixedFxRate : real,
    domRate : real, forRate : real, forDivYield : real,
    assetVol : real, fxVol : real, fxCorr : real, expiry : real
  } -> real

  (* `nag_opt_quanto_greeks spec` computes the Reiner quanto option price and analytical Greeks.

     Raises: `FinanceError.Error` on invalid parameters.

     Equivalents: `OptionPricing.quanto`. *)
  val nag_opt_quanto_greeks : {
    kind : call_put, spot : real, strike : real, fixedFxRate : real,
    domRate : real, forRate : real, forDivYield : real,
    assetVol : real, fxVol : real, fxCorr : real, expiry : real
  } -> greeks

  (* `nag_opt_implied_vol_black spec` computes machine-precision Black-76 implied volatility.

     Raises: `FinanceError.Error` on arbitrage-bound violation or invalid inputs.

     Equivalents: `OptionPricing.impliedVolBlack`. *)
  val nag_opt_implied_vol_black : {
    kind : call_put, forward : real, strike : real,
    discountFactor : real, expiry : real, targetPrice : real
  } -> real

  (* `nag_opt_implied_vol_black_grid spec` inverts a 2D strike-expiry grid of Black-76 prices.

     Raises: `FinanceError.Error` on shape, arbitrage-bound, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.impliedVolBlackGrid`. *)
  val nag_opt_implied_vol_black_grid : {
    limits : FinanceLimits.t, kind : call_put, forwards : Tensor.f64,
    strikes : Tensor.f64, expiries : Tensor.f64,
    discountFactors : Tensor.f64, targetPrices : Tensor.f64
  } -> Tensor.f64

  (* `nag_opt_implied_vol_normal spec` computes Bachelier normal implied volatility.

     Raises: `FinanceError.Error` on arbitrage-bound violation or invalid inputs.

     Equivalents: `OptionPricing.impliedVolNormal`. *)
  val nag_opt_implied_vol_normal : {
    kind : call_put, forward : real, strike : real,
    discountFactor : real, expiry : real, targetPrice : real
  } -> real

  (* `nag_opt_implied_vol_normal_grid spec` inverts a 2D strike-expiry grid of Bachelier prices.

     Raises: `FinanceError.Error` on shape, arbitrage-bound, or `FinanceLimits.t` violation.

     Equivalents: `OptionPricing.impliedVolNormalGrid`. *)
  val nag_opt_implied_vol_normal_grid : {
    limits : FinanceLimits.t, kind : call_put, forwards : Tensor.f64,
    strikes : Tensor.f64, expiries : Tensor.f64,
    discountFactors : Tensor.f64, targetPrices : Tensor.f64
  } -> Tensor.f64
end
