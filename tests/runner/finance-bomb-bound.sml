(* M14 capped-heap bomb-resistance proof: verifies all six lib/finance
   adversarial bomb classes are cleanly rejected with Money.FinanceError inside
   a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216)
   before large allocation and without OOM:
     1. contract-dag-and-depth-bombs: 40-step exponential shared-DAG (2^40
        logical nodes rejected at 100001 nodes), linear chain depth > 512,
        Anytime with 2501 exercise dates, NaN/Inf Const observables
     2. monte-carlo-cell-bombs: numPaths = 1000000 x 100 steps (> 25000000
        cells), Int.maxInt overflow product (IntInf safe),
        maxStepsPerYear = 1000000, invalid Heston/HW1F parameters
     3. pde-1d-grid-bombs: spaceNodes = 50001, timeSteps = 50001,
        spaceNodes = 10000 x timeSteps = 1000 (10000000 > 5000000 cells),
        Int.maxInt overflow, intrinsic-violating impliedVolBlack
     4. curve-vol-market-bombs: YieldCurve 513 pillars (> 512), CreditCurve
        257 knots (> 256) & negative-implied-hazard CDS & recovery = 1.0,
        VolSurface 129 slices (> 128) & bad SVI/SABR params, Market
        projection-curve cycle & non-positive FX/equity spots
     5. portfolio-and-legal-bombs: Instrument.validatePortfolio with 100001
        trades (> maxPortfolioTrades), duplicate trade IDs, self-trades,
        Legal negative thresholds/MTAs/MPoR, inverted date windows, duplicate
        MA/CSA IDs
     6. risk-bump-sweep-bombs: Risk.fairValueSensitivities &
        Risk.xvaSensitivities with 4097 bump factors (> maxBumpFactors = 4096)
        rejected before touching Market.applyBump, plus NaN/Inf bump shifts *)
structure FinanceBombBound =
struct
  val nanVal : real = 0.0 / 0.0
  val posInfVal : real = Real.posInf
  val negInfVal : real = Real.negInf

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Money.FinanceError _ => true

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  val asOfDate : CivilDate.t = ymd (2026, 1, 5)
  val dc365 : BusinessCalendar.day_count = BusinessCalendar.Act365Fixed

  (* Compact flat test market keeping baseline heap usage minimal under 16 MiB. *)
  fun makeCompactMarket () : Market.t =
    let
      val usdOis = YieldCurve.flat {
        id = "USD-SOFR",
        currency = Money.usd,
        asOf = asOfDate,
        continuousRate = 0.045,
        dayCount = dc365
      }
      val eurOis = YieldCurve.flat {
        id = "EUR-ESTR",
        currency = Money.eur,
        asOf = asOfDate,
        continuousRate = 0.030,
        dayCount = dc365
      }
      val eqVol = VolSurface.flatBlack {
        id = "EQA-VOL",
        asOf = asOfDate,
        dayCount = dc365,
        vol = 0.22
      }
      val ownCr = CreditCurve.flat {
        entityId = "RUNE-BANK",
        currency = Money.usd,
        asOf = asOfDate,
        hazardRate = 0.008,
        recoveryRate = 0.40,
        dayCount = dc365
      }
      val cptyCr = CreditCurve.flat {
        entityId = "ACME-CORP",
        currency = Money.usd,
        asOf = asOfDate,
        hazardRate = 0.020,
        recoveryRate = 0.40,
        dayCount = dc365
      }
      val m0 = Market.empty asOfDate
      val m1 = Market.withYieldCurve (m0, usdOis)
      val m2 = Market.withYieldCurve (m1, eurOis)
      val m3 = Market.withCurrencyDiscountCurve (m2, Money.usd, "USD-SOFR")
      val m4 = Market.withCurrencyDiscountCurve (m3, Money.eur, "EUR-ESTR")
      val m5 = Market.withFxSpot (m4, Money.eur, Money.usd, 1.08)
      val m6 = Market.withVolSurface (m5, eqVol)
      val m7 = Market.withEquity (m6, {
        ticker = "EQA",
        currency = Money.usd,
        spot = 100.0,
        dividendYield = 0.01,
        discreteDividends = [],
        discountCurveId = "USD-SOFR",
        volSurfaceId = "EQA-VOL"
      })
      val m8 = Market.withCreditCurve (m7, ownCr)
    in
      Market.withCreditCurve (m8, cptyCr)
    end

  fun makeCompactLegalBook () : Legal.book =
    let
      val eff = ymd (2020, 1, 1)
      val b0 = Legal.emptyBook
      val b1 = Legal.withParty (b0, {
        id = "US",
        name = "Rune Bank",
        creditCurveId = "RUNE-BANK",
        fundingSpreadPosBps = 45.0,
        fundingSpreadNegBps = 30.0,
        rating = SOME "AA"
      })
      val b2 = Legal.withParty (b1, {
        id = "ACME",
        name = "Acme Corp",
        creditCurveId = "ACME-CORP",
        fundingSpreadPosBps = 120.0,
        fundingSpreadNegBps = 90.0,
        rating = SOME "BBB"
      })
      val b3 = Legal.withMasterAgreement (b2, {
        id = "ISDA-ACME",
        version = Legal.Isda2002,
        partyA = "US",
        partyB = "ACME",
        effectiveDate = eff,
        terminationDate = NONE,
        closeOutNettingEnforceable = true,
        eligibleProducts = NONE
      })
    in
      Legal.withCsa (b3, {
        id = "CSA-ACME",
        masterAgreementId = "ISDA-ACME",
        effectiveDate = eff,
        terminationDate = NONE,
        baseCurrency = Money.usd,
        collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0,
        thresholdOwn = 0.0,
        mtaCpty = 0.0,
        mtaOwn = 0.0,
        independentAmount = 0.0,
        marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal,
        eligibleProducts = NONE
      })
    end

  (* ---- Bomb 1: Contract DAG & Depth Bombs ---- *)

  fun testBomb1ContractDagDepthBombs () : bool =
    let
      val constsOk =
        Contract.maxContractDepth = 512
        andalso Contract.maxContractNodes = 100000
        andalso Contract.maxExerciseDates = 2500

      (* 1a. 40-step exponential shared-DAGs: 2^40 logical nodes in ~40 physical nodes *)
      fun expAndDag (0, c) = c
        | expAndDag (k, c) = expAndDag (k - 1, Contract.And (c, c))

      fun expOrDag (0, c) = c
        | expOrDag (k, c) = expOrDag (k - 1, Contract.Or (c, c))

      fun expObsDag (0, ob) = ob
        | expObsDag (k, ob) = expObsDag (k - 1, Contract.AddObs (ob, ob))

      val andDag40 = expAndDag (40, Contract.One Money.usd)
      val orDag40 = expOrDag (40, Contract.One Money.eur)
      val obsDag40 = Contract.Scale (expObsDag (40, Contract.Const 1.0), Contract.One Money.usd)
      val dagOk =
        raisesFinanceError (fn () => Contract.validate andDag40)
        andalso raisesFinanceError (fn () => Contract.validate orDag40)
        andalso raisesFinanceError (fn () => Contract.validate obsDag40)

      (* 1b. Linear chain depth > 512 (contract depth and observable depth) *)
      fun deepGive (0, c) = c
        | deepGive (k, c) = deepGive (k - 1, Contract.Give c)

      fun deepNegObs (0, ob) = ob
        | deepNegObs (k, ob) = deepNegObs (k - 1, Contract.NegObs ob)

      val deepContract = deepGive (Contract.maxContractDepth + 5, Contract.One Money.usd)
      val deepObsContract =
        Contract.Scale (deepNegObs (Contract.maxContractDepth + 5, Contract.Const 1.0), Contract.One Money.usd)
      val depthOk =
        raisesFinanceError (fn () => Contract.validate deepContract)
        andalso raisesFinanceError (fn () => Contract.validate deepObsContract)

      (* 1c. Anytime with 2501 exercise dates (> maxExerciseDates = 2500), plus unsorted/out-of-window *)
      val exCount = Contract.maxExerciseDates + 1
      val exDates2501 = Vector.tabulate (exCount, fn i => CivilDate.addDays (asOfDate, i))
      val exWindow = DateRange.closed (asOfDate, CivilDate.addDays (asOfDate, exCount + 10))
      val anytimeBomb = Contract.Anytime {
        window = exWindow,
        exerciseDates = exDates2501,
        inner = Contract.One Money.usd
      }
      val anytimeUnsorted = Contract.Anytime {
        window = exWindow,
        exerciseDates = Vector.fromList [CivilDate.addDays (asOfDate, 10), CivilDate.addDays (asOfDate, 5)],
        inner = Contract.One Money.usd
      }
      val anytimeOutOfWindow = Contract.Anytime {
        window = DateRange.closed (asOfDate, CivilDate.addDays (asOfDate, 5)),
        exerciseDates = Vector.fromList [CivilDate.addDays (asOfDate, 10)],
        inner = Contract.One Money.usd
      }
      val anytimeOk =
        raisesFinanceError (fn () => Contract.validate anytimeBomb)
        andalso raisesFinanceError (fn () => Contract.validate anytimeUnsorted)
        andalso raisesFinanceError (fn () => Contract.validate anytimeOutOfWindow)

      (* 1d. NaN / +Inf / -Inf Const observables and Money currency mismatch *)
      val nonFiniteOk =
        raisesFinanceError (fn () => Contract.validate (Contract.Scale (Contract.Const nanVal, Contract.One Money.usd)))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Scale (Contract.Const posInfVal, Contract.One Money.usd)))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Scale (Contract.Const negInfVal, Contract.One Money.usd)))
        andalso raisesFinanceError (fn () => Money.money (Money.usd, nanVal))
        andalso raisesFinanceError (fn () => Money.add (Money.money (Money.usd, 10.0), Money.money (Money.eur, 10.0)))
    in
      constsOk andalso dagOk andalso depthOk andalso anytimeOk andalso nonFiniteOk
    end

  (* ---- Bomb 2: Monte Carlo Scenario-Cube Cell Bombs ---- *)

  fun testBomb2MonteCarloCellBombs (m : Market.t) : bool =
    let
      val maxI = Option.valOf Int.maxInt
      val constsOk = MonteCarlo.maxScenarioCells = 25000000
      val dates100 = Vector.tabulate (100, fn i => CivilDate.addDays (asOfDate, i * 3))
      val dates2 = Vector.fromList [asOfDate, CivilDate.addDays (asOfDate, 365)]
      val depsUsd = Money.singleId (Money.YieldCurveId "USD-SOFR")
      val depsEq = Money.idsFromList [Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "EQA"]

      fun mkCfg (nPaths : int, maxSpy : int, model : MonteCarlo.model_spec) : MonteCarlo.config = {
        numPaths = nPaths,
        antithetic = true,
        seed = 0w12345,
        timeGrid = NONE,
        maxStepsPerYear = maxSpy,
        model = model
      }

      (* 2a. 1,000,000 paths x 100 steps (> 25,000,000 cells) rejected before allocation *)
      val cellBombOk =
        raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (1000000, 4, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = depsUsd, dates = dates100
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.priceContract (mkCfg (10000000, 4, MonteCarlo.defaultModelSpec)) {
            market = m,
            fixings = Market.emptyFixings,
            reportingCurrency = Money.usd,
            contract = Contract.cashflow (CivilDate.addDays (asOfDate, 365), Money.usd, 100.0)
          })

      (* 2b. Int.maxInt overflow product safely caught in IntInf *)
      val overflowOk =
        raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (maxI, 4, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = depsUsd, dates = dates100
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (maxI, 4, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = depsEq, dates = dates2
          })

      (* 2c. maxStepsPerYear = 1000000 (and 0, inverted horizon) rejected cleanly *)
      val d1Y = CivilDate.addDays (asOfDate, 365)
      val gridBombOk =
        raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = asOfDate, horizon = d1Y, requiredDates = Vector.fromList [d1Y], maxStepsPerYear = 1000000
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = asOfDate, horizon = d1Y, requiredDates = Vector.fromList [d1Y], maxStepsPerYear = 0
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.buildTimeGrid {
            asOf = d1Y, horizon = asOfDate, requiredDates = Vector.fromList [], maxStepsPerYear = 4
          })
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (64, 1000000, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = depsUsd, dates = dates2
          })

      (* 2d. Invalid HW1F and Heston QE model parameters rejected cleanly *)
      val badHwNegRev : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.0, sigma = 0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val badHwNegSig : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = ~0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val badHwNan : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = nanVal, sigma = 0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val badHestonRho : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [],
        equityModels = [("EQA", MonteCarlo.HestonQe {
          v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.3, rhoSpotVar = 1.0
        })],
        lsmPolynomialDegree = 3
      }
      val badHestonKappa : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [],
        equityModels = [("EQA", MonteCarlo.HestonQe {
          v0 = 0.04, kappa = ~1.0, theta = 0.04, xi = 0.3, rhoSpotVar = ~0.5
        })],
        lsmPolynomialDegree = 3
      }
      val badHestonV0 : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [],
        equityModels = [("EQA", MonteCarlo.HestonQe {
          v0 = ~0.01, kappa = 1.5, theta = 0.04, xi = 0.3, rhoSpotVar = ~0.5
        })],
        lsmPolynomialDegree = 3
      }
      val badLsmDeg : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 50
      }

      fun simWithModel ms =
        MonteCarlo.simulate (mkCfg (32, 4, ms)) {
          market = m, dependencies = depsEq, dates = dates2
        }

      val modelOk =
        raisesFinanceError (fn () => simWithModel badHwNegRev)
        andalso raisesFinanceError (fn () => simWithModel badHwNegSig)
        andalso raisesFinanceError (fn () => simWithModel badHwNan)
        andalso raisesFinanceError (fn () => simWithModel badHestonRho)
        andalso raisesFinanceError (fn () => simWithModel badHestonKappa)
        andalso raisesFinanceError (fn () => simWithModel badHestonV0)
        andalso raisesFinanceError (fn () => simWithModel badLsmDeg)
        andalso raisesFinanceError (fn () =>
          MonteCarlo.simulate (mkCfg (0, 4, MonteCarlo.defaultModelSpec)) {
            market = m, dependencies = depsUsd, dates = dates2
          })
    in
      constsOk andalso cellBombOk andalso overflowOk andalso gridBombOk andalso modelOk
    end

  (* ---- Bomb 3: PDE 1D Grid Allocation & Implied-Vol Bombs ---- *)

  fun testBomb3Pde1dGridBombs (m : Market.t) : bool =
    let
      val maxI = Option.valOf Int.maxInt
      val constsOk = Pricing.maxPdeGridNodes = 50000
      val d1Y = CivilDate.addDays (asOfDate, 365)
      val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val amerPut = Instrument.EquityOption {
        ticker = "EQA",
        optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 50},
        barrier = NONE,
        asian = NONE,
        contracts = 1.0,
        strike = 100.0,
        expiryDate = d1Y,
        settlementDate = d1Y
      }

      fun pricePde (nx : int, nt : int, rann : int, sdev : real) =
        Pricing.priceInstrument (Pricing.Pde1d {
          spaceNodes = nx, timeSteps = nt, rannacherSteps = rann, stdDevs = sdev
        }) env amerPut

      (* 3a. Single-axis > 50000, cell product > 5000000, Int.maxInt overflow, bad params *)
      val gridOk =
        raisesFinanceError (fn () => pricePde (50001, 100, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (100, 50001, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (10000, 1000, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (50000, 50000, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (maxI, maxI, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (3, 50, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (50, 0, 4, 6.0))
        andalso raisesFinanceError (fn () => pricePde (50, 50, ~1, 6.0))
        andalso raisesFinanceError (fn () => pricePde (50, 50, 4, 0.0))
        andalso raisesFinanceError (fn () => pricePde (50, 50, 4, nanVal))

      (* 3b. Intrinsic-violating impliedVolBlack and invalid blackScholes domain *)
      val ivOk =
        raisesFinanceError (fn () =>
          Pricing.impliedVolBlack {
            optionKind = Instrument.Call,
            forward = 100.0,
            strike = 90.0,
            discountFactor = 0.95,
            expiry = 1.0,
            targetPrice = 5.0
          })
        andalso raisesFinanceError (fn () =>
          Pricing.impliedVolBlack {
            optionKind = Instrument.Call,
            forward = 100.0,
            strike = 90.0,
            discountFactor = 0.95,
            expiry = 1.0,
            targetPrice = 96.0
          })
        andalso raisesFinanceError (fn () =>
          Pricing.impliedVolBlack {
            optionKind = Instrument.Put,
            forward = 100.0,
            strike = 110.0,
            discountFactor = 0.95,
            expiry = 1.0,
            targetPrice = 4.0
          })
        andalso raisesFinanceError (fn () =>
          Pricing.impliedVolBlack {
            optionKind = Instrument.Call,
            forward = 100.0,
            strike = 100.0,
            discountFactor = 0.95,
            expiry = 1.0,
            targetPrice = nanVal
          })
        andalso raisesFinanceError (fn () =>
          Pricing.blackScholes {
            optionKind = Instrument.Call,
            spot = 0.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
          })
        andalso raisesFinanceError (fn () =>
          Pricing.blackScholes {
            optionKind = Instrument.Call,
            spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = ~0.1, expiry = 1.0
          })
    in
      constsOk andalso gridOk andalso ivOk
    end

  (* ---- Bomb 4: Curve, Vol Surface & Market Bombs ---- *)

  fun testBomb4CurveVolMarketBombs (m : Market.t) : bool =
    let
      val constsOk =
        YieldCurve.maxPillars = 512
        andalso CreditCurve.maxKnots = 256
        andalso VolSurface.maxSlices = 128

      (* 4a. YieldCurve > 512 pillars, negative/zero DF, unsorted pillars *)
      val ycPillars513 = Vector.tabulate (YieldCurve.maxPillars + 1, fn i =>
        (CivilDate.addDays (asOfDate, (i + 1) * 7), Math.exp (~0.04 * Real.fromInt (i + 1) * 7.0 / 365.0)))
      val ycHelpers513 = List.tabulate (YieldCurve.maxPillars + 1, fn i =>
        YieldCurve.DepositHelper {
          tenorLabel = "P" ^ Int.toString (i + 1),
          startDate = asOfDate,
          maturity = CivilDate.addDays (asOfDate, (i + 1) * 7),
          rate = 0.04,
          dayCount = dc365
        })
      val ycOk =
        raisesFinanceError (fn () =>
          YieldCurve.fromDiscountFactors {
            id = "YC-BOMB", currency = Money.usd, asOf = asOfDate,
            dayCount = dc365, interp = YieldCurve.LogLinearDiscount, pillars = ycPillars513
          })
        andalso raisesFinanceError (fn () =>
          YieldCurve.fromZeroRates {
            id = "YC-ZERO-BOMB", currency = Money.usd, asOf = asOfDate,
            dayCount = dc365, compounding = YieldCurve.Continuous,
            interp = YieldCurve.MonotonePchipZero,
            pillars = Vector.tabulate (YieldCurve.maxPillars + 1, fn i =>
              (CivilDate.addDays (asOfDate, (i + 1) * 7), 0.04))
          })
        andalso raisesFinanceError (fn () =>
          YieldCurve.bootstrapDiscount {
            id = "YC-BOOT-BOMB", currency = Money.usd, asOf = asOfDate,
            dayCount = dc365, interp = YieldCurve.LogLinearDiscount, helpers = ycHelpers513
          })
        andalso raisesFinanceError (fn () =>
          YieldCurve.fromDiscountFactors {
            id = "YC-NEG-DF", currency = Money.usd, asOf = asOfDate,
            dayCount = dc365, interp = YieldCurve.LogLinearDiscount,
            pillars = Vector.fromList [(CivilDate.addDays (asOfDate, 365), ~0.1)]
          })

      (* 4b. CreditCurve > 256 knots, recovery = 1.0, negative-implied-hazard CDS quotes *)
      val ccKnots257 = Vector.tabulate (CreditCurve.maxKnots + 1, fn i =>
        (CivilDate.addDays (asOfDate, (i + 1) * 30), 0.02))
      val discUsd = Market.yieldCurve (m, "USD-SOFR")
      val negHazQuotes : CreditCurve.cds_quote list = [
        {
          tenorLabel = "1Y",
          maturity = ymd (2027, 1, 5),
          parSpreadBps = 5000.0,
          runningCouponBps = 500.0,
          paymentTenor = BusinessCalendar.TenorMonths 3,
          calendar = BusinessCalendar.usFederal,
          roll = BusinessCalendar.ModifiedFollowing,
          dayCount = BusinessCalendar.Act360,
          accruedOnDefault = true
        },
        {
          tenorLabel = "5Y",
          maturity = ymd (2031, 1, 5),
          parSpreadBps = 10.0,
          runningCouponBps = 100.0,
          paymentTenor = BusinessCalendar.TenorMonths 3,
          calendar = BusinessCalendar.usFederal,
          roll = BusinessCalendar.ModifiedFollowing,
          dayCount = BusinessCalendar.Act360,
          accruedOnDefault = true
        }
      ]
      val validCdsQuote : CreditCurve.cds_quote = {
        tenorLabel = "1Y",
        maturity = ymd (2027, 1, 5),
        parSpreadBps = 100.0,
        runningCouponBps = 100.0,
        paymentTenor = BusinessCalendar.TenorMonths 3,
        calendar = BusinessCalendar.usFederal,
        roll = BusinessCalendar.ModifiedFollowing,
        dayCount = BusinessCalendar.Act360,
        accruedOnDefault = true
      }
      val ccOk =
        raisesFinanceError (fn () =>
          CreditCurve.fromPiecewiseHazard {
            entityId = "CC-BOMB", currency = Money.usd, asOf = asOfDate,
            recoveryRate = 0.40, dayCount = dc365, knots = ccKnots257
          })
        andalso raisesFinanceError (fn () =>
          CreditCurve.flat {
            entityId = "CC-REC1", currency = Money.usd, asOf = asOfDate,
            hazardRate = 0.02, recoveryRate = 1.0, dayCount = dc365
          })
        andalso raisesFinanceError (fn () =>
          CreditCurve.bootstrapCds {
            entityId = "CC-BOOT-REC1", currency = Money.usd, asOf = asOfDate,
            recoveryRate = 1.0, discountCurve = discUsd, quotes = [validCdsQuote]
          })
        andalso raisesFinanceError (fn () =>
          CreditCurve.bootstrapCds {
            entityId = "CC-NEG-HAZ", currency = Money.usd, asOf = asOfDate,
            recoveryRate = 0.40, discountCurve = discUsd, quotes = negHazQuotes
          })

      (* 4c. VolSurface > 128 slices and bad SVI/SABR parameters *)
      val sviSlices129 = Vector.tabulate (VolSurface.maxSlices + 1, fn i => {
        expiry = Real.fromInt (i + 1) * 0.1,
        forward = 100.0,
        params = {a = 0.004 * Real.fromInt (i + 1), b = 0.05, rho = ~0.3, m = 0.0, sigma = 0.1}
      })
      val sabrSlices129 = Vector.tabulate (VolSurface.maxSlices + 1, fn i => {
        expiry = Real.fromInt (i + 1) * 0.1,
        forward = 100.0,
        params = {alpha = 0.2, beta = 1.0, rho = ~0.2, nu = 0.3}
      })
      val volOk =
        raisesFinanceError (fn () =>
          VolSurface.fromSviSlices {
            id = "SVI-129", asOf = asOfDate, dayCount = dc365, slices = sviSlices129
          })
        andalso raisesFinanceError (fn () =>
          VolSurface.fromSabrSlices {
            id = "SABR-129", asOf = asOfDate, dayCount = dc365,
            quoteType = VolSurface.LognormalBlack, slices = sabrSlices129
          })
        andalso raisesFinanceError (fn () =>
          VolSurface.fromSviSlices {
            id = "SVI-BAD-B", asOf = asOfDate, dayCount = dc365,
            slices = Vector.fromList [{
              expiry = 1.0, forward = 100.0,
              params = {a = 0.04, b = ~0.1, rho = 0.0, m = 0.0, sigma = 0.1}
            }]
          })
        andalso raisesFinanceError (fn () =>
          VolSurface.fromSviSlices {
            id = "SVI-BAD-RHO", asOf = asOfDate, dayCount = dc365,
            slices = Vector.fromList [{
              expiry = 1.0, forward = 100.0,
              params = {a = 0.04, b = 0.1, rho = 1.0, m = 0.0, sigma = 0.1}
            }]
          })
        andalso raisesFinanceError (fn () =>
          VolSurface.sabrImpliedVolBlack {alpha = 0.0, beta = 0.5, rho = 0.0, nu = 0.3}
            {forward = 100.0, strike = 100.0, expiry = 1.0})
        andalso raisesFinanceError (fn () =>
          VolSurface.sabrImpliedVolBlack {alpha = 0.2, beta = 1.5, rho = 0.0, nu = 0.3}
            {forward = 100.0, strike = 100.0, expiry = 1.0})
        andalso raisesFinanceError (fn () =>
          VolSurface.sabrImpliedVolBlack {alpha = 0.2, beta = 0.5, rho = ~1.0, nu = 0.3}
            {forward = 100.0, strike = 100.0, expiry = 1.0})

      (* 4d. Market projection-curve cycle, non-positive FX/equity spots, invalid correlation matrix *)
      val depHelper = YieldCurve.DepositHelper {
        tenorLabel = "1Y",
        startDate = asOfDate,
        maturity = ymd (2027, 1, 5),
        rate = 0.045,
        dayCount = dc365
      }
      val mCyc0 = Market.withBootstrappedDiscountCurve (Market.empty asOfDate, {
        id = "CURVE-A", currency = Money.usd, dayCount = dc365,
        interp = YieldCurve.LogLinearDiscount, helpers = [depHelper]
      })
      val mCyc1 = Market.withBootstrappedProjectionCurve (mCyc0, {
        id = "CURVE-B", currency = Money.usd, dayCount = dc365,
        interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-A", helpers = [depHelper]
      })
      val badCorrMat = LinAlg.tabulate (2, 2, fn (i, j) => if i = j then 1.0 else 1.5)
      val marketOk =
        raisesFinanceError (fn () =>
          Market.withBootstrappedProjectionCurve (mCyc0, {
            id = "CURVE-A", currency = Money.usd, dayCount = dc365,
            interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-A", helpers = [depHelper]
          }))
        andalso raisesFinanceError (fn () =>
          Market.withBootstrappedProjectionCurve (mCyc1, {
            id = "CURVE-A", currency = Money.usd, dayCount = dc365,
            interp = YieldCurve.LogLinearDiscount, discountCurveId = "CURVE-B", helpers = [depHelper]
          }))
        andalso raisesFinanceError (fn () => Market.withFxSpot (m, Money.gbp, Money.usd, 0.0))
        andalso raisesFinanceError (fn () => Market.withFxSpot (m, Money.gbp, Money.usd, ~1.2))
        andalso raisesFinanceError (fn () => Market.withFxSpot (m, Money.gbp, Money.usd, nanVal))
        andalso raisesFinanceError (fn () => Market.withEquity (m, {
          ticker = "BAD-EQ", currency = Money.usd, spot = 0.0, dividendYield = 0.0,
          discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "EQA-VOL"
        }))
        andalso raisesFinanceError (fn () => Market.withEquity (m, {
          ticker = "BAD-EQ2", currency = Money.usd, spot = ~50.0, dividendYield = 0.0,
          discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "EQA-VOL"
        }))
        andalso raisesFinanceError (fn () =>
          Market.correlationFromMatrix (Vector.fromList ["F1", "F2"], badCorrMat))
    in
      constsOk andalso ycOk andalso ccOk andalso volOk andalso marketOk
    end

  (* ---- Bomb 5: Portfolio & Legal Agreement Bombs ---- *)

  fun testBomb5PortfolioLegalBombs (lb : Legal.book) : bool =
    let
      val constsOk = Instrument.maxPortfolioTrades = 100000
      val d1Y = CivilDate.addDays (asOfDate, 365)
      val sharedTrade : Instrument.trade = {
        id = "T-SHARED",
        instrument = Instrument.Cash {currency = Money.usd, amount = 1000.0, settlementDate = d1Y},
        ourParty = "US",
        counterparty = "ACME",
        tradeDate = asOfDate,
        masterAgreementId = SOME "ISDA-ACME",
        csaId = SOME "CSA-ACME",
        book = NONE
      }

      (* 5a. 100001 trades sharing one trade record (~0.8 MiB pointer vector) rejected before traversal *)
      val hugePf : Instrument.portfolio = {
        id = "PF-100001",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.tabulate (Instrument.maxPortfolioTrades + 1, fn _ => sharedTrade)
      }

      (* 5b. Duplicate trade IDs, self-trade, and mismatched portfolio ourParty *)
      val dupPf : Instrument.portfolio = {
        id = "PF-DUP",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [sharedTrade, sharedTrade]
      }
      val selfTrade : Instrument.trade = {
        id = "T-SELF",
        instrument = Instrument.Cash {currency = Money.usd, amount = 100.0, settlementDate = d1Y},
        ourParty = "US",
        counterparty = "US",
        tradeDate = asOfDate,
        masterAgreementId = NONE,
        csaId = NONE,
        book = NONE
      }
      val selfPf : Instrument.portfolio = {
        id = "PF-SELF",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [selfTrade]
      }
      val mismatchPf : Instrument.portfolio = {
        id = "PF-MISMATCH",
        ourParty = "OTHER-BANK",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [sharedTrade]
      }
      val pfOk =
        raisesFinanceError (fn () => Instrument.validatePortfolio hugePf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio dupPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio selfPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio mismatchPf)

      (* 5c. Legal negative thresholds/MTAs/MPoR, inverted dates, duplicate MA/CSA IDs *)
      val eff = ymd (2025, 1, 1)
      val beforeEff = ymd (2024, 1, 1)

      fun mkCsa (cid, maId, effD, termOpt, thC, thO, mtaC, mtaO, ia, mpor) : Legal.csa = {
        id = cid,
        masterAgreementId = maId,
        effectiveDate = effD,
        terminationDate = termOpt,
        baseCurrency = Money.usd,
        collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = thC,
        thresholdOwn = thO,
        mtaCpty = mtaC,
        mtaOwn = mtaO,
        independentAmount = ia,
        marginPeriodOfRiskDays = mpor,
        marginCalendar = BusinessCalendar.usFederal,
        eligibleProducts = NONE
      }

      val legalOk =
        raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NEG-THC", "ISDA-ACME", eff, NONE, ~1.0, 0.0, 0.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NEG-THO", "ISDA-ACME", eff, NONE, 0.0, ~1.0, 0.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NEG-MTAC", "ISDA-ACME", eff, NONE, 0.0, 0.0, ~1.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NEG-MTAO", "ISDA-ACME", eff, NONE, 0.0, 0.0, 0.0, ~1.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NEG-MPOR", "ISDA-ACME", eff, NONE, 0.0, 0.0, 0.0, 0.0, 0.0, ~1)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-NAN-IA", "ISDA-ACME", eff, NONE, 0.0, 0.0, 0.0, 0.0, nanVal, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-INVDATES", "ISDA-ACME", eff, SOME beforeEff, 0.0, 0.0, 0.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-ACME", "ISDA-ACME", eff, NONE, 0.0, 0.0, 0.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withCsa (lb, mkCsa ("CSA-ORPHAN", "NO-SUCH-MA", eff, NONE, 0.0, 0.0, 0.0, 0.0, 0.0, 10)))
        andalso raisesFinanceError (fn () =>
          Legal.withMasterAgreement (lb, {
            id = "ISDA-INVDATES", version = Legal.Isda2002,
            partyA = "US", partyB = "ACME",
            effectiveDate = eff, terminationDate = SOME beforeEff,
            closeOutNettingEnforceable = true, eligibleProducts = NONE
          }))
        andalso raisesFinanceError (fn () =>
          Legal.withMasterAgreement (lb, {
            id = "ISDA-ACME", version = Legal.Isda2002,
            partyA = "US", partyB = "ACME",
            effectiveDate = eff, terminationDate = NONE,
            closeOutNettingEnforceable = true, eligibleProducts = NONE
          }))
        andalso raisesFinanceError (fn () =>
          Legal.withMasterAgreement (lb, {
            id = "ISDA-SELF", version = Legal.Isda2002,
            partyA = "US", partyB = "US",
            effectiveDate = eff, terminationDate = NONE,
            closeOutNettingEnforceable = true, eligibleProducts = NONE
          }))
    in
      constsOk andalso pfOk andalso legalOk
    end

  (* ---- Bomb 6: Risk Bump-Sweep & Non-Finite Shift Bombs ---- *)

  fun testBomb6RiskBumpSweepBombs (m : Market.t, lb : Legal.book) : bool =
    let
      val constsOk = Risk.maxBumpFactors = 4096
      val d1Y = CivilDate.addDays (asOfDate, 365)
      val pf : Instrument.portfolio = {
        id = "PF-RISK-BOMB",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T1",
          instrument = Instrument.Cash {currency = Money.usd, amount = 10000.0, settlementDate = d1Y},
          ourParty = "US",
          counterparty = "ACME",
          tradeDate = asOfDate,
          masterAgreementId = SOME "ISDA-ACME",
          csaId = SOME "CSA-ACME",
          book = NONE
        }]
      }

      (* 6a. 4097 factors (> maxBumpFactors = 4096) rejected before touching Market.applyBump *)
      val sharedFactor = Money.RatePillar {curveId = "NON-EXISTENT-CURVE", tenor = "1Y"}
      val factors4097 = List.tabulate (Risk.maxBumpFactors + 1, fn _ => sharedFactor)
      val xvaCfg : Xva.config = {
        mode = Xva.UnilateralCva,
        mc = {
          numPaths = 64,
          antithetic = true,
          seed = 0w77,
          timeGrid = NONE,
          maxStepsPerYear = 4,
          model = MonteCarlo.defaultModelSpec
        },
        pfeQuantile1 = 0.95,
        pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99,
        wrongWayCorrelation = false
      }

      val sweepCountOk =
        raisesFinanceError (fn () =>
          Risk.fairValueSensitivities {
            cache = NONE,
            method = Pricing.Analytical,
            bumps = Risk.defaultBumpConfig,
            factors = SOME factors4097
          } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () =>
          Risk.xvaSensitivities {
            cache = NONE,
            xvaConfig = xvaCfg,
            bumps = Risk.defaultBumpConfig,
            factors = SOME factors4097
          } {market = m, fixings = Market.emptyFixings, legalBook = lb} pf)

      (* 6b. NaN / Inf / invalid bump_config shifts rejected in Risk *)
      val nanRateBump : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = nanVal, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 0
      }
      val infVolBump : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = posInfVal,
        correlationShift = 0.01, thetaDays = 0
      }
      val negInfCreditBump : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 1.0, creditBumpBps = negInfVal,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 0
      }
      val badFxPctBump : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
        fxSpotPct = 1.0, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 0
      }
      val riskBumpShiftOk =
        raisesFinanceError (fn () =>
          Risk.fairValueSensitivities {
            cache = NONE, method = Pricing.Analytical, bumps = nanRateBump, factors = SOME []
          } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () =>
          Risk.fairValueSensitivities {
            cache = NONE, method = Pricing.Analytical, bumps = infVolBump, factors = SOME []
          } {market = m, fixings = Market.emptyFixings} pf)
        andalso raisesFinanceError (fn () =>
          Risk.xvaSensitivities {
            cache = NONE, xvaConfig = xvaCfg, bumps = negInfCreditBump, factors = SOME []
          } {market = m, fixings = Market.emptyFixings, legalBook = lb} pf)
        andalso raisesFinanceError (fn () =>
          Risk.fairValueSensitivities {
            cache = NONE, method = Pricing.Analytical, bumps = badFxPctBump, factors = SOME []
          } {market = m, fixings = Market.emptyFixings} pf)

      (* 6c. NaN / Inf bump shifts rejected directly by Market.applyBump *)
      val rateKey = Money.RatePillar {curveId = "USD-SOFR", tenor = "ALL"}
      val fxKey = Money.FxSpotFactor {base = Money.eur, quote = Money.usd}
      val eqKey = Money.EquitySpotFactor {ticker = "EQA"}
      val volKey = Money.VolFactor {surfaceId = "EQA-VOL", expiry = "ALL", strikeOrDelta = "ALL"}
      val marketBumpShiftOk =
        raisesFinanceError (fn () => Market.applyBump (m, (rateKey, Market.ShiftAbsolute nanVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (rateKey, Market.ShiftAbsolute posInfVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (fxKey, Market.ShiftRelative nanVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (fxKey, Market.ShiftRelative ~1.0)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (eqKey, Market.OverrideValue negInfVal)))
        andalso raisesFinanceError (fn () => Market.applyBump (m, (volKey, Market.ShiftAbsolute nanVal)))
    in
      constsOk andalso sweepCountOk andalso riskBumpShiftOk andalso marketBumpShiftOk
    end

  fun main () : unit =
    let
      val m = makeCompactMarket ()
      val lb = makeCompactLegalBook ()
      val b1 = testBomb1ContractDagDepthBombs ()
      val b2 = testBomb2MonteCarloCellBombs m
      val b3 = testBomb3Pde1dGridBombs m
      val b4 = testBomb4CurveVolMarketBombs m
      val b5 = testBomb5PortfolioLegalBombs lb
      val b6 = testBomb6RiskBumpSweepBombs (m, lb)
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS finance-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit\n"
      else (
        print ("FAIL finance-bomb-bound: " ^ Int.toString passed ^ "/6 bombs rejected"
               ^ " (contract-dag-depth=" ^ Bool.toString b1
               ^ " mc-cells=" ^ Bool.toString b2
               ^ " pde-grid=" ^ Bool.toString b3
               ^ " curve-vol-market=" ^ Bool.toString b4
               ^ " portfolio-legal=" ^ Bool.toString b5
               ^ " risk-bump-sweep=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = FinanceBombBound.main ()
