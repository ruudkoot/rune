(* libraries: test/unit calendar math/float stats/core finance *)
(* Milestone M1-M2 test suite: Money, YieldCurve (multi-curve OIS/IBOR/FX-basis
   bootstrapping, 3 interpolants, compounded RFR), and CreditCurve (ISDA CDS
   piecewise-constant hazard bootstrapping) (docs/plans/lib/finance.md, M2). *)
structure FinanceMoneyCurvesTests =
struct
  val check = Expect.that

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun approxEq (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun addYears (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = n, months = 0, weeks = 0, days = 0})

  fun addMonths (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = 0, months = n, weeks = 0, days = 0})

  fun makeSched (eff : CivilDate.t, mat : CivilDate.t, ten : BusinessCalendar.tenor,
                 cal : BusinessCalendar.t, roll : BusinessCalendar.roll_convention)
                : BusinessCalendar.schedule_spec =
    {
      effective = eff,
      termination = mat,
      tenor = ten,
      calendar = cal,
      roll = roll,
      stub = BusinessCalendar.ShortFront,
      endOfMonth = false,
      maxPeriods = 2000
    }

  (* ---- 1. Money, Bags, Market ID Sets & Risk Factor Keys ---- *)

  fun testMoneyAndTaxonomy () =
    let
      val cUsd = Money.currencyFromCode "USD"
      val cEur = Money.currencyFromCode "EUR"
      val cJpy = Money.currencyFromCode "JPY"
      val cCad = Money.currencyFromCode "CAD"
      val cXbt = Money.customCurrency {code = "XBT", minorUnits = 6, spotLagDays = 0}

      val a1 = Money.money (Money.usd, 100.256)
      val a2 = Money.money (Money.usd, 50.104)
      val sumA = Money.add (a1, a2)
      val diffA = Money.sub (a1, a2)
      val negA = Money.neg a1
      val scaledA = Money.scale (2.0, a2)
      val roundedUsd = Money.roundMinor (Money.money (Money.usd, 12.346))
      val roundedJpy = Money.roundMinor (Money.money (Money.jpy, 1234.6))

      fun fxLookup (src, dst) =
        if src = Money.eur andalso dst = Money.usd then 1.10
        else if src = Money.usd andalso dst = Money.eur then 1.0 / 1.10
        else if src = Money.jpy andalso dst = Money.usd then 1.0 / 150.0
        else if src = dst then 1.0
        else ~1.0

      val eurToUsd = Money.convert fxLookup Money.usd (Money.money (Money.eur, 100.0))

      val b1 = Money.fromAmounts [
        Money.money (Money.usd, 100.0),
        Money.money (Money.eur, 50.0),
        Money.money (Money.usd, ~25.0),
        Money.money (Money.jpy, 15000.0)
      ]
      val b2 = Money.fromAmounts [
        Money.money (Money.eur, ~50.0),
        Money.money (Money.gbp, 20.0)
      ]
      val bSum = Money.addBag (b1, b2)
      val bSub = Money.subBag (b1, Money.singleBag (Money.money (Money.usd, 75.0)))
      val bNeg = Money.negBag b1
      val bSc = Money.scaleBag (2.0, b1)
      val totalInUsd = Money.valueIn fxLookup Money.usd b1

      val id1 = Money.YieldCurveId "USD-SOFR"
      val id2 = Money.FxSpotId (Money.eur, Money.usd)
      val id3 = Money.CreditCurveId "ACME"
      val id4 = Money.CorrelationMatrixId
      val s1 = Money.idsFromList [id3, id1, id2, id1]
      val s2 = Money.idsFromList [id2, id4]
      val sUnion = Money.unionIds (s1, s2)
      val sInter = Money.intersectIds (s1, s2)
      val sDisj = Money.idsFromList [id4]

      val rfRate = Money.RatePillar {curveId = "USD-SOFR", tenor = "5Y"}
      val rfFx = Money.FxSpotFactor {base = Money.eur, quote = Money.usd}
      val rfEq = Money.EquitySpotFactor {ticker = "AAPL"}
      val rfDiv = Money.DividendFactor {ticker = "AAPL"}
      val rfCr = Money.CreditPillar {entityId = "ACME", tenor = "5Y"}
      val rfVolFx = Money.VolFactor {surfaceId = "FX:EURUSD", expiry = "1Y", strikeOrDelta = "25DC"}
      val rfVolIr = Money.VolFactor {surfaceId = "IR:USD-SWAPTION", expiry = "5Y", strikeOrDelta = "ATM"}
      val rfVolEq = Money.VolFactor {surfaceId = "EQ:SPX", expiry = "1Y", strikeOrDelta = "100"}
      val rfCorrCr = Money.CorrelationFactor {factorA = "CR:ACME", factorB = "IR:USD"}
      val rfCorrFx = Money.CorrelationFactor {factorA = "FX:EURUSD", factorB = "IR:USD"}
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
    in
      check ("built-in ISO 4217 currencies and metadata",
        cUsd = Money.usd
        andalso cEur = Money.eur
        andalso cJpy = Money.jpy
        andalso cCad = Money.cad
        andalso Money.currencyCode Money.eur = "EUR"
        andalso Money.minorUnits Money.usd = 2
        andalso Money.minorUnits Money.jpy = 0
        andalso Money.spotLagDays Money.usd = 2
        andalso Money.spotLagDays Money.cad = 1
        andalso Money.currencyCode cXbt = "XBT"
        andalso Money.minorUnits cXbt = 6
        andalso Money.spotLagDays cXbt = 0
        andalso Money.compareCurrency (Money.eur, Money.usd) = LESS
        andalso Money.currencyFromCode "GBP" = Money.gbp
        andalso Money.currencyFromCode "CHF" = Money.chf
        andalso Money.currencyFromCode "AUD" = Money.aud
        andalso Money.currencyFromCode "ZAR" = Money.zar);

      check ("currency validation errors raise FinanceError",
        raisesFinanceError (fn () => Money.currencyFromCode "XXX")
        andalso raisesFinanceError (fn () => Money.customCurrency {code = "usd", minorUnits = 2, spotLagDays = 2})
        andalso raisesFinanceError (fn () => Money.customCurrency {code = "US", minorUnits = 2, spotLagDays = 2})
        andalso raisesFinanceError (fn () => Money.customCurrency {code = "ABC", minorUnits = 7, spotLagDays = 2})
        andalso raisesFinanceError (fn () => Money.customCurrency {code = "ABC", minorUnits = 2, spotLagDays = 6}));

      check ("currency-safe arithmetic, rounding, formatting, and FX conversion",
        approxEq (#amount sumA, 150.36, 1.0e~12)
        andalso approxEq (#amount diffA, 50.152, 1.0e~12)
        andalso approxEq (#amount negA, ~100.256, 1.0e~12)
        andalso approxEq (#amount scaledA, 100.208, 1.0e~12)
        andalso approxEq (#amount roundedUsd, 12.35, 1.0e~12)
        andalso approxEq (#amount roundedJpy, 1235.0, 1.0e~12)
        andalso Real.== (#amount (Money.roundMinor (Money.money (Money.jpy, 0.49999999999999994))), 0.0)
        andalso Real.== (#amount (Money.roundMinor (Money.money (Money.jpy, ~0.49999999999999994))), 0.0)
        andalso not (Real.signBit (#amount (Money.roundMinor (Money.money (Money.jpy, ~0.49999999999999994)))))
        andalso Real.== (#amount (Money.roundMinor (Money.money (Money.jpy, 4503599627370497.0))), 4503599627370497.0)
        andalso Real.== (#amount (Money.roundMinor (Money.money (Money.usd, 1.0e307))), 1.0e307)
        andalso not (Real.signBit (#amount (Money.roundMinor (Money.money (Money.usd, ~0.0)))))
        andalso #currency eurToUsd = Money.usd
        andalso approxEq (#amount eurToUsd, 110.0, 1.0e~12)
        andalso Money.formatAmount (Money.money (Money.usd, 1234.5)) = "1234.50 USD"
        andalso Money.formatAmount (Money.money (Money.jpy, ~42.4)) = "-42 JPY"
        andalso approxEq (#amount (Money.zero Money.eur), 0.0, 1.0e~15));

      check ("currency mismatch and non-finite arithmetic raise FinanceError",
        raisesFinanceError (fn () => Money.add (Money.money (Money.usd, 1.0), Money.money (Money.eur, 1.0)))
        andalso raisesFinanceError (fn () => Money.sub (Money.money (Money.usd, 1.0), Money.money (Money.jpy, 1.0)))
        andalso raisesFinanceError (fn () => Money.money (Money.usd, nanVal))
        andalso raisesFinanceError (fn () => Money.money (Money.usd, infVal))
        andalso raisesFinanceError (fn () => Money.scale (nanVal, a1))
        andalso raisesFinanceError (fn () => Money.convert fxLookup Money.gbp a1));

      check ("multi-currency bag algebra and valuation",
        List.length (Money.toAmounts Money.emptyBag) = 0
        andalso approxEq (Money.amountIn (b1, Money.usd), 75.0, 1.0e~12)
        andalso approxEq (Money.amountIn (b1, Money.eur), 50.0, 1.0e~12)
        andalso approxEq (Money.amountIn (b1, Money.jpy), 15000.0, 1.0e~12)
        andalso approxEq (Money.amountIn (b1, Money.gbp), 0.0, 1.0e~12)
        (* EUR cancelled cleanly to 0 in bSum *)
        andalso approxEq (Money.amountIn (bSum, Money.eur), 0.0, 1.0e~12)
        andalso approxEq (Money.amountIn (bSum, Money.gbp), 20.0, 1.0e~12)
        andalso List.length (Money.toAmounts bSum) = 3
        andalso approxEq (Money.amountIn (bSub, Money.usd), 0.0, 1.0e~12)
        andalso approxEq (Money.amountIn (bNeg, Money.usd), ~75.0, 1.0e~12)
        andalso approxEq (Money.amountIn (bSc, Money.eur), 100.0, 1.0e~12)
        (* 75 USD + 50*1.10 USD + 15000/150 USD = 75 + 55 + 100 = 230 USD *)
        andalso approxEq (#amount totalInUsd, 230.0, 1.0e~12)
        andalso raisesFinanceError (fn () => Money.scaleBag (infVal, b1)));

      check ("market_id_set operations and riskClassOf taxonomy",
        List.length (Money.idsToList Money.emptyIds) = 0
        andalso List.length (Money.idsToList (Money.singleId id1)) = 1
        andalso List.length (Money.idsToList s1) = 3
        andalso Money.idMember (s1, id1)
        andalso Money.idMember (s1, id2)
        andalso not (Money.idMember (s1, id4))
        andalso List.length (Money.idsToList sUnion) = 4
        andalso Money.idsToList sInter = [id2]
        andalso Money.disjointIds (s1, sDisj)
        andalso not (Money.disjointIds (s1, s2))
        andalso Money.riskClassOf rfRate = Money.Girr
        andalso Money.riskClassOf rfFx = Money.FxRisk
        andalso Money.riskClassOf rfEq = Money.EquityRisk
        andalso Money.riskClassOf rfDiv = Money.EquityRisk
        andalso Money.riskClassOf rfCr = Money.CsrNonSec
        andalso Money.riskClassOf rfVolFx = Money.FxRisk
        andalso Money.riskClassOf rfVolIr = Money.Girr
        andalso Money.riskClassOf rfVolEq = Money.EquityRisk
        andalso Money.riskClassOf rfCorrCr = Money.CsrNonSec
        andalso Money.riskClassOf rfCorrFx = Money.FxRisk
        andalso Money.riskFactorToString rfRate = "RATE:USD-SOFR:5Y"
        andalso Money.riskFactorToString rfFx = "FX:EUR/USD"
        andalso Money.compareRiskFactor (rfRate, rfFx) = LESS)
    end

  (* ---- 2. YieldCurve Construction, Compounding & 3 Interpolants vs SciPy ---- *)

  fun testYieldCurveInterpolants () =
    let
      val d0 = ymd (2026, 1, 5)
      val dc = BusinessCalendar.Act365Fixed

      (* Signature example & flat curve invariants *)
      val cFlat = YieldCurve.flat {
        id = "USD-OIS-FLAT",
        currency = Money.usd,
        asOf = d0,
        continuousRate = 0.04,
        dayCount = dc
      }
      val d1y = ymd (2027, 1, 5)
      val d2y = ymd (2028, 1, 5)

      (* Compounding round-trips *)
      val zPillars = Vector.fromList [
        (ymd (2026, 7, 5), 0.042),
        (ymd (2027, 1, 5), 0.045),
        (ymd (2029, 1, 5), 0.048)
      ]
      val cSimple = YieldCurve.fromZeroRates {
        id = "SIMPLE", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Simple, interp = YieldCurve.LogLinearDiscount,
        pillars = zPillars
      }
      val cSemi = YieldCurve.fromZeroRates {
        id = "SEMI", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Periodic 2, interp = YieldCurve.LogLinearDiscount,
        pillars = zPillars
      }
      val cQuart = YieldCurve.fromZeroRates {
        id = "QUART", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Periodic 4, interp = YieldCurve.MonotonePchipZero,
        pillars = zPillars
      }

      (* 6-pillar curve matching SciPy PchipInterpolator & NotAKnotCubic ground truth *)
      val p6 = Vector.fromList [
        (ymd (2026, 4, 5), 0.0410),
        (ymd (2026, 7, 5), 0.0425),
        (ymd (2027, 1, 5), 0.0440),
        (ymd (2028, 1, 5), 0.0455),
        (ymd (2031, 1, 5), 0.0430),
        (ymd (2036, 1, 5), 0.0475)
      ]
      fun mkCurve k = YieldCurve.fromZeroRates {
        id = "USD-CURVE", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Continuous, interp = k, pillars = p6
      }
      val cLogLin = mkCurve YieldCurve.LogLinearDiscount
      val cPchip = mkCurve YieldCurve.MonotonePchipZero
      val cLogCub = mkCurve YieldCurve.LogCubicDiscount

      (* SciPy reference points: (t, df, z, f) *)
      val pchipRef = [
        (0.10, 0.995908393524931, 0.041000000000000, 0.041000000000000),
        (0.75, 0.967983909989176, 0.043386418340952, 0.045563370573018),
        (1.50, 0.934715536851003, 0.045008689763633, 0.047607620472734),
        (3.50, 0.856517107505410, 0.044251710765949, 0.039880706193089),
        (7.50, 0.718885328902489, 0.044007122787108, 0.050398290732339),
        (15.0, 0.444173027255193, 0.054102739429228, 0.067329949739455)
      ]
      val logCubRef = [
        (0.10, 0.996033260431392, 0.039746279476845, 0.040695549628685),
        (0.75, 0.968000959319345, 0.043362934231560, 0.045442928629476),
        (1.50, 0.934676232295684, 0.045036723520190, 0.047400928042925),
        (3.50, 0.856182323560487, 0.044363408773405, 0.040527119895860),
        (7.50, 0.723057646766892, 0.043235510302342, 0.049723074506383),
        (15.0, 0.431630632382627, 0.056012338273793, 0.073065031294031)
      ]

      fun checkRef (c, refs) =
        List.all (fn (t, dfR, zR, fR) =>
          approxEq (YieldCurve.discountAtTime (c, t), dfR, 1.0e~12)
          andalso approxEq (YieldCurve.zeroRateAtTime (c, t), zR, 1.0e~12)
          andalso approxEq (YieldCurve.instForwardAtTime (c, t), fR, 1.0e~11)) refs

      (* Central finite-difference check of instForwardAtTime *)
      fun checkInstFwdFd (c, ts) =
        let
          val h = 1.0e~5
        in
          List.all (fn t =>
            let
              val fd = Real.~ (Math.ln (YieldCurve.discountAtTime (c, t + h))
                               - Math.ln (YieldCurve.discountAtTime (c, t - h))) / (2.0 * h)
              val an = YieldCurve.instForwardAtTime (c, t)
            in
              approxEq (an, fd, 1.0e~8)
            end) ts
        end

      (* 1-knot and 2-knot edge curves for all 3 interpolants *)
      val p1 = Vector.fromList [(d1y, 0.04)]
      val p2 = Vector.fromList [(d1y, 0.04), (d2y, 0.05)]
      fun checkSmallCurve (k, p) =
        let
          val c = YieldCurve.fromZeroRates {
            id = "SMALL", currency = Money.usd, asOf = d0, dayCount = dc,
            compounding = YieldCurve.Continuous, interp = k, pillars = p
          }
          val df0 = YieldCurve.discountAtTime (c, 0.0)
          val df50 = YieldCurve.discountAtTime (c, 50.0)
        in
          approxEq (df0, 1.0, 1.0e~15)
          andalso df50 > 0.0 andalso df50 < 1.0
        end

      (* Parallel shift +25 bps invariant across all 3 interpolants *)
      fun checkShift c =
        let
          val cUp = YieldCurve.parallelShiftBps (c, 25.0)
          val testTs = [0.0, 0.1, 0.75, 1.5, 3.5, 7.5, 15.0]
        in
          List.all (fn t =>
            approxEq (YieldCurve.zeroRateAtTime (cUp, t) - YieldCurve.zeroRateAtTime (c, t),
                      0.0025, 1.0e~12)) testTs
        end

      (* Monotone PCHIP zero-overshoot test on monotone increasing zero rates *)
      val cMono = YieldCurve.fromZeroRates {
        id = "MONO", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Continuous, interp = YieldCurve.MonotonePchipZero,
        pillars = Vector.fromList [
          (ymd (2026, 7, 5), 0.020),
          (ymd (2027, 1, 5), 0.020),
          (ymd (2028, 1, 5), 0.050),
          (ymd (2031, 1, 5), 0.050)
        ]
      }
      val noOvershoot =
        List.all (fn i =>
          let
            val t = Real.fromInt i * 0.1
            val z = YieldCurve.zeroRateAtTime (cMono, t)
          in
            z >= 0.020 - 1.0e~14 andalso z <= 0.050 + 1.0e~14
          end) [1, 3, 5, 7, 9, 12, 15, 18, 22, 26, 30, 40, 48]

      (* > maxPillars DoS check *)
      val tooManyPillars =
        Vector.tabulate (YieldCurve.maxPillars + 1, fn i =>
          (CivilDate.addDays (d0, i + 1), 0.9999))
    in
      check ("flat curve accessors, discount, forward, and shift invariants",
        YieldCurve.id cFlat = "USD-OIS-FLAT"
        andalso YieldCurve.currency cFlat = Money.usd
        andalso YieldCurve.asOf cFlat = d0
        andalso YieldCurve.interp cFlat = YieldCurve.LogLinearDiscount
        andalso approxEq (YieldCurve.discount (cFlat, d0), 1.0, 1.0e~15)
        andalso approxEq (YieldCurve.discountAtTime (cFlat, 2.5), Math.exp (~0.1), 1.0e~15)
        andalso approxEq (YieldCurve.zeroRate (cFlat, YieldCurve.Continuous, d1y), 0.04, 1.0e~15)
        andalso approxEq (YieldCurve.instForwardAtTime (cFlat, 3.0), 0.04, 1.0e~15)
        andalso approxEq (YieldCurve.forwardDiscount (cFlat, d1y, d2y),
                          YieldCurve.discount (cFlat, d2y) / YieldCurve.discount (cFlat, d1y), 1.0e~15)
        andalso approxEq (YieldCurve.zeroRateAtTime (YieldCurve.parallelShiftBps (cFlat, ~15.0), 5.0),
                          0.0385, 1.0e~15));

      check ("Simple and Periodic compounding zero-rate round-trip",
        approxEq (YieldCurve.zeroRate (cSimple, YieldCurve.Simple, ymd (2026, 7, 5)), 0.042, 1.0e~13)
        andalso approxEq (YieldCurve.zeroRate (cSimple, YieldCurve.Simple, ymd (2029, 1, 5)), 0.048, 1.0e~13)
        andalso approxEq (YieldCurve.zeroRate (cSemi, YieldCurve.Periodic 2, ymd (2027, 1, 5)), 0.045, 1.0e~13)
        andalso approxEq (YieldCurve.zeroRate (cQuart, YieldCurve.Periodic 4, ymd (2029, 1, 5)), 0.048, 1.0e~13)
        andalso approxEq (YieldCurve.zeroRate (cFlat, YieldCurve.Periodic 2, d0),
                          2.0 * (Math.exp 0.02 - 1.0), 1.0e~13));

      check ("MonotonePchipZero matches SciPy PchipInterpolator to 1e-12",
        checkRef (cPchip, pchipRef) andalso noOvershoot);

      check ("LogCubicDiscount matches SciPy NotAKnotCubic + flat-forward tail to 1e-12",
        checkRef (cLogCub, logCubRef));

      check ("analytic instForwardAtTime matches central finite difference for all 3 interpolants",
        checkInstFwdFd (cLogLin, [0.10, 0.35, 0.75, 1.50, 3.50, 7.50, 15.0])
        andalso checkInstFwdFd (cPchip, [0.10, 0.35, 0.75, 1.50, 3.50, 7.50, 15.0])
        andalso checkInstFwdFd (cLogCub, [0.10, 0.35, 0.75, 1.50, 3.50, 7.50, 15.0]));

      check ("1-knot and 2-knot fallbacks and long-maturity positivity",
        checkSmallCurve (YieldCurve.LogLinearDiscount, p1)
        andalso checkSmallCurve (YieldCurve.MonotonePchipZero, p1)
        andalso checkSmallCurve (YieldCurve.LogCubicDiscount, p1)
        andalso checkSmallCurve (YieldCurve.LogLinearDiscount, p2)
        andalso checkSmallCurve (YieldCurve.MonotonePchipZero, p2)
        andalso checkSmallCurve (YieldCurve.LogCubicDiscount, p2));

      check ("parallelShiftBps shifts continuous zero rates uniformly across all 3 interpolants",
        checkShift cLogLin andalso checkShift cPchip andalso checkShift cLogCub);

      check ("YieldCurve validation errors raise FinanceError",
        YieldCurve.maxPillars = 512
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "E", currency = Money.usd, asOf = d0, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = Vector.fromList []
        })
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "E", currency = Money.usd, asOf = d0, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = tooManyPillars
        })
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "E", currency = Money.usd, asOf = d0, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = Vector.fromList [(d0, 1.0)]
        })
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "E", currency = Money.usd, asOf = d0, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = Vector.fromList [(d2y, 0.9), (d1y, 0.95)]
        })
        andalso raisesFinanceError (fn () => YieldCurve.fromDiscountFactors {
          id = "E", currency = Money.usd, asOf = d0, dayCount = dc,
          interp = YieldCurve.LogLinearDiscount, pillars = Vector.fromList [(d1y, 0.0)]
        })
        andalso raisesFinanceError (fn () => YieldCurve.zeroRate (cFlat, YieldCurve.Periodic 0, d1y))
        andalso raisesFinanceError (fn () => YieldCurve.discount (cFlat, CivilDate.addDays (d0, ~1)))
        andalso raisesFinanceError (fn () => YieldCurve.discountAtTime (cFlat, ~0.1))
        andalso raisesFinanceError (fn () => YieldCurve.forwardDiscount (cFlat, d2y, d1y))
        andalso raisesFinanceError (fn () => YieldCurve.forwardRate (cFlat, dc, d1y, d1y)))
    end

  (* ---- Independent Helper Repricer for Exact Par Verification ---- *)

  fun repriceHelper (asOf : CivilDate.t, discCurve : YieldCurve.t, projCurve : YieldCurve.t,
                     h : YieldCurve.rate_helper) : real =
    case h of
      YieldCurve.DepositHelper {startDate, maturity, rate, dayCount, ...} =>
        let
          val tau = BusinessCalendar.yearFraction dayCount (startDate, maturity)
        in
          YieldCurve.discount (projCurve, maturity) * (1.0 + rate * tau)
          - YieldCurve.discount (projCurve, startDate)
        end
    | YieldCurve.FraHelper {startDate, endDate, rate, dayCount, ...} =>
        let
          val tau = BusinessCalendar.yearFraction dayCount (startDate, endDate)
        in
          YieldCurve.discount (projCurve, endDate) * (1.0 + rate * tau)
          - YieldCurve.discount (projCurve, startDate)
        end
    | YieldCurve.OisSwapHelper {schedule, fixedRate, fixedDayCount, ...} =>
        let
          val ds = BusinessCalendar.generateSchedule schedule
          val d0 = List.hd ds
          fun last [x] = x | last (_ :: xs) = last xs | last [] = d0
          val dn = last ds
          fun sumFix ([], acc) = acc
            | sumFix ([_], acc) = acc
            | sumFix (d1 :: (rest as d2 :: _), acc) =
                if CivilDate.compare (d2, asOf) <> GREATER then sumFix (rest, acc)
                else
                  let val tau = BusinessCalendar.yearFraction fixedDayCount (d1, d2)
                  in sumFix (rest, acc + fixedRate * tau * YieldCurve.discount (discCurve, d2)) end
          val floatPv = YieldCurve.discount (discCurve, CivilDate.max (d0, asOf))
                        - YieldCurve.discount (discCurve, dn)
        in
          floatPv - sumFix (ds, 0.0)
        end
    | YieldCurve.IborSwapHelper {fixedSchedule, floatSchedule, fixedRate, fixedDayCount, floatDayCount, ...} =>
        let
          val fxs = BusinessCalendar.generateSchedule fixedSchedule
          val fls = BusinessCalendar.generateSchedule floatSchedule
          fun sumFix ([], acc) = acc
            | sumFix ([_], acc) = acc
            | sumFix (d1 :: (rest as d2 :: _), acc) =
                if CivilDate.compare (d2, asOf) <> GREATER then sumFix (rest, acc)
                else
                  let val tau = BusinessCalendar.yearFraction fixedDayCount (d1, d2)
                  in sumFix (rest, acc + fixedRate * tau * YieldCurve.discount (discCurve, d2)) end
          fun sumFlt ([], acc) = acc
            | sumFlt ([_], acc) = acc
            | sumFlt (d1 :: (rest as d2 :: _), acc) =
                if CivilDate.compare (d2, asOf) <> GREATER then sumFlt (rest, acc)
                else
                  let
                    val tau = BusinessCalendar.yearFraction floatDayCount (d1, d2)
                    val fwd = YieldCurve.forwardRate (projCurve, floatDayCount, CivilDate.max (d1, asOf), d2)
                  in
                    sumFlt (rest, acc + tau * fwd * YieldCurve.discount (discCurve, d2))
                  end
        in
          sumFlt (fls, 0.0) - sumFix (fxs, 0.0)
        end
    | YieldCurve.ZeroBondHelper {maturity, pricePct, ...} =>
        YieldCurve.discount (discCurve, maturity) - pricePct / 100.0
    | YieldCurve.CouponBondHelper {schedule, couponRate, dirtyPricePct, dayCount, ...} =>
        let
          val ds = BusinessCalendar.generateSchedule schedule
          fun last [x] = x | last (_ :: xs) = last xs | last [] = asOf
          val dn = last ds
          fun sumC ([], acc) = acc
            | sumC ([_], acc) = acc
            | sumC (d1 :: (rest as d2 :: _), acc) =
                if CivilDate.compare (d2, asOf) <> GREATER then sumC (rest, acc)
                else
                  let val tau = BusinessCalendar.yearFraction dayCount (d1, d2)
                  in sumC (rest, acc + couponRate * tau * YieldCurve.discount (discCurve, d2)) end
        in
          sumC (ds, 0.0) + YieldCurve.discount (discCurve, dn) - dirtyPricePct / 100.0
        end

  (* ---- 3. Single-Curve Bootstrapping (All 6 Helpers x All 3 Interpolants) ---- *)

  fun testSingleCurveBootstrap () =
    let
      val d0 = ymd (2026, 1, 5)
      val cal = BusinessCalendar.usFederal
      val roll = BusinessCalendar.ModifiedFollowing
      val dcCurve = BusinessCalendar.Act365Fixed

      val d1m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 1)
      val d3m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 3)
      val d6m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 6)
      val d9m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 9)
      val d1y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 1)
      val d2y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 2)
      val d3y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 3)
      val d5y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 5)
      val d7y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 7)
      val d10y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 10)

      (* Intentionally shuffled order to test sorting by maturity *)
      val oisHelpers = [
        YieldCurve.OisSwapHelper {
          tenorLabel = "5Y",
          schedule = makeSched (d0, d5y, BusinessCalendar.TenorYears 1, cal, roll),
          fixedRate = 0.0435,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.DepositHelper {
          tenorLabel = "1M",
          startDate = d0,
          maturity = d1m,
          rate = 0.0410,
          dayCount = BusinessCalendar.Act360
        },
        YieldCurve.FraHelper {
          tenorLabel = "3x6",
          startDate = d3m,
          endDate = d6m,
          rate = 0.0418,
          dayCount = BusinessCalendar.Act360
        },
        YieldCurve.DepositHelper {
          tenorLabel = "3M",
          startDate = d0,
          maturity = d3m,
          rate = 0.0414,
          dayCount = BusinessCalendar.Act360
        },
        YieldCurve.OisSwapHelper {
          tenorLabel = "2Y",
          schedule = makeSched (d0, d2y, BusinessCalendar.TenorYears 1, cal, roll),
          fixedRate = 0.0428,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.OisSwapHelper {
          tenorLabel = "1Y",
          schedule = makeSched (d0, d1y, BusinessCalendar.TenorYears 1, cal, roll),
          fixedRate = 0.0422,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.OisSwapHelper {
          tenorLabel = "10Y",
          schedule = makeSched (d0, d10y, BusinessCalendar.TenorYears 1, cal, roll),
          fixedRate = 0.0455,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.OisSwapHelper {
          tenorLabel = "3Y",
          schedule = makeSched (d0, d3y, BusinessCalendar.TenorYears 1, cal, roll),
          fixedRate = 0.0432,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.ZeroBondHelper {
          tenorLabel = "9M-ZB",
          maturity = d9m,
          pricePct = 96.88
        },
        YieldCurve.CouponBondHelper {
          tenorLabel = "7Y-CB",
          schedule = makeSched (d0, d7y, BusinessCalendar.TenorMonths 6, cal, roll),
          couponRate = 0.0450,
          dirtyPricePct = 100.35,
          dayCount = BusinessCalendar.Thirty360Us
        }
      ]

      fun checkAllReprice interpKind =
        let
          val c = YieldCurve.bootstrapDiscount {
            id = "USD-OIS",
            currency = Money.usd,
            asOf = d0,
            dayCount = dcCurve,
            interp = interpKind,
            helpers = oisHelpers
          }
          val okReprice =
            List.all (fn h => Real.abs (repriceHelper (d0, c, c, h)) < 1.0e~12) oisHelpers
          val okCount = Vector.length (YieldCurve.pillars c) = List.length oisHelpers
        in
          okReprice andalso okCount
        end

      (* Seasoned OIS swap with effective < asOf plus single-curve IborSwapHelper *)
      val seasonedHelpers = [
        YieldCurve.OisSwapHelper {
          tenorLabel = "SEASONED-1Y",
          schedule = makeSched (ymd (2025, 10, 5), d1y, BusinessCalendar.TenorMonths 6, cal, roll),
          fixedRate = 0.040,
          fixedDayCount = BusinessCalendar.Act360,
          floatDayCount = BusinessCalendar.Act360
        },
        YieldCurve.IborSwapHelper {
          tenorLabel = "SC-IBOR-2Y",
          fixedSchedule = makeSched (d0, d2y, BusinessCalendar.TenorMonths 6, cal, roll),
          floatSchedule = makeSched (d0, d2y, BusinessCalendar.TenorMonths 3, cal, roll),
          fixedRate = 0.043,
          fixedDayCount = BusinessCalendar.Thirty360Us,
          floatDayCount = BusinessCalendar.Act360
        }
      ]
      val cSeasoned = YieldCurve.bootstrapDiscount {
        id = "SEASONED", currency = Money.usd, asOf = d0, dayCount = dcCurve,
        interp = YieldCurve.LogLinearDiscount, helpers = seasonedHelpers
      }

      (* Negative-rate EUR/CHF curve with T+2 spot-lag deposits + OIS swaps *)
      val dSpot = BusinessCalendar.addBusinessDays (cal, d0, 2)
      val dSpot3m = BusinessCalendar.advanceTenor (cal, roll) (dSpot, BusinessCalendar.TenorMonths 3)
      val dSpot1y = BusinessCalendar.advanceTenor (cal, roll) (dSpot, BusinessCalendar.TenorYears 1)
      val dSpot2y = BusinessCalendar.advanceTenor (cal, roll) (dSpot, BusinessCalendar.TenorYears 2)
      val negHelpers = [
        YieldCurve.DepositHelper {tenorLabel = "ON-T2", startDate = d0, maturity = dSpot, rate = ~0.0050, dayCount = BusinessCalendar.Act360},
        YieldCurve.DepositHelper {tenorLabel = "3M-SPOT", startDate = dSpot, maturity = dSpot3m, rate = ~0.0045, dayCount = BusinessCalendar.Act360},
        YieldCurve.OisSwapHelper {tenorLabel = "1Y-NEG", schedule = makeSched (dSpot, dSpot1y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = ~0.0030, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
        YieldCurve.OisSwapHelper {tenorLabel = "2Y-NEG", schedule = makeSched (dSpot, dSpot2y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = 0.0010, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360}
      ]
      val cNeg = YieldCurve.bootstrapDiscount {
        id = "CHF-SARON-NEG", currency = Money.chf, asOf = d0, dayCount = dcCurve,
        interp = YieldCurve.LogCubicDiscount, helpers = negHelpers
      }
      val okNegReprice =
        List.all (fn h => Real.abs (repriceHelper (d0, cNeg, cNeg, h)) < 1.0e~12) negHelpers
        andalso YieldCurve.discount (cNeg, dSpot3m) > 1.0

      (* Arbitrage bond: 1Y zero DF = 0.95, 2Y bond pays 50% coupon/yr so 1Y coupon PV = 47.5,
         but dirty price = 40.0 < 47.5 => impossible positive P(0, 2Y) *)
      val arbHelpers = [
        YieldCurve.ZeroBondHelper {tenorLabel = "1Y", maturity = d1y, pricePct = 95.0},
        YieldCurve.CouponBondHelper {
          tenorLabel = "2Y-ARB",
          schedule = makeSched (d0, d2y, BusinessCalendar.TenorYears 1, cal, roll),
          couponRate = 0.50,
          dirtyPricePct = 40.0,
          dayCount = BusinessCalendar.Act365Fixed
        }
      ]
      val dupHelpers = [
        YieldCurve.ZeroBondHelper {tenorLabel = "1Y-A", maturity = d1y, pricePct = 96.0},
        YieldCurve.ZeroBondHelper {tenorLabel = "1Y-B", maturity = d1y, pricePct = 95.9}
      ]
    in
      check ("bootstrapDiscount reprices all 10 mixed helpers to < 1e-12 under LogLinearDiscount",
        checkAllReprice YieldCurve.LogLinearDiscount);
      check ("bootstrapDiscount reprices all 10 mixed helpers to < 1e-12 under MonotonePchipZero",
        checkAllReprice YieldCurve.MonotonePchipZero);
      check ("bootstrapDiscount reprices all 10 mixed helpers to < 1e-12 under LogCubicDiscount",
        checkAllReprice YieldCurve.LogCubicDiscount);
      check ("seasoned OIS (d0 < asOf) and single-curve IborSwapHelper reprice to < 1e-12",
        List.all (fn h => Real.abs (repriceHelper (d0, cSeasoned, cSeasoned, h)) < 1.0e~12) seasonedHelpers);
      check ("negative-rate curve with T+2 spot-lag deposits reprices to < 1e-12 with DF > 1",
        okNegReprice);
      check ("bootstrapDiscount rejects arbitrage, duplicates, empty helpers, and past maturities",
        raisesFinanceError (fn () => YieldCurve.bootstrapDiscount {
          id = "ARB", currency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, helpers = arbHelpers
        })
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapDiscount {
          id = "DUP", currency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, helpers = dupHelpers
        })
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapDiscount {
          id = "EMPTY", currency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, helpers = []
        })
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapDiscount {
          id = "PAST", currency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount,
          helpers = [YieldCurve.ZeroBondHelper {tenorLabel = "PAST", maturity = d0, pricePct = 100.0}]
        }))
    end

  (* ---- 4. Dual-Curve IBOR Projection & FX-Implied Cross-Currency Basis ---- *)

  fun testDualCurveAndFxBasis () =
    let
      val d0 = ymd (2026, 1, 5)
      val cal = BusinessCalendar.usFederal
      val roll = BusinessCalendar.ModifiedFollowing
      val dcCurve = BusinessCalendar.Act365Fixed

      val d3m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 3)
      val d6m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 6)
      val d9m = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorMonths 9)
      val d1y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 1)
      val d2y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 2)
      val d3y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 3)
      val d5y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 5)
      val d10y = BusinessCalendar.advanceTenor (cal, roll) (d0, BusinessCalendar.TenorYears 10)

      val oisCurve = YieldCurve.bootstrapDiscount {
        id = "USD-SOFR",
        currency = Money.usd,
        asOf = d0,
        dayCount = dcCurve,
        interp = YieldCurve.MonotonePchipZero,
        helpers = [
          YieldCurve.DepositHelper {tenorLabel = "3M", startDate = d0, maturity = d3m, rate = 0.0400, dayCount = BusinessCalendar.Act360},
          YieldCurve.OisSwapHelper {tenorLabel = "1Y", schedule = makeSched (d0, d1y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = 0.0410, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
          YieldCurve.OisSwapHelper {tenorLabel = "2Y", schedule = makeSched (d0, d2y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = 0.0420, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
          YieldCurve.OisSwapHelper {tenorLabel = "5Y", schedule = makeSched (d0, d5y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = 0.0435, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360},
          YieldCurve.OisSwapHelper {tenorLabel = "10Y", schedule = makeSched (d0, d10y, BusinessCalendar.TenorYears 1, cal, roll), fixedRate = 0.0450, fixedDayCount = BusinessCalendar.Act360, floatDayCount = BusinessCalendar.Act360}
        ]
      }

      (* 3M IBOR swaps quoted +30 bps above OIS *)
      fun iborSwap (lbl, mat, rate) =
        YieldCurve.IborSwapHelper {
          tenorLabel = lbl,
          fixedSchedule = makeSched (d0, mat, BusinessCalendar.TenorMonths 6, cal, roll),
          floatSchedule = makeSched (d0, mat, BusinessCalendar.TenorMonths 3, cal, roll),
          fixedRate = rate,
          fixedDayCount = BusinessCalendar.Thirty360Us,
          floatDayCount = BusinessCalendar.Act360
        }

      val projHelpers = [
        YieldCurve.DepositHelper {tenorLabel = "3M", startDate = d0, maturity = d3m, rate = 0.0430, dayCount = BusinessCalendar.Act360},
        YieldCurve.FraHelper {tenorLabel = "3x6", startDate = d3m, endDate = d6m, rate = 0.0435, dayCount = BusinessCalendar.Act360},
        YieldCurve.FraHelper {tenorLabel = "6x9", startDate = d6m, endDate = d9m, rate = 0.0440, dayCount = BusinessCalendar.Act360},
        iborSwap ("1Y", d1y, 0.0442),
        iborSwap ("2Y", d2y, 0.0452),
        iborSwap ("3Y", d3y, 0.0460),
        iborSwap ("5Y", d5y, 0.0470),
        iborSwap ("10Y", d10y, 0.0488)
      ]

      fun checkDualCurve interpKind =
        let
          val proj = YieldCurve.bootstrapProjection {
            id = "USD-3M-IBOR",
            currency = Money.usd,
            asOf = d0,
            dayCount = dcCurve,
            interp = interpKind,
            discountCurve = oisCurve,
            helpers = projHelpers
          }
          val okReprice =
            List.all (fn h => Real.abs (repriceHelper (d0, oisCurve, proj, h)) < 1.0e~12) projHelpers
          val okPositiveBasis =
            YieldCurve.zeroRate (proj, YieldCurve.Continuous, d1y) > YieldCurve.zeroRate (oisCurve, YieldCurve.Continuous, d1y) + 0.0020
            andalso YieldCurve.zeroRate (proj, YieldCurve.Continuous, d5y) > YieldCurve.zeroRate (oisCurve, YieldCurve.Continuous, d5y) + 0.0020
            andalso YieldCurve.zeroRate (proj, YieldCurve.Continuous, d10y) > YieldCurve.zeroRate (oisCurve, YieldCurve.Continuous, d10y) + 0.0020
        in
          okReprice andalso okPositiveBasis
        end

      (* FX-implied cross-currency basis discount curve (EUR base -> USD quote) *)
      val eurBase = YieldCurve.flat {
        id = "EUR-ESTR", currency = Money.eur, asOf = d0,
        continuousRate = 0.028, dayCount = dcCurve
      }
      val spotEurUsd = 1.10
      val fxPillars = [
        {tenorLabel = "3M", maturity = d3m, outrightForward = 1.1045},
        {tenorLabel = "6M", maturity = d6m, outrightForward = 1.1092},
        {tenorLabel = "1Y", maturity = d1y, outrightForward = 1.1190},
        {tenorLabel = "2Y", maturity = d2y, outrightForward = 1.1395},
        {tenorLabel = "5Y", maturity = d5y, outrightForward = 1.2080}
      ]
      val usdFxImplied = YieldCurve.bootstrapFxImpliedDiscount {
        id = "USD-EUR-CSA-BASIS",
        quoteCurrency = Money.usd,
        asOf = d0,
        dayCount = dcCurve,
        interp = YieldCurve.LogLinearDiscount,
        spotQuotePerBase = spotEurUsd,
        baseDiscountCurve = eurBase,
        pillars = fxPillars
      }
      val cipExact =
        List.all (fn {maturity, outrightForward, ...} =>
          let
            val pBase = YieldCurve.discount (eurBase, maturity)
            val pQuote = YieldCurve.discount (usdFxImplied, maturity)
            val impliedFwd = spotEurUsd * (pBase / pQuote)
          in
            approxEq (impliedFwd, outrightForward, 1.0e~12)
          end) fxPillars
    in
      check ("dual-curve bootstrapProjection reprices all helpers to < 1e-12 with IBOR > OIS (LogLinear)",
        checkDualCurve YieldCurve.LogLinearDiscount);
      check ("dual-curve bootstrapProjection reprices all helpers to < 1e-12 with IBOR > OIS (PCHIP)",
        checkDualCurve YieldCurve.MonotonePchipZero);
      check ("dual-curve bootstrapProjection reprices all helpers to < 1e-12 with IBOR > OIS (LogCubic)",
        checkDualCurve YieldCurve.LogCubicDiscount);
      check ("bootstrapProjection enforces currency and asOf matching",
        raisesFinanceError (fn () => YieldCurve.bootstrapProjection {
          id = "BAD-CCY", currency = Money.eur, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, discountCurve = oisCurve, helpers = projHelpers
        })
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapProjection {
          id = "BAD-DATE", currency = Money.usd, asOf = CivilDate.addDays (d0, 1), dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, discountCurve = oisCurve, helpers = projHelpers
        }));
      check ("bootstrapFxImpliedDiscount enforces exact covered interest-rate parity",
        cipExact
        andalso YieldCurve.currency usdFxImplied = Money.usd
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapFxImpliedDiscount {
          id = "BAD", quoteCurrency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, spotQuotePerBase = ~1.1,
          baseDiscountCurve = eurBase, pillars = fxPillars
        })
        andalso raisesFinanceError (fn () => YieldCurve.bootstrapFxImpliedDiscount {
          id = "BAD2", quoteCurrency = Money.usd, asOf = d0, dayCount = dcCurve,
          interp = YieldCurve.LogLinearDiscount, spotQuotePerBase = 1.1,
          baseDiscountCurve = eurBase,
          pillars = [{tenorLabel = "1Y", maturity = d1y, outrightForward = 1.12},
                     {tenorLabel = "6M", maturity = d6m, outrightForward = 1.11}]
        }))
    end

  (* ---- 5. Compounded-in-Arrears RFR ---- *)

  fun testCompoundedRfr () =
    let
      val asOf = ymd (2026, 1, 15)
      val cal = BusinessCalendar.usFederal
      val dc = BusinessCalendar.Act360
      val curve = YieldCurve.fromZeroRates {
        id = "USD-SOFR",
        currency = Money.usd,
        asOf = asOf,
        dayCount = BusinessCalendar.Act365Fixed,
        compounding = YieldCurve.Continuous,
        interp = YieldCurve.MonotonePchipZero,
        pillars = Vector.fromList [
          (ymd (2026, 4, 15), 0.0410),
          (ymd (2026, 7, 15), 0.0425),
          (ymd (2027, 1, 15), 0.0440)
        ]
      }

      (* Purely forward period [2026-01-20, 2026-04-20]: telescoping identity *)
      val fwdStart = ymd (2026, 1, 20)
      val fwdEnd = ymd (2026, 4, 20)
      val rfrFwd = YieldCurve.compoundedRfr {
        curve = curve, calendar = cal, dayCount = dc,
        startDate = fwdStart, endDate = fwdEnd,
        lookupFixing = fn _ => NONE
      }
      val simpleFwd = YieldCurve.forwardRate (curve, dc, fwdStart, fwdEnd)

      (* Mixed historical + forward period [2026-01-12 (Mon), 2026-01-21 (Wed)]
         2026-01-12 Mon -> 13 (1d), 13 Tue -> 14 (1d), 14 Wed -> 15 (1d) [historical < asOf]
         2026-01-15 Thu -> 16 (1d), 16 Fri -> 20 (4d over MLK Day Mon Jan 19!), 20 Tue -> 21 (1d) [forward] *)
      val mixStart = ymd (2026, 1, 12)
      val mixEnd = ymd (2026, 1, 21)
      fun histFixing d =
        if d = ymd (2026, 1, 12) then SOME 0.0405
        else if d = ymd (2026, 1, 13) then SOME 0.0408
        else if d = ymd (2026, 1, 14) then SOME 0.0412
        else NONE
      val rfrMix = YieldCurve.compoundedRfr {
        curve = curve, calendar = cal, dayCount = dc,
        startDate = mixStart, endDate = mixEnd,
        lookupFixing = histFixing
      }
      val expectedProd =
        (1.0 + 0.0405 * (1.0 / 360.0))
        * (1.0 + 0.0408 * (1.0 / 360.0))
        * (1.0 + 0.0412 * (1.0 / 360.0))
        * (YieldCurve.discount (curve, ymd (2026, 1, 15)) / YieldCurve.discount (curve, ymd (2026, 1, 21)))
      val expectedMix = (expectedProd - 1.0) / (9.0 / 360.0)
    in
      check ("purely forward compoundedRfr satisfies exact telescoping forward-rate identity",
        approxEq (rfrFwd, simpleFwd, 1.0e~12));
      check ("mixed historical + forward compoundedRfr handles weekend/MLK holiday accurately",
        approxEq (rfrMix, expectedMix, 1.0e~13));
      check ("compoundedRfr raises FinanceError on missing historical fixing or inverted dates",
        raisesFinanceError (fn () => YieldCurve.compoundedRfr {
          curve = curve, calendar = cal, dayCount = dc,
          startDate = mixStart, endDate = mixEnd,
          lookupFixing = fn d => if d = ymd (2026, 1, 12) then SOME 0.04 else NONE
        })
        andalso raisesFinanceError (fn () => YieldCurve.compoundedRfr {
          curve = curve, calendar = cal, dayCount = dc,
          startDate = fwdEnd, endDate = fwdStart,
          lookupFixing = fn _ => NONE
        }))
    end

  (* ---- 6. CreditCurve & ISDA Standard CDS Bootstrapping ---- *)

  fun evalCdsParSpreadBps (
      discCurve : YieldCurve.t,
      cc : CreditCurve.t,
      q : CreditCurve.cds_quote
    ) : real =
    let
      val asOf = CreditCurve.asOf cc
      val recov = CreditCurve.recoveryRate cc
      val raw = BusinessCalendar.generateSchedule {
        effective = asOf,
        termination = #maturity q,
        tenor = #paymentTenor q,
        calendar = #calendar q,
        roll = #roll q,
        stub = BusinessCalendar.ShortFront,
        endOfMonth = false,
        maxPeriods = 2000
      }
      val dates =
        case raw of
          [] => [asOf, #maturity q]
        | _ :: rest => asOf :: rest
      (* High-order Simpson quadrature per coupon period split at curve knots as independent check *)
      val discTs = Vector.foldr (fn ((d, _), acc) => YieldCurve.yearFrac (discCurve, d) :: acc)
                     [] (YieldCurve.pillars discCurve)
      val credTs = Vector.foldr (fn ((d, _), acc) => YieldCurve.yearFrac (discCurve, d) :: acc)
                     [] (CreditCurve.knots cc)
      fun simpson (f : real -> real, a : real, b : real, nPanels : int) : real =
        let
          val h = (b - a) / Real.fromInt nPanels
          fun go (i, acc) =
            if i >= nPanels then acc
            else
              let
                val x0 = a + Real.fromInt i * h
                val x1 = x0 + 0.5 * h
                val x2 = x0 + h
              in
                go (i + 1, acc + (h / 6.0) * (f x0 + 4.0 * f x1 + f x2))
              end
        in
          go (0, 0.0)
        end
      fun mergeUnique (xs : real list) : real list =
        let
          fun ins (x, []) = [x]
            | ins (x, y :: ys) =
                if Real.abs (x - y) <= 1.0e~12 then y :: ys
                else if x < y then x :: y :: ys
                else y :: ins (x, ys)
        in
          List.foldl ins [] xs
        end
      fun walkPeriods (ds, protAcc, rpv01Acc) =
        case ds of
          [] => (protAcc, rpv01Acc)
        | [_] => (protAcc, rpv01Acc)
        | d1 :: (rest as d2 :: _) =>
            let
              val t1 = if d1 = asOf then 0.0 else YieldCurve.yearFrac (discCurve, d1)
              val t2 = YieldCurve.yearFrac (discCurve, d2)
              val tau = BusinessCalendar.yearFraction (#dayCount q) (d1, d2)
              val inner = List.filter (fn x => x > t1 + 1.0e~12 andalso x < t2 - 1.0e~12) (discTs @ credTs)
              val pts = mergeUnique ([t1, t2] @ inner)
              fun sumSubs ([], pA, aA) = (pA, aA)
                | sumSubs ([_], pA, aA) = (pA, aA)
                | sumSubs (a :: (rs as b :: _), pA, aA) =
                    let
                      val lam = CreditCurve.hazardRateAtTime (cc, 0.5 * (a + b))
                      val pSub = simpson (fn u =>
                        (1.0 - recov) * YieldCurve.discountAtTime (discCurve, u)
                        * lam * CreditCurve.survivalAtTime (cc, u), a, b, 16)
                      val aSub =
                        if #accruedOnDefault q then
                          simpson (fn u =>
                            (tau / (t2 - t1)) * (u - t1)
                            * YieldCurve.discountAtTime (discCurve, u)
                            * lam * CreditCurve.survivalAtTime (cc, u), a, b, 16)
                        else 0.0
                    in
                      sumSubs (rs, pA + pSub, aA + aSub)
                    end
              val (pP, aP) = sumSubs (pts, 0.0, 0.0)
              val sched = tau * YieldCurve.discountAtTime (discCurve, t2)
                          * CreditCurve.survivalAtTime (cc, t2)
            in
              walkPeriods (rest, protAcc + pP, rpv01Acc + sched + aP)
            end
      val (pvProt, rpv01) = walkPeriods (dates, 0.0, 0.0)
    in
      (pvProt / rpv01) * 1.0e4
    end

  fun testCreditCurveAndBootstrap () =
    let
      val d0 = ymd (2026, 1, 5)
      val dc = BusinessCalendar.Act365Fixed

      (* Flat curve and doc-comment example *)
      val ccFlat = CreditCurve.flat {
        entityId = "ACME",
        currency = Money.usd,
        asOf = d0,
        hazardRate = 0.02,
        recoveryRate = 0.4,
        dayCount = dc
      }
      val d1y = addYears (d0, 1)
      val d2y = addYears (d0, 2)
      val d3y = addYears (d0, 3)
      val d5y = addYears (d0, 5)
      val d7y = addYears (d0, 7)
      val d10y = addYears (d0, 10)

      val ccShiftedDown = CreditCurve.shiftHazardBps (ccFlat, ~500.0)
      val ccShiftedUp = CreditCurve.shiftHazardBps (ccFlat, 50.0)

      (* Piecewise-constant manual curve *)
      val ccPw = CreditCurve.fromPiecewiseHazard {
        entityId = "BETA",
        currency = Money.usd,
        asOf = d0,
        recoveryRate = 0.35,
        dayCount = dc,
        knots = Vector.fromList [(d1y, 0.01), (d3y, 0.02), (d5y, 0.03)]
      }

      (* Flat discount curve r = 0.04 for exact SciPy brentq + quad cross-check *)
      val discFlat = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = d0,
        continuousRate = 0.04, dayCount = dc
      }
      fun mkQuote (lbl, mat, sp, accr, cal, roll) : CreditCurve.cds_quote = {
        tenorLabel = lbl,
        maturity = mat,
        parSpreadBps = sp,
        runningCouponBps = 100.0,
        paymentTenor = BusinessCalendar.TenorMonths 3,
        calendar = cal,
        roll = roll,
        dayCount = BusinessCalendar.Act360,
        accruedOnDefault = accr
      }

      (* Intentionally shuffled input quotes *)
      val qsAccr = [
        mkQuote ("5Y", d5y, 110.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted),
        mkQuote ("1Y", d1y, 60.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted),
        mkQuote ("10Y", d10y, 150.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted),
        mkQuote ("3Y", d3y, 85.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted),
        mkQuote ("7Y", d7y, 130.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      ]
      val qsNoAccr = List.map (fn q =>
        mkQuote (#tenorLabel q, #maturity q, #parSpreadBps q, false, #calendar q, #roll q)) qsAccr

      val ccAccr = CreditCurve.bootstrapCds {
        entityId = "CORP-A", currency = Money.usd, asOf = d0,
        recoveryRate = 0.40, discountCurve = discFlat, quotes = qsAccr
      }
      val ccNoAccr = CreditCurve.bootstrapCds {
        entityId = "CORP-A", currency = Money.usd, asOf = d0,
        recoveryRate = 0.40, discountCurve = discFlat, quotes = qsNoAccr
      }

      (* Independent 15-digit SciPy brentq + quad reference hazard rates *)
      val refAccr = [
        0.010088302133074,
        0.016568214139860,
        0.025828180963165,
        0.032440489191244,
        0.036432194365340
      ]
      val refNoAccr = [
        0.010075559850303,
        0.016535594704316,
        0.025754514114223,
        0.032324616846457,
        0.036280969943046
      ]
      fun checkHazards (cc, refs) =
        let
          val ks = CreditCurve.knots cc
          fun go (_, []) = true
            | go (i, r :: rs) =
                approxEq (#2 (Vector.sub (ks, i)), r, 1.0e~11) andalso go (i + 1, rs)
        in
          Vector.length ks = List.length refs andalso go (0, refs)
        end

      (* Integration-by-parts exact identity: r = 0, R = 0.4, s = 120 bps, Act365Fixed, accrued = true
         => exact continuous limit lambda = s / (1 - R) = 0.012 / 0.6 = 0.02! *)
      val discZero = YieldCurve.flat {
        id = "ZERO", currency = Money.usd, asOf = d0, continuousRate = 0.0, dayCount = dc
      }
      val ccExactZeroR = CreditCurve.bootstrapCds {
        entityId = "EXACT", currency = Money.usd, asOf = d0, recoveryRate = 0.40,
        discountCurve = discZero,
        quotes = [{
          tenorLabel = "5Y", maturity = d5y, parSpreadBps = 120.0, runningCouponBps = 100.0,
          paymentTenor = BusinessCalendar.TenorMonths 3,
          calendar = BusinessCalendar.isoWeekends, roll = BusinessCalendar.Unadjusted,
          dayCount = BusinessCalendar.Act365Fixed, accruedOnDefault = true
        }]
      }

      (* Multi-pillar non-flat discount curve + US Federal ModifiedFollowing CDS quotes *)
      val discSteep = YieldCurve.fromZeroRates {
        id = "USD-STEEP", currency = Money.usd, asOf = d0, dayCount = dc,
        compounding = YieldCurve.Continuous, interp = YieldCurve.LogLinearDiscount,
        pillars = Vector.fromList [
          (addMonths (d0, 6), 0.032),
          (d2y, 0.038),
          (d5y, 0.044),
          (d10y, 0.050)
        ]
      }
      val qsFed = [
        mkQuote ("1Y", d1y, 75.0, true, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing),
        mkQuote ("3Y", d3y, 115.0, true, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing),
        mkQuote ("5Y", d5y, 145.0, true, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing),
        mkQuote ("7Y", d7y, 170.0, true, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing),
        mkQuote ("10Y", d10y, 195.0, true, BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing)
      ]
      val ccFed = CreditCurve.bootstrapCds {
        entityId = "CORP-FED", currency = Money.usd, asOf = d0,
        recoveryRate = 0.40, discountCurve = discSteep, quotes = qsFed
      }

      (* Recovery = 0.0 boundary & weekend maturity with Following roll *)
      val qsWeekend = [
        mkQuote ("1Y-WKND", ymd (2026, 6, 20), 90.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Following),
        mkQuote ("3Y-WKND", ymd (2028, 6, 20), 125.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Following)
      ]
      val ccZeroRec = CreditCurve.bootstrapCds {
        entityId = "ZERO-REC", currency = Money.usd, asOf = d0,
        recoveryRate = 0.0, discountCurve = discSteep, quotes = qsWeekend
      }

      (* Negative implied hazard intensity case: 1Y = 600 bps, 3Y = 20 bps *)
      val qsNegHaz = [
        mkQuote ("1Y", d1y, 600.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted),
        mkQuote ("3Y", d3y, 20.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      ]
      val tooManyKnots =
        Vector.tabulate (CreditCurve.maxKnots + 1, fn i => (CivilDate.addDays (d0, i + 1), 0.01))
    in
      check ("CreditCurve.flat survival, defaultProb, forwardSurvival, and shiftHazardBps",
        CreditCurve.entityId ccFlat = "ACME"
        andalso CreditCurve.currency ccFlat = Money.usd
        andalso CreditCurve.asOf ccFlat = d0
        andalso approxEq (CreditCurve.recoveryRate ccFlat, 0.4, 1.0e~15)
        andalso approxEq (CreditCurve.survival (ccFlat, d0), 1.0, 1.0e~15)
        andalso approxEq (CreditCurve.survivalAtTime (ccFlat, 1.0), Math.exp ~0.02, 1.0e~14)
        andalso approxEq (CreditCurve.defaultProb (ccFlat, d1y),
                          1.0 - CreditCurve.survival (ccFlat, d1y), 1.0e~15)
        andalso approxEq (CreditCurve.forwardSurvival (ccFlat, d1y, d3y),
                          CreditCurve.survival (ccFlat, d3y) / CreditCurve.survival (ccFlat, d1y), 1.0e~14)
        andalso approxEq (CreditCurve.hazardRateAtTime (ccShiftedDown, 2.0), 0.0, 1.0e~15)
        andalso approxEq (CreditCurve.survivalAtTime (ccShiftedDown, 5.0), 1.0, 1.0e~15)
        andalso approxEq (CreditCurve.hazardRateAtTime (ccShiftedUp, 2.0), 0.025, 1.0e~15));

      check ("fromPiecewiseHazard piecewise-constant intensity and flat tail extension",
        approxEq (CreditCurve.hazardRateAtTime (ccPw, 0.5), 0.01, 1.0e~15)
        andalso approxEq (CreditCurve.hazardRateAtTime (ccPw, 2.0), 0.02, 1.0e~15)
        andalso approxEq (CreditCurve.hazardRateAtTime (ccPw, 4.0), 0.03, 1.0e~15)
        andalso approxEq (CreditCurve.hazardRateAtTime (ccPw, 12.0), 0.03, 1.0e~15)
        andalso approxEq (CreditCurve.survivalAtTime (ccPw, 1.0), Math.exp ~0.01, 1.0e~14)
        andalso approxEq (CreditCurve.forwardSurvival (ccPw, d1y, d5y),
                          CreditCurve.survival (ccPw, d5y) / CreditCurve.survival (ccPw, d1y), 1.0e~14));

      check ("bootstrapCds matches SciPy brentq+quad 1Y/3Y/5Y/7Y/10Y hazards to 1e-11 (accrued=true & false)",
        checkHazards (ccAccr, refAccr) andalso checkHazards (ccNoAccr, refNoAccr));

      check ("bootstrapCds exact integration-by-parts continuous limit at r=0 (lambda = s/(1-R))",
        approxEq (CreditCurve.hazardRateAtTime (ccExactZeroR, 2.5), 0.02, 1.0e~13));

      check ("bootstrapCds reprices all 1Y/3Y/5Y/7Y/10Y CDS quotes to < 1e-10 bps via independent Simpson",
        List.all (fn q => approxEq (evalCdsParSpreadBps (discFlat, ccAccr, q), #parSpreadBps q, 1.0e~10)) qsAccr
        andalso List.all (fn q => approxEq (evalCdsParSpreadBps (discFlat, ccNoAccr, q), #parSpreadBps q, 1.0e~10)) qsNoAccr
        andalso List.all (fn q => approxEq (evalCdsParSpreadBps (discSteep, ccFed, q), #parSpreadBps q, 1.0e~10)) qsFed
        andalso List.all (fn q => approxEq (evalCdsParSpreadBps (discSteep, ccZeroRec, q), #parSpreadBps q, 1.0e~10)) qsWeekend);

      check ("Signature Example claims hold verbatim",
        Money.currencyFromCode "USD" = Money.usd
        andalso Money.currencyCode Money.eur = "EUR"
        andalso Real.abs (#amount (Money.add (Money.money (Money.usd, 10.0), Money.money (Money.usd, 2.5))) - 12.5) < 1.0e~12
        andalso Money.riskClassOf (Money.RatePillar {curveId = "USD-SOFR", tenor = "5Y"}) = Money.Girr
        andalso let
                  val exD0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1}
                  val exYc = YieldCurve.flat {
                    id = "USD-OIS", currency = Money.usd, asOf = exD0,
                    continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed
                  }
                  val exCc = CreditCurve.flat {
                    entityId = "ACME", currency = Money.usd, asOf = exD0,
                    hazardRate = 0.02, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed
                  }
                in
                  Real.abs (YieldCurve.discount (exYc, exD0) - 1.0) < 1.0e~15
                  andalso Real.abs (CreditCurve.survivalAtTime (exCc, 1.0) - Math.exp ~0.02) < 1.0e~14
                end);

      check ("CreditCurve validation and negative implied hazard raise FinanceError",
        CreditCurve.maxKnots = 256
        andalso raisesFinanceError (fn () => CreditCurve.flat {
          entityId = "E", currency = Money.usd, asOf = d0, hazardRate = ~0.01, recoveryRate = 0.4, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.flat {
          entityId = "E", currency = Money.usd, asOf = d0, hazardRate = 0.01, recoveryRate = 1.0, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.flat {
          entityId = "E", currency = Money.usd, asOf = d0, hazardRate = 0.01, recoveryRate = ~0.1, dayCount = dc
        })
        andalso raisesFinanceError (fn () => CreditCurve.fromPiecewiseHazard {
          entityId = "E", currency = Money.usd, asOf = d0, recoveryRate = 0.4, dayCount = dc,
          knots = tooManyKnots
        })
        andalso raisesFinanceError (fn () => CreditCurve.fromPiecewiseHazard {
          entityId = "E", currency = Money.usd, asOf = d0, recoveryRate = 0.4, dayCount = dc,
          knots = Vector.fromList [(d2y, 0.01), (d1y, 0.02)]
        })
        andalso raisesFinanceError (fn () => CreditCurve.bootstrapCds {
          entityId = "NEG", currency = Money.usd, asOf = d0, recoveryRate = 0.40,
          discountCurve = discFlat, quotes = qsNegHaz
        })
        andalso raisesFinanceError (fn () => CreditCurve.bootstrapCds {
          entityId = "ZERO-SP", currency = Money.usd, asOf = d0, recoveryRate = 0.40,
          discountCurve = discFlat,
          quotes = [mkQuote ("1Y", d1y, 0.0, true, BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)]
        })
        andalso raisesFinanceError (fn () => CreditCurve.bootstrapCds {
          entityId = "CCY-MIS", currency = Money.eur, asOf = d0, recoveryRate = 0.40,
          discountCurve = discFlat, quotes = qsAccr
        })
        andalso raisesFinanceError (fn () => CreditCurve.bootstrapCds {
          entityId = "DATE-MIS", currency = Money.usd, asOf = CivilDate.addDays (d0, 1), recoveryRate = 0.40,
          discountCurve = discFlat, quotes = qsAccr
        })
        andalso raisesFinanceError (fn () => CreditCurve.survival (ccFlat, CivilDate.addDays (d0, ~1)))
        andalso raisesFinanceError (fn () => CreditCurve.forwardSurvival (ccFlat, d2y, d1y)))
    end

  fun testFinanceErrorPrettyRepl () =
    let
      val () = FinanceLimits.validate FinanceLimits.default
      val () = FinanceLimits.validate FinanceLimits.strict
      val () = FinanceLimits.validate FinanceLimits.unlimited
      val badLim : FinanceLimits.t = {
        maxScenarioCells = IntInf.fromInt 0,
        maxPaths = 100,
        maxGridDates = 100,
        maxPdeSpaceNodes = 100,
        maxPdeTimeSteps = 100,
        maxLsmDegree = 3,
        maxBootstrapIters = 50,
        maxCurvePillars = 64
      }
      val limRejected =
        (FinanceLimits.validate badLim; false)
        handle FinanceError.Error {code, ...} => code = FinanceError.LimitExceeded
      val errFmt = FinanceError.format {code = FinanceError.InvalidCurrency, message = "bad ccy"}
      val d0 = ymd (2026, 1, 5)
      val yc = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = d0,
        continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed
      }
      val cc = CreditCurve.flat {
        entityId = "ACME", currency = Money.usd, asOf = d0,
        hazardRate = 0.02, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed
      }
      val vs = VolSurface.flatBlack {
        id = "SPX", asOf = d0, dayCount = BusinessCalendar.Act365Fixed, vol = 0.20
      }
      val m = Market.withVolSurface (Market.withCreditCurve (Market.withYieldCurve (Market.empty d0, yc), cc), vs)
      val bag = Money.fromAmounts [Money.money (Money.usd, 100.0), Money.money (Money.eur, 50.0)]
      val inst = Instrument.Cash {currency = Money.usd, amount = 250.0, settlementDate = d0}
      val opts = FinancePretty.defaultOptions
      val () = FinanceRepl.installPrinters ()
      val savedOpts = FinanceRepl.getPrintOptions ()
      val () = FinanceRepl.setPrintOptions {
        precision = 2, maxRows = 6, maxWidth = 80, showDetails = false, ascii = true
      }
      val p0 = FinanceRepl.prettyYieldCurve 0 () yc
      val p1 = FinanceRepl.prettyYieldCurve 4 () yc
      val p2 = FinanceRepl.prettyInstrument 4 () inst
      val () = FinanceRepl.setPrintOptions savedOpts
    in
      check ("FinanceError.format and codeToString",
        errFmt = "[InvalidCurrency] bad ccy"
        andalso FinanceError.codeToString FinanceError.ConvergenceFailure = "ConvergenceFailure");
      check ("FinanceLimits.validate rejects zero cap with LimitExceeded", limRejected);
      check ("FinancePretty formats currency/amount/bag/curves/surface/market/instrument",
        FinancePretty.render 80 (FinancePretty.docCurrency opts Money.usd) = "USD"
        andalso String.isSubstring "USD" (FinancePretty.render 80 (FinancePretty.docAmount opts (Money.money (Money.usd, 10.0))))
        andalso String.isSubstring "MoneyBag" (FinancePretty.render 80 (FinancePretty.docBag opts bag))
        andalso String.isSubstring "USD-OIS" (FinancePretty.render 80 (FinancePretty.docYieldCurve opts yc))
        andalso String.isSubstring "ACME" (FinancePretty.render 80 (FinancePretty.docCreditCurve opts cc))
        andalso String.isSubstring "SPX" (FinancePretty.render 80 (FinancePretty.docVolSurface opts vs))
        andalso String.isSubstring "Market(" (FinancePretty.render 80 (FinancePretty.docMarket opts m))
        andalso String.isSubstring "Cash(" (FinancePretty.render 80 (FinancePretty.docInstrument opts inst)));
      check ("FinanceRepl options and depth 0/>0 printers work",
        let
          val _ = (p0, p1, p2)
        in
          #precision (FinanceRepl.getPrintOptions ()) = #precision savedOpts
        end)
    end

  fun testAuditRegressions () =
    let
      val nanVal = 0.0 / 0.0
      val badInf : Money.amount = {currency = Money.usd, amount = Real.posInf}
      val badNan : Money.amount = {currency = Money.usd, amount = nanVal}
      val bigPos = Money.roundMinor (Money.money (Money.usd, 1.0e14 + 0.25))
      val bigNeg = Money.roundMinor (Money.money (Money.usd, ~(1.0e14 + 0.25)))

      (* Weekend startDate carry-forward fixing in compoundedRfr *)
      val asOfRfr = ymd (2026, 1, 6) (* Tuesday *)
      val ycRfr = YieldCurve.flat {
        id = "USD-SOFR", currency = Money.usd, asOf = asOfRfr,
        continuousRate = 0.05, dayCount = BusinessCalendar.Act360
      }
      val dFri = ymd (2026, 1, 2)
      val dSat = ymd (2026, 1, 3)
      val dMon = ymd (2026, 1, 5)
      val dEnd = ymd (2026, 1, 8)
      fun fixLookup d =
        if d = dFri orelse d = dMon then SOME 0.05 else NONE
      val rfrRate = YieldCurve.compoundedRfr {
        curve = ycRfr,
        calendar = BusinessCalendar.usFederal,
        dayCount = BusinessCalendar.Act360,
        startDate = dSat,
        endDate = dEnd,
        lookupFixing = fixLookup
      }

      (* Tiny hazard defaultProb avoids 1 - exp(-h) catastrophic cancellation *)
      val d0 = ymd (2026, 1, 5)
      val d1 = ymd (2027, 1, 5)
      val ccTiny = CreditCurve.flat {
        entityId = "ULTRA-SAFE", currency = Money.usd, asOf = d0,
        hazardRate = 1.0e~12, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed
      }
      val dpTiny = CreditCurve.defaultProb (ccTiny, d1)
    in
      check ("Money.neg and same-currency convert reject forged NaN/Inf amounts",
        raisesFinanceError (fn () => Money.neg badInf)
        andalso raisesFinanceError (fn () => Money.neg badNan)
        andalso raisesFinanceError (fn () => Money.convert (fn _ => 1.0) Money.usd badInf)
        andalso raisesFinanceError (fn () => Money.convert (fn _ => 1.0) Money.usd badNan));
      check ("Money.roundMinor preserves exact cents at large magnitudes (1e14 + 0.25)",
        Real.== (#amount bigPos, 1.0e14 + 0.25)
        andalso Real.== (#amount bigNeg, ~(1.0e14 + 0.25)));
      check ("Money.riskClassOf classifies built-in FX and swaption vol naming conventions",
        Money.riskClassOf (Money.VolFactor {surfaceId = "EURUSD-VOL", expiry = "1Y", strikeOrDelta = "ATM"}) = Money.FxRisk
        andalso Money.riskClassOf (Money.VolFactor {surfaceId = "EUR/USD-VOL", expiry = "1Y", strikeOrDelta = "ATM"}) = Money.FxRisk
        andalso Money.riskClassOf (Money.VolFactor {surfaceId = "USDJPY-VOL", expiry = "1Y", strikeOrDelta = "ATM"}) = Money.FxRisk
        andalso Money.riskClassOf (Money.VolFactor {surfaceId = "EUR/USD", expiry = "1Y", strikeOrDelta = "ATM"}) = Money.FxRisk
        andalso Money.riskClassOf (Money.VolFactor {surfaceId = "USD-SWPT-VOL", expiry = "5Y", strikeOrDelta = "ATM"}) = Money.Girr
        andalso Money.riskClassOf (Money.VolFactor {surfaceId = "EUR-FLOOR-VOL", expiry = "2Y", strikeOrDelta = "ATM"}) = Money.Girr);
      check ("YieldCurve.compoundedRfr carries forward prior business day fixing on weekend startDate",
        approxEq (rfrRate, 0.05, 2.0e~3));
      check ("CreditCurve.defaultProb preserves full precision for tiny cumulative hazard",
        approxEq (dpTiny, 1.0e~12, 1.0e~20))
    end

  val tests =
    Test.describe "finance/money_curves"
      [Test.it "money-currencies-bags-and-taxonomy" testMoneyAndTaxonomy,
       Test.it "yield-curve-construction-and-interpolants" testYieldCurveInterpolants,
       Test.it "yield-curve-single-curve-bootstrap" testSingleCurveBootstrap,
       Test.it "yield-curve-dual-curve-and-fx-basis" testDualCurveAndFxBasis,
       Test.it "yield-curve-compounded-rfr" testCompoundedRfr,
       Test.it "credit-curve-and-isda-cds-bootstrap" testCreditCurveAndBootstrap,
       Test.it "audit-regressions" testAuditRegressions,
       Test.it "finance-error-limits-pretty-repl" testFinanceErrorPrettyRepl]
end

structure FinanceMoneyCurvesTestsMain =
  Main (struct val name = "finance/money_curves" val tests = FinanceMoneyCurvesTests.tests end)
val () = FinanceMoneyCurvesTestsMain.main ()
