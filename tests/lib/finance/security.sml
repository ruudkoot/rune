(* libraries: test/unit random digest calendar math/float stats/core tensor finance *)
(* Security, DoS hardening, and resource-bound negative tests across all six
   adversarial bomb classes of lib/finance (docs/plans/lib/finance.md, D10 & M12),
   designed to pass cleanly inside a 16 MiB fixed heap
   (bin/runevm --heap-size 16777216 --heap-limit 16777216):
     1. Contract deep-AST (> 512), exponential shared-DAG (2^30 > 100000 nodes),
        Anytime exercise-date cap (> 2500), and NaN/Inf Const guards.
     2. MonteCarlo scenario-cube cell bomb (numPaths*numSteps*numFactors > 25M)
        pre-allocation guard + invalid HW1F/Heston/date-order/LSM rejection.
     3. Pricing.Pde1d grid bombs (> 50000 nodes or > 5M cells pre-allocation),
        intrinsic-violating impliedVolBlack, invalid analytical/Heston inputs,
        and incompatible method dispatch.
     4. YieldCurve (> 512 pillars), CreditCurve (> 256 knots, negative implied
        hazard, recovery >= 1), VolSurface (> 128 slices, invalid SVI/SABR,
        arbitrage detection), Market projection-curve cycle & non-positive spot
        & non-PSD correlation rejection, and Money currency-mismatch guards.
     5. Instrument portfolio bomb (> 100000 trades), duplicate trade IDs,
        mismatched ourParty, self-trade, and Legal invalid dates / negative
        thresholds/MTAs/MPoR / duplicate MA & CSA IDs.
     6. Risk bump-sweep cap (> 4096 factors rejected before running bumps),
        invalid bump_config, NaN/Inf quote injection in Market.applyBump, and
        invalid Xva.config quantile bounds. *)
structure FinanceSecurityTests =
struct
  val check = Expect.that

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  val nanVal : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0
  val negInf : real = ~1.0 / 0.0

  fun buildMinimalMarket (asOf : CivilDate.t) : Market.t =
    let
      val dc = BusinessCalendar.Act365Fixed
      val ycUsd = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.04, dayCount = dc
      }
      val surf = VolSurface.flatBlack {
        id = "EQ-VOL", asOf = asOf, dayCount = dc, vol = 0.20
      }
      val cc = CreditCurve.flat {
        entityId = "ACME", currency = Money.usd, asOf = asOf,
        hazardRate = 0.02, recoveryRate = 0.40, dayCount = dc
      }
      val m0 = Market.empty asOf
      val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, ycUsd), Money.usd, "USD-OIS")
      val m2 = Market.withVolSurface (m1, surf)
      val m3 = Market.withEquity (m2, {
        ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"
      })
    in
      Market.withCreditCurve (m3, cc)
    end

  (* ---- Bomb Class 1: Contract Deep-AST, Shared-DAG, Exercise Cap & NaN ---- *)

  fun bombClass1ContractAstAndDag () =
    let
      val d0 = ymd (2026, 1, 5)
      val d1 = ymd (2027, 1, 5)

      (* Deep Give nesting (depth = 520 > 512) *)
      fun nestGive (0, c) = c
        | nestGive (n, c) = nestGive (n - 1, Contract.Give c)
      val deepGive = nestGive (Contract.maxContractDepth + 8, Contract.One Money.usd)

      (* Deep observable nesting (depth > 512) *)
      fun nestObs (0, ob) = ob
        | nestObs (n, ob) = nestObs (n - 1, Contract.NegObs ob)
      val deepObsContract = Contract.Scale (nestObs (Contract.maxContractDepth + 8, Contract.Const 1.0), Contract.One Money.usd)

      (* Exponential shared-DAG contract bomb: 30 doublings => 2^30 > 1e9 logical nodes in ~1 KiB RAM *)
      fun dagDouble (0, c) = c
        | dagDouble (n, c) = dagDouble (n - 1, Contract.And (c, c))
      val expDagContract = dagDouble (30, Contract.One Money.usd)

      (* Exponential shared-DAG observable bomb: 25 doublings => 2^25 logical obs nodes *)
      fun dagObs (0, ob) = ob
        | dagObs (n, ob) = dagObs (n - 1, Contract.AddObs (ob, ob))
      val expDagObs = Contract.Scale (dagObs (25, Contract.Const 1.0), Contract.One Money.usd)

      (* Anytime exercise date cap bomb: 2501 dates > maxExerciseDates = 2500 *)
      val tooManyExDates = Vector.tabulate (Contract.maxExerciseDates + 1, fn i => CivilDate.addDays (d0, i + 1))
      val wideWin = DateRange.closed (d0, CivilDate.addDays (d0, Contract.maxExerciseDates + 10))
      val anytimeCapBomb = Contract.Anytime {
        window = wideWin, exerciseDates = tooManyExDates, inner = Contract.One Money.usd
      }
      val anytimeOutsideWin = Contract.Anytime {
        window = DateRange.closed (d0, d1),
        exerciseDates = Vector.fromList [CivilDate.addDays (d1, 5)],
        inner = Contract.One Money.usd
      }
      val anytimeUnsorted = Contract.Anytime {
        window = DateRange.closed (d0, d1),
        exerciseDates = Vector.fromList [ymd (2026, 6, 1), ymd (2026, 3, 1)],
        inner = Contract.One Money.usd
      }

      (* NaN / Inf Const rejection *)
      val nanContract = Contract.Scale (Contract.Const nanVal, Contract.One Money.usd)
      val posInfContract = Contract.Scale (Contract.Const posInf, Contract.One Money.usd)
      val negInfContract = Contract.Scale (Contract.Const negInf, Contract.One Money.usd)

      val simpleC = Contract.cashflow (d1, Money.usd, 100.0)
    in
      check ("Class 1a: Contract deep AST (> 512) and deep observable nesting rejected",
        Contract.maxContractDepth = 512
        andalso raisesFinanceError (fn () => Contract.validate deepGive)
        andalso raisesFinanceError (fn () => Contract.validate deepObsContract));

      check ("Class 1b: Contract 2^30 shared-DAG contract & 2^25 shared-DAG obs bombs short-circuit cleanly",
        Contract.maxContractNodes = 100000
        andalso raisesFinanceError (fn () => Contract.validate expDagContract)
        andalso raisesFinanceError (fn () => Contract.validate expDagObs));

      check ("Class 1c: Anytime > 2500 exercise dates, out-of-window, unsorted, NaN/Inf Const & bad advance rejected",
        Contract.maxExerciseDates = 2500
        andalso raisesFinanceError (fn () => Contract.validate anytimeCapBomb)
        andalso raisesFinanceError (fn () => Contract.validate anytimeOutsideWin)
        andalso raisesFinanceError (fn () => Contract.validate anytimeUnsorted)
        andalso raisesFinanceError (fn () => Contract.validate nanContract)
        andalso raisesFinanceError (fn () => Contract.validate posInfContract)
        andalso raisesFinanceError (fn () => Contract.validate negInfContract)
        andalso raisesFinanceError (fn () => Contract.advance {
          fromDate = d1, toDate = d0,
          evalObsAt = fn _ => 1.0, evalCondAt = fn _ => true, chooseOr = fn _ => true
        } simpleC)
        andalso raisesFinanceError (fn () => Contract.advance {
          fromDate = d0, toDate = d1,
          evalObsAt = fn _ => nanVal, evalCondAt = fn _ => true, chooseOr = fn _ => true
        } (Contract.When (Contract.AtDate d1, Contract.Scale (Contract.EquitySpotObs "EQA", Contract.One Money.usd)))))
    end

  (* ---- Bomb Class 2: MonteCarlo Cell Bomb & Invalid Dynamics/Dates ---- *)

  fun bombClass2MonteCarloCellAndModelBombs () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val m = buildMinimalMarket asOf
      val deps = Money.idsFromList [Money.YieldCurveId "USD-OIS", Money.EquitySpotId "EQA"]
      val smallDates = Vector.fromList [asOf, ymd (2026, 7, 5), d1y]
      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "EQA", strike = 100.0
      }

      fun mkCfg (nPaths, maxSpy, modelSpec) : MonteCarlo.config = {
        numPaths = nPaths, antithetic = true, seed = 0w42,
        timeGrid = NONE, maxStepsPerYear = maxSpy, model = modelSpec
      }
      val badHw1fMeanRev : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.0, sigma = 0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val badHw1fSigma : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = ~0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val badHestonRho : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [],
        equityModels = [("EQA", MonteCarlo.HestonQe {
          v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rhoSpotVar = 1.0
        })],
        lsmPolynomialDegree = 3
      }
      val badHestonV0 : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [],
        equityModels = [("EQA", MonteCarlo.HestonQe {
          v0 = ~0.01, kappa = 2.0, theta = 0.04, xi = 0.5, rhoSpotVar = ~0.5
        })],
        lsmPolynomialDegree = 3
      }
      val badLsmDeg : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 100
      }
    in
      check ("Class 2a: MonteCarlo cell bomb (> 25M cells) rejected pre-allocation in simulate & priceContract",
        MonteCarlo.maxScenarioCells = 25000000
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (100000000, 12, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.priceContract (mkCfg (100000000, 12, MonteCarlo.defaultModelSpec)) {
            market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.priceContract (mkCfg (100000, 300, MonteCarlo.defaultModelSpec)) {
            market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = asOf, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 50000
          }));

      check ("Class 2b: MonteCarlo rejects invalid paths, HW1F, HestonQe, LSM degree & date order",
        raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (0, 12, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (~4, 12, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, badHw1fMeanRev)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, badHw1fSigma)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, badHestonRho)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, badHestonV0)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, badLsmDeg)) {
            market = m, dependencies = deps, dates = smallDates
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = d1y, horizon = asOf, requiredDates = Vector.fromList [], maxStepsPerYear = 4
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = asOf, horizon = d1y, requiredDates = Vector.fromList [], maxStepsPerYear = 0
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 12, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = deps, dates = Vector.fromList [asOf, d1y, ymd (2026, 7, 5)]
          }))
    end

  (* ---- Bomb Class 3: Pricing.Pde1d Grid Bombs & Domain Rejections ---- *)

  fun bombClass3PdeGridAndPricingGuards () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val m = buildMinimalMarket asOf
      val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val eqCall = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val negStrikeOpt = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = NONE, contracts = 1.0, strike = ~10.0, expiryDate = d1y, settlementDate = d1y
      }
      val cashInst = Instrument.Cash {currency = Money.usd, amount = 100.0, settlementDate = d1y}
    in
      check ("Class 3a: Pricing.Pde1d enforces spaceNodes <= 50000, timeSteps <= 50000, and 5M cell cap pre-allocation",
        Pricing.maxPdeGridNodes = 50000
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50001, timeSteps = 10, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 10, timeSteps = 50001, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 5000, timeSteps = 2000, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 10000, timeSteps = 1000, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 2, timeSteps = 10, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 0, rannacherSteps = 4, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = ~1, stdDevs = 6.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = 4, stdDevs = 0.0}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = 4, stdDevs = nanVal}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = 4, stdDevs = posInf}) env eqCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d Pricing.defaultPdeConfig) env negStrikeOpt)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d Pricing.defaultPdeConfig) env cashInst));

      check ("Class 3b: impliedVolBlack & analytical kernels reject intrinsic violations and invalid domains",
        raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 110.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 10.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 110.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 5.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 100.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 95.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Put, forward = 100.0, strike = 110.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 5.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 100.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = nanVal
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = ~100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.0, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = ~1.0
        })
        andalso raisesFinanceError (fn () => Pricing.hestonEuropean
          {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = 1.0}
          {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0})
        andalso raisesFinanceError (fn () => Pricing.bachelier {
          optionKind = Instrument.Call, forward = 0.02, strike = 0.02, discountFactor = 0.95, normalVol = ~0.01, expiry = 1.0
        }))
    end

  (* ---- Bomb Class 4: Curves, VolSurface, Market Cycles & Money Guards ---- *)

  fun bombClass4CurvesVolSurfaceMarketAndMoney () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
      val mBase = buildMinimalMarket asOf

      val tooManyPillars = Vector.tabulate (YieldCurve.maxPillars + 1, fn i => (CivilDate.addDays (asOf, i + 1), 0.999))
      val tooManyKnots = Vector.tabulate (CreditCurve.maxKnots + 1, fn i => (CivilDate.addDays (asOf, i + 1), 0.01))
      val tooManySlices = Vector.tabulate (VolSurface.maxSlices + 1, fn i => {
        expiry = 0.1 * Real.fromInt (i + 1),
        forward = 100.0,
        params = {a = 0.02, b = 0.08, rho = ~0.3, m = 0.0, sigma = 0.2}
      })

      val discFlat = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.04, dayCount = dc}
      fun mkCdsQ (lbl, mat, sp) : CreditCurve.cds_quote = {
        tenorLabel = lbl, maturity = mat, parSpreadBps = sp, runningCouponBps = 100.0,
        paymentTenor = BusinessCalendar.TenorMonths 3,
        calendar = BusinessCalendar.isoWeekends, roll = BusinessCalendar.Unadjusted,
        dayCount = BusinessCalendar.Act360, accruedOnDefault = true
      }
      val negHazardQuotes = [mkCdsQ ("1Y", d1y, 600.0), mkCdsQ ("3Y", d3y, 20.0)]

      (* Planted calendar arbitrage surface detected by VolSurface.checkArbitrage *)
      val calArbSurf = VolSurface.fromStrikeGrid {
        id = "ARB-CAL", asOf = asOf, dayCount = dc, quoteType = VolSurface.LognormalBlack,
        expiries = Vector.fromList [0.5, 1.0],
        forwards = Vector.fromList [100.0, 100.0],
        strikes = Vector.fromList [80.0, 100.0, 120.0],
        vols = Vector.fromList [Vector.fromList [0.45, 0.45, 0.45], Vector.fromList [0.20, 0.20, 0.20]]
      }
      val calRep = VolSurface.checkArbitrage calArbSurf {
        expiries = Vector.fromList [0.5, 1.0],
        forwards = Vector.fromList [100.0, 100.0],
        logMoneynessGrid = Vector.fromList [~0.1, 0.0, 0.1]
      }

      (* Projection-curve cycle A -> B -> A and self-cycle A -> A *)
      val dep1y = [YieldCurve.DepositHelper {
        tenorLabel = "1Y", startDate = asOf, maturity = d1y, rate = 0.045, dayCount = BusinessCalendar.Act360
      }]
      val mA = Market.withBootstrappedDiscountCurve (Market.empty asOf, {
        id = "CURVE-A", currency = Money.usd, dayCount = dc,
        interp = YieldCurve.LogLinearDiscount, helpers = dep1y
      })
      val mAB = Market.withBootstrappedProjectionCurve (mA, {
        id = "CURVE-B", currency = Money.usd, dayCount = dc,
        interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-A", helpers = dep1y
      })

      val nonPsdMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 0.9, 0.9,
        0.9, 1.0, ~0.9,
        0.9, ~0.9, 1.0
      ])
      val nanMat = Tensor.fromList TensorDtype.f64 ([2, 2], [
        1.0, nanVal,
        nanVal, 1.0
      ])
    in
      check ("Class 4a: YieldCurve > 512 pillars & CreditCurve > 256 knots / negative hazard / recovery >= 1 rejected",
        YieldCurve.maxPillars = 512
        andalso CreditCurve.maxKnots = 256
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "BOMB-YC", currency = Money.usd, asOf = asOf, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = tooManyPillars
        })
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "ZERO-DF", currency = Money.usd, asOf = asOf, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = Vector.fromList [(d1y, 0.0)]
        })
        andalso raisesFinanceError (fn () => YieldCurve.flat {
          id = "NAN-YC", currency = Money.usd, asOf = asOf, continuousRate = nanVal, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.fromPiecewiseHazard {
          entityId = "BOMB-CC", currency = Money.usd, asOf = asOf, recoveryRate = 0.4,
          dayCount = dc, knots = tooManyKnots
        })
        andalso raisesFinanceError (fn () => CreditCurve.flat {
          entityId = "BAD-REC1", currency = Money.usd, asOf = asOf, hazardRate = 0.02, recoveryRate = 1.0, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.flat {
          entityId = "BAD-REC2", currency = Money.usd, asOf = asOf, hazardRate = 0.02, recoveryRate = 1.2, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.bootstrapCds {
          entityId = "NEG-HAZ", currency = Money.usd, asOf = asOf, recoveryRate = 0.4,
          discountCurve = discFlat, quotes = negHazardQuotes
        }));

      check ("Class 4b: VolSurface > 128 slices, invalid SVI/SABR parameters rejected & arbitrage detected",
        VolSurface.maxSlices = 128
        andalso not (#calendarFree calRep)
        andalso raisesFinanceError (fn () => VolSurface.fromSviSlices {
          id = "BOMB-VS", asOf = asOf, dayCount = dc, slices = tooManySlices
        })
        andalso raisesFinanceError (fn () => VolSurface.fromSviSlices {
          id = "BAD-SVI-B", asOf = asOf, dayCount = dc,
          slices = Vector.fromList [{expiry = 1.0, forward = 100.0, params = {a = 0.02, b = ~0.1, rho = 0.0, m = 0.0, sigma = 0.1}}]
        })
        andalso raisesFinanceError (fn () => VolSurface.fromSviSlices {
          id = "BAD-SVI-RHO", asOf = asOf, dayCount = dc,
          slices = Vector.fromList [{expiry = 1.0, forward = 100.0, params = {a = 0.02, b = 0.1, rho = 1.0, m = 0.0, sigma = 0.1}}]
        })
        andalso raisesFinanceError (fn () => VolSurface.sabrImpliedVolBlack
          {alpha = 0.0, beta = 0.5, rho = ~0.3, nu = 0.4} {forward = 0.04, strike = 0.04, expiry = 1.0})
        andalso raisesFinanceError (fn () => VolSurface.sabrImpliedVolBlack
          {alpha = 0.2, beta = 1.5, rho = ~0.3, nu = 0.4} {forward = 0.04, strike = 0.04, expiry = 1.0})
        andalso raisesFinanceError (fn () => VolSurface.sabrImpliedVolNormal
          {alpha = 0.01, beta = 0.0, rho = ~1.0, nu = 0.4} {forward = 0.02, strike = 0.02, expiry = 1.0})
        andalso raisesFinanceError (fn () => VolSurface.flatBlack {id = "ZERO-V", asOf = asOf, dayCount = dc, vol = 0.0}));

      check ("Class 4c: Market projection cycles, non-positive spots, non-PSD/NaN correlations & Money mismatches rejected",
        raisesFinanceError (fn () => Market.withBootstrappedProjectionCurve (mA, {
          id = "CURVE-A", currency = Money.usd, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-A", helpers = dep1y
        }))
        andalso raisesFinanceError (fn () => Market.withBootstrappedProjectionCurve (mAB, {
          id = "CURVE-A", currency = Money.usd, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-B", helpers = dep1y
        }))
        andalso raisesFinanceError (fn () => Market.withFxSpot (mBase, Money.eur, Money.usd, 0.0))
        andalso raisesFinanceError (fn () => Market.withFxSpot (mBase, Money.eur, Money.usd, ~1.1))
        andalso raisesFinanceError (fn () => Market.withFxSpot (mBase, Money.usd, Money.usd, 1.0))
        andalso raisesFinanceError (fn () => Market.withEquity (mBase, {
          ticker = "BAD", currency = Money.usd, spot = ~10.0, dividendYield = 0.0,
          discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"
        }))
        andalso raisesFinanceError (fn () => Market.correlationFromMatrix (Vector.fromList ["A", "B", "C"], nonPsdMat))
        andalso raisesFinanceError (fn () => Market.nearestCorrelationMatrix {maxIters = 100, tol = 1.0e~10} (Vector.fromList ["A", "B"], nanMat))
        andalso raisesFinanceError (fn () => Market.rollAsOf (mBase, CivilDate.addDays (asOf, ~1)))
        andalso raisesFinanceError (fn () => Money.add (Money.money (Money.usd, 10.0), Money.money (Money.eur, 10.0)))
        andalso raisesFinanceError (fn () => Money.money (Money.usd, nanVal)))
    end

  (* ---- Bomb Class 5: Instrument Portfolio Bomb & Legal Validation ---- *)

  fun bombClass5PortfolioAndLegalGuards () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val cashInst = Instrument.Cash {currency = Money.usd, amount = 100.0, settlementDate = d1y}
      val sampleTrade : Instrument.trade = {
        id = "T-SHARED", instrument = cashInst,
        ourParty = "US", counterparty = "ACME", tradeDate = asOf,
        masterAgreementId = NONE, csaId = NONE, book = NONE
      }
      (* Share the single trade record across 100,001 vector slots (~800 KiB total inside 16 MiB heap) *)
      val hugePortfolio : Instrument.portfolio = {
        id = "BOMB-PF", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.tabulate (Instrument.maxPortfolioTrades + 1, fn _ => sampleTrade)
      }
      val dupIdPortfolio : Instrument.portfolio = {
        id = "DUP-PF", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [sampleTrade, sampleTrade]
      }
      val badPartyPortfolio : Instrument.portfolio = {
        id = "MISMATCH-PF", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T1", instrument = cashInst,
          ourParty = "OTHER", counterparty = "ACME", tradeDate = asOf,
          masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val selfTradePortfolio : Instrument.portfolio = {
        id = "SELF-PF", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T1", instrument = cashInst,
          ourParty = "US", counterparty = "US", tradeDate = asOf,
          masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }

      val lb0 = Legal.withParty (Legal.withParty (Legal.emptyBook, {
        id = "US", name = "Own", creditCurveId = "US-CR",
        fundingSpreadPosBps = 20.0, fundingSpreadNegBps = 15.0, rating = NONE
      }), {
        id = "ACME", name = "Acme", creditCurveId = "ACME",
        fundingSpreadPosBps = 100.0, fundingSpreadNegBps = 80.0, rating = NONE
      })
      val ma1 : Legal.master_agreement = {
        id = "MA-1", version = Legal.Isda2002, partyA = "US", partyB = "ACME",
        effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      }
      val lb1 = Legal.withMasterAgreement (lb0, ma1)
      val csa1 : Legal.csa = {
        id = "CSA-1", masterAgreementId = "MA-1",
        effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      }
      val lb2 = Legal.withCsa (lb1, csa1)
    in
      check ("Class 5a: Instrument.validatePortfolio rejects > 100000 trades bomb, duplicates, mismatched ourParty & self-trade",
        Instrument.maxPortfolioTrades = 100000
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio hugePortfolio)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio dupIdPortfolio)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio badPartyPortfolio)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio selfTradePortfolio));

      check ("Class 5b: Legal rejects inverted dates, negative thresholds/MTAs/MPoR, missing parent & duplicate MA/CSA IDs",
        raisesFinanceError (fn () => Legal.withMasterAgreement (lb1, ma1))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (lb0, {
          id = "MA-SELF", version = Legal.Isda2002, partyA = "US", partyB = "US",
          effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
          closeOutNettingEnforceable = true, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (lb0, {
          id = "MA-INV", version = Legal.Isda2002, partyA = "US", partyB = "ACME",
          effectiveDate = ymd (2026, 1, 1), terminationDate = SOME (ymd (2025, 1, 1)),
          closeOutNettingEnforceable = true, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb2, csa1))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb0, csa1))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb1, {
          id = "CSA-NEG-THR", masterAgreementId = "MA-1",
          effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
          baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
          postingDirection = Legal.TwoWay,
          thresholdCpty = ~1.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
          independentAmount = 0.0, marginPeriodOfRiskDays = 10,
          marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb1, {
          id = "CSA-NEG-MTA", masterAgreementId = "MA-1",
          effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
          baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
          postingDirection = Legal.TwoWay,
          thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = ~10.0,
          independentAmount = 0.0, marginPeriodOfRiskDays = 10,
          marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb1, {
          id = "CSA-NEG-MPOR", masterAgreementId = "MA-1",
          effectiveDate = ymd (2024, 1, 1), terminationDate = NONE,
          baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
          postingDirection = Legal.TwoWay,
          thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
          independentAmount = 0.0, marginPeriodOfRiskDays = ~1,
          marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (lb1, {
          id = "CSA-INV-DATE", masterAgreementId = "MA-1",
          effectiveDate = ymd (2026, 6, 1), terminationDate = SOME (ymd (2026, 1, 1)),
          baseCurrency = Money.usd, collateralCurveId = "USD-OIS",
          postingDirection = Legal.TwoWay,
          thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
          independentAmount = 0.0, marginPeriodOfRiskDays = 10,
          marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withParty (lb0, {
          id = "BAD-NAN", name = "NaN", creditCurveId = "ACME",
          fundingSpreadPosBps = nanVal, fundingSpreadNegBps = 0.0, rating = NONE
        })))
    end

  (* ---- Bomb Class 6: Risk Bump-Sweep Cap & NaN/Inf Quote Injection ---- *)

  fun bombClass6RiskBumpCapAndQuoteInjection () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val m = buildMinimalMarket asOf
      val lb = Legal.withParty (Legal.withParty (Legal.emptyBook, {
        id = "US", name = "Own", creditCurveId = "ACME",
        fundingSpreadPosBps = 20.0, fundingSpreadNegBps = 15.0, rating = NONE
      }), {
        id = "ACME", name = "Acme", creditCurveId = "ACME",
        fundingSpreadPosBps = 100.0, fundingSpreadNegBps = 80.0, rating = NONE
      })
      val pf : Instrument.portfolio = {
        id = "SMALL-PF", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T1",
          instrument = Instrument.Cash {currency = Money.usd, amount = 1000.0, settlementDate = d1y},
          ourParty = "US", counterparty = "ACME", tradeDate = asOf,
          masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val sharedFactor = Money.RatePillar {curveId = "USD-OIS", tenor = "ALL"}
      val factorBomb = List.tabulate (Risk.maxBumpFactors + 1, fn _ => sharedFactor)
      val badBumpsRate : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 0.0, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 1
      }
      val badBumpsNan : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = nanVal, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 1
      }
      val badXvaQuant : Xva.config = {
        mode = Xva.FullLinearXva, mc = MonteCarlo.defaultConfig,
        pfeQuantile1 = 1.0, pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
      }
    in
      check ("Class 6a: Risk enforces maxBumpFactors = 4096 cap before running bumps (FV & XVA) + bad bump_config",
        Risk.maxBumpFactors = 4096
        andalso raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = Risk.defaultBumpConfig, factors = SOME factorBomb
        } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () => Risk.xvaSensitivities {
          cache = NONE, xvaConfig = Xva.defaultConfig, bumps = Risk.defaultBumpConfig, factors = SOME factorBomb
        } {market = m, fixings = Market.emptyFixings, legalBook = lb} pf)
        andalso raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = badBumpsRate, factors = SOME []
        } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = badBumpsNan, factors = SOME []
        } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () => Xva.valuePortfolioXva badXvaQuant {
          market = m, fixings = Market.emptyFixings, legalBook = lb
        } pf));

      check ("Class 6b: NaN/Inf and non-positive quote injection in Market.applyBump rejected",
        raisesFinanceError (fn () => Market.applyBump (m, (Money.RatePillar {curveId = "USD-OIS", tenor = "ALL"}, Market.ShiftAbsolute nanVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.RatePillar {curveId = "USD-OIS", tenor = "ALL"}, Market.ShiftAbsolute posInf)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.EquitySpotFactor {ticker = "EQA"}, Market.ShiftRelative nanVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.EquitySpotFactor {ticker = "EQA"}, Market.OverrideValue ~50.0)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.VolFactor {surfaceId = "EQ-VOL", expiry = "ALL", strikeOrDelta = "ALL"}, Market.OverrideValue 0.0)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.VolFactor {surfaceId = "EQ-VOL", expiry = "ALL", strikeOrDelta = "ALL"}, Market.ShiftAbsolute negInf)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.CreditPillar {entityId = "ACME", tenor = "ALL"}, Market.ShiftAbsolute nanVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (Money.EquitySpotFactor {ticker = "UNKNOWN"}, Market.ShiftRelative 0.01))))
    end

  fun testFinanceLimitsEnforcement () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1Y = CivilDate.addDays (asOf, 365)
      val dc = BusinessCalendar.Act365Fixed
      val yc = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.04, dayCount = dc
      }
      val m0 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty asOf, yc), Money.usd, "USD-OIS")
      val eqVol = VolSurface.flatBlack {id = "EQA-VOL", asOf = asOf, dayCount = dc, vol = 0.22}
      val m = Market.withEquity (Market.withVolSurface (m0, eqVol), {
        ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQA-VOL"
      })
      val tinyLim : FinanceLimits.t = {
        maxScenarioCells = IntInf.fromInt 100,
        maxPaths = 16,
        maxGridDates = 8,
        maxPdeSpaceNodes = 32,
        maxPdeTimeSteps = 32,
        maxLsmDegree = 2,
        maxBootstrapIters = 50,
        maxCurvePillars = 16
      }
      val badLim : FinanceLimits.t = {
        maxScenarioCells = IntInf.fromInt 100,
        maxPaths = ~1,
        maxGridDates = 8,
        maxPdeSpaceNodes = 32,
        maxPdeTimeSteps = 32,
        maxLsmDegree = 2,
        maxBootstrapIters = 50,
        maxCurvePillars = 16
      }
      val optInst = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 1.0, strike = 100.0, expiryDate = d1Y, settlementDate = d1Y
      }
      fun raisesLimit f =
        (ignore (f ()); false)
        handle FinanceError.Error {code = FinanceError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("FinanceLimits enforces maxPaths, maxPdeSpaceNodes, and positive validate",
        raisesLimit (fn () => MonteCarlo.priceContractWithLimits tinyLim {
          numPaths = 32, antithetic = true, seed = 0w1, timeGrid = NONE,
          maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
        } {
          market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd,
          contract = Contract.cashflow (d1Y, Money.usd, 100.0)
        })
        andalso raisesLimit (fn () => Pricing.priceInstrumentWithLimits tinyLim (Pricing.Pde1d {
          spaceNodes = 64, timeSteps = 16, rannacherSteps = 2, stdDevs = 6.0
        }) {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd} optInst)
        andalso raisesLimit (fn () => Pricing.priceInstrumentWithLimits badLim Pricing.Analytical
          {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd} optInst))
    end

  val tests =
    Test.describe "finance/security"
      [Test.it "class1-contract-ast-dag-exercise-and-nan" bombClass1ContractAstAndDag,
       Test.it "class2-monte-carlo-cell-and-model-bombs" bombClass2MonteCarloCellAndModelBombs,
       Test.it "class3-pde1d-grid-and-pricing-domain-guards" bombClass3PdeGridAndPricingGuards,
       Test.it "class4-curves-vol-market-cycles-and-money" bombClass4CurvesVolSurfaceMarketAndMoney,
       Test.it "class5-portfolio-and-legal-guards" bombClass5PortfolioAndLegalGuards,
       Test.it "class6-risk-bump-cap-and-quote-injection" bombClass6RiskBumpCapAndQuoteInjection,
       Test.it "finance-limits-enforcement" testFinanceLimitsEnforcement]
end

structure FinanceSecurityTestsMain =
  Main (struct val name = "finance/security" val tests = FinanceSecurityTests.tests end)
val () = FinanceSecurityTestsMain.main ()
