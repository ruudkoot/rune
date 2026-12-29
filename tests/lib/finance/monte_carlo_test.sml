(* libraries: test/unit random calendar math/float stats/core tensor finance *)
(* Unit tests for Milestone M9 (MonteCarlo) of lib/finance
   (docs/plans/lib/finance.md). *)
structure FinanceMonteCarloTests =
struct
  val check = Expect.that
  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun raisesFinanceError f =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun approx (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun bsPrice (isCall : bool, s : real, k : real, r : real, q : real, vol : real, t : real) : real =
    let
      val srt = vol * Math.sqrt t
      val d1 = (Math.ln (s / k) + (r - q + 0.5 * vol * vol) * t) / srt
      val d2 = d1 - srt
      val dfR = Math.exp (~r * t)
      val dfQ = Math.exp (~q * t)
    in
      if isCall then
        s * dfQ * Dist.cdf stdNormal d1 - k * dfR * Dist.cdf stdNormal d2
      else
        k * dfR * Dist.cdf stdNormal (~d2) - s * dfQ * Dist.cdf stdNormal (~d1)
    end

  fun black76Call (fwd : real, k : real, df : real, vol : real, t : real) : real =
    let
      val srt = vol * Math.sqrt t
      val d1 = (Math.ln (fwd / k) + 0.5 * vol * vol * t) / srt
      val d2 = d1 - srt
    in
      df * (fwd * Dist.cdf stdNormal d1 - k * Dist.cdf stdNormal d2)
    end

  (* Little Heston Trap (Albrecher et al. 2007) + Lewis (2001) damped Fourier call reference. *)
  fun hestonCallRef {s : real, k : real, r : real, q : real, t : real,
                     v0 : real, kappa : real, theta : real, xi : real, rho : real} : real =
    let
      val xLog = Math.ln (s / k) + (r - q) * t
      val xi2 = xi * xi
      fun cfLewis (u : real) : Complex.t =
        let
          (* z = u - 0.5 i *)
          val z = Complex.rect (u, ~0.5)
          val iZ = Complex.mul (Complex.i, z)
          val b = Complex.sub (Complex.fromReal kappa, Complex.scale (rho * xi, iZ))
          val z2PlusIz = Complex.add (Complex.mul (z, z), iZ)
          val disc = Complex.add (Complex.mul (b, b), Complex.scale (xi2, z2PlusIz))
          val d = Complex.sqrt disc
          (* Little Trap ratio g = (b - d) / (b + d) with Re(d) >= 0 so |exp(-d*t)| <= 1 *)
          val dPos = if #re d < 0.0 then Complex.neg d else d
          val bMinusD = Complex.sub (b, dPos)
          val bPlusD = Complex.add (b, dPos)
          val g = Complex.divide (bMinusD, bPlusD)
          val expNegDt = Complex.exp (Complex.scale (~t, dPos))
          val one = Complex.one
          val gExp = Complex.mul (g, expNegDt)
          val logTerm = Complex.ln (Complex.divide (Complex.sub (one, gExp), Complex.sub (one, g)))
          val bigC = Complex.scale (kappa * theta / xi2,
            Complex.sub (Complex.scale (t, bMinusD), Complex.scale (2.0, logTerm)))
          val bigD = Complex.mul (Complex.scale (1.0 / xi2, bMinusD),
            Complex.divide (Complex.sub (one, expNegDt), Complex.sub (one, gExp)))
          val exponent = Complex.add (bigC, Complex.scale (v0, bigD))
        in
          Complex.exp exponent
        end
      fun integrand (u : real) : real =
        let
          val phi = cfLewis u
          val phase = Complex.exp (Complex.rect (0.0, u * xLog))
          val prod = Complex.mul (phase, phi)
        in
          #re prod / (u * u + 0.25)
        end
      (* Composite Simpson integration over [0, 80] with 800 panels. *)
      val uMax = 80.0
      val nPanels = 800
      val h = uMax / Real.fromInt nPanels
      fun simp (j, acc) =
        if j >= nPanels then acc
        else
          let
            val u = Real.fromInt j * h
            val w = if (j mod 2) = 1 then 4.0 else 2.0
          in
            simp (j + 1, acc + w * integrand u)
          end
      val integral = (h / 3.0) * (integrand 0.0 + integrand uMax + simp (1, 0.0))
      val dfR = Math.exp (~r * t)
      val dfQ = Math.exp (~q * t)
    in
      s * dfQ - (Math.sqrt (s * k) * Math.exp (~0.5 * (r + q) * t) / Math.pi) * integral
    end

  fun meanAndSe (vals : real vector, antithetic : bool) : real * real =
    let
      val n = Vector.length vals
      val mean = Vector.foldl op+ 0.0 vals / Real.fromInt n
    in
      if n <= 1 then (mean, 0.0)
      else if antithetic andalso n >= 4 then
        let
          val nPairs = n div 2
          fun pairSum (k, acc) =
            if k >= nPairs then acc
            else pairSum (k + 1, acc + 0.5 * (Vector.sub (vals, 2 * k) + Vector.sub (vals, 2 * k + 1)))
          val pm = pairSum (0, 0.0) / Real.fromInt nPairs
          fun pairSq (k, acc) =
            if k >= nPairs then acc
            else
              let val d = 0.5 * (Vector.sub (vals, 2 * k) + Vector.sub (vals, 2 * k + 1)) - pm
              in pairSq (k + 1, acc + d * d) end
          val vp = pairSq (0, 0.0) / Real.fromInt (nPairs - 1)
        in
          (mean, Math.sqrt (vp / Real.fromInt nPairs))
        end
      else
        let
          val ss = Vector.foldl (fn (v, acc) => let val d = v - mean in acc + d * d end) 0.0 vals
          val s2 = ss / Real.fromInt (n - 1)
        in
          (mean, Math.sqrt (s2 / Real.fromInt n))
        end
    end

  fun mkBasicUsdMarket (asOf : CivilDate.t, r : real, s0 : real, q : real, vol : real) : Market.t =
    let
      val yc = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = asOf,
        continuousRate = r, dayCount = BusinessCalendar.Act365Fixed
      }
      val surf = VolSurface.flatBlack {
        id = "SPX-VOL", asOf = asOf, dayCount = BusinessCalendar.Act365Fixed, vol = vol
      }
      val m0 = Market.empty asOf
      val m1 = Market.withYieldCurve (m0, yc)
      val m2 = Market.withCurrencyDiscountCurve (m1, Money.usd, "USD-SOFR")
      val m3 = Market.withVolSurface (m2, surf)
      val m4 = Market.withEquity (m3, {
        ticker = "SPX", currency = Money.usd, spot = s0, dividendYield = q,
        discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "SPX-VOL"
      })
    in
      m4
    end

  (* ---- Test 1: Time Grid, Defaults, Validation & Bomb Guard ---- *)

  fun testGridValidationAndBombGuard () =
    let
      val d0 = ymd (2026, 1, 1)
      val dBefore = ymd (2025, 6, 1)
      val dMid = ymd (2026, 5, 17)
      val d1 = ymd (2027, 1, 1)
      val dAfter = ymd (2028, 1, 1)
      val g = MonteCarlo.buildTimeGrid {
        asOf = d0,
        horizon = d1,
        requiredDates = Vector.fromList [dAfter, d1, dMid, dBefore, dMid, d0],
        maxStepsPerYear = 4
      }
      val len = Vector.length g
      fun strictlyAsc i =
        if i >= len then true
        else CivilDate.compare (Vector.sub (g, i - 1), Vector.sub (g, i)) = LESS
             andalso strictlyAsc (i + 1)
      fun containsDate target =
        Vector.exists (fn d => d = target) g
      val gSingle = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d0, requiredDates = Vector.fromList [], maxStepsPerYear = 12
      }

      val m = mkBasicUsdMarket (d0, 0.05, 100.0, 0.0, 0.20)
      val deps = Money.idsFromList [Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "SPX"]
      val grid100 = Vector.tabulate (100, fn i => CivilDate.addDays (d0, i))
      val nanVal = 0.0 / 0.0
      val defModel = MonteCarlo.defaultModelSpec
      val defCfg = MonteCarlo.defaultConfig
    in
      check ("defaultModelSpec and defaultConfig match specification",
        MonteCarlo.maxScenarioCells = 25000000
        andalso approx (#meanReversion (#defaultHw1f defModel), 0.05, 1.0e~15)
        andalso approx (#sigma (#defaultHw1f defModel), 0.01, 1.0e~15)
        andalso #lsmPolynomialDegree defModel = 3
        andalso #numPaths defCfg = 4096
        andalso #antithetic defCfg
        andalso #seed defCfg = 0w20260601
        andalso #maxStepsPerYear defCfg = 12);
      check ("buildTimeGrid produces strictly ascending deduplicated grid with required dates",
        len >= 5
        andalso Vector.sub (g, 0) = d0
        andalso Vector.sub (g, len - 1) = d1
        andalso strictlyAsc 1
        andalso containsDate dMid
        andalso not (containsDate dBefore)
        andalso not (containsDate dAfter)
        andalso Vector.length gSingle = 1
        andalso Vector.sub (gSingle, 0) = d0);
      check ("buildTimeGrid rejects invalid horizon and maxStepsPerYear",
        raisesFinanceError (fn () => MonteCarlo.buildTimeGrid {
          asOf = d1, horizon = d0, requiredDates = Vector.fromList [], maxStepsPerYear = 4
        })
        andalso raisesFinanceError (fn () => MonteCarlo.buildTimeGrid {
          asOf = d0, horizon = d1, requiredDates = Vector.fromList [], maxStepsPerYear = 0
        })
        andalso raisesFinanceError (fn () => MonteCarlo.buildTimeGrid {
          asOf = d0, horizon = d1, requiredDates = Vector.fromList [], maxStepsPerYear = 50000
        }));
      check ("maxScenarioCells bomb guard rejects 1M paths x 100 steps immediately",
        raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 1000000, antithetic = true, seed = 0w1,
          timeGrid = NONE, maxStepsPerYear = 12, model = defModel
        } {market = m, dependencies = deps, dates = grid100}));
      check ("priceContract rejects numPaths=100000000 and maxStepsPerYear=50000 bombs",
        raisesFinanceError (fn () => MonteCarlo.priceContract {
          numPaths = 100000000, antithetic = true, seed = 0w1,
          timeGrid = NONE, maxStepsPerYear = 12, model = defModel
        } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd,
           contract = Contract.cashflow (d1, Money.usd, 100.0)})
        andalso raisesFinanceError (fn () => MonteCarlo.priceContract {
          numPaths = 4096, antithetic = true, seed = 0w1,
          timeGrid = NONE, maxStepsPerYear = 50000, model = defModel
        } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd,
           contract = Contract.cashflow (d1, Money.usd, 100.0)}));
      check ("simulate rejects invalid configs, HW1F, Heston, LSM degree, and dates",
        raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 0, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12, model = defModel
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 16, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = 0.0, sigma = 0.01}, currencyHw1f = [],
                   equityModels = [], lsmPolynomialDegree = 3}
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 16, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = 0.05, sigma = ~0.01}, currencyHw1f = [],
                   equityModels = [], lsmPolynomialDegree = 3}
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 16, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.01}, currencyHw1f = [],
                   equityModels = [("SPX", MonteCarlo.HestonQe {
                     v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.3, rhoSpotVar = 1.0
                   })], lsmPolynomialDegree = 3}
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 16, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = nanVal, sigma = 0.01}, currencyHw1f = [],
                   equityModels = [], lsmPolynomialDegree = 3}
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate {
          numPaths = 16, antithetic = true, seed = 0w1, timeGrid = NONE, maxStepsPerYear = 12,
          model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.01}, currencyHw1f = [],
                   equityModels = [], lsmPolynomialDegree = 7}
        } {market = m, dependencies = deps, dates = Vector.fromList [d0, d1]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate defCfg
          {market = m, dependencies = deps, dates = Vector.fromList []})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate defCfg
          {market = m, dependencies = deps, dates = Vector.fromList [dBefore, d0]})
        andalso raisesFinanceError (fn () => MonteCarlo.simulate defCfg
          {market = m, dependencies = deps, dates = Vector.fromList [d1, d0]}))
    end

  (* ---- Test 2: HW1F Exact Martingale & Affine Bond Reconstruction ---- *)

  fun testHw1fMartingaleAndBonds () =
    let
      val d0 = ymd (2026, 1, 1)
      val d6m = ymd (2026, 7, 2)
      val d1y = ymd (2027, 1, 1)
      val d3y = ymd (2029, 1, 1)
      val d5y = ymd (2031, 1, 1)
      val yc = YieldCurve.fromZeroRates {
        id = "USD-SOFR",
        currency = Money.usd,
        asOf = d0,
        dayCount = BusinessCalendar.Act365Fixed,
        compounding = YieldCurve.Continuous,
        interp = YieldCurve.MonotonePchipZero,
        pillars = Vector.fromList [(d6m, 0.042), (d1y, 0.045), (d3y, 0.048), (d5y, 0.051)]
      }
      val m = Market.withCurrencyDiscountCurve (Market.withYieldCurve (Market.empty d0, yc), Money.usd, "USD-SOFR")
      val dates = Vector.fromList [d0, d6m, d1y, d3y, d5y]
      val nPaths = 4096
      val cfg : MonteCarlo.config = {
        numPaths = nPaths,
        antithetic = true,
        seed = 0w20260901,
        timeGrid = SOME dates,
        maxStepsPerYear = 4,
        model = {
          defaultHw1f = {meanReversion = 0.08, sigma = 0.015},
          currencyHw1f = [],
          equityModels = [],
          lsmPolynomialDegree = 3
        }
      }
      val cube = MonteCarlo.simulate cfg {
        market = m,
        dependencies = Money.singleId (Money.YieldCurveId "USD-SOFR"),
        dates = dates
      }

      (* Exact initial curve fit at stepIdx = 0 *)
      val p0_6m = YieldCurve.discount (yc, d6m)
      val p0_1y = YieldCurve.discount (yc, d1y)
      val p0_3y = YieldCurve.discount (yc, d3y)
      val p0_5y = YieldCurve.discount (yc, d5y)
      val b0_6m = MonteCarlo.hw1fBondPrice cube {currency = Money.usd, stepIdx = 0, pathIdx = 0, maturity = d6m}
      val b0_3y = MonteCarlo.hw1fBondPrice cube {currency = Money.usd, stepIdx = 0, pathIdx = 17, maturity = d3y}
      val b0_5y = MonteCarlo.hw1fBondPrice cube {currency = Money.usd, stepIdx = 0, pathIdx = 123, maturity = d5y}
      val bSame = MonteCarlo.hw1fBondPrice cube {currency = Money.usd, stepIdx = 2, pathIdx = 5, maturity = d1y}

      (* Exact martingale E[1 / M(T)] = P(0, T) at T = 1Y and T = 5Y *)
      val invM1y = Vector.tabulate (nPaths, fn p =>
        1.0 / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = 2, pathIdx = p})
      val (mean1y, se1y) = meanAndSe (invM1y, true)
      val invM5y = Vector.tabulate (nPaths, fn p =>
        1.0 / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = 4, pathIdx = p})
      val (mean5y, se5y) = meanAndSe (invM5y, true)

      (* Exact affine bond martingale E[P(1Y, 5Y) / M(1Y)] = P(0, 5Y) *)
      val discBond1y5y = Vector.tabulate (nPaths, fn p =>
        MonteCarlo.hw1fBondPrice cube {currency = Money.usd, stepIdx = 2, pathIdx = p, maturity = d5y}
        / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = 2, pathIdx = p})
      val (meanB15, seB15) = meanAndSe (discBond1y5y, true)

      (* Deterministic sigma = 0 check *)
      val cfgDet : MonteCarlo.config = {
        numPaths = 16, antithetic = true, seed = 0w42, timeGrid = SOME dates, maxStepsPerYear = 4,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
      }
      val cubeDet = MonteCarlo.simulate cfgDet {
        market = m, dependencies = Money.singleId (Money.YieldCurveId "USD-SOFR"), dates = dates
      }
      val detInvM5y = 1.0 / MonteCarlo.numeraireAt cubeDet {currency = Money.usd, stepIdx = 4, pathIdx = 3}
      val detFwdBond = MonteCarlo.hw1fBondPrice cubeDet {currency = Money.usd, stepIdx = 2, pathIdx = 3, maturity = d5y}
    in
      check ("cubeDates and cubePaths match configuration",
        Vector.length (MonteCarlo.cubeDates cube) = 5 andalso MonteCarlo.cubePaths cube = nPaths);
      check ("hw1fBondPrice at step 0 matches YieldCurve.discount to < 1e-14",
        approx (b0_6m, p0_6m, 1.0e~14)
        andalso approx (b0_3y, p0_3y, 1.0e~14)
        andalso approx (b0_5y, p0_5y, 1.0e~14)
        andalso approx (bSame, 1.0, 1.0e~15));
      check ("E[1 / M_USD(1Y)] matches P(0, 1Y) within 3*SE",
        Real.abs (mean1y - p0_1y) <= 3.0 * se1y + 1.0e~5);
      check ("E[1 / M_USD(5Y)] matches P(0, 5Y) within 3*SE",
        Real.abs (mean5y - p0_5y) <= 3.0 * se5y + 1.0e~5);
      check ("E[P_USD(1Y, 5Y) / M_USD(1Y)] matches P(0, 5Y) within 3*SE",
        Real.abs (meanB15 - p0_5y) <= 3.0 * seB15 + 1.0e~5);
      check ("zero-vol HW1F matches deterministic discount and forward bond to < 1e-14",
        approx (detInvM5y, p0_5y, 1.0e~14)
        andalso approx (detFwdBond, p0_5y / p0_1y, 1.0e~14))
    end

  (* ---- Test 3: Multi-Currency FX CIP Martingale & Triangular Consistency ---- *)

  fun testFxCipAndCross () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val ycUsd = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = d0, continuousRate = 0.05, dayCount = BusinessCalendar.Act365Fixed
      }
      val ycEur = YieldCurve.flat {
        id = "EUR-ESTR", currency = Money.eur, asOf = d0, continuousRate = 0.025, dayCount = BusinessCalendar.Act365Fixed
      }
      val ycJpy = YieldCurve.flat {
        id = "JPY-TONA", currency = Money.jpy, asOf = d0, continuousRate = 0.005, dayCount = BusinessCalendar.Act365Fixed
      }
      val vEurUsd = VolSurface.flatBlack {
        id = "EURUSD-VOL", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = 0.10
      }
      val vUsdJpy = VolSurface.flatBlack {
        id = "USDJPY-VOL", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = 0.12
      }
      val factors = Vector.fromList ["IR:USD", "IR:EUR", "IR:JPY", "FX:EUR/USD", "FX:USD/JPY"]
      val corrMat = Tensor.fromList TensorDtype.f64 ([5, 5], [
        1.0,  0.40, 0.20, ~0.25,  0.30,
        0.40, 1.0,  0.15,  0.35,  0.10,
        0.20, 0.15, 1.0,   0.05, ~0.30,
        ~0.25, 0.35, 0.05, 1.0,  ~0.40,
        0.30, 0.10, ~0.30, ~0.40, 1.0
      ])
      val cm = Market.correlationFromMatrix (factors, corrMat)
      val m =
        Market.withCorrelations (
          Market.withVolSurface (
            Market.withVolSurface (
              Market.withFxSpot (
                Market.withFxSpot (
                  Market.withCurrencyDiscountCurve (
                    Market.withCurrencyDiscountCurve (
                      Market.withCurrencyDiscountCurve (
                        Market.withYieldCurve (
                          Market.withYieldCurve (
                            Market.withYieldCurve (Market.empty d0, ycUsd),
                            ycEur),
                          ycJpy),
                        Money.usd, "USD-SOFR"),
                      Money.eur, "EUR-ESTR"),
                    Money.jpy, "JPY-TONA"),
                  Money.eur, Money.usd, 1.10),
                Money.usd, Money.jpy, 150.0),
              vEurUsd),
            vUsdJpy),
          cm)

      val dates = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 12
      }
      val lastStep = Vector.length dates - 1
      val nPaths = 4096
      val cfg : MonteCarlo.config = {
        numPaths = nPaths, antithetic = true, seed = 0w20260902,
        timeGrid = SOME dates, maxStepsPerYear = 12,
        model = MonteCarlo.defaultModelSpec
      }
      val deps = Money.idsFromList [
        Money.YieldCurveId "USD-SOFR",
        Money.YieldCurveId "EUR-ESTR",
        Money.YieldCurveId "JPY-TONA",
        Money.FxSpotId (Money.eur, Money.usd),
        Money.FxSpotId (Money.usd, Money.jpy),
        Money.VolSurfaceId "EURUSD-VOL",
        Money.VolSurfaceId "USDJPY-VOL"
      ]
      val cube = MonteCarlo.simulate cfg {market = m, dependencies = deps, dates = dates}

      (* CIP check 1: E[X_{EUR/USD}(T) / M_USD(T)] = X_{EUR/USD}(0) * P_EUR(0, T) *)
      val cipEur = Vector.tabulate (nPaths, fn p =>
        MonteCarlo.fxSpotAt cube {base = Money.eur, quote = Money.usd, stepIdx = lastStep, pathIdx = p}
        / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = lastStep, pathIdx = p})
      val (meanEur, seEur) = meanAndSe (cipEur, true)
      val exactEur = 1.10 * YieldCurve.discount (ycEur, d1y)

      (* CIP check 2: E[X_{JPY/USD}(T) / M_USD(T)] = (1/150) * P_JPY(0, T) *)
      val cipJpy = Vector.tabulate (nPaths, fn p =>
        MonteCarlo.fxSpotAt cube {base = Money.jpy, quote = Money.usd, stepIdx = lastStep, pathIdx = p}
        / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = lastStep, pathIdx = p})
      val (meanJpy, seJpy) = meanAndSe (cipJpy, true)
      val exactJpy = (1.0 / 150.0) * YieldCurve.discount (ycJpy, d1y)

      (* Triangular FX consistency *)
      val eurJpy = MonteCarlo.fxSpotAt cube {base = Money.eur, quote = Money.jpy, stepIdx = lastStep, pathIdx = 7}
      val eurUsd = MonteCarlo.fxSpotAt cube {base = Money.eur, quote = Money.usd, stepIdx = lastStep, pathIdx = 7}
      val usdJpy = MonteCarlo.fxSpotAt cube {base = Money.usd, quote = Money.jpy, stepIdx = lastStep, pathIdx = 7}
      val selfFx = MonteCarlo.fxSpotAt cube {base = Money.eur, quote = Money.eur, stepIdx = lastStep, pathIdx = 7}

      (* FX Forward contract pricing check in USD *)
      val kFwd = 1.12
      val fxFwdContract =
        Contract.And (
          Contract.When (Contract.AtDate d1y, Contract.One Money.eur),
          Contract.Give (Contract.When (Contract.AtDate d1y, Contract.Scale (Contract.Const kFwd, Contract.One Money.usd))))
      val estFwd = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = fxFwdContract
      }
      val exactFwd = 1.10 * YieldCurve.discount (ycEur, d1y) - kFwd * YieldCurve.discount (ycUsd, d1y)
    in
      check ("FX CIP martingale E[X_{EUR/USD}(T)/M_USD(T)] matches X0 * P_EUR(0,T) within 3*SE",
        Real.abs (meanEur - exactEur) <= 3.0 * seEur + 1.0e~5);
      check ("FX CIP martingale E[X_{JPY/USD}(T)/M_USD(T)] matches X0 * P_JPY(0,T) within 3*SE",
        Real.abs (meanJpy - exactJpy) <= 3.0 * seJpy + 1.0e~6);
      check ("triangular FX cross rate and identity hold to < 1e-12",
        approx (eurJpy, eurUsd * usdJpy, 1.0e~12)
        andalso approx (selfFx, 1.0, 1.0e~15));
      check ("FX forward contract matches analytical CIP PV within 3*SE",
        Real.abs (#amount (#mean estFwd) - exactFwd) <= 3.0 * #stdError estFwd + 1.0e~5)
    end

  (* ---- Test 4: Equity GBM Black-Scholes, Antithetic Variance Reduction & Discrete Dividends ---- *)

  fun testEquityGbmAntitheticAndDivs () =
    let
      val d0 = ymd (2026, 1, 1)
      val d6m = ymd (2026, 7, 2)
      val d1y = ymd (2027, 1, 1)
      val r = 0.05
      val q = 0.02
      val s0 = 100.0
      val k = 100.0
      val vol = 0.20
      val m = mkBasicUsdMarket (d0, r, s0, q, vol)
      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = k
      }
      val putC = Contract.europeanPut {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = k
      }
      val bsModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val cfgAnti : MonteCarlo.config = {
        numPaths = 4096, antithetic = true, seed = 0w20260903,
        timeGrid = NONE, maxStepsPerYear = 4, model = bsModel
      }
      val cfgNoAnti : MonteCarlo.config = {
        numPaths = 4096, antithetic = false, seed = 0w20260903,
        timeGrid = NONE, maxStepsPerYear = 4, model = bsModel
      }
      val estAnti = MonteCarlo.priceContract cfgAnti {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val estNoAnti = MonteCarlo.priceContract cfgNoAnti {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val estPut = MonteCarlo.priceContract cfgAnti {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = putC
      }
      val exactCall = bsPrice (true, s0, k, r, q, vol, 1.0)
      val exactPut = bsPrice (false, s0, k, r, q, vol, 1.0)

      (* Odd path count with antithetic = true *)
      val estOdd = MonteCarlo.priceContract {
        numPaths = 101, antithetic = true, seed = 0w77,
        timeGrid = NONE, maxStepsPerYear = 4, model = bsModel
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC}

      (* Discrete cash dividend forward martingale test *)
      val mDiv = Market.withEquity (m, {
        ticker = "SPX", currency = Money.usd, spot = s0, dividendYield = 0.0,
        discreteDividends = [{exDate = d6m, cashAmount = 3.5}],
        discountCurveId = "USD-SOFR", volSurfaceId = "SPX-VOL"
      })
      val spotPayoff = Contract.When (Contract.AtDate d1y,
        Contract.Scale (Contract.EquitySpotObs "SPX", Contract.One Money.usd))
      val estDivFwd = MonteCarlo.priceContract cfgAnti {
        market = mDiv, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = spotPayoff
      }
      val exactDivPv = YieldCurve.discount (Market.yieldCurve (mDiv, "USD-SOFR"), d1y)
                       * Market.equityForward (mDiv, "SPX", d1y)
    in
      check ("GBM European call matches analytical Black-Scholes within 3*SE",
        Real.abs (#amount (#mean estAnti) - exactCall) <= 3.0 * #stdError estAnti
        andalso #effectivePaths estAnti = 4096
        andalso #ci95Lo estAnti < #amount (#mean estAnti)
        andalso #amount (#mean estAnti) < #ci95Hi estAnti);
      check ("GBM European put matches analytical Black-Scholes within 3*SE",
        Real.abs (#amount (#mean estPut) - exactPut) <= 3.0 * #stdError estPut);
      check ("antithetic variates reduce standard error substantially",
        #stdError estAnti < 0.75 * #stdError estNoAnti);
      check ("odd path count with antithetic=true returns finite estimate",
        Real.isFinite (#amount (#mean estOdd))
        andalso Real.isFinite (#stdError estOdd)
        andalso #effectivePaths estOdd = 101);
      check ("discrete cash dividend equity forward PV matches Market.equityForward within 3*SE",
        Real.abs (#amount (#mean estDivFwd) - exactDivPv) <= 3.0 * #stdError estDivFwd + 1.0e~4)
    end

  (* ---- Test 5: Quanto Equity Option Analytical Parity ---- *)

  fun testQuantoEquity () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val rUsd = 0.05
      val rEur = 0.02
      val s0 = 100.0
      val k = 100.0
      val qEq = 0.03
      val sigEq = 0.22
      val sigFx = 0.15
      val rhoEqFx = ~0.60
      val fx0 = 1.10

      val ycUsd = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = d0, continuousRate = rUsd, dayCount = BusinessCalendar.Act365Fixed
      }
      val ycEur = YieldCurve.flat {
        id = "EUR-ESTR", currency = Money.eur, asOf = d0, continuousRate = rEur, dayCount = BusinessCalendar.Act365Fixed
      }
      val vEq = VolSurface.flatBlack {
        id = "SX5E-VOL", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = sigEq
      }
      val vFx = VolSurface.flatBlack {
        id = "EURUSD-VOL", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = sigFx
      }
      val cm = Market.correlationFromMatrix (
        Vector.fromList ["EQ:SX5E", "FX:EUR/USD"],
        Tensor.fromList TensorDtype.f64 ([2, 2], [
          1.0, rhoEqFx,
          rhoEqFx, 1.0
        ]))
      val m =
        Market.withCorrelations (
          Market.withEquity (
            Market.withVolSurface (
              Market.withVolSurface (
                Market.withFxSpot (
                  Market.withCurrencyDiscountCurve (
                    Market.withCurrencyDiscountCurve (
                      Market.withYieldCurve (
                        Market.withYieldCurve (Market.empty d0, ycUsd),
                        ycEur),
                      Money.usd, "USD-SOFR"),
                    Money.eur, "EUR-ESTR"),
                  Money.eur, Money.usd, fx0),
                vEq),
              vFx),
            {ticker = "SX5E", currency = Money.eur, spot = s0, dividendYield = qEq,
             discreteDividends = [], discountCurveId = "EUR-ESTR", volSurfaceId = "SX5E-VOL"}),
          cm)

      val detHwModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3
      }
      val cfg : MonteCarlo.config = {
        numPaths = 8192, antithetic = true, seed = 0w20260904,
        timeGrid = NONE, maxStepsPerYear = 12, model = detHwModel
      }

      (* Case 1: True Quanto call (EUR equity SX5E payoff paid directly in USD) *)
      val quantoCall = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SX5E", strike = k
      }
      val estQuanto = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = quantoCall
      }
      val fwdQuanto = s0 * Math.exp ((rEur - qEq - rhoEqFx * sigEq * sigFx) * 1.0)
      val exactQuanto = black76Call (fwdQuanto, k, Math.exp (~rUsd * 1.0), sigEq, 1.0)
      val wrongZeroRho = black76Call (s0 * Math.exp ((rEur - qEq) * 1.0), k, Math.exp (~rUsd * 1.0), sigEq, 1.0)

      (* Case 2: Standard EUR call reported in USD (FX conversion cancels quanto drift!) *)
      val eurCall = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.eur,
        notional = 1.0, underlying = Contract.EquitySpotObs "SX5E", strike = k
      }
      val estEurInUsd = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = eurCall
      }
      val exactEurInUsd = fx0 * bsPrice (true, s0, k, rEur, qEq, sigEq, 1.0)
    in
      check ("quanto call matches analytical quanto Black-Scholes within 3*SE",
        Real.abs (#amount (#mean estQuanto) - exactQuanto) <= 3.0 * #stdError estQuanto);
      check ("quanto call significantly differs from unadjusted zero-rho price",
        Real.abs (#amount (#mean estQuanto) - wrongZeroRho) > 4.0 * #stdError estQuanto);
      check ("EUR-settled equity call reported in USD matches X0 * BS_EUR within 3*SE",
        Real.abs (#amount (#mean estEurInUsd) - exactEurInUsd) <= 3.0 * #stdError estEurInUsd)
    end

  (* ---- Test 6: Andersen (2008) QE-M Heston Simulation & Analytical Parity ---- *)

  fun testHestonQe () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val r = 0.05
      val q = 0.0
      val s0 = 100.0
      val k = 100.0
      (* Feller condition violated: 2*kappa*theta = 0.16 < xi^2 = 0.25 -> exercises BOTH QE branches! *)
      val v0 = 0.04
      val kappa = 2.0
      val theta = 0.04
      val xi = 0.50
      val rho = ~0.70

      val m = mkBasicUsdMarket (d0, r, s0, q, 0.20)
      val hestModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [],
        equityModels = [("SPX", MonteCarlo.HestonQe {
          v0 = v0, kappa = kappa, theta = theta, xi = xi, rhoSpotVar = rho
        })],
        lsmPolynomialDegree = 3
      }
      val dates = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 24
      }
      val lastStep = Vector.length dates - 1
      val nPaths = 8192
      val cfg : MonteCarlo.config = {
        numPaths = nPaths, antithetic = true, seed = 0w20260905,
        timeGrid = SOME dates, maxStepsPerYear = 24, model = hestModel
      }
      val cube = MonteCarlo.simulate cfg {
        market = m,
        dependencies = Money.idsFromList [Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "SPX"],
        dates = dates
      }

      (* Check all simulated spots are strictly positive and finite. *)
      fun allPos (step, p) =
        if step >= Vector.length dates then true
        else if p >= nPaths then allPos (step + 1, 0)
        else
          let val sp = MonteCarlo.equitySpotAt cube {ticker = "SPX", stepIdx = step, pathIdx = p}
          in Real.isFinite sp andalso sp > 0.0 andalso allPos (step, p + 1) end

      (* Check martingale forward E[S(T) / M(T)] = S(0) * exp(-q*T) *)
      val discSpots = Vector.tabulate (nPaths, fn p =>
        MonteCarlo.equitySpotAt cube {ticker = "SPX", stepIdx = lastStep, pathIdx = p}
        / MonteCarlo.numeraireAt cube {currency = Money.usd, stepIdx = lastStep, pathIdx = p})
      val (meanFwd, seFwd) = meanAndSe (discSpots, true)

      (* Check European call price vs Little-Trap Heston analytical reference *)
      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = k
      }
      val estHest = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val exactHest = hestonCallRef {
        s = s0, k = k, r = r, q = q, t = 1.0,
        v0 = v0, kappa = kappa, theta = theta, xi = xi, rho = rho
      }
    in
      check ("HestonQe produces finite strictly positive spots everywhere",
        allPos (0, 0));
      check ("HestonQe martingale E[S(T)/M(T)] matches S0 within 3*SE",
        Real.abs (meanFwd - s0) <= 3.0 * seFwd + 0.05);
      check ("HestonQe European call matches Little-Trap Heston reference within 3*SE",
        Real.abs (#amount (#mean estHest) - exactHest) <= 3.0 * #stdError estHest + 0.05)
    end

  (* ---- Test 7: Dupire Local Volatility (Flat & Skewed SVI) ---- *)

  fun testDupireLocalVol () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val mFlat = mkBasicUsdMarket (d0, 0.04, 100.0, 0.01, 0.22)
      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 100.0
      }
      val cfgGbm : MonteCarlo.config = {
        numPaths = 1024, antithetic = true, seed = 0w20260906,
        timeGrid = NONE, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [("SPX", MonteCarlo.LognormalGbm)],
                 lsmPolynomialDegree = 3}
      }
      val cfgLocFlat : MonteCarlo.config = {
        numPaths = 1024, antithetic = true, seed = 0w20260906,
        timeGrid = NONE, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [("SPX", MonteCarlo.DupireLocalVol)],
                 lsmPolynomialDegree = 3}
      }
      val estGbm = MonteCarlo.priceContract cfgGbm {
        market = mFlat, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val estLocFlat = MonteCarlo.priceContract cfgLocFlat {
        market = mFlat, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }

      (* Skewed SVI surface *)
      val (sviSurf, _) = SyntheticMarket.genEquitySviSurface {
        id = "SPX-VOL", asOf = d0, spot = 100.0, rate = 0.04, divYield = 0.01,
        atmVol1Y = 0.20, skew = ~0.22
      } (Random.fromSeed 0w99)
      val mSvi = Market.withVolSurface (mFlat, sviSurf)
      val estLocSvi = MonteCarlo.priceContract {
        numPaths = 2048, antithetic = true, seed = 0w20260907,
        timeGrid = NONE, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [("SPX", MonteCarlo.DupireLocalVol)],
                 lsmPolynomialDegree = 3}
      } {market = mSvi, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC}
      val fwdPayoff = Contract.When (Contract.AtDate d1y,
        Contract.Scale (Contract.EquitySpotObs "SPX", Contract.One Money.usd))
      val estSviFwd = MonteCarlo.priceContract {
        numPaths = 2048, antithetic = true, seed = 0w20260907,
        timeGrid = NONE, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [("SPX", MonteCarlo.DupireLocalVol)],
                 lsmPolynomialDegree = 3}
      } {market = mSvi, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = fwdPayoff}
      val exactSviFwdPv = 100.0 * Math.exp (~0.01 * 1.0)
    in
      check ("DupireLocalVol on flat surface matches LognormalGbm to < 1e-11",
        approx (#amount (#mean estLocFlat), #amount (#mean estGbm), 1.0e~11));
      check ("DupireLocalVol on skewed SVI surface returns finite positive option price and preserves forward",
        Real.isFinite (#amount (#mean estLocSvi))
        andalso #amount (#mean estLocSvi) > 5.0
        andalso Real.abs (#amount (#mean estSviFwd) - exactSviFwdPv) <= 3.0 * #stdError estSviFwd + 0.05)
    end

  (* ---- Test 8: Cox Credit Defaults, Survival Curves, Correlation & Historical Defaults ---- *)

  fun testCoxCredit () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val d3y = ymd (2029, 1, 1)
      val d5y = ymd (2031, 1, 1)
      val ycUsd = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = d0, continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed
      }
      val ccA = CreditCurve.fromPiecewiseHazard {
        entityId = "ENTITY-A", currency = Money.usd, asOf = d0, recoveryRate = 0.40,
        dayCount = BusinessCalendar.Act365Fixed,
        knots = Vector.fromList [(d1y, 0.05), (d5y, 0.10)]
      }
      val ccB = CreditCurve.flat {
        entityId = "ENTITY-B", currency = Money.usd, asOf = d0,
        hazardRate = 0.08, recoveryRate = 0.40, dayCount = BusinessCalendar.Act365Fixed
      }
      val cm = Market.correlationFromMatrix (
        Vector.fromList ["CR:ENTITY-A", "CR:ENTITY-B"],
        Tensor.fromList TensorDtype.f64 ([2, 2], [
          1.0, 0.75,
          0.75, 1.0
        ]))
      val m =
        Market.withCorrelations (
          Market.withCreditCurve (
            Market.withCreditCurve (
              Market.withCurrencyDiscountCurve (
                Market.withYieldCurve (Market.empty d0, ycUsd),
                Money.usd, "USD-SOFR"),
              ccA),
            ccB),
          cm)
      val dates = Vector.fromList [d0, d1y, d3y, d5y]
      val nPaths = 8192
      val cfg : MonteCarlo.config = {
        numPaths = nPaths, antithetic = true, seed = 0w20260908,
        timeGrid = SOME dates, maxStepsPerYear = 4,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
      }
      val cube = MonteCarlo.simulate cfg {
        market = m,
        dependencies = Money.idsFromList [
          Money.YieldCurveId "USD-SOFR",
          Money.CreditCurveId "ENTITY-A",
          Money.CreditCurveId "ENTITY-B"
        ],
        dates = dates
      }

      (* Empirical survival fraction of ENTITY-A at 1Y and 5Y *)
      val surv1y = Vector.tabulate (nPaths, fn p =>
        if MonteCarlo.defaultedByAt cube {entityId = "ENTITY-A", stepIdx = 1, pathIdx = p} then 0.0 else 1.0)
      val surv5y = Vector.tabulate (nPaths, fn p =>
        if MonteCarlo.defaultedByAt cube {entityId = "ENTITY-A", stepIdx = 3, pathIdx = p} then 0.0 else 1.0)
      val (m1y, se1y) = meanAndSe (surv1y, true)
      val (m5y, se5y) = meanAndSe (surv5y, true)
      val exactS1y = CreditCurve.survival (ccA, d1y)
      val exactS5y = CreditCurve.survival (ccA, d5y)

      (* Positive empirical correlation between ENTITY-A and ENTITY-B defaults at 5Y *)
      val defA = Vector.tabulate (nPaths, fn p =>
        if MonteCarlo.defaultedByAt cube {entityId = "ENTITY-A", stepIdx = 3, pathIdx = p} then 1.0 else 0.0)
      val defB = Vector.tabulate (nPaths, fn p =>
        if MonteCarlo.defaultedByAt cube {entityId = "ENTITY-B", stepIdx = 3, pathIdx = p} then 1.0 else 0.0)
      val empCorr = Stats.corPearson (defA, defB)

      (* Digital default contract pricing via DefaultedBy *)
      val digDef = Contract.When (Contract.AtDate d5y,
        Contract.Cond (Contract.DefaultedBy {entityId = "ENTITY-A", byDate = d5y},
          Contract.One Money.usd, Contract.Zero))
      val estDig = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = digDef
      }
      val exactDig = YieldCurve.discount (ycUsd, d5y) * CreditCurve.defaultProb (ccA, d5y)

      (* Pre-existing default in fixings *)
      val fxDef = Market.recordDefault (Market.emptyFixings, "ENTITY-A",
        {defaultDate = ymd (2025, 11, 1), realizedRecovery = 0.4})
      val survContract = Contract.When (Contract.AtDate d1y,
        Contract.Scale (Contract.SurvivalObs "ENTITY-A", Contract.One Money.usd))
      val estHistDef = MonteCarlo.priceContract {
        numPaths = 64, antithetic = true, seed = 0w1, timeGrid = SOME dates, maxStepsPerYear = 4,
        model = #model cfg
      } {market = m, fixings = fxDef, reportingCurrency = Money.usd, contract = survContract}
    in
      check ("empirical survival matches piecewise CreditCurve.survival at 1Y and 5Y within 3*SE",
        Real.abs (m1y - exactS1y) <= 3.0 * se1y + 1.0e~4
        andalso Real.abs (m5y - exactS5y) <= 3.0 * se5y + 1.0e~4);
      check ("correlated credit entities exhibit strong positive default correlation",
        empCorr > 0.35);
      check ("DefaultedBy contract matches discounted default probability within 3*SE",
        Real.abs (#amount (#mean estDig) - exactDig) <= 3.0 * #stdError estDig + 1.0e~4);
      check ("historical default in fixings zeroes SurvivalObs payoff",
        approx (#amount (#mean estHistDef), 0.0, 1.0e~15))
    end

  (* ---- Test 9: Counter-Based CRN Invariance ---- *)

  fun testCrnInvariance () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val m0 = mkBasicUsdMarket (d0, 0.05, 100.0, 0.01, 0.20)
      val surfA = VolSurface.flatBlack {
        id = "AAA-VOL", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = 0.30
      }
      val ycEur = YieldCurve.flat {
        id = "EUR-ESTR", currency = Money.eur, asOf = d0, continuousRate = 0.02, dayCount = BusinessCalendar.Act365Fixed
      }
      val ccUnrel = CreditCurve.flat {
        entityId = "UNREL", currency = Money.usd, asOf = d0,
        hazardRate = 0.03, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed
      }
      val m =
        Market.withCreditCurve (
          Market.withFxSpot (
            Market.withCurrencyDiscountCurve (
              Market.withYieldCurve (
                Market.withEquity (
                  Market.withVolSurface (m0, surfA),
                  {ticker = "AAA", currency = Money.usd, spot = 50.0, dividendYield = 0.0,
                   discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "AAA-VOL"}),
                ycEur),
              Money.eur, "EUR-ESTR"),
            Money.eur, Money.usd, 1.08),
          ccUnrel)

      val dates = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 4
      }
      val cfg : MonteCarlo.config = {
        numPaths = 256, antithetic = true, seed = 0w987654321,
        timeGrid = SOME dates, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      }
      val depsSmall = Money.idsFromList [Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "SPX"]
      (* Add unrelated equity "AAA" (alphabetically BEFORE "SPX"!), EUR curve, and UNREL credit *)
      val depsBig = Money.idsFromList [
        Money.YieldCurveId "USD-SOFR",
        Money.YieldCurveId "EUR-ESTR",
        Money.EquitySpotId "AAA",
        Money.EquitySpotId "SPX",
        Money.CreditCurveId "UNREL"
      ]
      val cubeSmall = MonteCarlo.simulate cfg {market = m, dependencies = depsSmall, dates = dates}
      val cubeBig = MonteCarlo.simulate cfg {market = m, dependencies = depsBig, dates = dates}

      fun bitExactCube (k, p) =
        if k >= Vector.length dates then true
        else if p >= 256 then bitExactCube (k + 1, 0)
        else
          let
            val s1 = MonteCarlo.equitySpotAt cubeSmall {ticker = "SPX", stepIdx = k, pathIdx = p}
            val s2 = MonteCarlo.equitySpotAt cubeBig {ticker = "SPX", stepIdx = k, pathIdx = p}
            val m1 = MonteCarlo.numeraireAt cubeSmall {currency = Money.usd, stepIdx = k, pathIdx = p}
            val m2 = MonteCarlo.numeraireAt cubeBig {currency = Money.usd, stepIdx = k, pathIdx = p}
          in
            Real.== (s1, s2) andalso Real.== (m1, m2) andalso bitExactCube (k, p + 1)
          end

      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 100.0
      }
      val est1 = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val est2 = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      val estDiffSeed = MonteCarlo.priceContract {
        numPaths = 256, antithetic = true, seed = 0w123456789,
        timeGrid = SOME dates, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC}
    in
      check ("adding unrelated dependencies leaves existing factor draws bit-for-bit identical",
        bitExactCube (0, 0));
      check ("identical seed yields bit-exact mc_estimate; distinct seed differs",
        Real.== (#amount (#mean est1), #amount (#mean est2))
        andalso Real.== (#stdError est1, #stdError est2)
        andalso Real.== (#ci95Lo est1, #ci95Lo est2)
        andalso Real.== (#ci95Hi est1, #ci95Hi est2)
        andalso not (Real.== (#amount (#mean est1), #amount (#mean estDiffSeed))))
    end

  (* ---- Test 10: Longstaff-Schwartz LSM Bermudan Put & Exotics ---- *)

  fun testLsmBermudanAndExotics () =
    let
      (* Classic Longstaff & Schwartz (2001) Table 1 benchmark:
         S0 = 36, K = 40, r = 0.06, q = 0, sigma = 0.20, T = 1.0.
         European Put = 3.8443; American Put ~ 4.478; 12-step Bermudan Put ~ 4.44-4.47. *)
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val m = mkBasicUsdMarket (d0, 0.06, 36.0, 0.0, 0.20)
      val grid = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 12
      }
      val exDates = Vector.tabulate (Vector.length grid - 1, fn i => Vector.sub (grid, i + 1))
      val putInner = Contract.Scale (
        Contract.MaxObs (Contract.SubObs (Contract.Const 40.0, Contract.EquitySpotObs "SPX"), Contract.Const 0.0),
        Contract.One Money.usd)
      val bermPut = Contract.Anytime {
        window = DateRange.closed (d0, d1y),
        exerciseDates = exDates,
        inner = putInner
      }
      val euroPut = Contract.europeanPut {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 40.0
      }
      val cfg : MonteCarlo.config = {
        numPaths = 8192, antithetic = true, seed = 0w20260910,
        timeGrid = SOME grid, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3}
      }
      val estBerm = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = bermPut
      }
      val estEuro = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = euroPut
      }
      val vBerm = #amount (#mean estBerm)
      val vEuro = #amount (#mean estEuro)
      val exactEuro = bsPrice (false, 36.0, 40.0, 0.06, 0.0, 0.20, 1.0)

      (* Knock-out up-and-out call via Until <= vanilla European call *)
      val euroCall = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 36.0
      }
      val koCall = Contract.Until (
        Contract.GeObs (Contract.EquitySpotObs "SPX", Contract.Const 44.0),
        euroCall)
      val estVanillaCall = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = euroCall
      }
      val estKoCall = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = koCall
      }

      (* Arithmetic Asian call via RunningAvgObs <= vanilla European call *)
      val asianCall = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0,
        underlying = Contract.RunningAvgObs {underlying = Contract.EquitySpotObs "SPX", dates = exDates},
        strike = 36.0
      }
      val estAsian = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = asianCall
      }
    in
      check ("Bermudan put via LSM exceeds European put and matches Longstaff-Schwartz reference",
        Real.abs (vEuro - exactEuro) <= 3.0 * #stdError estEuro
        andalso vBerm >= vEuro - 2.0 * #stdError estBerm
        andalso vBerm > vEuro + 0.35
        andalso vBerm >= 4.30 andalso vBerm <= 4.58);
      check ("Until knock-out barrier call is strictly below vanilla call and positive",
        #amount (#mean estKoCall) > 0.0
        andalso #amount (#mean estKoCall) < #amount (#mean estVanillaCall));
      check ("RunningAvgObs Asian call is positive and below vanilla European call",
        #amount (#mean estAsian) > 0.0
        andalso #amount (#mean estAsian) < #amount (#mean estVanillaCall))
    end

  (* ---- Test 11: exposurePathsContract Clean MtM Matrix ---- *)

  fun testExposurePathsContract () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1y = ymd (2027, 1, 1)
      val m = mkBasicUsdMarket (d0, 0.05, 100.0, 0.01, 0.22)
      val dates = MonteCarlo.buildTimeGrid {
        asOf = d0, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 4
      }
      val nSteps = Vector.length dates
      val nPaths = 1024
      val cfg : MonteCarlo.config = {
        numPaths = nPaths, antithetic = true, seed = 0w20260911,
        timeGrid = SOME dates, maxStepsPerYear = 4,
        model = MonteCarlo.defaultModelSpec
      }
      val deps = Money.idsFromList [Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "SPX"]
      val cube = MonteCarlo.simulate cfg {market = m, dependencies = deps, dates = dates}
      val callC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 100.0
      }
      val expMat = MonteCarlo.exposurePathsContract {
        cube = cube, market = m, fixings = Market.emptyFixings,
        reportingCurrency = Money.usd, lsmDegree = 3
      } callC
      val est = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = callC
      }
      fun allFiniteAndSized () =
        Vector.length expMat = nSteps
        andalso Vector.all (fn row =>
          Vector.length row = nPaths andalso Vector.all Real.isFinite row) expMat

      val row0 = Vector.sub (expMat, 0)
      val rowMid = Vector.sub (expMat, nSteps div 2)
      val rowLast = Vector.sub (expMat, nSteps - 1)
      val spotsMid = Vector.tabulate (nPaths, fn p =>
        MonteCarlo.equitySpotAt cube {ticker = "SPX", stepIdx = nSteps div 2, pathIdx = p})
      val corrMid = Stats.corPearson (spotsMid, rowMid)
      val allLastZero = Vector.all (fn v => approx (v, 0.0, 1.0e~15)) rowLast

      (* Standard multi-currency synthetic market integration test on a common business day *)
      val dBiz = ymd (2026, 6, 15)
      val dBiz1y = ymd (2027, 6, 15)
      val {market = stdM, fixings = stdFx, nextGen = _} =
        SyntheticMarket.standardMultiCurrency dBiz (Random.fromSeed 0w2026)
      val stdCall = Contract.europeanCall {
        expiry = dBiz1y, settlement = dBiz1y, currency = Money.usd,
        notional = 1.0, underlying = Contract.EquitySpotObs "SPX", strike = 5400.0
      }
      val estStd = MonteCarlo.priceContract {
        numPaths = 512, antithetic = true, seed = 0w55,
        timeGrid = NONE, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      } {market = stdM, fixings = stdFx, reportingCurrency = Money.usd, contract = stdCall}

      (* Multi-curve ForwardRateObs & DiscountFactorObs pricing check on standardMultiCurrency *)
      val dBiz6m = ymd (2026, 12, 15)
      val dBiz9m = ymd (2027, 3, 15)
      val fraPayoff = Contract.When (Contract.AtDate dBiz6m,
        Contract.Scale (
          Contract.ForwardRateObs {
            curveId = "USD-LIBOR3M",
            dayCount = BusinessCalendar.Act360,
            startDate = dBiz6m,
            endDate = dBiz9m
          },
          Contract.When (Contract.AtDate dBiz9m, Contract.One Money.usd)))
      val estFra = MonteCarlo.priceContract {
        numPaths = 1024, antithetic = true, seed = 0w56,
        timeGrid = NONE, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      } {market = stdM, fixings = stdFx, reportingCurrency = Money.usd, contract = fraPayoff}
      val exactFra =
        YieldCurve.forwardRate (Market.yieldCurve (stdM, "USD-LIBOR3M"), BusinessCalendar.Act360, dBiz6m, dBiz9m)
        * YieldCurve.discount (Market.yieldCurve (stdM, "USD-SOFR"), dBiz9m)

      (* Bermudan exposurePathsContract check *)
      val exDates = Vector.tabulate (nSteps - 1, fn i => Vector.sub (dates, i + 1))
      val bermPut = Contract.Anytime {
        window = DateRange.closed (d0, d1y),
        exerciseDates = exDates,
        inner = Contract.Scale (
          Contract.MaxObs (Contract.SubObs (Contract.Const 105.0, Contract.EquitySpotObs "SPX"), Contract.Const 0.0),
          Contract.One Money.usd)
      }
      val expBerm = MonteCarlo.exposurePathsContract {
        cube = cube, market = m, fixings = Market.emptyFixings,
        reportingCurrency = Money.usd, lsmDegree = 3
      } bermPut
      val estBerm = MonteCarlo.priceContract cfg {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = bermPut
      }
    in
      check ("exposurePathsContract has exact (numSteps, numPaths) shape and zero NaNs",
        allFiniteAndSized ());
      check ("exposurePathsContract stepIdx=0 matches priceContract mean",
        approx (Vector.sub (row0, 0), #amount (#mean est), 1.0e~12)
        andalso approx (Vector.sub (row0, nPaths - 1), #amount (#mean est), 1.0e~12));
      check ("exposurePathsContract drops to 0.0 at final maturity and correlates positively with spot mid-life",
        allLastZero andalso corrMid > 0.85);
      check ("exposurePathsContract on Bermudan Anytime matches priceContract at step 0 with zero NaNs",
        Vector.length expBerm = nSteps
        andalso Vector.all (fn row => Vector.length row = nPaths andalso Vector.all Real.isFinite row) expBerm
        andalso approx (Vector.sub (Vector.sub (expBerm, 0), 0), #amount (#mean estBerm), 1.0e~12));
      check ("SyntheticMarket.standardMultiCurrency SPX call and multi-curve ForwardRateObs price accurately",
        Real.isFinite (#amount (#mean estStd)) andalso #amount (#mean estStd) > 100.0
        andalso Real.abs (#amount (#mean estFra) - exactFra) <= 4.0 * #stdError estFra + 5.0e~4)
    end

  fun testAuditRegressions () =
    let
      val d0 = ymd (2026, 1, 5)
      val dPast = ymd (2025, 12, 15)
      val d6m = ymd (2026, 7, 5)
      val d1y = ymd (2027, 1, 5)
      val dc = BusinessCalendar.Act365Fixed

      val ycUsd = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = d0, continuousRate = 0.05, dayCount = dc
      }
      val ycEur = YieldCurve.flat {
        id = "EUR-ESTR", currency = Money.eur, asOf = d0, continuousRate = 0.02, dayCount = dc
      }
      val vEq = VolSurface.flatBlack {id = "SX5E-VOL", asOf = d0, dayCount = dc, vol = 0.20}
      val vFx = VolSurface.flatBlack {id = "EURUSD-VOL", asOf = d0, dayCount = dc, vol = 0.12}
      val cm = Market.correlationFromMatrix (
        Vector.fromList ["EQ:SX5E", "FX:EUR/USD"],
        Tensor.fromList TensorDtype.f64 ([2, 2], [
          1.0, 0.60,
          0.60, 1.0
        ]))
      val m =
        Market.withCorrelations (
          Market.withEquity (
            Market.withVolSurface (
              Market.withVolSurface (
                Market.withFxSpot (
                  Market.withCurrencyDiscountCurve (
                    Market.withCurrencyDiscountCurve (
                      Market.withYieldCurve (
                        Market.withYieldCurve (Market.empty d0, ycUsd),
                        ycEur),
                      Money.usd, "USD-SOFR"),
                    Money.eur, "EUR-ESTR"),
                  Money.eur, Money.usd, 1.10),
                vEq),
              vFx),
            {ticker = "SX5E", currency = Money.eur, spot = 100.0, dividendYield = 0.0,
             discreteDividends = [], discountCurveId = "EUR-ESTR", volSurfaceId = "SX5E-VOL"}),
          cm)

      (* 1. HestonQe tiny psi <= 1e-12 guard (xi > 1e-14, near-zero variance of variance) *)
      val tinyPsiModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [],
        equityModels = [("SX5E", MonteCarlo.HestonQe {
          v0 = 0.04, kappa = 1.0, theta = 0.04, xi = 1.0e~10, rhoSpotVar = ~0.5
        })],
        lsmPolynomialDegree = 3
      }
      val eurCall = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.eur,
        notional = 1.0, underlying = Contract.EquitySpotObs "SX5E", strike = 100.0
      }
      val estTinyPsi = MonteCarlo.priceContract {
        numPaths = 2048, antithetic = true, seed = 0w77,
        timeGrid = NONE, maxStepsPerYear = 12, model = tinyPsiModel
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.eur, contract = eurCall}
      val bsRefEur = bsPrice (true, 100.0, 100.0, 0.02, 0.0, 0.20, 1.0)

      (* 2. Foreign-currency HestonQe exact quanto martingale invariance (sqrt(1 - rho^2) drift) *)
      val foreignHestModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [],
        equityModels = [("SX5E", MonteCarlo.HestonQe {
          v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.30, rhoSpotVar = ~0.70
        })],
        lsmPolynomialDegree = 3
      }
      val eqFwdEur = Contract.When (Contract.AtDate d1y,
        Contract.Scale (Contract.EquitySpotObs "SX5E", Contract.One Money.eur))
      val estForeignHest = MonteCarlo.priceContract {
        numPaths = 4096, antithetic = true, seed = 0w88,
        timeGrid = NONE, maxStepsPerYear = 24, model = foreignHestModel
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = eqFwdEur}

      (* 3. LSM degree > 6 via hermiteScaled recurrence under FinanceLimits.unlimited *)
      val bermPut = Contract.Anytime {
        window = DateRange.closed (d0, d1y),
        exerciseDates = Vector.fromList [d6m, d1y],
        inner = Contract.Scale (
          Contract.MaxObs (Contract.SubObs (Contract.Const 105.0, Contract.EquitySpotObs "SX5E"), Contract.Const 0.0),
          Contract.One Money.eur)
      }
      val deg8Model : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [],
        equityModels = [],
        lsmPolynomialDegree = 8
      }
      val estDeg8 = MonteCarlo.priceContractWithLimits FinanceLimits.unlimited {
        numPaths = 2048, antithetic = true, seed = 0w99,
        timeGrid = NONE, maxStepsPerYear = 4, model = deg8Model
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.eur, contract = bermPut}

      (* 4. Custom timeGrid starting strictly after asOf (dates[0] > asOf) *)
      val cash1y = Contract.cashflow (d1y, Money.usd, 100.0)
      val detHwModel : MonteCarlo.model_spec = {
        defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
        currencyHw1f = [],
        equityModels = [],
        lsmPolynomialDegree = 3
      }
      val estPostAsOfDet = MonteCarlo.priceContract {
        numPaths = 64, antithetic = true, seed = 0w101,
        timeGrid = SOME (Vector.fromList [d6m, d1y]),
        maxStepsPerYear = 4, model = detHwModel
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = cash1y}
      val estPostAsOfStoch = MonteCarlo.priceContract {
        numPaths = 256, antithetic = true, seed = 0w101,
        timeGrid = SOME (Vector.fromList [d6m, d1y]),
        maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      } {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, contract = cash1y}
      val expectedCashPv = 100.0 * Math.exp (~0.05)

      (* 5. evalObsPast inverse FX fixing fallback (only EUR/USD fixed, contract asks USD/EUR) *)
      val fixInv = Market.addFixing (Market.emptyFixings, "EUR/USD", dPast, 1.25)
      val invFxAvg = Contract.When (Contract.AtDate d1y,
        Contract.Scale (
          Contract.RunningAvgObs {
            underlying = Contract.FxRateObs (Money.usd, Money.eur),
            dates = Vector.fromList [dPast, d1y]
          },
          Contract.One Money.usd))
      val estInvFx = MonteCarlo.priceContract {
        numPaths = 256, antithetic = true, seed = 0w102,
        timeGrid = NONE, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
      } {market = m, fixings = fixInv, reportingCurrency = Money.usd, contract = invFxAvg}
    in
      check ("HestonQe guards near-zero psi <= 1e-12 without NaN and matches Black-Scholes",
        Real.isFinite (#amount (#mean estTinyPsi))
        andalso Real.isFinite (#stdError estTinyPsi)
        andalso Real.abs (#amount (#mean estTinyPsi) - bsRefEur) <= 4.0 * #stdError estTinyPsi + 0.15);
      check ("Foreign-currency HestonQe preserves exact martingale PV S0*FX0=110 with rhoSpotVar<>0 and rhoEqFx<>0",
        Real.abs (#amount (#mean estForeignHest) - 110.0) <= 4.0 * #stdError estForeignHest + 0.25);
      check ("LSM degree > 6 (degree=8) works cleanly via Hermite recurrence under FinanceLimits.unlimited",
        Real.isFinite (#amount (#mean estDeg8))
        andalso #amount (#mean estDeg8) > 8.0 andalso #amount (#mean estDeg8) < 15.0);
      check ("priceContract with custom timeGrid starting after asOf discounts to asOf (not dates[0])",
        approx (#amount (#mean estPostAsOfDet), expectedCashPv, 1.0e~12)
        andalso Real.abs (#amount (#mean estPostAsOfStoch) - expectedCashPv) <= 4.0 * #stdError estPostAsOfStoch + 1.0e~3);
      check ("evalObsPast resolves inverse FX fixing Q/B when direct B/Q fixing is absent",
        Real.isFinite (#amount (#mean estInvFx)) andalso #amount (#mean estInvFx) > 0.5)
    end

  val tests =
    Test.describe "finance/monte_carlo"
      [Test.it "time-grid-validation-and-bomb-guard" testGridValidationAndBombGuard,
       Test.it "hw1f-martingale-and-affine-bonds" testHw1fMartingaleAndBonds,
       Test.it "fx-cip-martingale-and-cross" testFxCipAndCross,
       Test.it "equity-gbm-antithetic-and-dividends" testEquityGbmAntitheticAndDivs,
       Test.it "quanto-equity-bs-parity" testQuantoEquity,
       Test.it "heston-qe-andersen" testHestonQe,
       Test.it "dupire-local-vol" testDupireLocalVol,
       Test.it "cox-credit-and-correlation" testCoxCredit,
       Test.it "crn-invariance" testCrnInvariance,
       Test.it "lsm-bermudan-and-exotics" testLsmBermudanAndExotics,
       Test.it "exposure-paths-contract" testExposurePathsContract,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FinanceMonteCarloTestsMain =
  Main (struct val name = "finance/monte_carlo" val tests = FinanceMonteCarloTests.tests end)
val () = FinanceMonteCarloTestsMain.main ()
