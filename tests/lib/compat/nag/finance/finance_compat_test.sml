(* libraries: test/unit collections math/algebra math/float tensor finance compat/nag/finance *)
(* End-to-end acceptance suite exercising every canonical NAG Mark 31.1 Chapter
   S30 short name (`s30aa`..`s30sb`), descriptive long-name alias (`nag_opt_*`),
   vectorized strike-maturity grid, and 16 MiB fixed-heap bomb guard in
   `lib/compat/nag/finance` (`NagS30`).

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure NagFinanceCompatTest =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun greeksEq (a : NagS30.greeks, b : NagS30.greeks) : bool =
    Real.== (#price a, #price b)
    andalso Real.== (#delta a, #delta b)
    andalso Real.== (#gamma a, #gamma b)
    andalso Real.== (#vega a, #vega b)
    andalso Real.== (#theta a, #theta b)
    andalso Real.== (#rho a, #rho b)
    andalso Real.== (#vanna a, #vanna b)
    andalso Real.== (#volga a, #volga b)

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun raisesLimitExceeded (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle FinanceError.Error {code = FinanceError.LimitExceeded, ...} => true
         | FinanceError.Error _ => false

  (* ---- 1. BSM, Lookback & Digital Short Names and Aliases (`s30aa`..`s30cd`) ---- *)

  fun testBsmLookbackDigital () : unit =
    let
      val bsmSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0
      }
      val pBsm = NagS30.s30aa bsmSpec
      val gBsm = NagS30.s30ab bsmSpec
      val () = check ("s30aa matches BSM reference & nag_opt_bsm_price",
        approx (1.0e~12, pBsm, 10.450583572185565)
        andalso Real.== (pBsm, NagS30.nag_opt_bsm_price bsmSpec))
      val () = check ("s30ab matches nag_opt_bsm_greeks & OptionPricing.blackScholes",
        greeksEq (gBsm, NagS30.nag_opt_bsm_greeks bsmSpec)
        andalso greeksEq (gBsm, OptionPricing.blackScholes bsmSpec))

      (* Lookback floating (`s30ba`/`s30bb`) & fixed (`s30bc`/`s30bd`) *)
      val flSpec = {
        kind = Instrument.Call, spot = 120.0, extremum = 100.0,
        rate = 0.10, divYield = 0.06, vol = 0.30, expiry = 0.5
      }
      val fxSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 95.0, extremum = 100.0,
        rate = 0.10, divYield = 0.0, vol = 0.25, expiry = 0.5
      }
      val () = check ("s30ba/s30bb floating lookback short & long aliases match Haug fixture",
        approx (1.0e~4, NagS30.s30ba flSpec, 25.353355)
        andalso Real.== (NagS30.s30ba flSpec, NagS30.nag_opt_lookback_fl_price flSpec)
        andalso greeksEq (NagS30.s30bb flSpec, NagS30.nag_opt_lookback_fl_greeks flSpec))
      val () = check ("s30bc/s30bd fixed lookback short & long aliases match fixture",
        approx (1.0e~4, NagS30.s30bc fxSpec, 21.915969)
        andalso Real.== (NagS30.s30bc fxSpec, NagS30.nag_opt_lookback_fx_price fxSpec)
        andalso greeksEq (NagS30.s30bd fxSpec, NagS30.nag_opt_lookback_fx_greeks fxSpec))

      (* Binary cash (`s30ca`/`s30cb`), asset (`s30cc`/`s30cd`), gap, supershare *)
      val cashSpec = {
        kind = Instrument.Call, payout = 1.0, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0
      }
      val assetSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0
      }
      val pCash = NagS30.s30ca cashSpec
      val pAsset = NagS30.s30cc assetSpec
      val () = check ("s30ca..s30cd cash/asset digital aliases and BSM replication",
        Real.== (pCash, NagS30.nag_opt_binary_cash_price cashSpec)
        andalso greeksEq (NagS30.s30cb cashSpec, NagS30.nag_opt_binary_cash_greeks cashSpec)
        andalso Real.== (pAsset, NagS30.nag_opt_binary_asset_price assetSpec)
        andalso greeksEq (NagS30.s30cd assetSpec, NagS30.nag_opt_binary_asset_greeks assetSpec)
        andalso approx (1.0e~12, pAsset - 100.0 * pCash, pBsm))

      val gapSpec = {
        kind = Instrument.Call, spot = 50.0, payoffStrike = 57.0, triggerStrike = 50.0,
        rate = 0.09, divYield = 0.0, vol = 0.20, expiry = 0.5
      }
      val ssSpec = {
        spot = 100.0, lowerStrike = 90.0, upperStrike = 110.0,
        rate = 0.10, divYield = 0.10, vol = 0.20, expiry = 0.25
      }
      val () = check ("nag_opt_gap_price/greeks and nag_opt_supershare_price",
        approx (1.0e~6, NagS30.nag_opt_gap_price gapSpec, ~0.0052525)
        andalso Real.== (NagS30.nag_opt_gap_price gapSpec, #price (NagS30.nag_opt_gap_greeks gapSpec))
        andalso approx (1.0e~6, NagS30.nag_opt_supershare_price ssSpec, 0.7389401))
    in
      ()
    end

  (* ---- 2. Barrier, Jump-Diffusion, Heston, American & Asian (`s30fa`..`s30sb`) ---- *)

  fun testBarriersStochVolAmericanAsian () : unit =
    let
      (* Barrier `s30fa`/`s30fb` + discrete + double barrier *)
      val barSpec = {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strike = 100.0, barrierLevel = 88.0, rebate = 0.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val dbSpec = {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }
      val () = check ("s30fa/s30fb barrier & discrete/double-barrier aliases",
        Real.== (NagS30.s30fa barSpec, NagS30.nag_opt_barrier_price barSpec)
        andalso greeksEq (NagS30.s30fb barSpec, NagS30.nag_opt_barrier_greeks barSpec)
        andalso #price (NagS30.nag_opt_barrier_discrete_greeks {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
          spot = 100.0, strike = 100.0, barrierLevel = 88.0, rebate = 0.0,
          monitoringSteps = 12, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
        }) > NagS30.s30fa barSpec
        andalso approx (1.0e~8, NagS30.nag_opt_double_barrier_price dbSpec, 2.29103463)
        andalso Real.== (NagS30.nag_opt_double_barrier_price dbSpec,
                         #price (NagS30.nag_opt_double_barrier_greeks dbSpec)))

      (* Merton `s30ja`/`s30jb` & Bates *)
      val mjSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0,
        params = {vol = 0.18, lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20}
      }
      val batesSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7,
                  lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20}
      }
      val () = check ("s30ja/s30jb Merton & Bates aliases",
        Real.== (NagS30.s30ja mjSpec, NagS30.nag_opt_jumpdiff_price mjSpec)
        andalso greeksEq (NagS30.s30jb mjSpec, NagS30.nag_opt_jumpdiff_greeks mjSpec)
        andalso approx (1.0e~8, NagS30.nag_opt_bates_price batesSpec, 11.51521808)
        andalso Real.== (NagS30.nag_opt_bates_price batesSpec, #price (NagS30.nag_opt_bates_greeks batesSpec)))

      (* Heston `s30na`/`s30nb`/`s30nc` & calibrate *)
      val hp : NagS30.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      val hSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0, params = hp
      }
      val hTsSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 2.0, v0 = 0.04,
        segments = Vector.fromList [
          {endTime = 0.5, kappa = 2.5, theta = 0.03, xi = 0.4, rho = ~0.6},
          {endTime = 2.0, kappa = 1.2, theta = 0.06, xi = 0.6, rho = ~0.75}
        ]
      }
      val calQuotes = Vector.tabulate (5, fn i =>
        let
          val ki = 90.0 + 5.0 * Real.fromInt i
          val px = NagS30.s30na {
            kind = Instrument.Call, spot = 100.0, strike = ki,
            rate = 0.05, divYield = 0.02, expiry = 1.0, params = hp
          }
        in
          {kind = Instrument.Call, strike = ki, expiry = 1.0, marketPrice = px, weight = 1.0}
        end)
      val calRes = NagS30.nag_opt_heston_calibrate {
        spot = 100.0, rate = 0.05, divYield = 0.02, quotes = calQuotes,
        initial = SOME {v0 = 0.045, kappa = 1.8, theta = 0.042, xi = 0.45, rho = ~0.65},
        maxIter = 40, tol = 1.0e~6
      }
      val () = check ("s30na/s30nb/s30nc Heston & calibration aliases",
        approx (1.0e~9, NagS30.s30na hSpec, 8.752596280)
        andalso Real.== (NagS30.s30na hSpec, NagS30.nag_opt_heston_price hSpec)
        andalso greeksEq (NagS30.s30nb hSpec, NagS30.nag_opt_heston_greeks hSpec)
        andalso approx (1.0e~8, NagS30.s30nc hTsSpec, 13.16683067)
        andalso Real.== (NagS30.s30nc hTsSpec, NagS30.nag_opt_heston_term_price hTsSpec)
        andalso Real.== (NagS30.s30nc hTsSpec, #price (NagS30.nag_opt_heston_term_greeks hTsSpec))
        andalso #rmse calRes < 1.0e~3)

      (* American `s30qc`/`s30qd`, BAW, Tree *)
      val amSpec = {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val treeRes = NagS30.nag_opt_amer_tree {
        kind = Instrument.Put, method = OptionPricing.LeisenReimer,
        steps = 81, richardson = true, spot = 100.0, strike = 100.0,
        rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val () = check ("s30qc/s30qd American BS2002, BAW, and tree aliases",
        Real.== (NagS30.s30qc amSpec, NagS30.nag_opt_amer_bs_price amSpec)
        andalso greeksEq (NagS30.s30qd amSpec, NagS30.nag_opt_amer_bs_greeks amSpec)
        andalso Real.== (NagS30.nag_opt_amer_baw_price amSpec, #price (NagS30.nag_opt_amer_baw_greeks amSpec))
        andalso approx (0.05, NagS30.s30qc amSpec, #price treeRes)
        andalso approx (0.05, NagS30.nag_opt_amer_baw_price amSpec, #price treeRes))

      (* Asian `s30sa`/`s30sb`, arithmetic & Curran *)
      val asSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      }
      val curRes = NagS30.nag_opt_asian_arith_curran asSpec
      val () = check ("s30sa/s30sb geometric Asian, arithmetic, and Curran aliases",
        Real.== (NagS30.s30sa asSpec, NagS30.nag_opt_asian_geom_price asSpec)
        andalso greeksEq (NagS30.s30sb asSpec, NagS30.nag_opt_asian_geom_greeks asSpec)
        andalso NagS30.nag_opt_asian_arith_price asSpec > NagS30.s30sa asSpec
        andalso #lowerBound curRes <= #price curRes
        andalso #price curRes <= #upperBound curRes)
    in
      ()
    end

  (* ---- 3. Exotics, Multi-Asset, Vectorized Grids & 16 MiB Bomb Guards ---- *)

  fun testExoticsGridsAndBombs () : unit =
    let
      val pCh = NagS30.nag_opt_chooser_price {
        chooserKind = OptionPricing.SimpleChooser {strike = 50.0, expiry = 0.5},
        spot = 50.0, choiceTime = 0.25, rate = 0.08, divYield = 0.0, vol = 0.25
      }
      val pCmp = NagS30.nag_opt_compound_price {
        compoundKind = OptionPricing.PutOnCall, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
        expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
      }
      val fsSpec = {
        kind = Instrument.Call, spot = 60.0, strikeRatio = 1.1, startTime = 0.25,
        expiry = 1.0, rate = 0.08, divYield = 0.04, vol = 0.30
      }
      val exG = NagS30.nag_opt_exchange_greeks {
        spot1 = 130.0, spot2 = 100.0, quantity1 = 1.0, quantity2 = 1.0,
        divYield1 = 0.0, divYield2 = 0.0, vol1 = 0.20, vol2 = 0.20, corr = 0.5, expiry = 0.5
      }
      val spP = NagS30.nag_opt_spread_price {
        kind = Instrument.Call, method = OptionPricing.BjerksundStensland2014,
        spot1 = 110.0, spot2 = 100.0, strike = 15.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }
      val qSpec = {
        kind = Instrument.Call, spot = 100.0, strike = 105.0, fixedFxRate = 1.5,
        domRate = 0.08, forRate = 0.05, forDivYield = 0.04,
        assetVol = 0.20, fxVol = 0.10, fxCorr = 0.30, expiry = 0.5
      }
      val () = check ("Exotic and multi-asset aliases match Haug fixtures",
        approx (1.0e~5, pCh, 6.1070775)
        andalso approx (1.0e~5, pCmp, 21.1963504)
        andalso approx (1.0e~5, NagS30.nag_opt_forward_start_price fsSpec, 4.4064543)
        andalso Real.== (NagS30.nag_opt_forward_start_price fsSpec,
                         #price (NagS30.nag_opt_forward_start_greeks fsSpec))
        andalso approx (1.0e~5, #price exG, 30.1997001)
        andalso approx (1.0e~5, spP, 8.0390974)
        andalso approx (1.0e~5, NagS30.nag_opt_quanto_price qSpec, 5.3280339)
        andalso Real.== (NagS30.nag_opt_quanto_price qSpec,
                         #price (NagS30.nag_opt_quanto_greeks qSpec)))

      (* Vectorized grids & implied volatility *)
      val strikesT = Tensor.fromList TensorDtype.f64 ([3], [90.0, 100.0, 110.0])
      val expiriesT = Tensor.fromList TensorDtype.f64 ([2], [0.5, 1.0])
      val fwdsT = Tensor.fromList TensorDtype.f64 ([2], [100.0 * Math.exp 0.015, 100.0 * Math.exp 0.03])
      val dfsT = Tensor.fromList TensorDtype.f64 ([2], [Math.exp ~0.025, Math.exp ~0.05])
      val hp : NagS30.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}

      val gBsm = NagS30.nag_opt_bsm_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.22
      }
      val gHest = NagS30.nag_opt_heston_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, params = hp
      }
      val gBar = NagS30.nag_opt_barrier_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strikes = strikesT, expiries = expiriesT, barrierLevel = 80.0,
        rebate = 0.0, rate = 0.05, divYield = 0.02, vol = 0.22
      }
      val gLb = NagS30.nag_opt_lookback_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
        spot = 100.0, strikes = strikesT, expiries = expiriesT, extremum = 100.0,
        rate = 0.05, divYield = 0.02, vol = 0.22
      }
      val gAm = NagS30.nag_opt_amer_grid {
        limits = FinanceLimits.strict, kind = Instrument.Put, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.22
      }
      val gIvB = NagS30.nag_opt_implied_vol_black_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, forwards = fwdsT,
        strikes = strikesT, expiries = expiriesT, discountFactors = dfsT, targetPrices = gBsm
      }
      val ivB = NagS30.nag_opt_implied_vol_black {
        kind = Instrument.Call, forward = 100.0 * Math.exp 0.03, strike = 100.0,
        discountFactor = Math.exp ~0.05, expiry = 1.0, targetPrice = Tensor.get (gBsm, [1, 1])
      }
      val ivN = NagS30.nag_opt_implied_vol_normal {
        kind = Instrument.Call, forward = ~0.005, strike = ~0.005,
        discountFactor = 1.0, expiry = 1.0, targetPrice = 0.008 / Math.sqrt (2.0 * Math.pi)
      }
      val normGridIn = Tensor.fromList TensorDtype.f64 ([3, 2], [
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 90.0,  discountFactor = Math.exp ~0.025, normalVol = 15.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.03,  strike = 90.0,  discountFactor = Math.exp ~0.05,  normalVol = 15.0, expiry = 1.0}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 100.0, discountFactor = Math.exp ~0.025, normalVol = 15.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.03,  strike = 100.0, discountFactor = Math.exp ~0.05,  normalVol = 15.0, expiry = 1.0}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 110.0, discountFactor = Math.exp ~0.025, normalVol = 15.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.03,  strike = 110.0, discountFactor = Math.exp ~0.05,  normalVol = 15.0, expiry = 1.0})
      ])
      val gIvN = NagS30.nag_opt_implied_vol_normal_grid {
        limits = FinanceLimits.strict, kind = Instrument.Call, forwards = fwdsT,
        strikes = strikesT, expiries = expiriesT, discountFactors = dfsT, targetPrices = normGridIn
      }

      (* 16 MiB fixed-heap bomb guards *)
      val hugeStrikes = Tensor.full TensorDtype.f64 ([5000], 100.0)
      val hugeExpiries = Tensor.full TensorDtype.f64 ([500], 1.0)
    in
      check ("Vectorized grids and scalar/grid IV inverters produce exact results",
        Tensor.shape gBsm = [3, 2]
        andalso Tensor.shape gHest = [3, 2]
        andalso Tensor.shape gBar = [3, 2]
        andalso Tensor.shape gLb = [3, 2]
        andalso Tensor.shape gAm = [3, 2]
        andalso approx (1.0e~12, Tensor.get (gIvB, [1, 1]), 0.22)
        andalso approx (1.0e~12, ivB, 0.22)
        andalso approx (1.0e~12, ivN, 0.008)
        andalso approx (1.0e~11, Tensor.get (gIvN, [1, 1]), 15.0));
      check ("16 MiB heap bomb guards reject oversized grids and arbitrage violations cleanly",
        raisesLimitExceeded (fn () => NagS30.nag_opt_bsm_grid {
          limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
          strikes = hugeStrikes, expiries = hugeExpiries, rate = 0.05, divYield = 0.02, vol = 0.22
        })
        andalso raisesLimitExceeded (fn () => NagS30.nag_opt_heston_grid {
          limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
          strikes = hugeStrikes, expiries = hugeExpiries, rate = 0.05, divYield = 0.02, params = hp
        })
        andalso raisesFinanceError (fn () => NagS30.nag_opt_implied_vol_black {
          kind = Instrument.Call, forward = 100.0, strike = 100.0,
          discountFactor = 1.0, expiry = 1.0, targetPrice = 0.0
        }))
    end

  val tests =
    Test.describe "compat/nag/finance"
      [Test.it "nag-s30-bsm-lookback-digital" testBsmLookbackDigital,
       Test.it "nag-s30-barriers-stochvol-american-asian" testBarriersStochVolAmericanAsian,
       Test.it "nag-s30-exotics-grids-and-16mib-bombs" testExoticsGridsAndBombs]
end

structure NagFinanceCompatTestMain =
  Main (struct val name = "compat/nag/finance" val tests = NagFinanceCompatTest.tests end)
val () = NagFinanceCompatTestMain.main ()
