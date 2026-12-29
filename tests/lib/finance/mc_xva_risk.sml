(* libraries: test/unit random digest calendar math/float stats/core tensor finance *)
(* Unit tests for Milestones M10 (Xva) and M11 (Risk) of lib/finance
   (docs/plans/lib/finance.md). *)
structure FinanceXvaRiskTests =
struct
  val check = Expect.that
  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun approx (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun relApprox (a : real, b : real, relTol : real, absTol : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  fun makeSchedule (eff : CivilDate.t, term : CivilDate.t, ten : BusinessCalendar.tenor, cal : BusinessCalendar.t)
      : BusinessCalendar.schedule_spec = {
    effective = eff,
    termination = term,
    tenor = ten,
    calendar = cal,
    roll = BusinessCalendar.ModifiedFollowing,
    stub = BusinessCalendar.ShortFront,
    endOfMonth = false,
    maxPeriods = 200
  }

  fun makeUsdParSwap (
      m : Market.t,
      asOf : CivilDate.t,
      mat : CivilDate.t,
      notional : real,
      side : Instrument.pay_receive,
      rateOffset : real
    ) : Instrument.t =
    let
      val fixSched = makeSchedule (asOf, mat, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal)
      val fltSched = makeSchedule (asOf, mat, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal)
      val probe = Instrument.InterestRateSwap {
        currency = Money.usd,
        side = side,
        notional = notional,
        notionalSchedule = NONE,
        fixedRate = 0.04,
        fixedSchedule = fixSched,
        fixedDayCount = BusinessCalendar.Thirty360Us,
        floatSchedule = fltSched,
        floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR",
        projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M",
        floatSpreadBps = 0.0
      }
      val parR = #parRate (Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} probe)
    in
      Instrument.InterestRateSwap {
        currency = Money.usd,
        side = side,
        notional = notional,
        notionalSchedule = NONE,
        fixedRate = parR + rateOffset,
        fixedSchedule = fixSched,
        fixedDayCount = BusinessCalendar.Thirty360Us,
        floatSchedule = fltSched,
        floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR",
        projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M",
        floatSpreadBps = 0.0
      }
    end

  fun makeEurParSwap (
      m : Market.t,
      asOf : CivilDate.t,
      mat : CivilDate.t,
      notional : real,
      side : Instrument.pay_receive,
      rateOffset : real
    ) : Instrument.t =
    let
      val fixSched = makeSchedule (asOf, mat, BusinessCalendar.TenorYears 1, BusinessCalendar.target2)
      val fltSched = makeSchedule (asOf, mat, BusinessCalendar.TenorMonths 6, BusinessCalendar.target2)
      val probe = Instrument.InterestRateSwap {
        currency = Money.eur,
        side = side,
        notional = notional,
        notionalSchedule = NONE,
        fixedRate = 0.03,
        fixedSchedule = fixSched,
        fixedDayCount = BusinessCalendar.ThirtyE360Eurobond,
        floatSchedule = fltSched,
        floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "EUR-ESTR",
        projectionCurveId = "EUR-EURIBOR6M",
        fixingIndexId = "EUR-EURIBOR6M",
        floatSpreadBps = 0.0
      }
      val parR = #parRate (Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} probe)
    in
      Instrument.InterestRateSwap {
        currency = Money.eur,
        side = side,
        notional = notional,
        notionalSchedule = NONE,
        fixedRate = parR + rateOffset,
        fixedSchedule = fixSched,
        fixedDayCount = BusinessCalendar.ThirtyE360Eurobond,
        floatSchedule = fltSched,
        floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "EUR-ESTR",
        projectionCurveId = "EUR-EURIBOR6M",
        fixingIndexId = "EUR-EURIBOR6M",
        floatSpreadBps = 0.0
      }
    end

  fun baseLegalBook (asOf : CivilDate.t) : Legal.book =
    let
      val b0 = Legal.emptyBook
      val b1 = Legal.withParty (b0, {
        id = "US", name = "Rune Bank", creditCurveId = "RUNE-BANK",
        fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 30.0, rating = SOME "AA"
      })
      val b2 = Legal.withParty (b1, {
        id = "ACME", name = "Acme Corp", creditCurveId = "ACME-CORP",
        fundingSpreadPosBps = 120.0, fundingSpreadNegBps = 90.0, rating = SOME "BBB"
      })
      val b3 = Legal.withParty (b2, {
        id = "EUROFIN", name = "EuroFin SA", creditCurveId = "EURO-FIN",
        fundingSpreadPosBps = 80.0, fundingSpreadNegBps = 60.0, rating = SOME "A"
      })
      val b4 = Legal.withParty (b3, {
        id = "HYCORP", name = "HighYield Inc", creditCurveId = "HIGH-YIELD",
        fundingSpreadPosBps = 450.0, fundingSpreadNegBps = 400.0, rating = SOME "B"
      })
      val eff = ymd (2020, 1, 1)
      val b5 = Legal.withMasterAgreement (b4, {
        id = "ISDA-ACME", version = Legal.Isda2002,
        partyA = "US", partyB = "ACME",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val b6 = Legal.withMasterAgreement (b5, {
        id = "ISDA-ACME-UNENF", version = Legal.Isda1992,
        partyA = "US", partyB = "ACME",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = false, eligibleProducts = NONE
      })
      val b7 = Legal.withMasterAgreement (b6, {
        id = "ISDA-EUROFIN", version = Legal.Isda2002,
        partyA = "US", partyB = "EUROFIN",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val b8 = Legal.withMasterAgreement (b7, {
        id = "ISDA-HY", version = Legal.Isda2002,
        partyA = "US", partyB = "HYCORP",
        effectiveDate = eff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val _ = asOf
    in
      b8
    end

  fun fastXvaConfig (mode : Xva.xva_mode, nPaths : int, seed : Word64.word, wwr : bool) : Xva.config = {
    mode = mode,
    mc = {
      numPaths = nPaths,
      antithetic = true,
      seed = seed,
      timeGrid = NONE,
      maxStepsPerYear = 8,
      model = MonteCarlo.defaultModelSpec
    },
    pfeQuantile1 = 0.95,
    pfeQuantile2 = 0.99,
    mvaInitialMarginQuantile = 0.99,
    wrongWayCorrelation = wwr
  }

  (* ---- Test 1: Fair Value Portfolio & Config Validation ---- *)

  fun testFairValueAndValidation () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w101)
      val lb = baseLegalBook asOf

      val emptyPf : Instrument.portfolio = {
        id = "EMPTY", ourParty = "US", reportingCurrency = Money.usd, trades = Vector.fromList []
      }
      val fvEmpty = Xva.valuePortfolioFairValue Pricing.Analytical {market = market, fixings = fixings} emptyPf
      val xvaEmpty = Xva.valuePortfolioXva Xva.defaultConfig {
        market = market, fixings = fixings, legalBook = lb
      } emptyPf

      val d1y = ymd (2027, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val tr1 : Instrument.trade = {
        id = "T-CASH",
        instrument = Instrument.Cash {currency = Money.usd, amount = 250000.0, settlementDate = d1y},
        ourParty = "US", counterparty = "ACME", tradeDate = asOf,
        masterAgreementId = NONE, csaId = NONE, book = SOME "TREASURY"
      }
      val tr2 : Instrument.trade = {
        id = "T-EUR-SWAP",
        instrument = makeEurParSwap (market, asOf, d3y, 1000000.0, Instrument.ReceiveFixed, 0.005),
        ourParty = "US", counterparty = "EUROFIN", tradeDate = asOf,
        masterAgreementId = NONE, csaId = NONE, book = SOME "RATES"
      }
      val tr3 : Instrument.trade = {
        id = "T-EQ-OPT",
        instrument = Instrument.EquityOption {
          ticker = "AAPL", optionKind = Instrument.Call,
          exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
          contracts = 500.0, strike = 210.0, expiryDate = d1y, settlementDate = d1y
        },
        ourParty = "US", counterparty = "ACME", tradeDate = asOf,
        masterAgreementId = NONE, csaId = NONE, book = SOME "EQ"
      }
      val pf : Instrument.portfolio = {
        id = "MULTI-FV", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [tr1, tr2, tr3]
      }
      val fv = Xva.valuePortfolioFairValue Pricing.Analytical {market = market, fixings = fixings} pf
      val manualSum =
        #amount (#npv (Pricing.priceTrade Pricing.Analytical {market = market, fixings = fixings, reportingCurrency = Money.usd, perspective = "US"} tr1))
        + #amount (#npv (Pricing.priceTrade Pricing.Analytical {market = market, fixings = fixings, reportingCurrency = Money.usd, perspective = "US"} tr2))
        + #amount (#npv (Pricing.priceTrade Pricing.Analytical {market = market, fixings = fixings, reportingCurrency = Money.usd, perspective = "US"} tr3))

      val badCfg1 : Xva.config = {
        mode = Xva.FullLinearXva, mc = MonteCarlo.defaultConfig,
        pfeQuantile1 = 1.0, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = true
      }
      val badCfg2 : Xva.config = {
        mode = Xva.FullLinearXva, mc = MonteCarlo.defaultConfig,
        pfeQuantile1 = 0.95, pfeQuantile2 = 0.0, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = true
      }
    in
      check ("empty portfolio Fair Value is 0.0 with empty tradeNpvs",
        approx (#amount (#totalNpv fvEmpty), 0.0, 1.0e~15)
        andalso Vector.length (#tradeNpvs fvEmpty) = 0);
      check ("empty portfolio XVA returns all zeros and empty nettingSets",
        approx (#cva (#totals xvaEmpty), 0.0, 1.0e~15)
        andalso approx (#totalXva (#totals xvaEmpty), 0.0, 1.0e~15)
        andalso approx (#unnettedEpePeak xvaEmpty, 0.0, 1.0e~15)
        andalso approx (#nettingBenefitRatio xvaEmpty, 0.0, 1.0e~15)
        andalso Vector.length (#nettingSets xvaEmpty) = 0);
      check ("multi-currency Fair Value matches manual sum of Pricing.priceTrade to < 1e-11",
        Vector.length (#tradeNpvs fv) = 3
        andalso approx (#amount (#totalNpv fv), manualSum, 1.0e~11));
      check ("invalid XVA quantiles rejected with FinanceError",
        raisesFinanceError (fn () => Xva.valuePortfolioXva badCfg1 {market = market, fixings = fixings, legalBook = lb} emptyPf)
        andalso raisesFinanceError (fn () => Xva.valuePortfolioXva badCfg2 {market = market, fixings = fixings, legalBook = lb} emptyPf))
    end

  (* ---- Test 2: Netting Benefit Proof ---- *)

  fun testNettingBenefit () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w202)
      val lb = baseLegalBook asOf
      val d5y = ymd (2031, 1, 5)
      val d3y = ymd (2029, 1, 5)

      (* Exact opposite 5Y swaps under enforceable ISDA MA -> near-100% netting benefit *)
      val swPay = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.PayFixed, 0.0)
      val swRec = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.ReceiveFixed, 0.0)
      val pfExactNet : Instrument.portfolio = {
        id = "EXACT-NET", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "SW-PAY", instrument = swPay, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE},
          {id = "SW-REC", instrument = swRec, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE}
        ]
      }
      val cfg = fastXvaConfig (Xva.UnilateralCva, 1024, 0w20261001, false)
      val repExact = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} pfExactNet

      (* Partially offsetting swaps (5Y PayFixed + 3Y ReceiveFixed): netted vs unnetted *)
      val swRec3y = makeUsdParSwap (market, asOf, d3y, 10000000.0, Instrument.ReceiveFixed, 0.0)
      val pfPartialNet : Instrument.portfolio = {
        id = "PARTIAL-NET", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "SW-5Y", instrument = swPay, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE},
          {id = "SW-3Y", instrument = swRec3y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE}
        ]
      }
      val pfUnnetted : Instrument.portfolio = {
        id = "UNNETTED", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "SW-5Y", instrument = swPay, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-UNENF", csaId = NONE, book = NONE},
          {id = "SW-3Y", instrument = swRec3y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-UNENF", csaId = NONE, book = NONE}
        ]
      }
      val repPartial = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} pfPartialNet
      val repUnnet = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} pfUnnetted
    in
      check ("exact opposite swaps under enforceable ISDA MA cancel exposure and CVA to ~0",
        Vector.length (#nettingSets repExact) = 1
        andalso #unnettedEpePeak repExact > 10000.0
        andalso #nettedUncollateralizedEpePeak repExact < 1.0e~6
        andalso #nettingBenefitRatio repExact > 0.999
        andalso Real.abs (#cva (#totals repExact)) < 1.0e~6);
      check ("partially offsetting swaps under ISDA MA strictly reduce EPE and |CVA| vs unnetted singletons",
        Vector.length (#nettingSets repPartial) = 1
        andalso Vector.length (#nettingSets repUnnet) = 2
        andalso #nettedUncollateralizedEpePeak repPartial < #unnettedEpePeak repPartial
        andalso #nettingBenefitRatio repPartial > 0.20
        andalso approx (#nettingBenefitRatio repUnnet, 0.0, 1.0e~12)
        andalso Real.abs (#cva (#totals repPartial)) < Real.abs (#cva (#totals repUnnet)))
    end

  (* ---- Test 3: CSA Collateral Reduction, MPoR Gap Risk & Posting Asymmetry ---- *)

  fun testCsaCollateralAndMpor () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w303)
      val eff = ymd (2020, 1, 1)
      val lb0 = baseLegalBook asOf
      (* CSA 1: zero-threshold, zero-MTA, MPoR = 0 *)
      val lb1 = Legal.withCsa (lb0, {
        id = "CSA-ZERO-MPOR0", masterAgreementId = "ISDA-ACME",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 0,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })
      (* CSA 2: zero-threshold, zero-MTA, MPoR = 10 business days *)
      val lb2 = Legal.withCsa (lb1, {
        id = "CSA-ZERO-MPOR10", masterAgreementId = "ISDA-ACME",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })
      (* CSA 3: One-way counterparty posts only (MPoR = 0) *)
      val lb3 = Legal.withCsa (lb2, {
        id = "CSA-ONEWAY-CPTY", masterAgreementId = "ISDA-ACME",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
        postingDirection = Legal.OneWayCounterpartyPosts,
        thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 0,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })
      (* CSA 4: Non-OIS collateral curve (USD-LIBOR3M vs USD-SOFR) to test ColVA *)
      val lb = Legal.withCsa (lb3, {
        id = "CSA-NON-OIS", masterAgreementId = "ISDA-ACME",
        effectiveDate = eff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-LIBOR3M",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0, mtaCpty = 0.0, mtaOwn = 0.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })

      val d5y = ymd (2031, 1, 5)
      val sw = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.PayFixed, 0.004)
      fun mkPf (pid, csaOpt) : Instrument.portfolio = {
        id = pid, ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "SW1", instrument = sw, ourParty = "US", counterparty = "ACME",
          tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = csaOpt, book = NONE
        }]
      }
      val cfg = fastXvaConfig (Xva.FullLinearXva, 1024, 0w20261002, false)
      (* Use lb0 (no CSAs registered on ISDA-ACME) for uncollateralized baseline *)
      val repUncoll = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb0} (mkPf ("UNCOLL", NONE))
      val repMpor0 = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} (mkPf ("MPOR0", SOME "CSA-ZERO-MPOR0"))
      val repMpor10 = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} (mkPf ("MPOR10", SOME "CSA-ZERO-MPOR10"))
      val repOneWay = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} (mkPf ("ONEWAY", SOME "CSA-ONEWAY-CPTY"))
      val repNonOis = Xva.valuePortfolioXva cfg {market = market, fixings = fixings, legalBook = lb} (mkPf ("NONOIS", SOME "CSA-NON-OIS"))
    in
      check ("zero-threshold MPoR=0 CSA eliminates collateralized EPE, CVA, DVA, FVA, and MVA",
        #collateralizedEpePeak repMpor0 < 1.0e~9
        andalso Real.abs (#cva (#totals repMpor0)) < 1.0e~9
        andalso Real.abs (#dva (#totals repMpor0)) < 1.0e~9
        andalso Real.abs (#fva (#totals repMpor0)) < 1.0e~9
        andalso Real.abs (#mva (#totals repMpor0)) < 1.0e~9);
      check ("MPoR=10 CSA produces realistic non-zero gap exposure strictly between 0 and uncollateralized",
        #collateralizedEpePeak repMpor10 > 100.0
        andalso #collateralizedEpePeak repMpor10 < #nettedUncollateralizedEpePeak repUncoll
        andalso #cva (#totals repMpor10) < ~1.0
        andalso #cva (#totals repMpor10) > #cva (#totals repUncoll)
        andalso #mva (#totals repMpor10) < ~1.0);
      check ("OneWayCounterpartyPosts eliminates CVA while preserving positive DVA",
        Real.abs (#cva (#totals repOneWay)) < 1.0e~9
        andalso #dva (#totals repOneWay) > 1.0);
      check ("non-OIS CSA collateral curve produces non-zero ColVA",
        Real.abs (#colva (#totals repNonOis)) > 1.0
        andalso approx (#colva (#totals repMpor10), 0.0, 1.0e~12))
    end

  (* ---- Test 4: XVA Mode Hierarchy, Sign Invariants & Exposure Profile Laws ---- *)

  fun testModeHierarchyAndSigns () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w404)
      val lb = baseLegalBook asOf
      val d5y = ymd (2031, 1, 5)
      val sw = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.PayFixed, 0.0)
      val pf : Instrument.portfolio = {
        id = "MODES", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "SW-PAR", instrument = sw, ourParty = "US", counterparty = "ACME",
          tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE
        }]
      }
      val rUni = Xva.valuePortfolioXva (fastXvaConfig (Xva.UnilateralCva, 1024, 0w20261003, false))
        {market = market, fixings = fixings, legalBook = lb} pf
      val rBil = Xva.valuePortfolioXva (fastXvaConfig (Xva.BilateralCvaDva, 1024, 0w20261003, false))
        {market = market, fixings = fixings, legalBook = lb} pf
      val rFull = Xva.valuePortfolioXva (fastXvaConfig (Xva.FullLinearXva, 1024, 0w20261003, false))
        {market = market, fixings = fixings, legalBook = lb} pf

      val tUni = #totals rUni
      val tBil = #totals rBil
      val tFull = #totals rFull

      val prof = #uncollateralizedProfile (Vector.sub (#nettingSets rFull, 0))
      val nSteps = Vector.length (#dates prof)
      fun checkProfileInvariants k =
        if k >= nSteps then true
        else
          let
            val epeK = Vector.sub (#epe prof, k)
            val eneK = Vector.sub (#ene prof, k)
            val effK = Vector.sub (#effectiveEpe prof, k)
            val p1K = Vector.sub (#pfe1 prof, k)
            val p2K = Vector.sub (#pfe2 prof, k)
            val monoOk = if k = 0 then true else effK >= Vector.sub (#effectiveEpe prof, k - 1) - 1.0e~12
          in
            epeK >= 0.0 andalso eneK >= 0.0 andalso effK >= epeK - 1.0e~12
            andalso monoOk andalso p1K >= 0.0 andalso p2K >= p1K - 1.0e~12
            andalso checkProfileInvariants (k + 1)
          end
    in
      check ("UnilateralCva sets DVA=FVA=ColVA=MVA=0 and CVA < 0",
        #cva tUni < ~10.0
        andalso approx (#dva tUni, 0.0, 1.0e~15)
        andalso approx (#fca tUni, 0.0, 1.0e~15)
        andalso approx (#fba tUni, 0.0, 1.0e~15)
        andalso approx (#fva tUni, 0.0, 1.0e~15)
        andalso approx (#colva tUni, 0.0, 1.0e~15)
        andalso approx (#mva tUni, 0.0, 1.0e~15)
        andalso approx (#totalXva tUni, #cva tUni, 1.0e~12)
        andalso approx (#adjustedValue tUni, #baseFairValue tUni + #totalXva tUni, 1.0e~12));
      check ("BilateralCvaDva has CVA < 0, DVA > 0, |CVA_bilat| < |CVA_unilat|, FVA=ColVA=MVA=0",
        #cva tBil < ~10.0
        andalso #dva tBil > 1.0
        andalso Real.abs (#cva tBil) < Real.abs (#cva tUni)
        andalso approx (#fva tBil, 0.0, 1.0e~15)
        andalso approx (#colva tBil, 0.0, 1.0e~15)
        andalso approx (#mva tBil, 0.0, 1.0e~15)
        andalso approx (#totalXva tBil, #cva tBil + #dva tBil, 1.0e~12));
      check ("FullLinearXva satisfies all sign invariants and decomposition identities",
        #cva tFull <= 0.0 andalso #dva tFull >= 0.0
        andalso #fca tFull < ~1.0 andalso #fba tFull > 1.0
        andalso approx (#fva tFull, #fca tFull + #fba tFull, 1.0e~12)
        andalso #mva tFull <= 0.0
        andalso approx (#totalXva tFull, #cva tFull + #dva tFull + #fva tFull + #colva tFull + #mva tFull, 1.0e~12)
        andalso approx (#adjustedValue tFull, #baseFairValue tFull + #totalXva tFull, 1.0e~12));
      check ("exposure_profile satisfies EffEPE monotonicity and PFE2 >= PFE1 >= 0",
        nSteps >= 10 andalso checkProfileInvariants 0)
    end

  (* ---- Test 5: Analytical Benchmarks (Bullet Cashflow & GK FX Forward CVA) ---- *)

  fun testAnalyticalBenchmarks () =
    let
      val asOf = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val d2y = ymd (2028, 1, 1)
      val rUsd = 0.04
      val rEur = 0.02
      val lam = 0.03
      val recov = 0.40
      val lgd = 1.0 - recov

      val ycUsd = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf,
        continuousRate = rUsd, dayCount = BusinessCalendar.Act365Fixed
      }
      val ycEur = YieldCurve.flat {
        id = "EUR-OIS", currency = Money.eur, asOf = asOf,
        continuousRate = rEur, dayCount = BusinessCalendar.Act365Fixed
      }
      val fxVol = VolSurface.flatBlack {
        id = "EURUSD-VOL", asOf = asOf, dayCount = BusinessCalendar.Act365Fixed, vol = 0.12
      }
      val ccCpty = CreditCurve.flat {
        entityId = "CPTY-A", currency = Money.usd, asOf = asOf,
        hazardRate = lam, recoveryRate = recov, dayCount = BusinessCalendar.Act365Fixed
      }
      val ccOwn = CreditCurve.flat {
        entityId = "OWN-A", currency = Money.usd, asOf = asOf,
        hazardRate = 0.01, recoveryRate = 0.40, dayCount = BusinessCalendar.Act365Fixed
      }
      val m0 = Market.empty asOf
      val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, ycUsd), Money.usd, "USD-OIS")
      val m2 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m1, ycEur), Money.eur, "EUR-OIS")
      val m3 = Market.withVolSurface (Market.withFxSpot (m2, Money.eur, Money.usd, 1.10), fxVol)
      val m = Market.withCreditCurve (Market.withCreditCurve (m3, ccCpty), ccOwn)

      val lb =
        Legal.withParty (
          Legal.withParty (Legal.emptyBook, {
            id = "US", name = "Own", creditCurveId = "OWN-A",
            fundingSpreadPosBps = 0.0, fundingSpreadNegBps = 0.0, rating = NONE
          }),
          {
            id = "CPTY", name = "Cpty", creditCurveId = "CPTY-A",
            fundingSpreadPosBps = 0.0, fundingSpreadNegBps = 0.0, rating = NONE
          })

      (* Benchmark A: 2Y bullet USD cashflow under deterministic & stochastic HW1F rates *)
      val notionalCash = 1000000.0
      val pfCash : Instrument.portfolio = {
        id = "BULLET-CASH", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "C1",
          instrument = Instrument.Cash {currency = Money.usd, amount = notionalCash, settlementDate = d2y},
          ourParty = "US", counterparty = "CPTY", tradeDate = asOf,
          masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val exactCashCva = ~(lgd * notionalCash * YieldCurve.discount (ycUsd, d2y) * (1.0 - CreditCurve.survival (ccCpty, d2y)))
      val cfgDet : Xva.config = {
        mode = Xva.UnilateralCva,
        mc = {
          numPaths = 512, antithetic = true, seed = 0w20261004,
          timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                   currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
        },
        pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
      }
      val repCashDet = Xva.valuePortfolioXva cfgDet {market = m, fixings = Market.emptyFixings, legalBook = lb} pfCash
      val repCashStoch = Xva.valuePortfolioXva (fastXvaConfig (Xva.UnilateralCva, 2048, 0w20261004, false))
        {market = m, fixings = Market.emptyFixings, legalBook = lb} pfCash

      (* Benchmark B: 1Y ATM EUR/USD FxForward exact Garman-Kohlhagen analytical CVA *)
      val fwd1y = Market.fxForward (m, Money.eur, Money.usd, d1y)
      val nFx = 1000000.0
      val pfFx : Instrument.portfolio = {
        id = "FXFWD-BENCH", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "FX1",
          instrument = Instrument.FxForward {
            baseCcy = Money.eur, quoteCcy = Money.usd,
            notionalBase = nFx, strike = fwd1y, deliveryDate = d1y, settlementCcy = NONE
          },
          ourParty = "US", counterparty = "CPTY", tradeDate = asOf,
          masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val cfgFx : Xva.config = {
        mode = Xva.UnilateralCva,
        mc = {
          numPaths = 2048, antithetic = true, seed = 0w20261005,
          timeGrid = NONE, maxStepsPerYear = 24,
          model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                   currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
        },
        pfeQuantile1 = 0.95, pfeQuantile2 = 0.99, mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
      }
      val repFx = Xva.valuePortfolioXva cfgFx {market = m, fixings = Market.emptyFixings, legalBook = lb} pfFx

      (* Analytical discounted EPE(t) = N * S0 * P_eur(0, T) * (2 * Phi(0.5 * sigma * sqrt(t)) - 1),
         integrated by 400-panel Simpson quadrature over [0, 1]. *)
      val pEur1y = YieldCurve.discount (ycEur, d1y)
      val sigFx = 0.12
      fun fxCvaIntegrand (t : real) : real =
        if t <= 0.0 then 0.0
        else
          let
            val eeDisc = nFx * 1.10 * pEur1y * (2.0 * Dist.cdf stdNormal (0.5 * sigFx * Math.sqrt t) - 1.0)
          in
            eeDisc * lam * Math.exp (~lam * t)
          end
      val nPan = 400
      val h = 1.0 / Real.fromInt nPan
      fun simp (j, acc) =
        if j >= nPan then acc
        else
          let val w = if (j mod 2) = 1 then 4.0 else 2.0
          in simp (j + 1, acc + w * fxCvaIntegrand (Real.fromInt j * h)) end
      val exactFxCva = ~(lgd * (h / 3.0) * (fxCvaIntegrand 0.0 + fxCvaIntegrand 1.0 + simp (1, 0.0)))
    in
      check ("bullet Cash deterministic CVA matches exact analytical -LGD*N*P(0,T)*(1-S(T)) to < 1e-9",
        approx (#cva (#totals repCashDet), exactCashCva, 1.0e~7));
      check ("bullet Cash stochastic HW1F CVA matches analytical formula within 0.5%",
        relApprox (#cva (#totals repCashStoch), exactCashCva, 0.005, 1.0));
      check ("1Y ATM FX Forward CVA matches exact analytical GK integral within 2.5%",
        relApprox (#cva (#totals repFx), exactFxCva, 0.025, 1.0))
    end

  (* ---- Test 6: All Instrument Classes & Wrong-Way / Right-Way Risk ---- *)

  fun testAllInstrumentsAndWwr () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w606)
      val lb = baseLegalBook asOf
      val d6m = ymd (2026, 7, 6)
      val d1y = ymd (2027, 1, 5)
      val d2y = ymd (2028, 1, 5)

      val fxFwd = Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 500000.0,
        strike = 1.08, deliveryDate = d1y, settlementCcy = NONE
      }
      val fxSw = Instrument.FxSwap {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 500000.0,
        nearDate = d6m, nearRate = 1.085, farDate = d1y, farRate = 1.09
      }
      val fxOpt = Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, notionalBase = 500000.0, strike = 1.09,
        expiryDate = d1y, deliveryDate = d1y
      }
      val eqSpot = Instrument.EquitySpot {ticker = "SPX", shares = 10.0}
      val eqOpt = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 200.0, strike = 210.0, expiryDate = d1y, settlementDate = d1y
      }
      val bondInst = Instrument.Bond {
        currency = Money.usd, notional = 500000.0, issueDate = asOf, maturityDate = d2y,
        discountCurveId = "USD-SOFR", issuerEntityId = SOME "ACME-CORP",
        coupon = Instrument.FixedCouponBond {
          couponRate = 0.05,
          schedule = makeSchedule (asOf, d2y, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal),
          dayCount = BusinessCalendar.Thirty360Us
        }
      }
      val swptInst = Instrument.Swaption {
        optionSide = Instrument.PayFixed, expiryDate = d1y,
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        underlyingSwap = {
          currency = Money.usd, notional = 1000000.0, strikeRate = 0.04,
          fixedSchedule = makeSchedule (d1y, d2y, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal),
          fixedDayCount = BusinessCalendar.Thirty360Us,
          floatSchedule = makeSchedule (d1y, d2y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
          floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M"
        }
      }
      val capInst = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Cap, notional = 1000000.0, strikeRate = 0.04,
        schedule = makeSchedule (asOf, d2y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
        dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        fixingIndexId = "USD-LIBOR3M"
      }
      val cdsInst = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionBuyer, notional = 1000000.0,
        runningCouponBps = 100.0,
        schedule = makeSchedule (asOf, d2y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
        dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR",
        upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val custInst = Instrument.CustomContract {
        label = "CUSTOM-CALL", productClass = Legal.EquityProduct, reportingCcy = Money.usd,
        contract = Contract.europeanCall {
          expiry = d1y, settlement = d1y, currency = Money.usd,
          notional = 50.0, underlying = Contract.EquitySpotObs "AAPL", strike = 215.0
        }
      }
      fun mkTr (tid, inst) : Instrument.trade = {
        id = tid, instrument = inst, ourParty = "US", counterparty = "ACME",
        tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE
      }
      val pfAll : Instrument.portfolio = {
        id = "ALL-INSTS", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          mkTr ("FXFWD", fxFwd), mkTr ("FXSW", fxSw), mkTr ("FXOPT", fxOpt),
          mkTr ("EQSP", eqSpot), mkTr ("EQOPT", eqOpt), mkTr ("BOND", bondInst),
          mkTr ("SWPT", swptInst), mkTr ("CAP", capInst), mkTr ("CDS", cdsInst),
          mkTr ("CUST", custInst)
        ]
      }
      val repAll = Xva.valuePortfolioXva (fastXvaConfig (Xva.FullLinearXva, 512, 0w20261006, true))
        {market = market, fixings = fixings, legalBook = lb} pfAll
      val fvAuto = Xva.valuePortfolioFairValue Pricing.AutoMethod {market = market, fixings = fixings} pfAll

      (* Wrong-Way Risk test: Long Put on SPX with high-yield counterparty correlated +0.85 with SPX
         (when SPX falls, Put exposure jumps AND counterparty creditworthiness falls -> defaults!). *)
      val wwrCm = Market.correlationFromMatrix (
        Vector.fromList ["IR:USD", "EQ:SPX", "CR:HIGH-YIELD"],
        Tensor.fromList TensorDtype.f64 ([3, 3], [
          1.0, 0.0, 0.0,
          0.0, 1.0, 0.85,
          0.0, 0.85, 1.0
        ]))
      val mWwr = Market.withCorrelations (market, wwrCm)
      val pfPut : Instrument.portfolio = {
        id = "WWR-PUT", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "PUT1",
          instrument = Instrument.EquityOption {
            ticker = "SPX", optionKind = Instrument.Put,
            exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
            contracts = 100.0, strike = 5400.0, expiryDate = d1y, settlementDate = d1y
          },
          ourParty = "US", counterparty = "HYCORP", tradeDate = asOf,
          masterAgreementId = SOME "ISDA-HY", csaId = NONE, book = NONE
        }]
      }
      val pfCall : Instrument.portfolio = {
        id = "RWR-CALL", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "CALL1",
          instrument = Instrument.EquityOption {
            ticker = "SPX", optionKind = Instrument.Call,
            exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
            contracts = 100.0, strike = 5400.0, expiryDate = d1y, settlementDate = d1y
          },
          ourParty = "US", counterparty = "HYCORP", tradeDate = asOf,
          masterAgreementId = SOME "ISDA-HY", csaId = NONE, book = NONE
        }]
      }
      val cfgWwrOn = fastXvaConfig (Xva.UnilateralCva, 2048, 0w20261007, true)
      val cfgWwrOff = fastXvaConfig (Xva.UnilateralCva, 2048, 0w20261007, false)
      val putWwr = Xva.valuePortfolioXva cfgWwrOn {market = mWwr, fixings = fixings, legalBook = lb} pfPut
      val putInd = Xva.valuePortfolioXva cfgWwrOff {market = mWwr, fixings = fixings, legalBook = lb} pfPut
      val callRwr = Xva.valuePortfolioXva cfgWwrOn {market = mWwr, fixings = fixings, legalBook = lb} pfCall
      val callInd = Xva.valuePortfolioXva cfgWwrOff {market = mWwr, fixings = fixings, legalBook = lb} pfCall
    in
      check ("all 10 instrument classes evaluate cleanly in Xva with finite CVA and matching t=0 Fair Value",
        Real.isFinite (#cva (#totals repAll))
        andalso #cva (#totals repAll) < 0.0
        andalso relApprox (#baseFairValue (#totals repAll), #amount (#totalNpv fvAuto), 0.01, 50.0));
      check ("wrong-way risk increases |CVA| significantly vs wrongWayCorrelation=false",
        Real.abs (#cva (#totals putWwr)) > 1.35 * Real.abs (#cva (#totals putInd)));
      check ("right-way risk reduces |CVA| vs wrongWayCorrelation=false",
        Real.abs (#cva (#totals callRwr)) < 0.85 * Real.abs (#cva (#totals callInd)))
    end

  (* ---- Test 7: Pre-Deal Incremental / Marginal XVA ---- *)

  fun testIncrementalXva () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w707)
      val lb = baseLegalBook asOf
      val d5y = ymd (2031, 1, 5)

      val swPay = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.PayFixed, 0.0)
      val swRec = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.ReceiveFixed, 0.0)
      val existingPf : Instrument.portfolio = {
        id = "EXISTING", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "SW-EX", instrument = swPay, ourParty = "US", counterparty = "ACME",
          tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE
        }]
      }
      val hedgeCandidate : Instrument.trade = {
        id = "SW-HEDGE", instrument = swRec, ourParty = "US", counterparty = "ACME",
        tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE
      }
      val otherCptyCandidate : Instrument.trade = {
        id = "SW-EURO", instrument = swRec, ourParty = "US", counterparty = "EUROFIN",
        tradeDate = asOf, masterAgreementId = SOME "ISDA-EUROFIN", csaId = NONE, book = NONE
      }
      val cfg = fastXvaConfig (Xva.FullLinearXva, 1024, 0w20261008, false)
      val incHedge = Xva.incrementalXva cfg {
        market = market, fixings = fixings, legalBook = lb,
        existingPortfolio = existingPf, candidateTrade = hedgeCandidate
      }
      val incOther = Xva.incrementalXva cfg {
        market = market, fixings = fixings, legalBook = lb,
        existingPortfolio = existingPf, candidateTrade = otherCptyCandidate
      }
    in
      check ("offsetting hedge trade has negative standalone CVA but positive marginal CVA (charge reduction)",
        #cva (#standaloneXva incHedge) < ~10.0
        andalso #cva (#marginalXva incHedge) > 10.0);
      check ("candidate trade with a different counterparty has marginal XVA equal to standalone XVA",
        approx (#cva (#marginalXva incOther), #cva (#standaloneXva incOther), 1.0e~9)
        andalso approx (#totalXva (#marginalXva incOther), #totalXva (#standaloneXva incOther), 1.0e~9))
    end

  (* ---- Test 8: Risk Valuation Cache Telemetry & Exactness ---- *)

  fun testRiskCacheTelemetry () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w808)
      val d1y = ymd (2027, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val d5y = ymd (2031, 1, 5)

      val pf : Instrument.portfolio = {
        id = "MIXED-USD-EUR", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "USD-SW1", instrument = makeUsdParSwap (market, asOf, d5y, 5000000.0, Instrument.PayFixed, 0.002),
           ourParty = "US", counterparty = "ACME", tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE},
          {id = "USD-CASH", instrument = Instrument.Cash {currency = Money.usd, amount = 1000000.0, settlementDate = d1y},
           ourParty = "US", counterparty = "ACME", tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE},
          {id = "USD-AAPL", instrument = Instrument.EquityOption {
             ticker = "AAPL", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
             barrier = NONE, asian = NONE, contracts = 100.0, strike = 210.0, expiryDate = d1y, settlementDate = d1y
           },
           ourParty = "US", counterparty = "ACME", tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE},
          {id = "EUR-SW1", instrument = makeEurParSwap (market, asOf, d3y, 4000000.0, Instrument.ReceiveFixed, 0.001),
           ourParty = "US", counterparty = "EUROFIN", tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE},
          {id = "EUR-CASH", instrument = Instrument.Cash {currency = Money.eur, amount = 500000.0, settlementDate = d1y},
           ourParty = "US", counterparty = "EUROFIN", tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE}
        ]
      }
      val cache = Risk.newCache ()
      val st0 = Risk.cacheStats cache
      val fvUncached = Xva.valuePortfolioFairValue Pricing.Analytical {market = market, fixings = fixings} pf
      val fvCached1 = Risk.pricePortfolioCached cache Pricing.Analytical {market = market, fixings = fixings} pf
      val st1 = Risk.cacheStats cache
      val fvCached2 = Risk.pricePortfolioCached cache Pricing.Analytical {market = market, fixings = fixings} pf
      val st2 = Risk.cacheStats cache

      (* Bump EUR-ESTR: ONLY the 2 EUR trades should miss; all 3 USD trades must hit cache! *)
      val (mEurBumped, _) = Market.applyBump (market, (Money.RatePillar {curveId = "EUR-ESTR", tenor = "3Y"}, Market.ShiftAbsolute 1.0e~4))
      val fvBumpedRef = Xva.valuePortfolioFairValue Pricing.Analytical {market = mEurBumped, fixings = fixings} pf
      val fvBumpedCached = Risk.pricePortfolioCached cache Pricing.Analytical {market = mEurBumped, fixings = fixings} pf
      val st3 = Risk.cacheStats cache

      val () = Risk.clearCache cache
      val stCleared = Risk.cacheStats cache
    in
      check ("fresh cache starts at zero counters",
        #tradeHits st0 = 0 andalso #tradeMisses st0 = 0 andalso #curveRebuildsSaved st0 = 0);
      check ("first cached run misses all 5 trades and matches uncached Fair Value to < 1e-12",
        #tradeHits st1 = 0 andalso #tradeMisses st1 = 5
        andalso approx (#amount (#totalNpv fvCached1), #amount (#totalNpv fvUncached), 1.0e~12));
      check ("repeat cached run hits all 5 trades with 0 additional misses",
        #tradeHits st2 = 5 andalso #tradeMisses st2 = 5
        andalso approx (#amount (#totalNpv fvCached2), #amount (#totalNpv fvUncached), 1.0e~12));
      check ("bumping EUR-ESTR hits all 3 USD trades, misses only 2 EUR trades, and matches uncached to < 1e-12",
        #tradeHits st3 = 8 andalso #tradeMisses st3 = 7
        andalso approx (#amount (#totalNpv fvBumpedCached), #amount (#totalNpv fvBumpedRef), 1.0e~12));
      check ("clearCache resets all cache telemetry counters",
        #tradeHits stCleared = 0 andalso #tradeMisses stCleared = 0 andalso #curveRebuildsSaved stCleared = 0)
    end

  (* ---- Test 9: Fair Value Sensitivities, CRIF Fields & Desk Risk Ladders ---- *)

  fun testFairValueSensitivitiesAndLadders () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w909)
      val d1y = ymd (2027, 1, 5)
      val d5y = ymd (2031, 1, 5)

      (* 9A. USD 5Y Swap: DV01 ladder additivity vs parallel PV01 + CRIF tags + Theta *)
      val sw5y = makeUsdParSwap (market, asOf, d5y, 10000000.0, Instrument.ReceiveFixed, 0.0)
      val pfSwap : Instrument.portfolio = {
        id = "SW-RISK", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "SW5Y", instrument = sw5y, ourParty = "US", counterparty = "ACME",
          tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val cacheSw = Risk.newCache ()
      val swRisks = Risk.fairValueSensitivities {
        cache = SOME cacheSw, method = Pricing.Analytical, bumps = Risk.defaultBumpConfig, factors = NONE
      } {market = market, fixings = fixings} pfSwap
      val stSw = Risk.cacheStats cacheSw
      val sofrLadder = Risk.dv01Ladder (swRisks, "USD-SOFR")
      val liborLadder = Risk.dv01Ladder (swRisks, "USD-LIBOR3M")
      val sumSofrDv01 = Vector.foldl (fn ((_, v), a) => a + v) 0.0 sofrLadder
      val sumLiborDv01 = Vector.foldl (fn ((_, v), a) => a + v) 0.0 liborLadder
      val pv01Sofr = #amount (Risk.pv01 {cache = SOME cacheSw, method = Pricing.Analytical, curveId = "USD-SOFR"}
        {market = market, fixings = fixings} pfSwap)
      val pv01Libor = #amount (Risk.pv01 {cache = SOME cacheSw, method = Pricing.Analytical, curveId = "USD-LIBOR3M"}
        {market = market, fixings = fixings} pfSwap)
      val hasTheta = Vector.exists (fn (s : Risk.sensitivity) => #measure s = Risk.ThetaMeasure) swRisks
      val allGirrValid = Vector.all (fn (s : Risk.sensitivity) =>
        case #factor s of
          Money.RatePillar _ => #riskClass s = Money.Girr andalso #bucket s = "USD"
        | _ => true) swRisks
      val tenorSorted =
        Vector.length sofrLadder >= 6
        andalso #1 (Vector.sub (sofrLadder, 0)) = "1M"
        andalso #1 (Vector.sub (sofrLadder, 1)) = "3M"
        andalso #1 (Vector.sub (sofrLadder, 2)) = "6M"
        andalso #1 (Vector.sub (sofrLadder, 3)) = "1Y"

      (* 9B. 5Y CDS on ACME-CORP: CS01 ladder vs Pricing.cdsMetrics rpv01 *)
      val cdsInst = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionBuyer, notional = 10000000.0,
        runningCouponBps = 100.0,
        schedule = makeSchedule (asOf, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
        dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR",
        upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val cdsM = Pricing.cdsMetrics {market = market, fixings = fixings} cdsInst
      val pfCds : Instrument.portfolio = {
        id = "CDS-RISK", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "CDS1", instrument = cdsInst, ourParty = "US", counterparty = "EUROFIN",
          tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val cdsRisks = Risk.fairValueSensitivities {
        cache = NONE, method = Pricing.Analytical, bumps = Risk.defaultBumpConfig, factors = NONE
      } {market = market, fixings = fixings} pfCds
      val acmeCs01 = Risk.cs01Ladder (cdsRisks, "ACME-CORP")
      val sumCs01 = Vector.foldl (fn ((_, v), a) => a + v) 0.0 acmeCs01

      (* 9C. Equity Option + FX Option: eqGreeksTable & fxDeltaTable vs analytical BSM / GK Greeks *)
      val mFlatVol =
        Market.withVolSurface (
          Market.withVolSurface (market,
            VolSurface.flatBlack {
              id = "AAPL-VOL", asOf = asOf, dayCount = BusinessCalendar.Act365Fixed, vol = 0.25
            }),
          VolSurface.flatBlack {
            id = "EURUSD-VOL", asOf = asOf, dayCount = BusinessCalendar.Act365Fixed, vol = 0.09
          })
      val aaplOpt = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 1000.0, strike = 210.0, expiryDate = d1y, settlementDate = d1y
      }
      val fxOpt = Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, notionalBase = 1000000.0, strike = 1.09,
        expiryDate = d1y, deliveryDate = d1y
      }
      val bsmRef = Pricing.optionGreeks Pricing.Analytical {market = mFlatVol, fixings = fixings} aaplOpt
      val gkRef = Pricing.optionGreeks Pricing.Analytical {market = mFlatVol, fixings = fixings} fxOpt
      val bsmSviRef = Pricing.optionGreeks Pricing.Analytical {market = market, fixings = fixings} aaplOpt
      val pfOpts : Instrument.portfolio = {
        id = "OPTS-RISK", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "EQ1", instrument = aaplOpt, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE},
          {id = "FX1", instrument = fxOpt, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE}
        ]
      }
      val optFactors = [
        Money.EquitySpotFactor {ticker = "AAPL"},
        Money.VolFactor {surfaceId = "AAPL-VOL", expiry = "ALL", strikeOrDelta = "ALL"},
        Money.FxSpotFactor {base = Money.eur, quote = Money.usd},
        Money.VolFactor {surfaceId = "EURUSD-VOL", expiry = "ALL", strikeOrDelta = "ALL"}
      ]
      val optRisks = Risk.fairValueSensitivities {
        cache = NONE, method = Pricing.Analytical, bumps = Risk.defaultBumpConfig, factors = SOME optFactors
      } {market = mFlatVol, fixings = fixings} pfOpts
      val eqTbl = Risk.eqGreeksTable optRisks
      val fxTbl = Risk.fxDeltaTable optRisks
      val eqRow = Vector.sub (eqTbl, 0)
      val fxRow = Vector.sub (fxTbl, 0)

      (* On negatively-skewed sticky-moneyness SVI surface, bump delta > BSM sticky-strike delta *)
      val sviRisks = Risk.fairValueSensitivities {
        cache = NONE, method = Pricing.Analytical,
        bumps = {scheme = Risk.CentralDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
                 fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
                 correlationShift = 0.01, thetaDays = 0},
        factors = SOME [
          Money.EquitySpotFactor {ticker = "AAPL"},
          Money.VolFactor {surfaceId = "AAPL-VOL", expiry = "ALL", strikeOrDelta = "ALL"}
        ]
      } {market = market, fixings = fixings} pfOpts
      val sviRow = Vector.sub (Risk.eqGreeksTable sviRisks, 0)

      (* 9D. Vega Matrix on explicit (expiry x strikeOrDelta) grid *)
      val spxOpt = Instrument.EquityOption {
        ticker = "SPX", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 10.0, strike = 5400.0, expiryDate = d1y, settlementDate = d1y
      }
      val pfSpx : Instrument.portfolio = {
        id = "SPX-VEGA", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "SPX1", instrument = spxOpt, ourParty = "US", counterparty = "ACME",
          tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val volGridFactors = [
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "6M", strikeOrDelta = "25P"},
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "6M", strikeOrDelta = "ATM"},
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "6M", strikeOrDelta = "25C"},
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "1Y", strikeOrDelta = "25P"},
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "1Y", strikeOrDelta = "ATM"},
        Money.VolFactor {surfaceId = "SPX-VOL", expiry = "1Y", strikeOrDelta = "25C"}
      ]
      val spxVolRisks = Risk.fairValueSensitivities {
        cache = NONE, method = Pricing.Analytical,
        bumps = {scheme = Risk.ForwardDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
                 fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
                 correlationShift = 0.01, thetaDays = 0},
        factors = SOME volGridFactors
      } {market = market, fixings = fixings} pfSpx
      val vMat = Risk.vegaMatrix (spxVolRisks, "SPX-VOL")
    in
      check ("DV01 ladder sorted economically and sums to parallel PV01 within 2% (plus irrelevant rebuilds saved)",
        tenorSorted
        andalso #curveRebuildsSaved stSw > 0
        andalso hasTheta andalso allGirrValid
        andalso relApprox (sumSofrDv01, pv01Sofr, 0.02, 1.0)
        andalso relApprox (sumLiborDv01, pv01Libor, 0.02, 1.0));
      check ("CDS CS01 ladder sums to Pricing.cdsMetrics rpv01 within 3%",
        Vector.length acmeCs01 = 5
        andalso #1 (Vector.sub (acmeCs01, 0)) = "1Y"
        andalso #1 (Vector.sub (acmeCs01, 2)) = "5Y"
        andalso relApprox (sumCs01, #rpv01 cdsM, 0.03, 5.0));
      check ("eqGreeksTable matches analytical BSM Delta, Gamma, and 1% Vega on flat vol + SVI skew shift",
        Vector.length eqTbl = 1
        andalso #ticker eqRow = "AAPL"
        andalso relApprox (#delta eqRow, #delta bsmRef, 0.005, 0.5)
        andalso relApprox (#gamma eqRow, #gamma bsmRef, 0.01, 0.05)
        andalso relApprox (#vega eqRow, 0.01 * #vega bsmRef, 0.005, 0.5)
        andalso #delta sviRow > #delta bsmSviRef
        andalso relApprox (#vega sviRow, 0.01 * #vega bsmSviRef, 0.01, 0.5));
      check ("fxDeltaTable matches analytical Garman-Kohlhagen Delta within 0.5%",
        Vector.length fxTbl = 1
        andalso #pair fxRow = "EUR/USD"
        andalso relApprox (#delta fxRow, #delta gkRef, 0.005, 100.0));
      check ("vegaMatrix pivots 2x3 surface grid cleanly with positive 1Y ATM Vega",
        Vector.length (#expiries vMat) = 2
        andalso Vector.sub (#expiries vMat, 0) = "6M"
        andalso Vector.sub (#expiries vMat, 1) = "1Y"
        andalso Vector.length (#strikes vMat) = 3
        andalso Vector.sub (#strikes vMat, 0) = "25P"
        andalso Vector.sub (#strikes vMat, 1) = "ATM"
        andalso Vector.sub (#strikes vMat, 2) = "25C"
        andalso Tensor.shape (#values vMat) = [2, 3]
        andalso Tensor.get (#values vMat, [1, 1]) > 10.0)
    end

  (* ---- Test 10: XVA Sensitivities (Netting-Set Skip + CVA CS01 Sign) & Bomb Guards ---- *)

  fun testXvaSensitivitiesAndGuards () =
    let
      val asOf = ymd (2026, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w1010)
      val lb = baseLegalBook asOf
      val d3y = ymd (2029, 1, 5)

      val pf : Instrument.portfolio = {
        id = "TWO-NS-XVA", ourParty = "US", reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "SW-ACME", instrument = makeUsdParSwap (market, asOf, d3y, 10000000.0, Instrument.PayFixed, 0.0),
           ourParty = "US", counterparty = "ACME", tradeDate = asOf,
           masterAgreementId = SOME "ISDA-ACME", csaId = NONE, book = NONE},
          {id = "SW-EURO", instrument = makeEurParSwap (market, asOf, d3y, 8000000.0, Instrument.ReceiveFixed, 0.0),
           ourParty = "US", counterparty = "EUROFIN", tradeDate = asOf,
           masterAgreementId = SOME "ISDA-EUROFIN", csaId = NONE, book = NONE}
        ]
      }
      val cache = Risk.newCache ()
      val xvaCfg = fastXvaConfig (Xva.FullLinearXva, 512, 0w20261010, false)
      val bumps : Risk.bump_config = {
        scheme = Risk.ForwardDiff,
        rateBumpBps = 1.0,
        creditBumpBps = 1.0,
        fxSpotPct = 0.01,
        equitySpotPct = 0.01,
        volShiftAbs = 0.01,
        correlationShift = 0.01,
        thetaDays = 0
      }
      val selectedFactors = [
        Money.CreditPillar {entityId = "ACME-CORP", tenor = "ALL"},
        Money.RatePillar {curveId = "USD-SOFR", tenor = "3Y"}
      ]
      val res = Risk.xvaSensitivities {
        cache = SOME cache, xvaConfig = xvaCfg, bumps = bumps, factors = SOME selectedFactors
      } {market = market, fixings = fixings, legalBook = lb} pf
      val st = Risk.cacheStats cache

      val fvCr = Vector.sub (#fairValueRisks res, 0)
      val cvaCr = Vector.sub (#cvaRisks res, 0)
      val totCr = Vector.sub (#totalXvaRisks res, 0)
      val cvaIr = Vector.sub (#cvaRisks res, 1)

      (* maxBumpFactors bomb guard (> 4096 factors rejected immediately) *)
      val tooManyFactors =
        List.tabulate (Risk.maxBumpFactors + 1, fn i =>
          Money.RatePillar {curveId = "USD-SOFR", tenor = Int.toString i ^ "Y"})
      val badBumps : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 0.0, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = 1
      }
      val badThetaBumps : Risk.bump_config = {
        scheme = Risk.CentralDiff, rateBumpBps = 1.0, creditBumpBps = 1.0,
        fxSpotPct = 0.01, equitySpotPct = 0.01, volShiftAbs = 0.01,
        correlationShift = 0.01, thetaDays = ~1
      }
    in
      check ("xvaSensitivities skips unaffected EUROFIN netting set on ACME credit bump (curveRebuildsSaved > 0)",
        #curveRebuildsSaved st >= 1
        andalso Vector.length (#fairValueRisks res) = 2
        andalso Vector.length (#cvaRisks res) = 2
        andalso Vector.length (#totalXvaRisks res) = 2);
      check ("wider counterparty credit spread makes CVA more negative (negative CVA CS01) while swap FV delta is 0",
        approx (#value fvCr, 0.0, 1.0e~12)
        andalso #value cvaCr < ~1.0
        andalso Real.isFinite (#value totCr)
        andalso Real.isFinite (#value cvaIr));
      check ("maxBumpFactors (> 4096) and invalid bump_config rejected immediately with FinanceError",
        raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = Risk.defaultBumpConfig, factors = SOME tooManyFactors
        } {market = market, fixings = fixings} pf)
        andalso raisesFinanceError (fn () => Risk.xvaSensitivities {
          cache = NONE, xvaConfig = xvaCfg, bumps = bumps, factors = SOME tooManyFactors
        } {market = market, fixings = fixings, legalBook = lb} pf)
        andalso raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = badBumps, factors = SOME []
        } {market = market, fixings = fixings} pf)
        andalso raisesFinanceError (fn () => Risk.fairValueSensitivities {
          cache = NONE, method = Pricing.Analytical, bumps = badThetaBumps, factors = SOME []
        } {market = market, fixings = fixings} pf))
    end

  fun testAuditRegressions () =
    let
      val asOf = ymd (2026, 6, 15)
      val dPast = ymd (2026, 5, 15)
      val d1y = ymd (2027, 6, 15)
      val std = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20261299)
      val market = #market std
      val fixings = #fixings std
      val lb = baseLegalBook asOf

      (* 1. Risk.pricePortfolioCached invalidates when MonteCarlo equityModels changes (GBM -> HestonQe) *)
      val eqCall = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 10.0, strike = 240.0, expiryDate = d1y, settlementDate = d1y
      }
      val pfEq : Instrument.portfolio = {
        id = "PF-EQ-CACHE",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T-AAPL",
          instrument = eqCall,
          ourParty = "US",
          counterparty = "ACME",
          tradeDate = asOf,
          masterAgreementId = NONE,
          csaId = NONE,
          book = NONE
        }]
      }
      val cache1 = Risk.newCache ()
      val mcGbm = Pricing.MonteCarloMethod {
        numPaths = 512, antithetic = true, seed = 0w42,
        timeGrid = NONE, maxStepsPerYear = 8, model = MonteCarlo.defaultModelSpec
      }
      val mcHest = Pricing.MonteCarloMethod {
        numPaths = 512, antithetic = true, seed = 0w42,
        timeGrid = NONE, maxStepsPerYear = 8,
        model = {
          defaultHw1f = #defaultHw1f MonteCarlo.defaultModelSpec,
          currencyHw1f = [],
          equityModels = [("AAPL", MonteCarlo.HestonQe {
            v0 = 0.36, kappa = 1.5, theta = 0.36, xi = 0.30, rhoSpotVar = ~0.50
          })],
          lsmPolynomialDegree = 3
        }
      }
      val pvGbm = Risk.pricePortfolioCached cache1 mcGbm {market = market, fixings = fixings} pfEq
      val pvHest = Risk.pricePortfolioCached cache1 mcHest {market = market, fixings = fixings} pfEq
      val st1 = Risk.cacheStats cache1

      (* 2. Risk.pricePortfolioCached invalidates when CustomContract historical fixing changes *)
      val custFix = Instrument.CustomContract {
        label = "FIXING-PAYOUT",
        productClass = Legal.RatesProduct,
        reportingCcy = Money.usd,
        contract = Contract.When (Contract.AtDate d1y,
          Contract.Scale (Contract.FixingObs {indexId = "USD-SOFR", date = dPast},
            Contract.Scale (Contract.Const 10000.0, Contract.One Money.usd)))
      }
      val pfCust : Instrument.portfolio = {
        id = "PF-CUST-FIX",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T-CUST",
          instrument = custFix,
          ourParty = "US",
          counterparty = "ACME",
          tradeDate = asOf,
          masterAgreementId = NONE,
          csaId = NONE,
          book = NONE
        }]
      }
      val cache2 = Risk.newCache ()
      val fixA = Market.addFixing (Market.emptyFixings, "USD-SOFR", dPast, 0.04)
      val fixB = Market.addFixing (Market.emptyFixings, "USD-SOFR", dPast, 0.08)
      val mcFast = Pricing.MonteCarloMethod {
        numPaths = 64, antithetic = true, seed = 0w7,
        timeGrid = NONE, maxStepsPerYear = 2, model = MonteCarlo.defaultModelSpec
      }
      val pvFixA = Risk.pricePortfolioCached cache2 mcFast {market = market, fixings = fixA} pfCust
      val pvFixB = Risk.pricePortfolioCached cache2 mcFast {market = market, fixings = fixB} pfCust
      val st2 = Risk.cacheStats cache2

      (* 3. dv01Ladder and vegaMatrix handle non-finite label strings ("NaN", "INF") without Unordered *)
      fun mkRateSens (ten : string, v : real) : Risk.sensitivity = {
        tradeId = NONE, nettingSetId = NONE, riskClass = Money.Girr,
        factor = Money.RatePillar {curveId = "USD-SOFR", tenor = ten},
        bucket = "USD", tenor = SOME ten, qualifier = SOME "USD-SOFR",
        measure = Risk.DeltaMeasure, currency = Money.usd, value = v
      }
      fun mkVolSens (exp : string, str : string, v : real) : Risk.sensitivity = {
        tradeId = NONE, nettingSetId = NONE, riskClass = Money.EquityRisk,
        factor = Money.VolFactor {surfaceId = "SPX-VOL", expiry = exp, strikeOrDelta = str},
        bucket = "SPX", tenor = SOME exp, qualifier = SOME ("SPX-VOL:" ^ str),
        measure = Risk.VegaMeasure, currency = Money.usd, value = v
      }
      val weirdRisks = Vector.fromList [
        mkRateSens ("NaN", 1.0), mkRateSens ("INF", 2.0), mkRateSens ("1Y", 3.0), mkRateSens ("5Y", 4.0),
        mkVolSens ("NaN", "NaN", 5.0), mkVolSens ("1Y", "ATM", 6.0), mkVolSens ("6M", "INF", 7.0)
      ]
      val dv01Weird = Risk.dv01Ladder (weirdRisks, "USD-SOFR")
      val vegaWeird = Risk.vegaMatrix (weirdRisks, "SPX-VOL")

      (* 4. Xva rejects custom mc timeGrid starting after asOf *)
      val badXvaCfg : Xva.config = {
        mode = Xva.UnilateralCva,
        mc = {
          numPaths = 64, antithetic = true, seed = 0w1,
          timeGrid = SOME (Vector.fromList [CivilDate.addDays (asOf, 30), d1y]),
          maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
        },
        pfeQuantile1 = 0.95, pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
      }
    in
      check ("Risk.pricePortfolioCached invalidates cache when MC equityModels switches GBM -> HestonQe",
        #tradeMisses st1 = 2 andalso #tradeHits st1 = 0
        andalso #amount (#totalNpv pvHest) > #amount (#totalNpv pvGbm) + 50.0);
      check ("Risk.pricePortfolioCached invalidates cache when CustomContract FixingObs changes",
        #tradeMisses st2 = 2 andalso #tradeHits st2 = 0
        andalso approx (#amount (#totalNpv pvFixB), 2.0 * #amount (#totalNpv pvFixA), 1.0e~6));
      check ("Risk.dv01Ladder and vegaMatrix sort safely on NaN/INF tenor and strike labels",
        Vector.length dv01Weird = 4
        andalso Vector.length (#expiries vegaWeird) = 3
        andalso Vector.length (#strikes vegaWeird) = 3);
      check ("Xva.valuePortfolioXva rejects custom mc timeGrid starting strictly after asOf",
        raisesFinanceError (fn () => Xva.valuePortfolioXva badXvaCfg {
          market = market, fixings = fixings, legalBook = lb
        } pfEq))
    end

  val tests =
    Test.describe "finance/mc_xva_risk"
      [Test.it "xva-fair-value-and-validation" testFairValueAndValidation,
       Test.it "xva-netting-benefit" testNettingBenefit,
       Test.it "xva-csa-collateral-and-mpor" testCsaCollateralAndMpor,
       Test.it "xva-mode-hierarchy-and-signs" testModeHierarchyAndSigns,
       Test.it "xva-analytical-benchmarks" testAnalyticalBenchmarks,
       Test.it "xva-all-instruments-and-wwr" testAllInstrumentsAndWwr,
       Test.it "xva-incremental" testIncrementalXva,
       Test.it "risk-cache-telemetry" testRiskCacheTelemetry,
       Test.it "risk-fair-value-sensitivities-and-ladders" testFairValueSensitivitiesAndLadders,
       Test.it "risk-xva-sensitivities-and-guards" testXvaSensitivitiesAndGuards,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FinanceXvaRiskTestsMain =
  Main (struct val name = "finance/mc_xva_risk" val tests = FinanceXvaRiskTests.tests end)
val () = FinanceXvaRiskTestsMain.main ()
