(* NAG Mark 31.1 Chapter S30 financial option pricing compatibility facade.

   Implements: NAG_S30 *)
structure NagS30 :> NAG_S30 =
struct
  type call_put = Instrument.call_put
  type greeks = OptionPricing.greeks
  type barrier_kind = OptionPricing.barrier_kind
  type double_barrier_kind = OptionPricing.double_barrier_kind
  type lookback_kind = OptionPricing.lookback_kind
  type heston_params = OptionPricing.heston_params
  type heston_segment = OptionPricing.heston_segment
  type heston_quote = OptionPricing.heston_quote
  type heston_calibration_result = OptionPricing.heston_calibration_result
  type merton_jump_params = OptionPricing.merton_jump_params
  type bates_params = OptionPricing.bates_params
  type tree_method = OptionPricing.tree_method
  type tree_result = OptionPricing.tree_result
  type curran_result = OptionPricing.curran_result
  type chooser_kind = OptionPricing.chooser_kind
  type compound_kind = OptionPricing.compound_kind
  type spread_method = OptionPricing.spread_method
  type exchange_greeks = OptionPricing.exchange_greeks

  (* ---- Canonical NAG S30 short names ---- *)

  fun s30aa spec = #price (OptionPricing.blackScholes spec)
  val s30ab = OptionPricing.blackScholes

  fun s30bb {kind, spot, extremum, rate, divYield, vol, expiry} =
    OptionPricing.lookback {
      kind = kind, lookbackKind = OptionPricing.FloatingStrike,
      spot = spot, strike = 0.0, extremum = extremum,
      rate = rate, divYield = divYield, vol = vol, expiry = expiry
    }

  fun s30ba spec = #price (s30bb spec)

  fun s30bd {kind, spot, strike, extremum, rate, divYield, vol, expiry} =
    OptionPricing.lookback {
      kind = kind, lookbackKind = OptionPricing.FixedStrike,
      spot = spot, strike = strike, extremum = extremum,
      rate = rate, divYield = divYield, vol = vol, expiry = expiry
    }

  fun s30bc spec = #price (s30bd spec)

  fun s30cb {kind, payout, spot, strike, rate, divYield, vol, expiry} =
    OptionPricing.digital {
      kind = kind, digitalKind = OptionPricing.CashOrNothing payout,
      spot = spot, strike = strike, rate = rate, divYield = divYield,
      vol = vol, expiry = expiry
    }

  fun s30ca spec = #price (s30cb spec)

  fun s30cd {kind, spot, strike, rate, divYield, vol, expiry} =
    OptionPricing.digital {
      kind = kind, digitalKind = OptionPricing.AssetOrNothing,
      spot = spot, strike = strike, rate = rate, divYield = divYield,
      vol = vol, expiry = expiry
    }

  fun s30cc spec = #price (s30cd spec)

  fun s30fa spec = #price (OptionPricing.barrier spec)
  val s30fb = OptionPricing.barrier

  fun s30ja spec = #price (OptionPricing.mertonJump spec)
  val s30jb = OptionPricing.mertonJump

  fun s30na spec = #price (OptionPricing.heston spec)
  val s30nb = OptionPricing.heston

  fun s30nc spec = #price (OptionPricing.hestonTermStructure spec)

  fun s30qc spec = #price (OptionPricing.americanBjerksundStensland spec)
  val s30qd = OptionPricing.americanBjerksundStensland

  fun s30sa spec = #price (OptionPricing.asianGeometric spec)
  val s30sb = OptionPricing.asianGeometric

  (* ---- Descriptive long-name aliases ---- *)

  val nag_opt_bsm_price = s30aa
  val nag_opt_bsm_greeks = s30ab
  val nag_opt_bsm_grid = OptionPricing.blackScholesGrid

  val nag_opt_lookback_fl_price = s30ba
  val nag_opt_lookback_fl_greeks = s30bb
  val nag_opt_lookback_fx_price = s30bc
  val nag_opt_lookback_fx_greeks = s30bd
  val nag_opt_lookback_grid = OptionPricing.lookbackGrid

  val nag_opt_binary_cash_price = s30ca
  val nag_opt_binary_cash_greeks = s30cb
  val nag_opt_binary_asset_price = s30cc
  val nag_opt_binary_asset_greeks = s30cd

  fun nag_opt_gap_price spec = #price (OptionPricing.gap spec)
  val nag_opt_gap_greeks = OptionPricing.gap
  fun nag_opt_supershare_price spec = #price (OptionPricing.supershare spec)

  val nag_opt_barrier_price = s30fa
  val nag_opt_barrier_greeks = s30fb
  val nag_opt_barrier_discrete_greeks = OptionPricing.barrierDiscrete
  val nag_opt_barrier_grid = OptionPricing.barrierGrid

  fun nag_opt_double_barrier_price spec = #price (OptionPricing.doubleBarrier spec)
  val nag_opt_double_barrier_greeks = OptionPricing.doubleBarrier

  val nag_opt_jumpdiff_price = s30ja
  val nag_opt_jumpdiff_greeks = s30jb

  fun nag_opt_bates_price spec = #price (OptionPricing.bates spec)
  val nag_opt_bates_greeks = OptionPricing.bates

  val nag_opt_heston_price = s30na
  val nag_opt_heston_greeks = s30nb
  val nag_opt_heston_grid = OptionPricing.hestonGrid
  val nag_opt_heston_term_price = s30nc
  val nag_opt_heston_term_greeks = OptionPricing.hestonTermStructure
  val nag_opt_heston_calibrate = OptionPricing.hestonCalibrate

  val nag_opt_amer_bs_price = s30qc
  val nag_opt_amer_bs_greeks = s30qd
  val nag_opt_amer_grid = OptionPricing.americanGrid
  fun nag_opt_amer_baw_price spec = #price (OptionPricing.americanBaw spec)
  val nag_opt_amer_baw_greeks = OptionPricing.americanBaw
  val nag_opt_amer_tree = OptionPricing.americanTree

  val nag_opt_asian_geom_price = s30sa
  val nag_opt_asian_geom_greeks = s30sb
  val nag_opt_asian_arith_price = OptionPricing.asianArithmetic
  val nag_opt_asian_arith_curran = OptionPricing.asianArithmeticCurran

  val nag_opt_chooser_price = OptionPricing.chooser
  val nag_opt_compound_price = OptionPricing.compound
  fun nag_opt_forward_start_price spec = #price (OptionPricing.forwardStart spec)
  val nag_opt_forward_start_greeks = OptionPricing.forwardStart
  val nag_opt_exchange_greeks = OptionPricing.exchange
  val nag_opt_spread_price = OptionPricing.spread
  fun nag_opt_quanto_price spec = #price (OptionPricing.quanto spec)
  val nag_opt_quanto_greeks = OptionPricing.quanto

  val nag_opt_implied_vol_black = OptionPricing.impliedVolBlack
  val nag_opt_implied_vol_black_grid = OptionPricing.impliedVolBlackGrid
  val nag_opt_implied_vol_normal = OptionPricing.impliedVolNormal
  val nag_opt_implied_vol_normal_grid = OptionPricing.impliedVolNormalGrid
end
